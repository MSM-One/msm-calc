import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/app_update_config.dart';
import '../widgets/update_dialog.dart';
import 'apk_installer.dart';
import 'web_update_service.dart';

/// Parsed and validated update manifest payload.
class AppUpdateInfo {
  final int versionCode;
  final String versionName;
  final String apkUrl;
  final bool forceUpdate;
  final String releaseNotes;

  /// Installed builds below this must update before continuing (0 = none).
  final int minSupportedVersionCode;

  /// APKs the app can install itself, by Android ABI. [apkUrl] is the fallback.
  final Map<String, ApkDownload> downloads;

  const AppUpdateInfo({
    required this.versionCode,
    required this.versionName,
    required this.apkUrl,
    required this.forceUpdate,
    required this.releaseNotes,
    this.minSupportedVersionCode = 0,
    this.downloads = const {},
  });

  static int? _parseCode(dynamic raw) {
    if (raw is int) return raw;
    if (raw is String) return int.tryParse(raw.trim());
    return null;
  }

  /// Parses and strictly validates the hosted update manifest JSON.
  /// The `latest_*`/`notes` names are preferred; the older names are what apps
  /// up to 1.0.2 read, and stay accepted here.
  /// Throws [FormatException] on missing or invalid fields.
  factory AppUpdateInfo.fromJson(Map<String, dynamic> json) {
    final int? parsedCode =
        _parseCode(json['latest_version_code'] ?? json['version_code']);
    if (parsedCode == null || parsedCode <= 0) {
      throw const FormatException(
          'Manifest "version_code" must be a positive integer.');
    }

    final dynamic rawMin = json['min_supported_version_code'];
    final int? parsedMin = rawMin == null ? 0 : _parseCode(rawMin);
    // A minimum above the latest release would block everyone for good.
    if (parsedMin == null || parsedMin < 0 || parsedMin > parsedCode) {
      throw const FormatException(
          'Manifest "min_supported_version_code" must be an integer no higher than the latest version code.');
    }

    final dynamic rawName = json['latest_version_name'] ?? json['version_name'];
    if (rawName is! String || rawName.trim().isEmpty) {
      throw const FormatException(
          'Manifest "version_name" must be a non-empty string.');
    }

    final dynamic rawUrl = json['apk_url'];
    if (rawUrl is! String || rawUrl.trim().isEmpty) {
      throw const FormatException(
          'Manifest "apk_url" must be a non-empty HTTPS URL.');
    }
    final Uri? parsedUri = Uri.tryParse(rawUrl.trim());
    if (parsedUri == null ||
        parsedUri.scheme.toLowerCase() != 'https' ||
        parsedUri.host.isEmpty) {
      throw const FormatException('Manifest "apk_url" must use HTTPS.');
    }

    final dynamic rawForce = json['force_update'];
    if (rawForce != null && rawForce is! bool) {
      throw const FormatException('Manifest "force_update" must be a boolean.');
    }

    final dynamic rawNotes = json['notes'] ?? json['release_notes'];
    final String parsedNotes;
    if (rawNotes == null) {
      parsedNotes = '';
    } else if (rawNotes is String) {
      parsedNotes = rawNotes.trim();
    } else if (rawNotes is List) {
      final List<String> lines = [];
      for (final item in rawNotes) {
        if (item is! String) {
          throw const FormatException(
              'Manifest "release_notes" list must contain only strings.');
        }
        final trimmed = item.trim();
        if (trimmed.isNotEmpty) lines.add(trimmed);
      }
      parsedNotes = lines.join('\n');
    } else {
      throw const FormatException(
          'Manifest "release_notes" must be a string or list of strings.');
    }

    return AppUpdateInfo(
      versionCode: parsedCode,
      versionName: rawName.trim(),
      apkUrl: rawUrl.trim(),
      forceUpdate: rawForce == true,
      releaseNotes: parsedNotes,
      minSupportedVersionCode: parsedMin,
      downloads: _parseDownloads(json['downloads']),
    );
  }

  /// Skips invalid entries, so a mistake here falls back to [apkUrl] instead of
  /// hiding the update. A malformed checksum drops the entry, never the check.
  static Map<String, ApkDownload> _parseDownloads(dynamic raw) {
    final result = <String, ApkDownload>{};
    if (raw is! Map) return result;
    raw.forEach((abi, entry) {
      if (abi is! String || entry is! Map) return;
      final url = entry['url'];
      final uri = url is String ? Uri.tryParse(url.trim()) : null;
      if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return;
      final hash = entry['sha256'];
      if (hash != null &&
          (hash is! String ||
              !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(hash.trim()))) {
        return;
      }
      result[abi] = ApkDownload(
          url: uri.toString(), sha256: (hash as String?)?.trim().toLowerCase());
    });
    return result;
  }

