import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:msm_calc/services/app_update_service.dart';
import 'package:msm_calc/services/app_version_service.dart';
import 'package:msm_calc/widgets/check_for_updates_tile.dart';
import 'package:msm_calc/widgets/update_dialog.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  PackageInfo fakePackageInfo({
    String version = '1.3.0',
    String buildNumber = '11',
  }) {
    return PackageInfo(
      appName: 'MSM Calc',
      packageName: 'com.metaroll.steelmart',
      version: version,
      buildNumber: buildNumber,
    );
  }

  group('AppUpdateInfo.fromJson', () {
    test('parses valid manifest with string release_notes', () {
      final info = AppUpdateInfo.fromJson({
        'version_code': 12,
        'version_name': '1.4.0',
        'apk_url': 'https://cdn.example.com/msm-calc-1.4.0.apk',
        'force_update': false,
        'release_notes': 'Faster reports\nBug fixes',
      });

      expect(info.versionCode, 12);
      expect(info.versionName, '1.4.0');
      expect(info.apkUrl, 'https://cdn.example.com/msm-calc-1.4.0.apk');
      expect(info.forceUpdate, isFalse);
      expect(info.releaseNotes, 'Faster reports\nBug fixes');
    });

    test('accepts numeric string version_code and list-form release_notes', () {
      final info = AppUpdateInfo.fromJson({
        'version_code': ' 15 ',
        'version_name': '1.5.0',
        'apk_url': 'https://cdn.example.com/msm-calc-1.5.0.apk',
        'force_update': true,
        'release_notes': ['Line one', 'Line two'],
      });

      expect(info.versionCode, 15);
      expect(info.forceUpdate, isTrue);
      expect(info.releaseNotes, 'Line one\nLine two');
    });

    test('throws on missing required fields', () {
      expect(
        () => AppUpdateInfo.fromJson({
          'version_name': '1.4.0',
          'apk_url': 'https://cdn.example.com/app.apk',
        }),
        throwsFormatException,
      );
      expect(
        () => AppUpdateInfo.fromJson({
          'version_code': 12,
          'apk_url': 'https://cdn.example.com/app.apk',
        }),
        throwsFormatException,
      );
      expect(
        () => AppUpdateInfo.fromJson({
          'version_code': 12,
          'version_name': '1.4.0',
        }),
        throwsFormatException,
      );
    });

    test('throws on wrong field types', () {
      expect(
        () => AppUpdateInfo.fromJson({
          'version_code': 12.5,
          'version_name': '1.4.0',
          'apk_url': 'https://cdn.example.com/app.apk',
        }),
        throwsFormatException,
      );
      expect(
        () => AppUpdateInfo.fromJson({
          'version_code': 12,
          'version_name': 140,
          'apk_url': 'https://cdn.example.com/app.apk',
        }),
        throwsFormatException,
      );
      expect(
        () => AppUpdateInfo.fromJson({
          'version_code': 12,
          'version_name': '1.4.0',
          'apk_url': 'https://cdn.example.com/app.apk',
          'force_update': 'yes',
        }),
        throwsFormatException,
      );
      expect(
        () => AppUpdateInfo.fromJson({
          'version_code': 12,
          'version_name': '1.4.0',
          'apk_url': 'https://cdn.example.com/app.apk',
          'release_notes': [1, 2],
        }),
        throwsFormatException,
      );
    });

    test('rejects non-HTTPS http:// apk_url', () {
      expect(
        () => AppUpdateInfo.fromJson({
          'version_code': 12,
          'version_name': '1.4.0',
          'apk_url': 'http://cdn.example.com/msm-calc-1.4.0.apk',
          'force_update': false,
        }),
        throwsFormatException,
      );
    });
  });

  group('AppUpdateService.isNewer', () {
    test('compares integer build numbers and falls back to 0 when unparseable',
        () {
      expect(AppUpdateService.isNewer(12, '11'), isTrue);
      expect(AppUpdateService.isNewer(11, '11'), isFalse);
      expect(AppUpdateService.isNewer(10, '11'), isFalse);
      expect(AppUpdateService.isNewer(1, 'invalid'), isTrue);
      expect(AppUpdateService.isNewer(1, ''), isTrue);
    });
  });

  group('AppUpdateService.check()', () {
    const manifestUrl = 'https://updates.example.com/app_version.json';

    test('returns UpdateAvailable on 200 with newer version and busts cache',
        () async {
      late Uri requestedUri;
      late Map<String, String> requestedHeaders;

      final client = MockClient((request) async {
        requestedUri = request.url;
        requestedHeaders = request.headers;
        return http.Response(
          jsonEncode({
            'version_code': 12,
            'version_name': '1.4.0',
            'apk_url': 'https://updates.example.com/msm-calc-1.4.0.apk',
            'force_update': false,
            'release_notes': 'Bug fixes',
          }),
          200,
        );
      });

      final service = AppUpdateService(
        httpClient: client,
        manifestUrl: manifestUrl,
        packageInfoProvider: () async => fakePackageInfo(buildNumber: '11'),
        clock: () => DateTime.fromMillisecondsSinceEpoch(1700000000123),
        isSupportedPlatform: () => true,
      );

      final result = await service.check();
      expect(result, isA<UpdateAvailable>());
      final info = (result as UpdateAvailable).info;
      expect(info.versionCode, 12);
      expect(requestedUri.queryParameters['t'], '1700000000123');
      expect(requestedHeaders['Cache-Control'], 'no-cache');
    });

    test('returns UpdateUpToDate on 200 with same or lower version', () async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'version_code': 11,
            'version_name': '1.3.0',
            'apk_url': 'https://updates.example.com/msm-calc-1.3.0.apk',
            'force_update': false,
          }),
          200,
        );
      });

      final service = AppUpdateService(
        httpClient: client,
        manifestUrl: manifestUrl,
        packageInfoProvider: () async => fakePackageInfo(buildNumber: '11'),
        isSupportedPlatform: () => true,
      );

      expect(await service.check(), isA<UpdateUpToDate>());
    });

    test('returns UpdateCheckFailed on HTTP 404', () async {
      final client = MockClient((_) async => http.Response('Not Found', 404));

      final service = AppUpdateService(
        httpClient: client,
        manifestUrl: manifestUrl,
        packageInfoProvider: () async => fakePackageInfo(),
        isSupportedPlatform: () => true,
      );

      expect(await service.check(), isA<UpdateCheckFailed>());
    });

    test('returns UpdateCheckFailed on malformed JSON', () async {
      final client =
          MockClient((_) async => http.Response('{not valid json', 200));

      final service = AppUpdateService(
        httpClient: client,
        manifestUrl: manifestUrl,
        packageInfoProvider: () async => fakePackageInfo(),
        isSupportedPlatform: () => true,
      );

      expect(await service.check(), isA<UpdateCheckFailed>());
    });

    test('returns UpdateCheckFailed on timeout without throwing', () async {
      final client = MockClient((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 120));
        return http.Response('{}', 200);
      });

      final service = AppUpdateService(
        httpClient: client,
        manifestUrl: manifestUrl,
        packageInfoProvider: () async => fakePackageInfo(),
        isSupportedPlatform: () => true,
        requestTimeout: const Duration(milliseconds: 20),
      );

      expect(await service.check(), isA<UpdateCheckFailed>());
    });

    test('is a no-op returning UpdateUpToDate on web / non-Android', () async {
      bool called = false;
      final client = MockClient((_) async {
        called = true;
        return http.Response('error', 500);
      });

      final service = AppUpdateService(
        httpClient: client,
        manifestUrl: manifestUrl,
        isSupportedPlatform: () => false,
      );

      expect(await service.check(), isA<UpdateUpToDate>());
      expect(called, isFalse);
    });
  });

  group('UpdateDialog & CheckForUpdatesTile Widget Tests', () {
    testWidgets(
        'hides Later button when forceUpdate is true and shows it when false',
        (tester) async {
      const optionalInfo = AppUpdateInfo(
        versionCode: 12,
        versionName: '1.4.0',
        apkUrl: 'https://updates.example.com/msm-calc-1.4.0.apk',
        forceUpdate: false,
        releaseNotes: 'Faster reports\nBug fixes',
      );

      bool laterCalled = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  showDialog<void>(
                    context: context,
                    barrierDismissible: !optionalInfo.forceUpdate,
                    builder: (_) => UpdateDialog(
                      currentVersionName: '1.3.0',
                      currentVersionCode: '11',
                      updateInfo: optionalInfo,
                      onLaterPressed: () async => laterCalled = true,
                      urlLauncher: (_) async => true,
                    ),
                  );
                },
                child: const Text('Open Optional'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Optional'));
      await tester.pumpAndSettle();

      expect(find.text('Update available'), findsOneWidget);
      expect(find.text('Current: v1.3.0 (11)'), findsOneWidget);
      expect(find.text('New: v1.4.0 (12)'), findsOneWidget);
      expect(find.text('Faster reports\nBug fixes'), findsOneWidget);
      expect(find.text('Later'), findsOneWidget);
      expect(find.text('Update Now'), findsOneWidget);

      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();
      expect(laterCalled, isTrue);
      expect(find.text('Update available'), findsNothing);

      const forcedInfo = AppUpdateInfo(
        versionCode: 13,
        versionName: '1.5.0',
        apkUrl: 'https://updates.example.com/msm-calc-1.5.0.apk',
        forceUpdate: true,
        releaseNotes: 'Mandatory security patch',
      );

      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  showDialog<void>(
                    context: context,
                    barrierDismissible: !forcedInfo.forceUpdate,
                    builder: (_) => UpdateDialog(
                      currentVersionName: '1.3.0',
                      currentVersionCode: '11',
                      updateInfo: forcedInfo,
                      urlLauncher: (_) async => false,
                    ),
                  );
                },
                child: const Text('Open Forced'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Forced'));
      await tester.pumpAndSettle();

      expect(find.text('Later'), findsNothing);
      expect(find.text('Update Now'), findsOneWidget);

      final popScope = tester.widget<PopScope>(find.byType(PopScope));
      expect(popScope.canPop, isFalse);

      // Failed launcher keeps dialog open and shows snackbar
      await tester.tap(find.text('Update Now'));
      await tester.pumpAndSettle();
      expect(find.text('Update available'), findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets(
        'CheckForUpdatesTile hides on non-Android and handles manual check states on Android',
        (tester) async {
      PackageInfo.setMockInitialValues(
        appName: 'MSM Calc',
        packageName: 'com.metaroll.steelmart',
        version: '1.3.0',
        buildNumber: '11',
        buildSignature: '',
      );
      await AppVersionService.init();

      final unsupportedService = AppUpdateService(
        isSupportedPlatform: () => false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CheckForUpdatesTile(updateService: unsupportedService),
          ),
        ),
      );
      expect(find.text('Check for Updates'), findsNothing);

      final completer = Completer<http.Response>();
      final supportedService = AppUpdateService(
        httpClient: MockClient((_) => completer.future),
        manifestUrl: 'https://updates.example.com/app_version.json',
        packageInfoProvider: () async => fakePackageInfo(),
        isSupportedPlatform: () => true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Container(
              decoration: const BoxDecoration(color: Colors.white),
              child: CheckForUpdatesTile(updateService: supportedService),
            ),
          ),
        ),
      );

      expect(find.text('Check for Updates'), findsOneWidget);
      expect(find.text(AppVersionService.fullVersion), findsOneWidget);

      await tester.tap(find.text('Check for Updates'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      completer.complete(
        http.Response(
          jsonEncode({
            'version_code': 11,
            'version_name': '1.3.0',
            'apk_url': 'https://updates.example.com/msm-calc-1.3.0.apk',
            'force_update': false,
          }),
          200,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text("You're on the latest version"), findsOneWidget);
    });
  });
}
