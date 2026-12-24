import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_config.dart';
import 'channels.dart';

/// Penyimpanan pengaturan di perangkat (shared_preferences) + cermin
/// native untuk foreground service. Ekspor/impor JSON lewat picker
/// dokumen Android (MethodChannel system).
class PresenceStore extends ChangeNotifier {
  PresenceStore({
    DiscordChannel? discord,
    SystemChannel? system,
    SharedPreferences? prefs,
    FlutterSecureStorage? secureStorage,
  })  : _discord = discord ?? DiscordChannel(),
        _system = system ?? SystemChannel(),
        _secureStorage = secureStorage ?? const FlutterSecureStorage(),
        _prefs = prefs;

  final DiscordChannel _discord;
  final SystemChannel _system;
  final FlutterSecureStorage _secureStorage;
  SharedPreferences? _prefs;

  static const _keyConfig = 'mypresence_config_v1';

  Map<String, AppConfig> configs = {};
  GlobalSettings global = const GlobalSettings();
  bool serviceRunning = false;
  bool usageAccessGranted = false;
  bool batteryIgnored = false;
  bool discordInstalled = false;
  bool isOnline = true;
  bool sdkAvailable = false;
  int discordAppId = 0;
  bool reduceEffects = false;
  bool engineActivitySet = false;
  String serviceError = '';
  String foregroundPackage = '';
  String lastPublishedPackage = '';

  // Diagnostik Tahap 1 (tanpa data rahasia).
  String? presencePhase; // 'connecting' | 'sending' | null
  String connStatus = 'Disconnected';
  String connError = '';
  bool? lastPresenceOk; // null = belum pernah
  DateTime? lastPresenceAt;
  String lastSentType = '';
  String lastSentName = '';

  bool get hasToken => _hasToken;
  bool _hasToken = false;

