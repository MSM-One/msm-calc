import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/app_update_config.dart';
import '../widgets/update_dialog.dart';

/// Parsed and validated update manifest payload.
class AppUpdateInfo {
  final int versionCode;
  final String versionName;
  final String apkUrl;
  final bool forceUpdate;
  final String releaseNotes;

  const AppUpdateInfo({
    required this.versionCode,
    required this.versionName,
    required this.apkUrl,
    required this.forceUpdate,
    required this.releaseNotes,
  });

  /// Parses and strictly validates the hosted update manifest JSON.
  /// Throws [FormatException] on missing or invalid fields.
  factory AppUpdateInfo.fromJson(Map<String, dynamic> json) {
    final dynamic rawCode = json['version_code'];
    final int? parsedCode;
    if (rawCode is int) {
      parsedCode = rawCode;
    } else if (rawCode is String) {
      parsedCode = int.tryParse(rawCode.trim());
    } else {
      parsedCode = null;
    }
    if (parsedCode == null || parsedCode <= 0) {
      throw const FormatException(
          'Manifest "version_code" must be a positive integer.');
    }

    final dynamic rawName = json['version_name'];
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

    final dynamic rawNotes = json['release_notes'];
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
    );
  }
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

  AppUpdateService({
    http.Client? httpClient,
    Future<PackageInfo> Function()? packageInfoProvider,
    DateTime Function()? clock,
    bool Function()? isSupportedPlatform,
    String manifestUrl = AppUpdateConfig.manifestUrl,
    Duration requestTimeout = AppUpdateConfig.requestTimeout,
  })  : _httpClient = httpClient,
        _packageInfoProvider = packageInfoProvider ?? PackageInfo.fromPlatform,
        _clock = clock ?? DateTime.now,
        _isSupportedPlatform = isSupportedPlatform ?? defaultIsAndroidPlatform,
        _manifestUrl = manifestUrl,
        _requestTimeout = requestTimeout;

  static bool defaultIsAndroidPlatform() =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// True when running on Android and [AppUpdateConfig.enabled] is enabled.
  bool get isUpdateSupported =>
      AppUpdateConfig.enabled && _isSupportedPlatform();

  /// Compares integer build numbers. Unparseable local build numbers fall back to 0.
  static bool isNewer(int remoteVersionCode, String localBuildNumber) {
    final int localCode = int.tryParse(localBuildNumber.trim()) ?? 0;
    return remoteVersionCode > localCode;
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
      final response = await client.get(
        requestUri,
        headers: const {'Cache-Control': 'no-cache'},
      ).timeout(_requestTimeout);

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
        return UpdateCheckResult.available(info);
      }
      return const UpdateCheckResult.upToDate();
    } catch (e) {
      return UpdateCheckResult.failed(e.toString());
    } finally {
      if (ownsClient) {
        client.close();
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
  static Future<void> checkAutoUpdates({
    required GlobalKey<NavigatorState> navigatorKey,
    AppUpdateService? service,
  }) async {
    final AppUpdateService updater = service ?? instance;
    if (!updater.isUpdateSupported || _isDialogOpen) return;

    final bool allowed = await shouldAutoCheck(updater._clock());
    if (!allowed) return;

    await recordThrottleTimestamp(updater._clock());

    final UpdateCheckResult result = await updater.check();
    if (result is! UpdateAvailable) return;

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
    await recordThrottleTimestamp(updater._clock());

    final UpdateCheckResult result = await updater.check();
    if (result is! UpdateAvailable) return;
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
  /// Shows one of: Update dialog, "You're on the latest version", or failure snackbar.
  static Future<void> checkManual(
    BuildContext context, {
    AppUpdateService? service,
  }) async {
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
        messenger?.showSnackBar(
          const SnackBar(
            content: Text("You're on the latest version"),
          ),
        );
      case UpdateCheckFailed():
        messenger?.showSnackBar(
          const SnackBar(
            content: Text("Couldn't check for updates. Try again later."),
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
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: !info.forceUpdate,
        builder: (_) => UpdateDialog(
          currentVersionName: currentVersionName,
          currentVersionCode: currentVersionCode,
          updateInfo: info,
          onLaterPressed: recordThrottleTimestamp,
        ),
      );
    } finally {
      _isDialogOpen = false;
    }
  }
}
