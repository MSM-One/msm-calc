import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// One APK from the manifest's `downloads`, keyed there by Android ABI.
class ApkDownload {
  final String url;

  /// Lower-case hex SHA-256, or null when the manifest gives none.
  final String? sha256;

  const ApkDownload({required this.url, this.sha256});
}

class ApkDownloadCancelled implements Exception {
  const ApkDownloadCancelled();
}

/// Stops a running [ApkInstaller.download].
class ApkDownloadToken {
  bool _cancelled = false;
  void Function()? _onCancel;

  bool get isCancelled => _cancelled;

  void cancel() {
    _cancelled = true;
    _onCancel?.call();
  }
}

/// Downloads an APK and hands it to the Android installer (Android only).
///
/// Android itself refuses an APK signed with a different key.
class ApkInstaller {
  static const _channel = MethodChannel('com.metaroll.steelmart/app_update');
  static const _connectAttempts = 3;

  final http.Client Function() _newClient;
  final Future<Directory> Function() _directory;
  final Duration _stallTimeout;

  ApkInstaller({
    http.Client Function()? newClient,
    Future<Directory> Function()? directory,
    Duration stallTimeout = const Duration(seconds: 30),
  })  : _newClient = newClient ?? http.Client.new,
        _directory = directory ?? getTemporaryDirectory,
        _stallTimeout = stallTimeout;

  /// The ABI Android installed this app for. Other supported ABIs are not
  /// interchangeable: their split APKs have lower version codes (see
  /// docs/APP_UPDATE.md), so Android would refuse them as a downgrade.
  Future<String?> primaryAbi() => _channel.invokeMethod<String>('primaryAbi');

  /// Whether the user has allowed this app to install APKs.
  Future<bool> canInstall() async =>
      await _channel.invokeMethod<bool>('canInstall') ?? false;

  Future<void> openInstallSettings() =>
      _channel.invokeMethod<void>('openInstallSettings');

  Future<void> install(String path) =>
      _channel.invokeMethod<void>('install', {'path': path});

  /// Returns the path of the verified file. Throws [ApkDownloadCancelled] when
  /// cancelled, and other exceptions on network, HTTP or checksum failures; no
  /// file is left behind in either case.
  Future<String> download(
    ApkDownload apk, {
    required ApkDownloadToken token,
    void Function(double? progress)? onProgress,
  }) async {
    final file = File('${(await _directory()).path}/msm_calc_update.apk');
    final client = _newClient();
    token._onCancel = client.close;
    try {
      final response = await _connect(client, Uri.parse(apk.url), token);
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}');
      }

      Digest? digest;
      final hasher = sha256.startChunkedConversion(
          ChunkedConversionSink<Digest>.withCallback((d) => digest = d.single));
      final total = response.contentLength;
      int received = 0;
      final output = await file.open(mode: FileMode.write);
      try {
        await for (final chunk in response.stream.timeout(_stallTimeout)) {
          if (token.isCancelled) throw const ApkDownloadCancelled();
          await output.writeFrom(chunk);
          hasher.add(chunk);
          received += chunk.length;
          onProgress?.call(total == null || total <= 0
              ? null
              : (received / total).clamp(0, 1));
        }
      } finally {
        await output.close();
      }
      if (token.isCancelled) throw const ApkDownloadCancelled();
      if (total != null && received != total) {
        throw const HttpException('Download ended early');
      }
      hasher.close();
      if (apk.sha256 != null && digest.toString() != apk.sha256) {
        throw const FormatException('APK checksum does not match');
      }
      return file.path;
    } catch (_) {
      try {
        if (await file.exists()) await file.delete();
      } catch (_) {}
      if (token.isCancelled) throw const ApkDownloadCancelled();
      rethrow;
    } finally {
      token._onCancel = null;
      client.close();
    }
  }

  Future<http.StreamedResponse> _connect(
      http.Client client, Uri uri, ApkDownloadToken token) async {
    for (int attempt = 1;; attempt++) {
      if (token.isCancelled) throw const ApkDownloadCancelled();
      try {
        return await client
            .send(http.Request('GET', uri))
            .timeout(_stallTimeout);
      } on TimeoutException {
        rethrow;
      } catch (_) {
        if (attempt >= _connectAttempts) rethrow;
      }
    }
  }
}
