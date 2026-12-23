import 'dart:async';

import 'package:flutter/material.dart';

import '../models/app_config.dart';
import '../services/presence_store.dart';
import 'account_screen.dart';
import '../theme.dart';
import '../widgets/presence_preview.dart';

/// Beranda — juga pusat pengujian Tahap 1:
/// satu tombol yang menerbitkan "Playing Test" lewat Discord Social SDK,
/// plus pemilih tipe (Playing / Listening / Watching / Competing) agar
/// dapat diuji di perangkat nyata. Tidak ada login yang diminta.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store});
  final PresenceStore store;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  PresenceType _testType = PresenceType.playing;
  bool _busy = false;
  String? _lastResult;
  Timer? _statusTimer;

  PresenceStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    _statusTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      if (!mounted) return;
      await store.refreshStatus();
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    super.dispose();
  }

  PresencePayload _testPayload() {
    final now = DateTime.now().millisecondsSinceEpoch;
    return PresencePayload(
      type: _testType,
      name: 'MyPresence',
      details: 'Test ${_testType.label}',
      state: 'Tahap 1 — uji foreground service',
      largeImage: store.global.defaultLargeImage,
      largeText: 'MyPresence',
      startMillis: now,
    );
  }

  void _goToAccount(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AccountScreen(store: store)),
    );
  }

  Future<void> _runTest() async {
    setState(() {
      _busy = true;
      _lastResult = null;
    });
    final result = await store.testPayload(_testPayload());
    if (!mounted) return;
    setState(() {
      _busy = false;
      _lastResult = result.ok
          ? 'Terkirim ke Discord. Minimize aplikasi ini, lalu buka aplikasi lain dan minta teman memeriksa profilmu.'
          : (result.error ?? 'Gagal terkirim.');
    });
  }

  Future<void> _clear() async {
    setState(() => _busy = true);
    await store.clearPresence();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _lastResult = 'Status dihapus (ClearRichPresence).';
    });
  }

  Future<void> _toggleService(bool on) async {
    String? error;
    if (on) {
      error = await store.startService();
    } else {
      await store.stopService();
    }
    if (!mounted) return;
    setState(() {
      if (error != null) {
        _lastResult = error;
        // Balikkan sakelar secara visual karena service tidak dimulai.
        store.serviceRunning = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'MyPresence',
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        const Text(
          'Tampilkan aplikasi yang sedang dibuka sebagai Discord Rich Presence. '
          'Login Discord (OAuth2 PKCE) dulu, lalu presence dikirim ke Discord.',
          style: TextStyle(color: DiscordTheme.textMuted),
        ),
        const SizedBox(height: 16),
        _StatusCard(store: store),
        const SizedBox(height: 16),
        if (!store.hasToken)
          Card(
            color: DiscordTheme.yellow.withValues(alpha: 0.12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.lock_outline, color: DiscordTheme.yellow),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Belum login. Hubungkan akun Discord (OAuth2 PKCE) '
                      'sebelum tombol uji dan deteksi otomatis bekerja.',
                    ),
                  ),
                  TextButton(
                    onPressed: () => _goToAccount(context),
                    child: const Text('Masuk'),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Uji Tahap 1',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Pilih tipe, lalu tekan tombol uji. Status akan muncul di '
                  'Discord selama aplikasi Discord terpasang dan masuk. '
                  'Coba minimize aplikasi ini setelah status muncul.',
                  style: TextStyle(color: DiscordTheme.textMuted),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: PresenceType.values.map((type) {
                    final selected = type == _testType;
                    return ChoiceChip(
                      label: Text(type.label),
                      selected: selected,
                      onSelected: (_) => setState(() => _testType = type),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                PresencePreview(payload: _testPayload()),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _busy ? null : _runTest,
                  icon: const Icon(Icons.play_arrow),
                  label: Text('Uji: ${_testType.label} Test'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _clear,
                  icon: const Icon(Icons.clear),
                  label: const Text('Hapus Status'),
                ),
                if (_lastResult != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _lastResult!,
                      style: TextStyle(
                        color: _lastResult!.startsWith('Terkirim')
                            ? DiscordTheme.green
                            : DiscordTheme.textMuted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Foreground service',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Service native mendeteksi aplikasi yang dibuka dan mengganti '
                  'status secara otomatis, bahkan saat aplikasi diminimize.',
                  style: TextStyle(color: DiscordTheme.textMuted),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Aktifkan deteksi otomatis'),
                  subtitle: Text(
                    store.serviceRunning
                        ? 'Berjalan — status terakhir: ${store.lastPublishedPackage.isEmpty ? '—' : store.lastPublishedPackage}'
                        : 'Berhenti',
                  ),
                  value: store.serviceRunning,
                  onChanged: _toggleService,
                ),
                if (store.serviceError.isNotEmpty)
                  Text(
                    store.serviceError,
                    style: const TextStyle(color: DiscordTheme.red),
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
                  'Cara kerja singkat',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                ),
                SizedBox(height: 8),
                Text(
                  '1. Beri izin Akses penggunaan di halaman Izin.\n'
                  '2. Aktifkan aplikasi di tab Aplikasi (default semua mati).\n'
                  '3. Mulai service di atas, lalu buka aplikasi yang diaktifkan.\n'
                  '4. Status muncul di Discord dan hilang saat kembali ke layar utama.',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.store});
  final PresenceStore store;

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      ('Build', store.sdkAvailable ? 'FULL — SDK terpasang' : 'PREVIEW — tanpa SDK'),
      ('Application ID', store.discordAppId > 0 ? 'Terisi (${store.discordAppId})' : 'Belum terisi'),
      ('Aplikasi Discord', store.discordInstalled ? 'Terpasang' : 'Tidak terpasang'),
      ('Internet', store.isOnline ? 'Terhubung' : 'Tidak ada internet'),
      ('Login Discord', store.hasToken ? 'Terhubung' : 'Belum login'),
      ('Akses penggunaan', store.usageAccessGranted ? 'Diberikan' : 'Belum diberikan'),
      ('Penghemat baterai', store.batteryIgnored ? 'Dikecualikan' : 'Belum dikecualikan'),
      ('Service', store.serviceRunning ? 'Berjalan' : 'Berhenti'),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Status koneksi',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
            const SizedBox(height: 10),
            for (final (label, value) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(child: Text(label)),
                    Flexible(
                      child: Text(
                        value,
                        textAlign: TextAlign.end,
                        style: const TextStyle(color: DiscordTheme.textMuted),
                      ),
                    ),
                  ],
                ),
              ),
            if (!store.sdkAvailable)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text(
                  'Build preview tidak mengirim apa pun ke Discord. '
                  'Jalankan workflow mode `full` agar SDK diunduh dari release tag `sdk`.',
                  style: TextStyle(color: DiscordTheme.yellow),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