  AppUpdateInfo _asForced() => AppUpdateInfo(
        versionCode: versionCode,
        versionName: versionName,
        apkUrl: apkUrl,
        forceUpdate: true,
        releaseNotes: releaseNotes,
        minSupportedVersionCode: minSupportedVersionCode,
        downloads: downloads,
      );
}

sealed class UpdateCheckResult {
  const UpdateCheckResult();

  const factory UpdateCheckResult.upToDate() = UpdateUpToDate;
  const factory UpdateCheckResult.available(AppUpdateInfo info) =
      UpdateAvailable;
  const factory UpdateCheckResult.failed(String reason) = UpdateCheckFailed;
}

class UpdateUpToDate extends UpdateCheckResult {
  const UpdateUpToDate();
}

class UpdateAvailable extends UpdateCheckResult {
  final AppUpdateInfo info;
  const UpdateAvailable(this.info);
}

class UpdateCheckFailed extends UpdateCheckResult {
  final String reason;
  const UpdateCheckFailed(this.reason);
}

/// Checks a hosted HTTPS JSON manifest for newer direct-APK Android builds.
/// Web-safe: strictly no-op on web and non-Android platforms (no `dart:io`).
class AppUpdateService {
  static const String _throttlePrefsKey = 'app_update_last_check_ms';
  static final AppUpdateService instance = AppUpdateService();

  static bool _isDialogOpen = false;
  static DateTime? _inMemoryThrottleAt;

  final http.Client? _httpClient;
  final Future<PackageInfo> Function() _packageInfoProvider;
  final DateTime Function() _clock;
  final bool Function() _isSupportedPlatform;
  final String _manifestUrl;
  final Duration _requestTimeout;
  final Duration _retryDelay;

  AppUpdateService({
    http.Client? httpClient,
    Future<PackageInfo> Function()? packageInfoProvider,
    DateTime Function()? clock,
    bool Function()? isSupportedPlatform,
    String manifestUrl = AppUpdateConfig.manifestUrl,
    Duration requestTimeout = AppUpdateConfig.requestTimeout,
    Duration retryDelay = AppUpdateConfig.retryDelay,
  })  : _httpClient = httpClient,
        _packageInfoProvider = packageInfoProvider ?? PackageInfo.fromPlatform,
        _clock = clock ?? DateTime.now,
        _isSupportedPlatform = isSupportedPlatform ?? defaultIsAndroidPlatform,
        _manifestUrl = manifestUrl,
        _requestTimeout = requestTimeout,
        _retryDelay = retryDelay;

  static bool defaultIsAndroidPlatform() =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// True when running on Android and [AppUpdateConfig.enabled] is enabled.
  bool get isUpdateSupported =>
      AppUpdateConfig.enabled && _isSupportedPlatform();

  /// Compares integer build numbers. Unparseable local build numbers fall back to 0.
  static bool isNewer(int remoteVersionCode, String localBuildNumber) {
    return remoteVersionCode > baseBuildNumber(localBuildNumber);
  }

  /// The `+N` from pubspec.yaml for an installed build number.
  ///
  /// `flutter build apk --split-per-abi` installs N as 1000 (armv7), 2000
  /// (arm64) or 4000 (x86_64) + N, so N must stay below 1000.
  static int baseBuildNumber(String buildNumber) {
    final int code = int.tryParse(buildNumber.trim()) ?? 0;
    return code > 1000 && code < 5000 ? code % 1000 : code;
  }

