import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/app_config.dart';
import '../services/presence_store.dart';
import 'account_screen.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import '../widgets/presence_preview.dart';

/// Beranda — juga pusat pengujian Tahap 1:
/// satu tombol yang menerbitkan "Playing Test" lewat Discord Social SDK,
/// plus pemilih tipe (Playing / Listening / Watching / Competing) agar
/// dapat diuji di perangkat nyata. Login wajib sebelum diterbitkan.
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
  String? _phase; // 'Menghubungkan…' | 'Mengirim…'
  Timer? _statusTimer;

  PresenceStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    _statusTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      if (!mounted) return;
      await store.refreshStatus();
      await store.refreshDiagnostics();
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    super.dispose();
  }

  // Waktu mulai tetap; diperbarui hanya saat tombol uji ditekan.
  int _testStart = DateTime.now().millisecondsSinceEpoch;

  PresencePayload _testPayload() {
    return PresencePayload(
      type: _testType,
      name: 'MyPresence',
      details: 'Test ${_testType.label}',
      state: 'Tahap 1 — uji foreground service',
      largeImage: store.global.defaultLargeImage,
      largeText: 'MyPresence',
      startMillis: _testStart,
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
      _phase = 'Menghubungkan…';
      _testStart = DateTime.now().millisecondsSinceEpoch;
    });
    final completer = Completer<({bool ok, String? error})>();
    store.testPayload(_testPayload()).then(completer.complete);
    // Pantau fase dari store agar tombol menunjukkan tahap yang sedang
    // berjalan (Menghubungkan… lalu Mengirim…).
    while (!completer.isCompleted) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!mounted) return;
      final label = store.presencePhase == 'sending'
          ? 'Mengirim…'
          : store.presencePhase == 'connecting'
              ? 'Menghubungkan…'
              : null;
      if (label != _phase) setState(() => _phase = label);
    }
    final result = await completer.future;
    if (!mounted) return;
    setState(() {
      _busy = false;
      _phase = null;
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
    final reduced = store.reduceEffects;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      children: [
        // Judul besar ala iOS.
        const Text(
          'Beranda',
          style: TextStyle(
            fontSize: 34,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Tampilkan aplikasi yang sedang dibuka sebagai Discord Rich Presence. '
          'Login Discord (OAuth2 PKCE) dulu, lalu presence dikirim ke Discord.',
          style: TextStyle(color: DiscordTheme.textMuted, fontSize: 15),
        ),
        const SizedBox(height: 20),
        _StatusCard(store: store, reduced: reduced),
        const SizedBox(height: 16),
        if (!store.hasToken)
          GlassCard(
            reduced: reduced,
            accent: DiscordTheme.yellow,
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
                GlassButton(
                  label: 'Masuk',
                  onPressed: () => _goToAccount(context),
                  reduced: reduced,
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        GlassCard(
          reduced: reduced,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Uji Tahap 1',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
              ),
              const SizedBox(height: 6),
              const Text(
                'Pilih tipe, lalu tekan tombol uji. Status akan muncul di '
                'Discord selama aplikasi Discord terpasang dan masuk. '
                'Coba minimize aplikasi ini setelah status muncul.',
                style: TextStyle(color: DiscordTheme.textMuted),
              ),
              const SizedBox(height: 14),
              GlassSegmentedControl(
                options: PresenceType.values.map((t) => t.label).toList(),
                selectedIndex: PresenceType.values.indexOf(_testType),
                onChanged: (i) =>
                    setState(() => _testType = PresenceType.values[i]),
                reduced: reduced,
              ),
              const SizedBox(height: 14),
              PresencePreview(payload: _testPayload()),
              const SizedBox(height: 14),
              GlassButton(
                label: _busy ? (_phase ?? 'Mengirim…') : 'Uji: ${_testType.label} Test',
                icon: Icons.play_arrow,
                primary: true,
                onPressed: _busy ? null : _runTest,
                reduced: reduced,
              ),
              const SizedBox(height: 10),
              GlassButton(
                label: 'Hapus Status',
                icon: Icons.clear,
                onPressed: _busy ? null : _clear,
                reduced: reduced,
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
        const SizedBox(height: 16),
        GlassCard(
          reduced: reduced,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Foreground service',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
              ),
              const SizedBox(height: 6),
              const Text(
                'Service native mendeteksi aplikasi yang dibuka dan mengganti '
                'status secara otomatis, bahkan saat aplikasi diminimize.',
                style: TextStyle(color: DiscordTheme.textMuted),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Aktifkan deteksi otomatis'),
                        const SizedBox(height: 2),
                        Text(
                          store.serviceRunning
                              ? 'Berjalan — status terakhir: ${store.lastPublishedPackage.isEmpty ? '—' : store.lastPublishedPackage}'
                              : 'Berhenti',
                          style: const TextStyle(
                            color: DiscordTheme.textMuted,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  GlassSwitch(
                    value: store.serviceRunning,
                    onChanged: _toggleService,
                    reduced: reduced,
                  ),
                ],
              ),
              if (store.serviceError.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  store.serviceError,
                  style: const TextStyle(color: DiscordTheme.red),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        _DiagnosticsCard(store: store, reduced: reduced),
        const SizedBox(height: 16),
        GlassCard(
          reduced: reduced,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Text(
                'Cara kerja singkat',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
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
      ],
    );
  }
}

/// Kartu Diagnostik Tahap 1: status koneksi, error terakhir, dan hasil
/// UpdateRichPresence terakhir — tanpa data rahasia.
class _DiagnosticsCard extends StatefulWidget {
  const _DiagnosticsCard({required this.store, required this.reduced});
  final PresenceStore store;
  final bool reduced;

  @override
  State<_DiagnosticsCard> createState() => _DiagnosticsCardState();
}

class _DiagnosticsCardState extends State<_DiagnosticsCard> {
  bool _expanded = false;

  PresenceStore get store => widget.store;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: store.diagnosticsReport()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Diagnostik disalin. Tempel (paste) untuk mengirimnya.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ok = store.lastPresenceOk;
    final rows = <(String, String)>[
      ('Status koneksi', store.connStatus),
      (
        'Error koneksi terakhir',
        store.connError.isEmpty ? '—' : store.connError
      ),
      (
        'UpdateRichPresence terakhir',
        ok == null
            ? 'Belum pernah'
            : '${ok ? 'BERHASIL' : 'GAGAL'}${store.lastPresenceAt != null ? ' · ${store.lastPresenceAt!.toLocal().toString().substring(0, 19)}' : ''}'
      ),
      (
        'Activity terakhir yang dikirim',
        store.lastSentName.isEmpty ? '—' : '${store.lastSentType} "${store.lastSentName}"'
      ),
    ];
    return GlassCard(
      reduced: widget.reduced,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Diagnostik',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
                  ),
                ),
                Icon(
                  _expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                ),
              ],
            ),
          ),
          if (_expanded) ...[
            const SizedBox(height: 10),
            for (final (label, value) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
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
            const SizedBox(height: 10),
            GlassButton(
              label: 'Salin diagnostik',
              icon: Icons.content_copy,
              onPressed: _copy,
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.store, required this.reduced});
  final PresenceStore store;
  final bool reduced;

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
    return GlassCard(
      reduced: reduced,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Status koneksi',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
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
    );
  }
}
