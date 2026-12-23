import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants/app_colors.dart';
import '../services/apk_installer.dart';
import '../services/app_update_service.dart';

typedef ApkUrlLauncher = Future<bool> Function(Uri url);

enum _Stage { idle, needsPermission, downloading, ready }

/// Update prompt. Downloads and installs the APK for this phone when the
/// manifest has one, and otherwise opens [AppUpdateInfo.apkUrl] in the browser.
class UpdateDialog extends StatefulWidget {
  final String currentVersionName;
  final String currentVersionCode;
  final AppUpdateInfo updateInfo;
  final Future<void> Function()? onLaterPressed;
  final Future<void> Function()? onUpdatePressed;
  final ApkUrlLauncher? urlLauncher;
  final ApkInstaller? installer;

  const UpdateDialog({
    super.key,
    required this.currentVersionName,
    required this.currentVersionCode,
    required this.updateInfo,
    this.onLaterPressed,
    this.onUpdatePressed,
    this.urlLauncher,
    this.installer,
  });

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog>
    with WidgetsBindingObserver {
  late final ApkInstaller _installer = widget.installer ?? ApkInstaller();

  _Stage _stage = _Stage.idle;
  bool _isBusy = false;
  double? _progress;
  String? _notice;
  ApkDownload? _apk;
  ApkDownloadToken? _token;
  String? _apkPath;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _token?.cancel();
    super.dispose();
  }

