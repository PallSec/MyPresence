import 'dart:async';

import 'package:flutter/material.dart';

import '../models/app_config.dart';
import '../services/presence_store.dart';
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

  Future<void> _runTest() async {
    setState(() {
      _busy = true;
      _lastResult = null;
    });
    final ok = await store.testPayload(_testPayload());
    if (!mounted) return;
    setState(() {
      _busy = false;
      _lastResult = ok
          ? 'Terkirim ke Discord. Minimize aplikasi ini, lalu buka aplikasi lain dan minta teman memeriksa profilmu.'
          : 'Gagal terkirim. Periksa: SDK terpasang di build ini? Application ID terisi? Aplikasi Discord terpasang & masuk? Izin penggunaan diberikan?';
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
    if (on) {
      await store.startService();
    } else {
      await store.stopService();
    }
    if (mounted) setState(() {});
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
          'Tanpa login dan tanpa token akun.',
          style: TextStyle(color: DiscordTheme.textMuted),
        ),
        const SizedBox(height: 16),
        _StatusCard(store: store),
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
                  'Letakkan discord_partner_sdk.aar di android/app/libs/ '
                  'atau aktifkan fetch dari repo private di GitHub Actions.',
                  style: TextStyle(color: DiscordTheme.yellow),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
