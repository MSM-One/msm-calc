import 'package:flutter/material.dart';
import '../constants/app_colors.dart';
import '../services/app_update_service.dart';
import '../services/app_version_service.dart';
import '../services/web_update_service.dart';

/// Manual "Check for Updates" tile for the web app and direct APK builds.
/// Hides itself on other platforms.
class CheckForUpdatesTile extends StatefulWidget {
  final AppUpdateService? updateService;
  final WebUpdateService? webUpdateService;

  const CheckForUpdatesTile({
    super.key,
    this.updateService,
    this.webUpdateService,
  });

  @override
  State<CheckForUpdatesTile> createState() => _CheckForUpdatesTileState();
}

class _CheckForUpdatesTileState extends State<CheckForUpdatesTile> {
  bool _isChecking = false;

  /// Result of the last check, shown in place of the version.
  String? _message;

  AppUpdateService get _service =>
      widget.updateService ?? AppUpdateService.instance;

  WebUpdateService get _webService =>
      widget.webUpdateService ?? WebUpdateService.instance;

  Future<void> _onTap() async {
    if (_isChecking) return;
    setState(() {
      _isChecking = true;
      _message = null;
    });
    try {
      await AppUpdateService.checkManual(context,
          service: _service, webService: _webService, onMessage: (message) {
        if (mounted) setState(() => _message = message);
      });
    } finally {
      if (mounted) {
        setState(() => _isChecking = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_service.isUpdateSupported && !_webService.isSupported) {
      return const SizedBox.shrink();
    }

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        leading: _isChecking
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: msmRed),
              )
            : const Icon(Icons.system_update_rounded, color: msmRed, size: 22),
        title: const Text(
          'Check for Updates',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: textDark,
          ),
        ),
        subtitle: Text(
          _message ?? AppVersionService.fullVersion,
          style: const TextStyle(fontSize: 12, color: textGrey),
        ),
        enabled: !_isChecking,
        onTap: _isChecking ? null : _onTap,
      ),
    );
  }
}
