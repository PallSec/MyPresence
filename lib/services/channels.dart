import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/app_config.dart';

/// Pembungkus MethodChannel "id.mypresence.app/discord".
class DiscordChannel {
  DiscordChannel([MethodChannel? channel])
      : _channel = channel ?? const MethodChannel('id.mypresence.app/discord');

  final MethodChannel _channel;

  Future<Map<String, dynamic>> getInfo() async {
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>('getInfo');
      if (result == null) return const {};
      return Map<String, dynamic>.from(result);
    } on PlatformException {
      return const {};
    } on MissingPluginException {
      return const {};
    }
  }

  Future<bool> init() async {
    try {
      return await _channel.invokeMethod<bool>('init') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> testPresence(PresencePayload payload) async {
    try {
      return await _channel.invokeMethod<bool>(
            'testPresence',
            payload.toMethodCallArgs(),
          ) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> clearPresence() async {
    try {
      await _channel.invokeMethod<void>('clearPresence');
    } on PlatformException {
      // Abaikan: status akan hilang saat service berhenti.
    } on MissingPluginException {
      // Abaikan.
    }
  }

  Future<void> startService() async {
    try {
      await _channel.invokeMethod<void>('startService');
    } on PlatformException {
      // Abaikan.
    } on MissingPluginException {
      // Abaikan.
    }
  }

  Future<void> stopService() async {
    try {
      await _channel.invokeMethod<void>('stopService');
    } on PlatformException {
      // Abaikan.
    } on MissingPluginException {
      // Abaikan.
    }
  }

  Future<Map<String, dynamic>> getServiceStatus() async {
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        'getServiceStatus',
      );
      if (result == null) return const {};
      return Map<String, dynamic>.from(result);
    } on PlatformException {
      return const {};
    } on MissingPluginException {
      return const {};
    }
  }

  // --- OAuth2 PKCE (wajib) ---

  Future<bool> beginAuth() async {
    try {
      return await _channel.invokeMethod<bool>('beginAuth') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<String> authStatus() async {
    try {
      final raw = await _channel.invokeMethod<String>('authStatus') ?? '{}';
      return raw;
    } on PlatformException {
      return '{}';
    } on MissingPluginException {
      return '{}';
    }
  }

  Future<Map<String, dynamic>> authStatusJson() async {
    final raw = await authStatus();
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return const {};
    }
  }

  Future<bool> exchangeAuth() async {
    try {
      return await _channel.invokeMethod<bool>('exchangeAuth') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<Map<String, dynamic>> takeTokens() async {
    try {
      final raw = await _channel.invokeMethod<String>('takeTokens') ?? '{}';
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return const {};
    }
  }

  Future<bool> refreshToken(String refreshToken) async {
    try {
      return await _channel.invokeMethod<bool>(
            'refreshToken',
            {'refreshToken': refreshToken},
          ) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> restoreToken(String accessToken) async {
    try {
      return await _channel.invokeMethod<bool>(
            'restoreToken',
            {'accessToken': accessToken},
          ) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> disconnectAuth() async {
    try {
      await _channel.invokeMethod<void>('disconnectAuth');
    } on PlatformException {
      // Abaikan.
    } on MissingPluginException {
      // Abaikan.
    }
  }
}

/// Pembungkus MethodChannel "id.mypresence.app/system".
class SystemChannel {
  SystemChannel([MethodChannel? channel])
      : _channel = channel ?? const MethodChannel('id.mypresence.app/system');

  final MethodChannel _channel;

  Future<List<InstalledAppInfo>> getInstalledApps() async {
    try {
      final raw = await _channel.invokeMethod<String>('getInstalledApps');
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map>()
          .map(
            (e) => InstalledAppInfo.fromJson(Map<String, dynamic>.from(e)),
          )
          .toList();
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    } catch (_) {
      return const [];
    }
  }

  Future<String?> getForegroundApp() async {
    try {
      return await _channel.invokeMethod<String>('getForegroundApp');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<bool> hasUsageAccess() async {
    try {
      return await _channel.invokeMethod<bool>('hasUsageAccess') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> openUsageAccess() async {
    try {
      await _channel.invokeMethod<void>('openUsageAccess');
    } on PlatformException {
      // Abaikan.
    } on MissingPluginException {
      // Abaikan.
    }
  }

  Future<void> openBatterySettings() async {
    try {
      await _channel.invokeMethod<void>('openBatterySettings');
    } on PlatformException {
      // Abaikan.
    } on MissingPluginException {
      // Abaikan.
    }
  }

  Future<bool> isBatteryIgnored() async {
    try {
      return await _channel.invokeMethod<bool>('isBatteryIgnored') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> requestNotificationPermission() async {
    try {
      await _channel.invokeMethod<void>('requestNotificationPermission');
    } on PlatformException {
      // Abaikan.
    } on MissingPluginException {
      // Abaikan.
    }
  }

  Future<void> openNotificationSettings() async {
    try {
      await _channel.invokeMethod<void>('openNotificationSettings');
    } on PlatformException {
      // Abaikan.
    } on MissingPluginException {
      // Abaikan.
    }
  }

  Future<bool> isOnline() async {
    try {
      return await _channel.invokeMethod<bool>('isOnline') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> isDiscordInstalled() async {
    try {
      return await _channel.invokeMethod<bool>('isDiscordInstalled') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Logcat proses aplikasi ini (untuk tombol "Salin log" di Akun).
  Future<String> getLogs() async {
    try {
      return await _channel.invokeMethod<String>('getLogs') ?? '';
    } on PlatformException {
      return '';
    } on MissingPluginException {
      return '';
    }
  }

  Future<void> saveConfig(String json) async {
    try {
      await _channel.invokeMethod<void>('saveConfig', {'json': json});
    } on PlatformException {
      // Abaikan.
    } on MissingPluginException {
      // Abaikan.
    }
  }

  Future<String?> loadConfig() async {
    try {
      return await _channel.invokeMethod<String>('loadConfig');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> exportJson(String content) async {
    try {
      await _channel.invokeMethod<void>('exportJson', {'content': content});
    } on PlatformException {
      // Abaikan.
    } on MissingPluginException {
      // Abaikan.
    }
  }

  Future<void> importJson() async {
    try {
      await _channel.invokeMethod<void>('importJson');
    } on PlatformException {
      // Abaikan.
    } on MissingPluginException {
      // Abaikan.
    }
  }

  /// Mengambil hasil impor setelah picker ditutup. `done=false` = picker
  /// belum selesai / dibatalkan.
  Future<ImportResult?> takeImportResult() async {
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        'takeImportResult',
      );
      if (result == null) return null;
      final map = Map<String, dynamic>.from(result);
      return ImportResult(
        done: map['done'] as bool? ?? false,
        content: map['content'] as String?,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

class InstalledAppInfo {
  const InstalledAppInfo({
    required this.packageName,
    required this.label,
    this.isSystem = false,
    this.iconBase64 = '',
  });

  final String packageName;
  final String label;
  final bool isSystem;
  final String iconBase64;

  factory InstalledAppInfo.fromJson(Map<String, dynamic> json) => InstalledAppInfo(
        packageName: (json['packageName'] as String?) ?? '',
        label: (json['label'] as String?) ?? '',
        isSystem: (json['isSystem'] as bool?) ?? false,
        iconBase64: (json['iconBase64'] as String?) ?? '',
      );
}

class ImportResult {
  const ImportResult({required this.done, this.content});
  final bool done;
  final String? content;
}
