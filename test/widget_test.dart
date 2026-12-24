import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresence/main.dart';
import 'package:mypresence/models/app_config.dart';
import 'package:mypresence/services/presence_store.dart';
import 'package:mypresence/widgets/presence_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pasang mock MethodChannel untuk native (discord/system) dan
/// flutter_secure_storage. [loggedIn] menentukan apakah secure storage
/// mengembalikan access token tersimpan.
void installMocks({required bool loggedIn}) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(const MethodChannel('id.mypresence.app/discord'),
      (call) async {
    switch (call.method) {
      case 'getInfo':
        return <String, Object?>{
          'sdkAvailable': false,
          'appId': 0,
          'discordInstalled': false,
          'engineActivitySet': false,
          'initialized': false,
        };
      case 'getServiceStatus':
        return <String, Object?>{
          'running': false,
          'foregroundPackage': '',
          'lastPublishedPackage': '',
          'lastError': '',
        };
      case 'authStatus':
        return '{"state":"idle","status":"Disconnected"}';
      case 'takeTokens':
        return '{"accessToken":"","refreshToken":"","expiresIn":0}';
      default:
        return null;
    }
  });
  messenger.setMockMethodCallHandler(const MethodChannel('id.mypresence.app/system'),
      (call) async {
    switch (call.method) {
      case 'isOnline':
        return true;
      default:
        return null;
    }
  });
  messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async {
    if (call.method == 'read') {
      final key = (call.arguments as Map?)?['key'] as String?;
      if (loggedIn && key == 'discord_access_token') {
        return 'fake-access-token';
      }
      return null;
    }
    if (call.method == 'containsKey') return false;
    return null;
  });
}

Future<void> pumpApp(WidgetTester tester, {required bool loggedIn}) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  installMocks(loggedIn: loggedIn);
  await tester.pumpWidget(const MyPresenceApp());
  // Biarkan load()/refreshStatus() selesai (tanpa pumpAndSettle:
  // Home punya Timer.periodic).
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Pindah tab lewat ikon nav bar (label teks hilang saat nav menyusut
/// setelah digulir).
Future<void> goToTab(WidgetTester tester, IconData icon) async {
  await tester.tap(find.byIcon(icon));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('Beranda (belum login) menampilkan tombol uji Tahap 1',
      (tester) async {
    await pumpApp(tester, loggedIn: false);
    // 'Beranda' muncul 2x: header layar + label nav bar.
    expect(find.text('Beranda'), findsWidgets);
    // Kartu Uji di bawah lipatan ListView (lazy build): gulir sampai
    // muncul, baru assert.
    await tester.scrollUntilVisible(
      find.text('Uji: Playing Test'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Uji: Playing Test'), findsOneWidget);
    // Kartu peringatan login muncul setelah refreshStatus membaca
    // secure storage (kosong).
    expect(find.textContaining('Belum login'), findsWidgets);
  });

  testWidgets('Semua tab ter-render saat belum login', (tester) async {
    await pumpApp(tester, loggedIn: false);

    await goToTab(tester, Icons.apps_outlined);
    expect(find.text('Cari aplikasi…'), findsOneWidget);

    await goToTab(tester, Icons.settings_outlined);
    // 'Pengaturan' muncul 2x: header layar + label nav bar.
    expect(find.text('Pengaturan'), findsWidgets);
    expect(find.text('Kurangi efek'), findsOneWidget);

    await goToTab(tester, Icons.vpn_key_outlined);
    expect(find.text('1. Akses penggunaan'), findsOneWidget);

    await goToTab(tester, Icons.account_circle_outlined);
    expect(find.text('Akun Discord'), findsOneWidget);
    expect(find.text('Status: belum terhubung.'), findsOneWidget);
    expect(find.text('Salin log'), findsOneWidget);

    await goToTab(tester, Icons.home_outlined);
    expect(find.text('Beranda'), findsWidgets);
  });

  testWidgets('Beranda & Akun saat sudah login', (tester) async {
    await pumpApp(tester, loggedIn: true);
    expect(find.text('Beranda'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Uji: Playing Test'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Uji: Playing Test'), findsOneWidget);

    await goToTab(tester, Icons.account_circle_outlined);
    expect(find.text('Status: terhubung (token tersimpan aman di perangkat).'),
        findsOneWidget);
    expect(find.text('Salin log'), findsOneWidget);

    await goToTab(tester, Icons.home_outlined);
    expect(find.text('Beranda'), findsWidgets);
  });

  testWidgets('Kartu Diagnostik ter-render di Beranda', (tester) async {
    await pumpApp(tester, loggedIn: true);
    await tester.scrollUntilVisible(
      find.text('Diagnostik'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Diagnostik'), findsOneWidget);
  });

  test('diagnosticsReport memuat status tanpa data rahasia', () {
    final store = PresenceStore();
    store.connStatus = 'Ready';
    store.connError = 'Http error (503)';
    store.lastPresenceOk = true;
    store.lastPresenceAt = DateTime(2026, 12, 24, 10, 30);
    store.lastSentType = 'Playing';
    store.lastSentName = 'MyPresence';
    final report = store.diagnosticsReport();
    expect(report, contains('Status koneksi: Ready'));
    expect(report, contains('Error koneksi terakhir: Http error (503)'));
    expect(report, contains('UpdateRichPresence terakhir: BERHASIL'));
    expect(report, contains('Activity terakhir yang dikirim: Playing "MyPresence"'));
    expect(report, isNot(contains('access')));
    expect(report, isNot(contains('refresh')));
  });

  testWidgets('PresencePreview menampilkan tipe dan teks', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PresencePreview(
            payload: PresencePayload(
              type: PresenceType.watching,
              name: 'Film',
              details: 'Sedang menonton',
              state: 'Episode 1',
              startMillis: 0,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Menonton Film'), findsOneWidget);
    expect(find.text('Sedang menonton'), findsOneWidget);
    expect(find.text('Episode 1'), findsOneWidget);
  });
}
