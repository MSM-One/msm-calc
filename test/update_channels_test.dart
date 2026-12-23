import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:msm_calc/services/app_update_service.dart';
import 'package:msm_calc/services/web_update_service.dart';
import 'package:msm_calc/widgets/check_for_updates_tile.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _manifest({int latest = 5, int? min}) => {
      'latest_version_code': latest,
      'latest_version_name': '1.0.4',
      if (min != null) 'min_supported_version_code': min,
      'apk_url': 'https://github.com/MSM-One/msm-calc/releases/latest',
      'notes': 'Stock fixes',
    };

AppUpdateService _android(
  String build, {
  Map<String, dynamic>? manifest,
  Future<http.Response> Function()? respond,
}) =>
    AppUpdateService(
      httpClient: MockClient((_) =>
          respond?.call() ??
          Future.value(http.Response(jsonEncode(manifest), 200))),
      manifestUrl: 'https://updates.example.com/app_version.json',
      packageInfoProvider: () async => PackageInfo(
        appName: 'MSM Calc',
        packageName: 'com.metaroll.steelmart',
        version: '1.0.2',
        buildNumber: build,
      ),
      isSupportedPlatform: () => true,
      retryDelay: Duration.zero,
    );

class _FakeBridge implements WebUpdateBridge {
  Object? checkError;
  Object? reloadError;
  String? latest;
  int checks = 0;
  int reloads = 0;

  @override
  Future<String?> newBuildId() async {
    checks++;
    if (checkError != null) throw checkError!;
    return latest;
  }