  /// Fetches the manifest JSON with cache-busting query & header and compares builds.
  /// Never throws; network, timeout, TLS, HTTP, or format errors map to [UpdateCheckFailed].
  Future<UpdateCheckResult> check() async {
    if (!isUpdateSupported) {
      return const UpdateCheckResult.upToDate();
    }

    final Uri? baseUri = Uri.tryParse(_manifestUrl.trim());
    if (baseUri == null ||
        baseUri.scheme.toLowerCase() != 'https' ||
        baseUri.host.isEmpty) {
      return const UpdateCheckResult.failed('Invalid HTTPS manifest URL.');
    }

    final int epochMs = _clock().millisecondsSinceEpoch;
    final Map<String, String> queryParams =
        Map<String, String>.from(baseUri.queryParameters);
    queryParams['t'] = '$epochMs';
    final Uri requestUri = baseUri.replace(queryParameters: queryParams);

    final http.Client client = _httpClient ?? http.Client();
    final bool ownsClient = _httpClient == null;

    try {
      final response = await _getWithRetry(client, requestUri);

      if (response.statusCode != 200) {
        return UpdateCheckResult.failed(
            'Manifest request failed with HTTP ${response.statusCode}.');
      }

      final dynamic decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        return const UpdateCheckResult.failed(
            'Manifest JSON root must be an object.');
      }

      final AppUpdateInfo info =
          AppUpdateInfo.fromJson(Map<String, dynamic>.from(decoded));
      final PackageInfo pkg = await _packageInfoProvider();

      if (isNewer(info.versionCode, pkg.buildNumber)) {
        final int installed = baseBuildNumber(pkg.buildNumber);
        final bool unsupported =
            installed > 0 && installed < info.minSupportedVersionCode;
        return UpdateCheckResult.available(
            unsupported ? info._asForced() : info);
      }
      return const UpdateCheckResult.upToDate();
    } catch (e) {
      debugPrint('[AppUpdateService] check failed: $e');
      return UpdateCheckResult.failed(e.toString());
    } finally {
      if (ownsClient) {
        client.close();
      }
    }
  }

  /// Retries dropped connections, which fail fast. A timeout is not retried, so
  /// a manual check never waits through several of them.
  Future<http.Response> _getWithRetry(http.Client client, Uri uri) async {
    for (int attempt = 1;; attempt++) {
      try {
        return await client.get(
          uri,
          headers: const {'Cache-Control': 'no-cache'},
        ).timeout(_requestTimeout);
      } on TimeoutException {
        rethrow;
      } catch (_) {
        if (attempt >= AppUpdateConfig.maxAttempts) rethrow;
      }
      if (_retryDelay > Duration.zero) {
        await Future<void>.delayed(_retryDelay * attempt);
      }
    }
  }

  /// Persists the check / "Later" throttle timestamp via `shared_preferences`
  /// (with an in-memory fallback if storage is unavailable).
  static Future<void> recordThrottleTimestamp([DateTime? now]) async {
    final DateTime stamp = now ?? DateTime.now();
    _inMemoryThrottleAt = stamp;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_throttlePrefsKey, stamp.millisecondsSinceEpoch);
    } catch (_) {}
  }

  /// Makes the next launch check again, so restarting cannot skip a block or
  /// lose an update the user started but did not finish.
  static Future<void> _clearThrottle() async {
    _inMemoryThrottleAt = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_throttlePrefsKey);
    } catch (_) {}
  }

  @visibleForTesting
  static Future<void> resetForTesting() {
    _isDialogOpen = false;
    return _clearThrottle();
  }

  /// Returns true if no auto-check or "Later" dismissal happened within [AppUpdateConfig.autoCheckInterval].
  static Future<bool> shouldAutoCheck([DateTime? now]) async {
    final DateTime current = now ?? DateTime.now();
    DateTime? lastAt = _inMemoryThrottleAt;
    try {
      final prefs = await SharedPreferences.getInstance();
      final int? savedMs = prefs.getInt(_throttlePrefsKey);
      if (savedMs != null) {
        lastAt = DateTime.fromMillisecondsSinceEpoch(savedMs);
      }
    } catch (_) {}

    if (lastAt == null) return true;
    return current.difference(lastAt) >= AppUpdateConfig.autoCheckInterval;
  }

  /// Silent, throttled startup check safe to invoke from `addPostFrameCallback`.
  ///
  /// The splash screen replaces every route when it finishes, which would also
  /// remove a dialog, so nothing is shown until [isAppReady] (or 30 seconds).
  static Future<void> checkAutoUpdates({
    required GlobalKey<NavigatorState> navigatorKey,
    AppUpdateService? service,
    bool Function()? isAppReady,
  }) async {
    final AppUpdateService updater = service ?? instance;
    if (!updater.isUpdateSupported || _isDialogOpen) return;

    final bool allowed = await shouldAutoCheck(updater._clock());
    if (!allowed) return;

    final UpdateCheckResult result = await updater.check();
    // A failed check does not count, so the next launch tries again.
    if (result is! UpdateCheckFailed) {
      await recordThrottleTimestamp(updater._clock());
    }
    if (result is! UpdateAvailable) return;
    if (result.info.forceUpdate) await _clearThrottle();

    const step = Duration(milliseconds: 250);
    for (int i = 0; i < 120 && !(isAppReady?.call() ?? true); i++) {
      await Future<void>.delayed(step);
    }

    final NavigatorState? nav = navigatorKey.currentState;
    if (nav == null || !nav.mounted || _isDialogOpen) return;

    String currentName = '';
    String currentCode = '0';
    try {
      final pkg = await updater._packageInfoProvider();
      currentName = pkg.version.trim();
      currentCode = pkg.buildNumber.trim();
    } catch (_) {}

    final NavigatorState? postNav = navigatorKey.currentState;
    if (postNav == null || !postNav.mounted || _isDialogOpen) return;

    await _presentUpdateDialog(
      context: postNav.context,
      currentVersionName: currentName,
      currentVersionCode: currentCode,
      info: result.info,
    );
  }

  /// Legacy entrypoint preserved for existing callers; runs throttled silent auto-check.
  static Future<void> checkForUpdates(BuildContext context) async {
    final updater = instance;
    if (!updater.isUpdateSupported || _isDialogOpen) return;

    final bool allowed = await shouldAutoCheck(updater._clock());
    if (!allowed) return;

    final UpdateCheckResult result = await updater.check();
    // A failed check does not count, so the next launch tries again.
    if (result is! UpdateCheckFailed) {
      await recordThrottleTimestamp(updater._clock());
    }
    if (result is! UpdateAvailable) return;
    if (result.info.forceUpdate) await _clearThrottle();
    if (!context.mounted || _isDialogOpen) return;

    String currentName = '';
    String currentCode = '0';
    try {
      final pkg = await updater._packageInfoProvider();
      currentName = pkg.version.trim();
      currentCode = pkg.buildNumber.trim();
    } catch (_) {}

    if (!context.mounted || _isDialogOpen) return;

    await _presentUpdateDialog(
      context: context,
      currentVersionName: currentName,
      currentVersionCode: currentCode,
      info: result.info,
    );
  }

  /// Manual update check triggered by staff from a menu tile.
  /// Shows one of: Update dialog, "You're on the latest version", or a failure.
  ///
  /// Messages go to [onMessage] when given, because a snackbar is hidden behind
  /// an open bottom sheet or drawer.
  static Future<void> checkManual(
    BuildContext context, {
    AppUpdateService? service,
    WebUpdateService? webService,
    ValueChanged<String>? onMessage,
  }) async {
    final WebUpdateService web = webService ?? WebUpdateService.instance;
    if (web.isSupported) return web.checkManual(context, onMessage: onMessage);

    final AppUpdateService updater = service ?? instance;
    if (!updater.isUpdateSupported) return;

    final ScaffoldMessengerState? messenger =
        ScaffoldMessenger.maybeOf(context);
    final UpdateCheckResult result = await updater.check();

    switch (result) {
      case UpdateAvailable(:final info):
        if (!context.mounted || _isDialogOpen) return;
        String currentName = '';
        String currentCode = '0';
        try {
          final pkg = await updater._packageInfoProvider();
          currentName = pkg.version.trim();
          currentCode = pkg.buildNumber.trim();
        } catch (_) {}
        if (!context.mounted || _isDialogOpen) return;
        await _presentUpdateDialog(
          context: context,
          currentVersionName: currentName,
          currentVersionCode: currentCode,
          info: info,
        );
      case UpdateUpToDate():
        const message = "You're on the latest version";
        if (onMessage != null) return onMessage(message);
        messenger?.showSnackBar(const SnackBar(content: Text(message)));
      case UpdateCheckFailed():
        const message = "Couldn't check for updates. Try again later.";
        if (onMessage != null) return onMessage(message);
        messenger?.showSnackBar(
          const SnackBar(
            content: Text(message),
            backgroundColor: Colors.redAccent,
          ),
        );
    }
  }

  static Future<void> _presentUpdateDialog({
    required BuildContext context,
    required String currentVersionName,
    required String currentVersionCode,
    required AppUpdateInfo info,
  }) async {
    if (_isDialogOpen) return;
    _isDialogOpen = true;
    // The root navigator outlives any screen that is replaced underneath.
    final rootContext = Navigator.of(context, rootNavigator: true).context;
    try {
      // A blocking dialog can only close by its route being removed (login or
      // session changes reset the stack), so put it back on the new screen.
      while (true) {
        if (!rootContext.mounted) break;
        await showDialog<void>(
          context: rootContext,
          barrierDismissible: !info.forceUpdate,
          builder: (_) => UpdateDialog(
            currentVersionName: currentVersionName,
            currentVersionCode: currentVersionCode,
            updateInfo: info,
            onLaterPressed: recordThrottleTimestamp,
            onUpdatePressed: _clearThrottle,
          ),
        );
        if (!info.forceUpdate) break;
        await WidgetsBinding.instance.endOfFrame;
      }
    } finally {
      _isDialogOpen = false;
    }
  }
}