  Future<void> load() async {
    _prefs ??= await SharedPreferences.getInstance();
    reduceEffects = _prefs!.getBool('mypresence_reduce_effects') ?? false;
    final raw = _prefs!.getString(_keyConfig);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        global = GlobalSettings.fromJson(
          Map<String, dynamic>.from(decoded['global'] as Map? ?? const {}),
        );
        final apps = decoded['apps'] as List<dynamic>? ?? const [];
        configs = {
          for (final item in apps.whereType<Map>())
            (item['packageName'] as String? ?? ''): AppConfig.fromJson(
              Map<String, dynamic>.from(item),
            ),
        }..removeWhere((key, _) => key.isEmpty);
      } catch (_) {
        // Data rusak: mulai bersih daripada crash.
        configs = {};
        global = const GlobalSettings();
      }
    } else {
      // Fallback: snapshot native yang mungkin ditulis sebelumnya.
      final nativeJson = await _system.loadConfig();
      if (nativeJson != null && nativeJson.isNotEmpty) {
        try {
          final decoded = jsonDecode(nativeJson) as Map<String, dynamic>;
          global = GlobalSettings.fromJson(
            Map<String, dynamic>.from(decoded['global'] as Map? ?? const {}),
          );
          final apps = decoded['apps'] as List<dynamic>? ?? const [];
          configs = {
            for (final item in apps.whereType<Map>())
              (item['packageName'] as String? ?? ''): AppConfig.fromJson(
                Map<String, dynamic>.from(item),
              ),
          }..removeWhere((key, _) => key.isEmpty);
        } catch (_) {
          // Abaikan.
        }
      }
    }
    await refreshStatus();
    notifyListeners();
  }

  /// JSON lengkap (versi yang diekspor dan dicerminkan ke native).
  String serialize() => jsonEncode({
        'version': 1,
        'global': global.toJson(),
        'apps': configs.values.map((c) => c.toJson()).toList(),
      });

  Future<void> _persist() async {
    _prefs ??= await SharedPreferences.getInstance();
    final json = serialize();
    await _prefs!.setString(_keyConfig, json);
    await _system.saveConfig(json);
  }

  AppConfig configFor(String packageName) =>
      configs[packageName] ?? AppConfig(packageName: packageName);

  Future<void> setEnabled(String packageName, bool enabled) async {
    configs[packageName] = configFor(packageName).copyWith(enabled: enabled);
    await _persist();
    notifyListeners();
  }

  Future<void> saveConfig(AppConfig config) async {
    configs[config.packageName] = config;
    await _persist();
    notifyListeners();
  }

  Future<void> setGlobal(GlobalSettings value) async {
    global = value;
    await _persist();
    notifyListeners();
  }

  Future<String> getLogs() => _system.getLogs();

  Future<void> clearAll() async {
    configs = {};
    global = const GlobalSettings();
    await _persist();
    notifyListeners();
  }

  Future<void> setReduceEffects(bool value) async {
    reduceEffects = value;
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setBool('mypresence_reduce_effects', value);
    notifyListeners();
  }

  Future<void> refreshStatus() async {
    final info = await _discord.getInfo();
    sdkAvailable = info['sdkAvailable'] as bool? ?? false;
    discordAppId = (info['appId'] as num?)?.toInt() ?? 0;
    engineActivitySet = info['engineActivitySet'] as bool? ?? false;
    discordInstalled = info['discordInstalled'] as bool? ?? false;
    isOnline = await _system.isOnline();
    usageAccessGranted = await _system.hasUsageAccess();
    batteryIgnored = await _system.isBatteryIgnored();
    final status = await _discord.getServiceStatus();
    serviceRunning = status['running'] as bool? ?? false;
    foregroundPackage = status['foregroundPackage'] as String? ?? '';
    lastPublishedPackage = status['lastPublishedPackage'] as String? ?? '';
    serviceError = status['lastError'] as String? ?? '';
    _hasToken = (await _secureStorage.read(key: 'discord_access_token')) != null;
  }

  Future<String?> startService() async {
    final error = await ensureSession();
    if (error != null) return error;
    await _discord.startService();
    await Future<void>.delayed(const Duration(milliseconds: 600));
    await refreshStatus();
    notifyListeners();
    return null;
  }

  Future<void> stopService() async {
    await _discord.stopService();
    await _discord.clearPresence();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await refreshStatus();
    notifyListeners();
  }

  /// Mengembalikan (ok, pesanError). Login wajib sebelum diterbitkan.
  Future<({bool ok, String? error})> testPayload(PresencePayload payload) async {
    lastSentType = payload.type.label;
    lastSentName = payload.name;
    presencePhase = 'connecting';
    final error = await ensureSession();
    if (error != null) {
      presencePhase = null;
      return (ok: false, error: error);
    }
    presencePhase = 'sending';
    final ok = await _discord.testPresence(payload);
    presencePhase = null;
    final status = await _discord.authStatusJson();
    _applyDiagnostics(status);
    if (ok) return (ok: true, error: null);
    final cause = (status['presenceError'] as String? ?? '').trim();
    return (
      ok: false,
      error: 'Gagal mengirim: '
          '${cause.isEmpty ? 'Discord tidak membalas' : cause} '
          '(koneksi: ${status['status']})',
    );
  }

  /// Segarkan data diagnostik dari native (dipakai timer Beranda).
  Future<void> refreshDiagnostics() async {
    final status = await _discord.authStatusJson();
    _applyDiagnostics(status);
  }

  void _applyDiagnostics(Map<String, dynamic> status) {
    connStatus = status['status'] as String? ?? 'Disconnected';
    connError = (status['connError'] as String? ?? '').trim();
    final ok = (status['presenceOk'] as num?)?.toInt();
    if (ok == 1) {
      lastPresenceOk = true;
    } else if (ok == 0) {
      lastPresenceOk = false;
    }
    final at = (status['presenceAt'] as num?)?.toInt() ?? 0;
    if (at > 0) lastPresenceAt = DateTime.fromMillisecondsSinceEpoch(at);
    notifyListeners();
  }

  /// Laporan diagnostik untuk disalin (tanpa token/rahasia).
  String diagnosticsReport() {
    final buf = StringBuffer()
      ..writeln('MyPresence — Diagnostik Tahap 1')
      ..writeln('Build: ${sdkAvailable ? 'FULL' : 'PREVIEW'}')
      ..writeln('Application ID: $discordAppId')
      ..writeln('Discord terpasang: $discordInstalled')
      ..writeln('Internet: $isOnline')
      ..writeln('setEngineActivity: $engineActivitySet')
      ..writeln('Token tersimpan: $_hasToken')
      ..writeln('Status koneksi: $connStatus')
      ..writeln('Error koneksi terakhir: ${connError.isEmpty ? '—' : connError}')
      ..writeln(
          'UpdateRichPresence terakhir: ${lastPresenceOk == null ? 'belum pernah' : (lastPresenceOk! ? 'BERHASIL' : 'GAGAL')}${lastPresenceAt != null ? ' pada ${lastPresenceAt!.toIso8601String()}' : ''}')
      ..writeln('Activity terakhir yang dikirim: $lastSentType "$lastSentName"');
    return buf.toString();
  }

  Future<void> clearPresence() async {
    await _discord.clearPresence();
    notifyListeners();
  }

  Future<void> exportSettings() => _system.exportJson(serialize());

  /// Meminta picker, lalu mengembalikan konten yang dipilih (atau null).
  /// Panggil berulang dalam interval singkat sampai [ImportResult.done]
  /// bernilai true — lihat `pollImport`.
  Future<void> requestImport() => _system.importJson();

  Future<ImportResult?> pollImport() => _system.takeImportResult();

  /// Terapkan JSON hasil impor. Mengembalikan pesan error, atau null.
  Future<String?> applyImport(String content) async {
    try {
      final decoded = jsonDecode(content) as Map<String, dynamic>;
      if (decoded['version'] == null && decoded['apps'] == null) {
        return 'Bukan berkas MyPresence (kunci "version"/"apps" tidak ditemukan).';
      }
      global = GlobalSettings.fromJson(
        Map<String, dynamic>.from(decoded['global'] as Map? ?? const {}),
      );
      final apps = decoded['apps'] as List<dynamic>? ?? const [];
      final parsed = <String, AppConfig>{};
      for (final item in apps.whereType<Map>()) {
        final config = AppConfig.fromJson(Map<String, dynamic>.from(item));
        if (config.packageName.isNotEmpty) parsed[config.packageName] = config;
      }
      configs = parsed;
      await _persist();
      notifyListeners();
      return null;
    } catch (_) {
      return 'Berkas tidak valid (bukan JSON MyPresence).';
    }
  }

  // --- OAuth2 PKCE (wajib sebelum presence diterbitkan) ---
  // Scope: Client::GetDefaultPresenceScopes() di native.
  // Token hanya disimpan di flutter_secure_storage (Keystore) dan
  // tidak pernah dicetak/log. Tidak ada token akun/client secret.

  /// Memulai login OAuth2 PKCE. Mengembalikan penyebab spesifik bila
  /// gagal (SDK tidak ada / Application ID kosong / nativeInit gagal /
  /// Authorize tidak dimulai), bukan pesan generik.
  Future<({bool ok, String? error})> beginAuth() async {
    if (!sdkAvailable) {
      return (
        ok: false,
        error:
            'SDK Discord tidak terpasang di build ini (preview). Jalankan workflow mode full.'
      );
    }
    if (discordAppId <= 0) {
      return (
        ok: false,
        error: 'Application ID belum terisi di build ini (Secret DISCORD_APP_ID kosong).'
      );
    }
    if (!engineActivitySet) {
      return (
        ok: false,
        error:
            'setEngineActivity gagal — SDK belum terinisialisasi dengan benar. Cek logcat (MyPresence/Main).'
      );
    }
    final initOk = await _discord.init();
    if (!initOk) {
      return (
        ok: false,
        error:
            'nativeInit gagal — library native tidak dimuat atau Application ID ditolak. Cek logcat (MyPresence/Discord).'
      );
    }
    final started = await _discord.beginAuth();
    if (!started) {
      final status = await _discord.authStatusJson();
      final nativeError = (status['error'] as String? ?? '').trim();
      return (
        ok: false,
        error: nativeError.isNotEmpty
            ? 'Authorize tidak dimulai: $nativeError'
            : 'Authorize tidak dimulai (status SDK: ${status['status'] ?? 'tidak diketahui'}).'
      );
    }
    return (ok: true, error: null);
  }

  Future<bool> exchangeAuth() => _discord.exchangeAuth();

  Future<Map<String, dynamic>> authStatusJson() => _discord.authStatusJson();

  Future<void> _storeTokens(Map<String, dynamic> tokens) async {
    final access = tokens['accessToken'] as String? ?? '';
    final refresh = tokens['refreshToken'] as String? ?? '';
    final expiresIn = (tokens['expiresIn'] as num?)?.toInt() ?? 0;
    if (access.isEmpty) return;
    await _secureStorage.write(key: 'discord_access_token', value: access);
    if (refresh.isNotEmpty) {
      // Refresh token berputar: SELALU timpa nilai lama.
      await _secureStorage.write(key: 'discord_refresh_token', value: refresh);
    }
    if (expiresIn > 0) {
      final expiry = DateTime.now().add(Duration(seconds: expiresIn));
      await _secureStorage.write(
        key: 'discord_token_expires_at',
        value: expiry.toIso8601String(),
      );
    }
  }

  /// Setelah status menjadi "linked", ambil token sekali lalu simpan aman.
  Future<String?> completeAuthAndStoreTokens() async {
    final status = await _discord.authStatusJson();
    if (status['state'] != 'linked') {
      return 'Status login: ${status['state'] ?? 'tidak diketahui'}';
    }
    final tokens = await _discord.takeTokens();
    if ((tokens['accessToken'] as String? ?? '').isEmpty) {
      return 'Token tidak diterima dari SDK.';
    }
    await _storeTokens(tokens);
    await _discord.restoreToken(tokens['accessToken'] as String);
    _hasToken = true;
    notifyListeners();
    return null;
  }

  bool _accessTokenExpired() {
    // Dipakai dari ensureSession; baca nilai sinkron dari cache _expiry.
    final expiry = _cachedExpiry;
    if (expiry == null) return true;
    return DateTime.now().isAfter(expiry.subtract(const Duration(minutes: 2)));
  }

  DateTime? _cachedExpiry;

  /// Pastikan sesi aktif: pulihkan token yang masih berlaku, atau
  /// perbarui lewat Client::RefreshToken bila kedaluwarsa / native
  /// melaporkan needs_refresh. Mengembalikan error untuk ditampilkan.
  Future<String?> ensureSession() async {
    if (!sdkAvailable) return 'SDK Discord tidak ada di build ini (preview).';
    if (discordAppId <= 0) return 'Application ID belum terisi di build ini.';
    if (!isOnline) return 'Tidak ada internet. Periksa koneksi lalu coba lagi.';
    if (!discordInstalled) {
      return 'Aplikasi Discord belum terpasang. Pasang dan masuk dulu di Discord.';
    }
    final access = await _secureStorage.read(key: 'discord_access_token');
    final refresh = await _secureStorage.read(key: 'discord_refresh_token');
    final expiryRaw =
        await _secureStorage.read(key: 'discord_token_expires_at');
    _cachedExpiry = DateTime.tryParse(expiryRaw ?? '');
    if (access == null || access.isEmpty) {
      _hasToken = false;
      return 'Belum login. Hubungkan akun Discord di tab Akun dulu.';
    }
    _hasToken = true;
    await _discord.init();
    final status = await _discord.authStatusJson();
    final needsRefresh =
        _accessTokenExpired() || status['state'] == 'needs_refresh';
    if (needsRefresh) {
      if (refresh == null || refresh.isEmpty) {
        return 'Sesi kedaluwarsa. Masuk lagi di tab Akun.';
      }
      final dispatched = await _discord.refreshToken(refresh);
      if (!dispatched) return 'Tidak bisa memperbarui sesi. Coba masuk lagi.';
      // native menyiapkan token baru; tunggu status linked maksimal 10 dtk.
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        final next = await _discord.authStatusJson();
        if (next['state'] == 'linked') {
          final tokens = await _discord.takeTokens();
          if ((tokens['accessToken'] as String? ?? '').isEmpty) {
            return 'Pembaruan sesi gagal. Masuk lagi di tab Akun.';
          }
          await _storeTokens(tokens);
          return _connectAndWait(tokens['accessToken'] as String, force: true);
        }
        if (next['state'] == 'error') {
          // Refresh token tidak lagi berlaku (dicabut/kedaluwarsa):
          // hapus token lokal agar pengguna masuk ulang dengan jelas,
          // tetapi tampilkan penyebab sebenarnya dari SDK.
          final cause = (next['error'] as String? ?? '').trim();
          await logout();
          return cause.isNotEmpty
              ? 'Sesi sudah tidak berlaku: $cause Masuk lagi di tab Akun.'
              : 'Sesi sudah tidak berlaku. Masuk lagi di tab Akun.';
        }
      }
      return 'Pembaruan sesi belum selesai. Coba lagi sebentar lagi.';
    }
    return _connectAndWait(access);
  }

  /// Presence hanya boleh dikirim setelah koneksi berstatus Ready.
  Future<String?> _connectAndWait(String access, {bool force = false}) async {
    var status = await _discord.authStatusJson();
    final current = status['status'];
    if (!force && current == 'Ready') return null;
    if (force || (current != 'Connecting' && current != 'Connected')) {
      if (!await _discord.restoreToken(access)) {
        return 'Tidak bisa memulai koneksi ke Discord.';
      }
    }
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      status = await _discord.authStatusJson();
      if (status['status'] == 'Ready') return null;
      if (status['state'] == 'error') {
        return 'Koneksi gagal: ${status['error'] ?? 'tidak diketahui'}';
      }
    }
    return 'Belum terhubung ke Discord (status: ${status['status']}).';
  }

  Future<void> restoreSavedToken() async {
    final access = await _secureStorage.read(key: 'discord_access_token');
    if (access != null && access.isNotEmpty) {
      _hasToken = true;
      await ensureSession();
    }
  }

  Future<void> logout() async {
    await _secureStorage.delete(key: 'discord_access_token');
    await _secureStorage.delete(key: 'discord_refresh_token');
    await _secureStorage.delete(key: 'discord_token_expires_at');
    _cachedExpiry = null;
    await _discord.disconnectAuth();
    await _discord.clearPresence();
    _hasToken = false;
    notifyListeners();
  }
}
