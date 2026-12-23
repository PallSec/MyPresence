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
  bool sdkAvailable = false;
  int discordAppId = 0;
  String serviceError = '';
  String foregroundPackage = '';
  String lastPublishedPackage = '';

  bool get hasToken => _hasToken;
  bool _hasToken = false;

  Future<void> load() async {
    _prefs ??= await SharedPreferences.getInstance();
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

  Future<void> clearAll() async {
    configs = {};
    global = const GlobalSettings();
    await _persist();
    notifyListeners();
  }

  Future<void> refreshStatus() async {
    final info = await _discord.getInfo();
    sdkAvailable = info['sdkAvailable'] as bool? ?? false;
    discordAppId = (info['appId'] as num?)?.toInt() ?? 0;
    discordInstalled = info['discordInstalled'] as bool? ?? false;
    usageAccessGranted = await _system.hasUsageAccess();
    batteryIgnored = await _system.isBatteryIgnored();
    final status = await _discord.getServiceStatus();
    serviceRunning = status['running'] as bool? ?? false;
    foregroundPackage = status['foregroundPackage'] as String? ?? '';
    lastPublishedPackage = status['lastPublishedPackage'] as String? ?? '';
    serviceError = status['lastError'] as String? ?? '';
    _hasToken = (await _secureStorage.read(key: 'discord_access_token')) != null;
  }

  Future<void> startService() async {
    await _discord.init();
    await _discord.startService();
    await Future<void>.delayed(const Duration(milliseconds: 600));
    await refreshStatus();
    notifyListeners();
  }

  Future<void> stopService() async {
    await _discord.stopService();
    await _discord.clearPresence();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await refreshStatus();
    notifyListeners();
  }

  Future<bool> testPayload(PresencePayload payload) async {
    await _discord.init();
    return _discord.testPresence(payload);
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

  // --- OAuth2 PKCE opsional ---

  Future<bool> beginAuth() => _discord.beginAuth();

  Future<Map<String, dynamic>> authStatusJson() => _discord.authStatusJson();

  /// Setelah status menjadi "linked", ambil token sekali lalu simpan aman.
  Future<String?> completeAuthAndStoreTokens() async {
    final status = await _discord.authStatusJson();
    if (status['state'] != 'linked') return 'Status login: ${status['state'] ?? 'tidak diketahui'}';
    final tokens = await _discord.takeTokens();
    final access = tokens['accessToken'] as String? ?? '';
    final refresh = tokens['refreshToken'] as String? ?? '';
    if (access.isEmpty) return 'Token tidak diterima dari SDK.';
    await _secureStorage.write(key: 'discord_access_token', value: access);
    if (refresh.isNotEmpty) {
      await _secureStorage.write(key: 'discord_refresh_token', value: refresh);
    }
    await _discord.restoreToken(access);
    _hasToken = true;
    notifyListeners();
    return null;
  }

  Future<void> restoreSavedToken() async {
    final token = await _secureStorage.read(key: 'discord_access_token');
    if (token != null && token.isNotEmpty) {
      _hasToken = true;
      await _discord.init();
      await _discord.restoreToken(token);
    }
  }

  Future<void> logout() async {
    await _secureStorage.delete(key: 'discord_access_token');
    await _secureStorage.delete(key: 'discord_refresh_token');
    await _discord.disconnectAuth();
    _hasToken = false;
    notifyListeners();
  }
}
