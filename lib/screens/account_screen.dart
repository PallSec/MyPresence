import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/presence_store.dart';
import '../theme.dart';
import '../widgets/glass.dart';

/// Login Discord OAuth2 PKCE — wajib sebelum presence diterbitkan.
/// Jalur resmi via Discord Social SDK, redirect
/// discord-1585171308965134538:/authorize/callback.
///
/// Scope dari Client::GetDefaultPresenceScopes() di native. Tidak ada
/// kata sandi atau token akun yang diminta; token yang diterima SDK
/// disimpan dengan flutter_secure_storage dan diperbarui otomatis
/// lewat Client::RefreshToken.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key, required this.store});
  final PresenceStore store;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  bool _working = false;
  String? _message;
  Timer? _pollTimer;

  PresenceStore get store => widget.store;

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _startAuth() async {
    setState(() {
      _working = true;
      _message = null;
    });
    final result = await store.beginAuth();
    if (!result.ok) {
      if (mounted) {
        setState(() {
          _working = false;
          _message = result.error ?? 'Tidak bisa memulai login.';
        });
      }
      return;
    }
    // SDK membuka aplikasi Discord / browser dan menunggu persetujuan.
    // Polling status native sampai user kembali ke aplikasi.
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
      final status = await store.authStatusJson();
      final state = status['state'] as String? ?? 'idle';
      if (state == 'code_ready') {
        await store.exchangeAuth();
      } else if (state == 'linked') {
        _pollTimer?.cancel();
        final error = await store.completeAuthAndStoreTokens();
        if (mounted) {
          setState(() {
            _working = false;
            _message = error ?? 'Akun terhubung. Presence tetap bekerja seperti biasa.';
          });
        }
      } else if (state == 'error') {
        _pollTimer?.cancel();
        if (mounted) {
          setState(() {
            _working = false;
            final cause = (status['error'] as String? ?? '').trim();
            _message = cause.isNotEmpty
                ? 'Login gagal: $cause'
                : 'Login gagal (status SDK: ${status['status'] ?? 'tidak diketahui'}). '
                    'Periksa redirect URI dan Public Client di Portal.';
          });
        }
      }
    });
  }

  Future<void> _logout() async {
    setState(() => _working = true);
    await store.logout();
    if (!mounted) return;
    setState(() {
      _working = false;
      _message = 'Akun diputuskan. Presence tanpa login tetap tersedia.';
    });
  }

  /// Salin logcat proses ini + status auth ke clipboard, untuk
  /// dikirim ke pengembang saat login gagal. Log tidak berisi token.
  Future<void> _copyLogs() async {
    setState(() => _working = true);
    final logs = await store.getLogs();
    final status = await store.authStatusJson();
    final report = StringBuffer()
      ..writeln('MyPresence — laporan Akun')
      ..writeln('Build: ${store.sdkAvailable ? 'FULL' : 'PREVIEW'}')
      ..writeln('Application ID: ${store.discordAppId}')
      ..writeln('Discord terpasang: ${store.discordInstalled}')
      ..writeln('Internet: ${store.isOnline}')
      ..writeln('setEngineActivity: ${store.engineActivitySet}')
      ..writeln('Token tersimpan: ${store.hasToken}')
      ..writeln('Status auth: $status')
      ..writeln()
      ..writeln('--- logcat (proses ini) ---')
      ..writeln(logs.isEmpty ? '(logcat kosong / tidak tersedia)' : logs);
    await Clipboard.setData(ClipboardData(text: report.toString()));
    if (!mounted) return;
    setState(() => _working = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Log disalin. Tempel (paste) untuk mengirimnya.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Akun Discord',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Login wajib (OAuth2 PKCE)',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Presence diterbitkan setelah kamu masuk dengan OAuth2 '
                  'PKCE resmi (scope presence dari SDK). Tidak ada kata '
                  'sandi atau token akun yang diminta di aplikasi ini.',
                  style: TextStyle(color: DiscordTheme.textMuted),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Cara kerja',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Menghubungkan akun lewat Discord Social SDK (Authorize '
                  '+ GetToken dengan code verifier). Membutuhkan Public '
                  'Client aktif dan redirect '
                  'discord-<APP_ID>:/authorize/callback di Portal.',
                  style: TextStyle(color: DiscordTheme.textMuted),
                ),
                const SizedBox(height: 12),
                if (store.hasToken)
                  const Text(
                    'Status: terhubung (token tersimpan aman di perangkat).',
                    style: TextStyle(color: DiscordTheme.green),
                  )
                else
                  const Text(
                    'Status: belum terhubung.',
                    style: TextStyle(color: DiscordTheme.textMuted),
                  ),
                const SizedBox(height: 12),
                if (store.hasToken)
                  OutlinedButton.icon(
                    onPressed: _working ? null : _logout,
                    icon: const Icon(Icons.logout),
                    label: const Text('Putuskan Akun'),
                  )
                else
                  FilledButton.icon(
                    onPressed: _working ? null : _startAuth,
                    icon: const Icon(Icons.link),
                    label: Text(_working ? 'Menunggu persetujuan Discord…' : 'Hubungkan dengan Discord'),
                  ),
                const SizedBox(height: 12),
                GlassButton(
                  label: 'Salin log',
                  icon: Icons.content_copy,
                  onPressed: _working ? null : _copyLogs,
                ),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(_message!),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Keamanan',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 8),
                Text(
                  '• Token Discord milik pengguna tidak pernah diminta.\n'
                  '• Tidak ada self-bot / gateway dengan token akun.\n'
                  '• Token OAuth2 hanya '
                  'disimpan di Keystore perangkat lewat '
                  'flutter_secure_storage.',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