  /// Continues by itself once the user returns from settings with it allowed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _stage == _Stage.needsPermission) {
      _downloadIfAllowed();
    }
  }

  Future<bool> _defaultLaunch(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);

  Future<void> _handleUpdateNow() async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _notice = null;
    });
    await widget.onUpdatePressed?.call();

    if (widget.updateInfo.downloads.isNotEmpty) {
      try {
        _apk = widget.updateInfo.downloads[await _installer.primaryAbi()];
      } catch (e) {
        debugPrint('[UpdateDialog] cannot install in the app: $e');
      }
    }
    if (!mounted) return;
    if (_apk == null) return _openInBrowser();
    await _downloadIfAllowed();
  }

  Future<void> _downloadIfAllowed() async {
    final bool allowed;
    try {
      allowed = await _installer.canInstall();
    } catch (e) {
      return _fallBackToBrowser(e);
    }
    if (!mounted || _stage == _Stage.downloading) return;
    if (allowed) return _download();
    setState(() {
      _isBusy = false;
      _stage = _Stage.needsPermission;
    });
  }

  Future<void> _openSettings() async {
    try {
      await _installer.openInstallSettings();
    } catch (e) {
      await _fallBackToBrowser(e);
    }
  }

  Future<void> _download() async {
    final token = _token = ApkDownloadToken();
    setState(() {
      _isBusy = false;
      _stage = _Stage.downloading;
      _progress = null;
    });
    try {
      final path = await _installer.download(
        _apk!,
        token: token,
        onProgress: (value) {
          if (!mounted || token.isCancelled) return;
          // Whole percentages are enough; chunks arrive far more often.
          if (_percent(value) == _percent(_progress)) return;
          setState(() => _progress = value);
        },
      );
      if (!mounted || token.isCancelled) return;
      _apkPath = path;
      setState(() => _stage = _Stage.ready);
      await _install();
    } catch (e) {
      if (!mounted || token.isCancelled) return;
      await _fallBackToBrowser(e);
    }
  }

  static int? _percent(double? value) =>
      value == null ? null : (value * 100).floor();

  void _cancelDownload() {
    _token?.cancel();
    setState(() => _stage = _Stage.idle);
  }

  Future<void> _install() async {
    try {
      await _installer.install(_apkPath!);
    } catch (e) {
      await _fallBackToBrowser(e);
    }
  }

  Future<void> _fallBackToBrowser(Object error) async {
    debugPrint('[UpdateDialog] in-app update failed: $error');
    if (!mounted) return;
    setState(() => _notice =
        "Couldn't update inside the app. Use the download page in your browser.");
    await _openInBrowser();
  }

  Future<void> _openInBrowser() async {
    setState(() {
      _isBusy = true;
      _stage = _Stage.idle;
    });
    bool launched = false;
    try {
      final Uri uri = Uri.parse(widget.updateInfo.apkUrl);
      final launcher = widget.urlLauncher ?? _defaultLaunch;
      launched = await launcher(uri);
    } catch (_) {
      launched = false;
    }

    if (!mounted) return;
    setState(() => _isBusy = false);

    if (!launched) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text("Couldn't open the download link. Try again later."),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  Future<void> _handleLater() async {
    if (widget.onLaterPressed != null) {
      await widget.onLaterPressed!();
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.updateInfo;
    final double maxNotesHeight = MediaQuery.of(context).size.height * 0.4;
    final String cleanCurrentName = widget.currentVersionName.trim().isEmpty
        ? '0.0.0'
        : widget.currentVersionName.trim().replaceFirst(RegExp(r'^v'), '');
    final String cleanCurrentCode = widget.currentVersionCode.trim().isEmpty
        ? '0'
        : widget.currentVersionCode.trim();
    final String cleanNewName =
        info.versionName.trim().replaceFirst(RegExp(r'^v'), '');

    final Widget dialog = Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      backgroundColor: Colors.white,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: msmRed.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.system_update_rounded,
                      color: msmRed,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Update available',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: textDark,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Current: v$cleanCurrentName ($cleanCurrentCode)',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: textGrey,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'New: v$cleanNewName (${info.versionCode})',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: msmRed,
                      ),
                    ),
                  ],
                ),
              ),
              if (info.releaseNotes.trim().isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text(
                  'Release notes',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: textGrey,
                  ),
                ),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: maxNotesHeight > 80 ? maxNotesHeight : 140,
                  ),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: SingleChildScrollView(
                      child: Text(
                        info.releaseNotes,
                        style: const TextStyle(
                          fontSize: 13,
                          color: textDark,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              ..._buildStatus(),
              const SizedBox(height: 18),
              _buildActions(),
            ],
          ),
        ),
      ),
    );

    if (info.forceUpdate || _stage == _Stage.downloading) {
      return PopScope(
        canPop: false,
        child: dialog,
      );
    }
    return dialog;
  }

  List<Widget> _buildStatus() {
    final String? message = switch (_stage) {
      _Stage.idle => _notice,
      _Stage.needsPermission =>
        'Android needs your permission first. Tap Open Settings, turn on '
            '"Allow from this source", then come back.',
      _Stage.downloading => _progress == null
          ? 'Downloading update...'
          : 'Downloading update... ${_percent(_progress)}%',
      _Stage.ready =>
        'Download complete. Follow the steps on screen to finish installing.',
    };
    if (message == null) return const [];
    return [
      const SizedBox(height: 14),
      Text(
        message,
        style: const TextStyle(fontSize: 13, color: textDark, height: 1.45),
      ),
      if (_stage == _Stage.downloading) ...[
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: _progress,
            minHeight: 6,
            color: msmRed,
            backgroundColor: const Color(0xFFE2E8F0),
          ),
        ),
      ],
    ];
  }

  Widget _buildActions() {
    final later = widget.updateInfo.forceUpdate
        ? null
        : _secondaryButton('Later', _isBusy ? null : _handleLater);
    final (Widget? secondary, Widget? primary) = switch (_stage) {
      _Stage.idle => (
          later,
          _primaryButton('Update Now', _isBusy ? null : _handleUpdateNow)
        ),
      _Stage.needsPermission => (
          _secondaryButton('Use Browser', _openInBrowser),
          _primaryButton('Open Settings', _openSettings)
        ),
      _Stage.downloading => (_secondaryButton('Cancel', _cancelDownload), null),
      _Stage.ready => (later, _primaryButton('Install', _install)),
    };
    return Row(
      children: [
        if (secondary != null) Expanded(child: secondary),
        if (secondary != null && primary != null) const SizedBox(width: 10),
        if (primary != null) Expanded(child: primary),
      ],
    );
  }

  Widget _secondaryButton(String label, VoidCallback? onPressed) => SizedBox(
        height: 44,
        child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            foregroundColor: textDark,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            side: const BorderSide(color: Color(0xFFCBD5E1)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      );

  Widget _primaryButton(String label, VoidCallback? onPressed) => SizedBox(
        height: 44,
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: msmRed,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: _isBusy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(
                  label,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
        ),
      );
}
