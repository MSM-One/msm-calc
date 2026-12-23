import 'dart:async';
import 'dart:io';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:msm_calc/services/apk_installer.dart';
import 'package:msm_calc/services/app_update_service.dart';
import 'package:msm_calc/widgets/update_dialog.dart';

const _page = 'https://msm-one.github.io/msm-calc/update/';
const _apkUrl = 'https://example.com/arm64.apk';

Map<String, dynamic> _manifest(dynamic downloads) => {
      'latest_version_code': 5,
      'latest_version_name': '1.0.4',
      'apk_url': _page,
      'downloads': downloads,
    };

class _FakeInstaller implements ApkInstaller {
  String? abi = 'arm64-v8a';
  bool allowed = true;
  Object? installError;
  int settingsOpened = 0;
  final installed = <String>[];
  final requested = <ApkDownload>[];
  ApkDownloadToken? token;
  void Function(double?)? onProgress;
  Completer<String> result = Completer<String>();

  @override
  Future<String?> primaryAbi() async => abi;
  @override
  Future<bool> canInstall() async => allowed;
  @override
  Future<void> openInstallSettings() async => settingsOpened++;
  @override
  Future<void> install(String path) async {
    if (installError != null) throw installError!;
    installed.add(path);
  }

  @override
  Future<String> download(ApkDownload apk,
      {required ApkDownloadToken token,
      void Function(double? progress)? onProgress}) {
    requested.add(apk);
    this.token = token;
    this.onProgress = onProgress;
    return (result = Completer<String>()).future;
  }
}