  @override
  Future<void> reload() async {
    if (reloadError != null) throw reloadError!;
    reloads++;
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppUpdateService.resetForTesting();
  });

  group('Android version comparison', () {
    test('split-per-abi codes compare by their base build number', () {
      // Flutter ships 1.0.2+3 as 1003 (armv7), 2003 (arm64) and 4003 (x86_64).
      for (final build in ['3', '1003', '2003', '4003']) {
        expect(AppUpdateService.isNewer(4, build), isTrue, reason: build);
        expect(AppUpdateService.isNewer(3, build), isFalse, reason: build);
      }
    });

    test('forces only below min_supported_version_code', () async {
      Future<bool> forced(String build, int? min) async {
        final result =
            await _android(build, manifest: _manifest(min: min)).check();
        return (result as UpdateAvailable).info.forceUpdate;
      }

      expect(await forced('3', 4), isTrue);
      expect(await forced('2003', 4), isTrue);
      expect(await forced('4', 4), isFalse);
      expect(await forced('2004', 4), isFalse);
      expect(await forced('3', null), isFalse);
      // An unreadable installed version must not lock anyone out.
      expect(await forced('', 4), isFalse);
    });

    test('rejects a minimum that the latest release cannot satisfy', () async {
      final result =
          await _android('3', manifest: _manifest(latest: 5, min: 6)).check();
      expect(result, isA<UpdateCheckFailed>());
    });

    test('offline maps to a failed check', () async {
      final result = await _android('3',
          respond: () => throw const SocketException('offline')).check();
      expect(result, isA<UpdateCheckFailed>());
    });
  });

  test('web/app_version.json is valid for new and already installed apps', () {
    final json = jsonDecode(File('web/app_version.json').readAsStringSync())
        as Map<String, dynamic>;
    final info = AppUpdateInfo.fromJson(json);
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version =
        RegExp(r'^version: (.+)\+(\d+)', multiLine: true).firstMatch(pubspec)!;
    expect(info.versionName, version[1]);
    expect(info.versionCode, int.parse(version[2]!));
    // 1.0.2 and older only read these names, and compare version_code with the
    // raw split-APK code (up to 4000 + N), so it carries that offset.
    expect(json['version_code'], 4000 + info.versionCode);
    expect(json['version_name'], json['latest_version_name']);
    expect(json['release_notes'], json['notes']);

    // Both phone types get an in-app download of this version, with checksums.
    expect(info.apkUrl, 'https://msm-one.github.io/msm-calc/update/');
    expect(info.downloads.keys, containsAll(['arm64-v8a', 'armeabi-v7a']));
    for (final apk in info.downloads.values) {
      expect(apk.url, contains('/v${info.versionName}/'));
      expect(apk.sha256, isNotNull);
    }
  });

  group('Android startup check', () {
    final navKey = GlobalKey<NavigatorState>();

    Future<void> pumpApp(WidgetTester tester) => tester.pumpWidget(MaterialApp(
        navigatorKey: navKey, home: const Scaffold(body: Text('Splash'))));

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('optional update offers Later and is then throttled',
        (tester) async {
      await pumpApp(tester);
      final service = _android('3', manifest: _manifest());
      unawaited(AppUpdateService.checkAutoUpdates(
          navigatorKey: navKey, service: service));
      await tester.pumpAndSettle();
      expect(find.text('Update Now'), findsOneWidget);
      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();
      expect(find.text('Update Now'), findsNothing);

      await AppUpdateService.checkAutoUpdates(
          navigatorKey: navKey, service: service);
      await tester.pumpAndSettle();
      expect(find.text('Update Now'), findsNothing);
    });

    testWidgets('blocking update waits for the splash and survives navigation',
        (tester) async {
      await pumpApp(tester);
      var splashDone = false;
      unawaited(AppUpdateService.checkAutoUpdates(
        navigatorKey: navKey,
        service: _android('3', manifest: _manifest(min: 4)),
        isAppReady: () => splashDone,
      ));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Update Now'), findsNothing);

      splashDone = true;
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Update Now'), findsOneWidget);
      expect(find.text('Later'), findsNothing);

      // Back button and barrier taps do nothing.
      await tester.binding.handlePopRoute();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('Update Now'), findsOneWidget);

      // A route reset (login, session eviction) must not clear the block.
      navKey.currentState!.pushAndRemoveUntil(
          MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('Login'))),
          (_) => false);
      await tester.pumpAndSettle();
      expect(find.text('Update Now'), findsOneWidget);

      // Relaunching inside the throttle window still checks.
      expect(await AppUpdateService.shouldAutoCheck(), isTrue);
      await close(tester);
    });

    testWidgets('offline startup is silent', (tester) async {
      await pumpApp(tester);
      var requests = 0;
      await AppUpdateService.checkAutoUpdates(
        navigatorKey: navKey,
        service: _android('3', respond: () {
          requests++;
          throw const SocketException('offline');
        }),
      );
      await tester.pumpAndSettle();
      expect(requests, 4);
      expect(find.text('Splash'), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });
  });

  group('Unreliable connections', () {
    final navKey = GlobalKey<NavigatorState>();

    test('a failed connection is retried', () async {
      var requests = 0;
      final result = await _android('3', respond: () {
        requests++;
        if (requests < 4) throw const HandshakeException('decode error');
        return Future.value(http.Response(jsonEncode(_manifest()), 200));
      }).check();
      expect(requests, 4);
      expect(result, isA<UpdateAvailable>());
    });

    test('a server answer or a timeout is not retried', () async {
      var requests = 0;
      expect(
          await _android('3', respond: () {
            requests++;
            return Future.value(http.Response('missing', 404));
          }).check(),
          isA<UpdateCheckFailed>());
      expect(requests, 1);

      requests = 0;
      expect(
          await _android('3', respond: () {
            requests++;
            throw TimeoutException('slow');
          }).check(),
          isA<UpdateCheckFailed>());
      expect(requests, 1);
    });

    testWidgets('only a completed startup check starts the wait',
        (tester) async {
      await tester
          .pumpWidget(MaterialApp(navigatorKey: navKey, home: const Scaffold()));
      await AppUpdateService.checkAutoUpdates(
        navigatorKey: navKey,
        service: _android('3',
            respond: () => throw const SocketException('offline')),
      );
      expect(await AppUpdateService.shouldAutoCheck(), isTrue);

      await AppUpdateService.checkAutoUpdates(
        navigatorKey: navKey,
        service: _android('5', manifest: _manifest()),
      );
      expect(await AppUpdateService.shouldAutoCheck(), isFalse);
    });

    testWidgets('the tile shows the result above a bottom sheet',
        (tester) async {
      await tester
          .pumpWidget(MaterialApp(navigatorKey: navKey, home: const Scaffold()));
      unawaited(showModalBottomSheet<void>(
        context: navKey.currentContext!,
        builder: (_) => CheckForUpdatesTile(
            updateService: _android('5', manifest: _manifest())),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Check for Updates'));
      await tester.pumpAndSettle();
      expect(find.text("You're on the latest version").hitTestable(),
          findsOneWidget);
    });
  });

  group('Web updates', () {
    late _FakeBridge bridge;
    late DateTime now;
    late WebUpdateService service;
    final navKey = GlobalKey<NavigatorState>();

    setUp(() {
      bridge = _FakeBridge();
      now = DateTime(2026, 1, 1);
      service = WebUpdateService(
          bridge: bridge, isSupportedPlatform: () => true, clock: () => now);
    });

    Future<void> pumpApp(WidgetTester tester) => tester.pumpWidget(MaterialApp(
          navigatorKey: navKey,
          home: Scaffold(
            body: Column(children: [
              const TextField(),
              CheckForUpdatesTile(webUpdateService: service),
            ]),
          ),
        ));

    testWidgets('banner is non-blocking and reloads only when asked',
        (tester) async {
      await pumpApp(tester);
      bridge.latest = '222';
      await service.checkAuto(navKey);
      await tester.pumpAndSettle();
      expect(find.byType(MaterialBanner), findsOneWidget);
      expect(find.textContaining('Update available'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '12.500');
      expect(find.text('12.500'), findsOneWidget);
      expect(bridge.reloads, 0);

      await tester.tap(find.text('Reload'));
      await tester.pumpAndSettle();
      expect(bridge.reloads, 1);
    });

    testWidgets('Later hides that build but a newer one shows again',
        (tester) async {
      await pumpApp(tester);
      bridge.latest = '222';
      await service.checkAuto(navKey);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();

      now = now.add(const Duration(hours: 1));
      await service.checkAuto(navKey);
      await tester.pumpAndSettle();
      expect(find.byType(MaterialBanner), findsNothing);

      now = now.add(const Duration(hours: 1));
      bridge.latest = '333';
      await service.checkAuto(navKey);
      await tester.pumpAndSettle();
      expect(find.byType(MaterialBanner), findsOneWidget);
    });

    testWidgets('auto checks are throttled and silent when offline',
        (tester) async {
      await pumpApp(tester);
      bridge.checkError = Exception('offline');
      await service.checkAuto(navKey);
      await service.checkAuto(navKey);
      await tester.pumpAndSettle();
      expect(bridge.checks, 1);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byType(MaterialBanner), findsNothing);
    });

    testWidgets('manual check reports latest, offline and available',
        (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text('Check for Updates'));
      await tester.pumpAndSettle();
      expect(find.text("You're on the latest version"), findsOneWidget);

      ScaffoldMessenger.of(navKey.currentContext!).removeCurrentSnackBar();
      bridge.checkError = Exception('offline');
      await tester.tap(find.text('Check for Updates'));
      await tester.pumpAndSettle();
      expect(find.textContaining("Couldn't check for updates"), findsOneWidget);

      bridge
        ..checkError = null
        ..latest = '222';
      await tester.tap(find.text('Check for Updates'));
      await tester.pumpAndSettle();
      expect(find.byType(MaterialBanner), findsOneWidget);
    });

    testWidgets('a failed reload keeps the page and the banner',
        (tester) async {
      await pumpApp(tester);
      bridge
        ..latest = '222'
        ..reloadError = Exception('offline');
      await service.checkAuto(navKey);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reload'));
      await tester.pumpAndSettle();
      expect(find.textContaining("Couldn't reload"), findsOneWidget);
      expect(find.byType(MaterialBanner), findsOneWidget);
    });
  });
}
