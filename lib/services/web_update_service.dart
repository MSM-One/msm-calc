import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../constants/app_colors.dart';
import '../constants/app_update_config.dart';
import '../utils/web_update_bridge.dart';

/// Browser side of the web update check; replaced by a fake in tests.
class WebUpdateBridge {
  const WebUpdateBridge();

  Future<String?> newBuildId() => fetchNewWebBuildId();
  Future<void> reload() => reloadWebApp();
}

/// Detects new gh-pages deploys and offers a reload. Never reloads by itself,
/// since that would discard a half-typed entry.
class WebUpdateService {
  static final WebUpdateService instance = WebUpdateService();

  final WebUpdateBridge _bridge;
  final bool Function() _isSupportedPlatform;
  final DateTime Function() _clock;

  DateTime? _lastAutoCheck;
  String? _dismissedBuildId;
  String? _shownBuildId;
  Timer? _timer;

  WebUpdateService({
    WebUpdateBridge bridge = const WebUpdateBridge(),
    bool Function()? isSupportedPlatform,
    DateTime Function()? clock,
  })  : _bridge = bridge,
        _isSupportedPlatform = isSupportedPlatform ?? (() => kIsWeb),
        _clock = clock ?? DateTime.now;

  bool get isSupported => _isSupportedPlatform();

  /// Checks periodically while the app stays open.
  void startMonitoring(GlobalKey<NavigatorState> navigatorKey) {
    if (!isSupported) return;
    _timer ??= Timer.periodic(
        AppUpdateConfig.webCheckInterval, (_) => checkAuto(navigatorKey));
  }

  void stopMonitoring() {
    _timer?.cancel();
    _timer = null;
  }

  /// Silent check: shows the banner for a new build, and nothing otherwise.
  Future<void> checkAuto(GlobalKey<NavigatorState> navigatorKey) async {
    if (!isSupported) return;
    final now = _clock();
    final last = _lastAutoCheck;
    if (last != null && now.difference(last) < AppUpdateConfig.webMinCheckGap) {
      return;
    }
    _lastAutoCheck = now;

    final String? buildId;
    try {
      buildId = await _bridge.newBuildId();
    } catch (e) {
      debugPrint('[WebUpdateService] check failed: $e');
      return;
    }
    if (buildId == null || buildId == _dismissedBuildId) return;

    final context = navigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    _showBanner(ScaffoldMessenger.maybeOf(context), buildId);
  }

  /// Check from a menu tile or the About dialog; always reports the outcome.
  /// Messages go to [onMessage] when given, for menus that cover the page.
  Future<void> checkManual(
    BuildContext context, {
    ValueChanged<String>? onMessage,
  }) async {
    if (!isSupported) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final buildId = await _bridge.newBuildId();
      if (buildId != null) {
        _showBanner(messenger, buildId);
        onMessage?.call('Update available. Close this menu to reload.');
      } else {
        const message = "You're on the latest version";
        if (onMessage != null) return onMessage(message);
        messenger?.showSnackBar(const SnackBar(content: Text(message)));
      }
    } catch (e) {
      debugPrint('[WebUpdateService] check failed: $e');
      const message = "Couldn't check for updates. Try again later.";
      if (onMessage != null) return onMessage(message);
      _showError(messenger, message);
    }
  }

  void _showBanner(ScaffoldMessengerState? messenger, String buildId) {
    if (messenger == null || !messenger.mounted || _shownBuildId == buildId) {
      return;
    }
    _shownBuildId = buildId;
    messenger.removeCurrentMaterialBanner();
    messenger
        .showMaterialBanner(
          MaterialBanner(
            backgroundColor: Colors.white,
            leading: const Icon(Icons.system_update_rounded, color: msmRed),
            content: const Text(
              'Update available. Finish any open entry, then reload.',
              style: TextStyle(fontSize: 13, color: textDark),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  _dismissedBuildId = buildId;
                  messenger.hideCurrentMaterialBanner();
                },
                child: const Text('Later', style: TextStyle(color: textGrey)),
              ),
              TextButton(
                onPressed: () => _reload(messenger),
                child: const Text(
                  'Reload',
                  style: TextStyle(color: msmRed, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        )
        .closed
        .then((_) {
      if (_shownBuildId == buildId) _shownBuildId = null;
    });
  }

  Future<void> _reload(ScaffoldMessengerState messenger) async {
    try {
      await _bridge.reload();
    } catch (e) {
      debugPrint('[WebUpdateService] reload failed: $e');
      _showError(messenger, "Couldn't reload. Check your connection.");
    }
  }

  void _showError(ScaffoldMessengerState? messenger, String message) {
    if (messenger == null || !messenger.mounted) return;
    messenger.showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.redAccent),
    );
  }
}