void main() {
  group('Manifest downloads', () {
    test('are optional and read per ABI', () {
      expect(AppUpdateInfo.fromJson(_manifest(null)).downloads, isEmpty);
      final info = AppUpdateInfo.fromJson(_manifest({
        'arm64-v8a': {'url': _apkUrl, 'sha256': 'A' * 64},
        'armeabi-v7a': {'url': 'https://example.com/v7.apk'},
      }));
      expect(info.apkUrl, _page);
      expect(info.downloads['arm64-v8a']!.sha256, 'a' * 64);
      expect(info.downloads['armeabi-v7a']!.sha256, isNull);
    });

    test('invalid entries are skipped without hiding the update', () {
      for (final bad in [
        'text',
        {'arm64-v8a': 'text'},
        {
          'arm64-v8a': {'url': 'http://example.com/a.apk'}
        },
        // A mistyped checksum must not turn verification off.
        {
          'arm64-v8a': {'url': _apkUrl, 'sha256': 'abc'}
        },
      ]) {
        final info = AppUpdateInfo.fromJson(_manifest(bad));
        expect(info.versionCode, 5);
        expect(info.downloads, isEmpty);
      }
    });
  });

  group('ApkInstaller.download', () {
    late Directory dir;
    final bytes = List<int>.generate(5000, (i) => i % 251);
    final hash = crypto.sha256.convert(bytes).toString();

    setUp(() => dir = Directory.systemTemp.createTempSync('apk_test'));
    tearDown(() => dir.deleteSync(recursive: true));

    ApkInstaller installer(MockClientStreamHandler handler) => ApkInstaller(
          newClient: () => MockClient.streaming(handler),
          directory: () async => dir,
          stallTimeout: const Duration(milliseconds: 200),
        );

    http.StreamedResponse ok({int? length}) => http.StreamedResponse(
        Stream.fromIterable([bytes.sublist(0, 2500), bytes.sublist(2500)]), 200,
        contentLength: length ?? bytes.length);

    test('saves a verified file and reports progress', () async {
      final progress = <double?>[];
      final path = await installer((_, __) async => ok()).download(
        ApkDownload(url: _apkUrl, sha256: hash),
        token: ApkDownloadToken(),
        onProgress: progress.add,
      );
      expect(File(path).readAsBytesSync(), bytes);
      expect(progress, [0.5, 1.0]);
    });

    test('works without a checksum and retries a dropped connection', () async {
      var requests = 0;
      await installer((_, __) async {
        if (++requests < 3) throw const HandshakeException('dropped');
        return ok();
      }).download(const ApkDownload(url: _apkUrl), token: ApkDownloadToken());
      expect(requests, 3);
    });

    test('rejects bad files and leaves nothing behind', () async {
      Future<void> fails(ApkDownload apk, MockClientStreamHandler handler,
          Matcher matcher) async {
        await expectLater(
            installer(handler).download(apk, token: ApkDownloadToken()),
            throwsA(matcher));
        expect(dir.listSync(), isEmpty);
      }

      final apk = ApkDownload(url: _apkUrl, sha256: hash);
      await fails(ApkDownload(url: _apkUrl, sha256: '0' * 64),
          (_, __) async => ok(), isA<FormatException>());
      await fails(
          apk, (_, __) async => ok(length: 9000), isA<HttpException>());
      await fails(
          apk,
          (_, __) async => http.StreamedResponse(const Stream.empty(), 404),
          isA<HttpException>());
      final stalled = StreamController<List<int>>()..add(bytes);
      await fails(
          apk,
          (_, __) async => http.StreamedResponse(stalled.stream, 200),
          isA<TimeoutException>());
    });

    test('can be cancelled part way', () async {
      final token = ApkDownloadToken();
      await expectLater(
          installer((_, __) async => ok()).download(
            ApkDownload(url: _apkUrl, sha256: hash),
            token: token,
            onProgress: (_) => token.cancel(),
          ),
          throwsA(isA<ApkDownloadCancelled>()));
      expect(dir.listSync(), isEmpty);
    });
  });

  group('Update dialog', () {
    late _FakeInstaller installer;
    late List<Uri> opened;

    setUp(() {
      installer = _FakeInstaller();
      opened = [];
    });

    Future<void> open(WidgetTester tester, {bool force = false}) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      unawaited(showDialog<void>(
        context: tester.element(find.byType(Scaffold)),
        barrierDismissible: !force,
        builder: (_) => UpdateDialog(
          currentVersionName: '1.0.3',
          currentVersionCode: '2004',
          updateInfo: AppUpdateInfo(
            versionCode: 5,
            versionName: '1.0.4',
            apkUrl: _page,
            forceUpdate: force,
            releaseNotes: '',
            downloads: const {'arm64-v8a': ApkDownload(url: _apkUrl)},
          ),
          installer: installer,
          urlLauncher: (uri) async {
            opened.add(uri);
            return true;
          },
        ),
      ));
      await tester.pumpAndSettle();
    }

    Future<void> tapUpdate(WidgetTester tester) async {
      await tester.tap(find.text('Update Now'));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('downloads for this phone, shows progress, then installs',
        (tester) async {
      await open(tester);
      await tapUpdate(tester);
      expect(installer.requested.single.url, _apkUrl);
      installer.onProgress!(0.42);
      await tester.pump();
      expect(find.text('Downloading update... 42%'), findsOneWidget);

      // Back and outside taps must not drop a running download.
      await tester.binding.handlePopRoute();
      await tester.tapAt(const Offset(5, 5));
      await tester.pump();
      expect(find.text('Cancel'), findsOneWidget);

      installer.result.complete('/cache/update.apk');
      await tester.pumpAndSettle();
      expect(installer.installed, ['/cache/update.apk']);

      // The system installer was dismissed: no second download needed.
      await tester.tap(find.text('Install'));
      await tester.pumpAndSettle();
      expect(installer.installed, hasLength(2));
      expect(installer.requested, hasLength(1));
      expect(opened, isEmpty);
    });

    testWidgets('asks for permission and continues on return', (tester) async {
      installer.allowed = false;
      await open(tester);
      await tapUpdate(tester);
      await tester.tap(find.text('Open Settings'));
      await tester.pump();
      expect(installer.settingsOpened, 1);

      void resume() {
        for (final s in [
          AppLifecycleState.inactive,
          AppLifecycleState.resumed
        ]) {
          tester.binding.handleAppLifecycleStateChanged(s);
        }
      }

      resume();
      await tester.pump();
      expect(find.text('Open Settings'), findsOneWidget);
      expect(installer.requested, isEmpty);

      installer.allowed = true;
      resume();
      await tester.pump();
      await tester.pump();
      expect(installer.requested, hasLength(1));
    });

    testWidgets('permission can be skipped by using the browser',
        (tester) async {
      installer.allowed = false;
      await open(tester);
      await tapUpdate(tester);
      await tester.tap(find.text('Use Browser'));
      await tester.pumpAndSettle();
      expect(opened.single.toString(), _page);
    });

    testWidgets('opens the page when the download or installer fails',
        (tester) async {
      await open(tester);
      await tapUpdate(tester);
      installer.result.completeError(const FormatException('checksum'));
      await tester.pumpAndSettle();
      expect(installer.installed, isEmpty);
      expect(opened, hasLength(1));
      expect(find.textContaining("Couldn't update inside the app"),
          findsOneWidget);

      installer.installError = Exception('no installer');
      await tapUpdate(tester);
      installer.result.complete('/cache/update.apk');
      await tester.pumpAndSettle();
      expect(opened, hasLength(2));
      expect(find.text('Update Now'), findsOneWidget);
    });

    testWidgets('opens the page for a phone type without its own APK',
        (tester) async {
      installer.abi = 'x86_64';
      await open(tester);
      await tapUpdate(tester);
      await tester.pumpAndSettle();
      expect(installer.requested, isEmpty);
      expect(opened.single.toString(), _page);
    });

    testWidgets('cancelling keeps a required update blocking', (tester) async {
      await open(tester, force: true);
      await tapUpdate(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(installer.token!.isCancelled, isTrue);
      installer.result.completeError(const ApkDownloadCancelled());
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
      expect(find.text('Later'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Update Now'), findsOneWidget);
    });
  });
}
