import 'package:flutter_test/flutter_test.dart';
import 'package:mypresence/models/app_config.dart';

void main() {
  group('PresenceType', () {
    test('nilai SDK sesuai enum discordpp::ActivityTypes', () {
      expect(PresenceType.playing.sdkValue, 0);
      expect(PresenceType.listening.sdkValue, 2);
      expect(PresenceType.watching.sdkValue, 3);
      expect(PresenceType.competing.sdkValue, 5);
    });

    test('fromSdkValue tidak dikenal -> playing', () {
      expect(PresenceType.fromSdkValue(99), PresenceType.playing);
    });
  });

  group('resolvePresence — Otomatis', () {
    test('nama asli, Playing, timer, gambar default global', () {
      const config = AppConfig(packageName: 'com.example.game');
      const global = GlobalSettings(
        defaultLargeImage: 'https://example.com/cover.png',
        defaultLargeText: 'Cover',
      );
      final payload = resolvePresence(
        config,
        'Game Contoh',
        global,
        startMillis: 1700000000000,
      );
      expect(payload.type, PresenceType.playing);
      expect(payload.name, 'Game Contoh');
      expect(payload.details, 'Membuka Game Contoh');
      expect(payload.largeImage, 'https://example.com/cover.png');
      expect(payload.largeText, 'Cover');
      expect(payload.startMillis, 1700000000000);
      expect(payload.buttons, isEmpty);
    });

    test('tanpa defaultLargeText memakai label aplikasi', () {
      final payload = resolvePresence(
        const AppConfig(packageName: 'com.x'),
        'Aplikasi X',
        const GlobalSettings(),
      );
      expect(payload.largeText, 'Aplikasi X');
    });
  });

  group('resolvePresence — Custom', () {
    test('memakai semua field dan timer mengikuti showTimer', () {
      const config = AppConfig(
        packageName: 'com.example.music',
        mode: 'custom',
        activityType: 2,
        name: 'Spotify',
        details: 'Lagu: Contoh',
        state: 'Artis Contoh',
        largeImage: 'https://example.com/cover.png',
        smallImage: 'album',
        showTimer: false,
        buttons: [
          PresenceButton(label: 'Buka', url: 'https://example.com'),
        ],
      );
      final payload = resolvePresence(
        config,
        'Spotify',
        const GlobalSettings(),
        startMillis: 123,
      );
      expect(payload.type, PresenceType.listening);
      expect(payload.name, 'Spotify');
      expect(payload.details, 'Lagu: Contoh');
      expect(payload.state, 'Artis Contoh');
      expect(payload.startMillis, 0);
      expect(payload.buttons, hasLength(1));
    });

    test('tombol dibatasi 2', () {
      const config = AppConfig(
        packageName: 'com.x',
        mode: 'custom',
        name: 'X',
        details: 'D',
        buttons: [
          PresenceButton(label: '1', url: 'https://a.example.com'),
          PresenceButton(label: '2', url: 'https://b.example.com'),
          PresenceButton(label: '3', url: 'https://c.example.com'),
        ],
      );
      final payload = resolvePresence(
        config,
        'X',
        const GlobalSettings(),
      );
      expect(payload.buttons, hasLength(2));
    });
  });

  group('JSON round-trip', () {
    test('AppConfig bertahan setelah serialize/deserialize', () {
      const original = AppConfig(
        packageName: 'com.example.game',
        enabled: true,
        mode: 'custom',
        activityType: 5,
        name: 'Turnamen',
        details: 'Final',
        state: 'Rank 1',
        largeImage: 'https://example.com/final.png',
        showTimer: true,
        buttons: [
          PresenceButton(label: 'Tonton', url: 'https://example.com/tonton'),
        ],
      );
      final decoded = AppConfig.fromJson(original.toJson());
      expect(decoded.packageName, original.packageName);
      expect(decoded.enabled, true);
      expect(decoded.mode, 'custom');
      expect(decoded.activityType, 5);
      expect(decoded.name, 'Turnamen');
      expect(decoded.buttons.single.label, 'Tonton');
    });

    test('default enabled=false bila kunci tidak ada', () {
      final decoded = AppConfig.fromJson({'packageName': 'com.x'});
      expect(decoded.enabled, false);
      expect(decoded.mode, 'auto');
    });
  });

  group('validasi custom', () {
    test('nama kosong ditolak', () {
      expect(
        const AppConfig(packageName: 'com.x', mode: 'custom').validateCustom(),
        isNotEmpty,
      );
    });

    test('konfigurasi lengkap valid', () {
      expect(
        const AppConfig(
          packageName: 'com.x',
          mode: 'custom',
          name: 'X',
          details: 'D',
        ).validateCustom(),
        isEmpty,
      );
    });

    test('tombol tanpa URL valid ditolak', () {
      expect(
        const AppConfig(
          packageName: 'com.x',
          mode: 'custom',
          name: 'X',
          details: 'D',
          buttons: [PresenceButton(label: 'Buka', url: 'bukan-url')],
        ).validateCustom(),
        isNotEmpty,
      );
    });
  });
}
