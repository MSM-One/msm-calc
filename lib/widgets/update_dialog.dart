import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants/app_colors.dart';
import '../services/app_update_service.dart';

typedef ApkUrlLauncher = Future<bool> Function(Uri url);

/// Lightweight direct-APK update dialog using external browser/system downloader.
class UpdateDialog extends StatefulWidget {
  final String currentVersionName;
  final String currentVersionCode;
  final AppUpdateInfo updateInfo;
  final Future<void> Function()? onLaterPressed;
  final ApkUrlLauncher? urlLauncher;

  const UpdateDialog({
    super.key,
    required this.currentVersionName,
    required this.currentVersionCode,
    required this.updateInfo,
    this.onLaterPressed,
    this.urlLauncher,
  });

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  bool _isLaunching = false;

  Future<bool> _defaultLaunch(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);

  Future<void> _handleUpdateNow() async {
    if (_isLaunching) return;
    setState(() => _isLaunching = true);

    bool launched = false;
    try {
      final Uri uri = Uri.parse(widget.updateInfo.apkUrl);
      final launcher = widget.urlLauncher ?? _defaultLaunch;
      launched = await launcher(uri);
    } catch (_) {
      launched = false;
    }

    if (!mounted) return;
    setState(() => _isLaunching = false);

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
              const SizedBox(height: 18),
              Row(
                children: [
                  if (!info.forceUpdate) ...[
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: OutlinedButton(
                          onPressed: _isLaunching ? null : _handleLater,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: textDark,
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'Later',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: ElevatedButton(
                        onPressed: _isLaunching ? null : _handleUpdateNow,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: msmRed,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: _isLaunching
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text(
                                'Update Now',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (info.forceUpdate) {
      return PopScope(
        canPop: false,
        child: dialog,
      );
    }
    return dialog;
  }
}
