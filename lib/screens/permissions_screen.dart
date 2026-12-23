import 'package:flutter/material.dart';

import '../services/channels.dart';
import '../services/presence_store.dart';
import '../theme.dart';

/// Panduan izin: akses penggunaan, notifikasi, dan pengecualian
/// penghemat baterai. Status diperbarui setiap kali kembali ke halaman.
class PermissionsScreen extends StatefulWidget {
  const PermissionsScreen({super.key, required this.store});
  final PresenceStore store;

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen> {
  PresenceStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    await store.refreshStatus();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Izin & Panduan',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        const Text(
          'Tanpa izin ini, deteksi aplikasi tidak jalan atau service '
          'dimatikan sistem. Urutannya dari yang paling penting.',
          style: TextStyle(color: DiscordTheme.textMuted),
        ),
        const SizedBox(height: 16),
        _PermissionCard(
          title: '1. Akses penggunaan',
          description:
              'Wajib. Satu-satunya cara Android memberi tahu aplikasi '
              'yang sedang dibuka (UsageStatsManager). Tanpa ini service '
              'tidak bisa mendeteksi perpindahan aplikasi.',
          granted: store.usageAccessGranted,
          actionLabel: 'Buka pengaturan akses penggunaan',
          onAction: () async {
            await SystemChannel().openUsageAccess();
            await Future<void>.delayed(const Duration(seconds: 1));
            await _refresh();
          },
        ),
        const SizedBox(height: 12),
        _PermissionCard(
          title: '2. Notifikasi',
          description:
              'Diperlukan Android 13+ agar foreground service bisa '
              'menampilkan notifikasi status yang membuatnya tetap hidup '
              'saat diminimize.',
          granted: null, // tidak mudah dibaca tanpa plugin khusus
          actionLabel: 'Minta izin notifikasi',
          secondaryLabel: 'Buka pengaturan notifikasi',
          onAction: () async {
            await SystemChannel().requestNotificationPermission();
            await _refresh();
          },
          onSecondaryAction: () async {
            await SystemChannel().openNotificationSettings();
            await Future<void>.delayed(const Duration(seconds: 1));
            await _refresh();
          },
        ),
        const SizedBox(height: 12),
        _PermissionCard(
          title: '3. Pengecualian penghemat baterai',
          description:
              'Sangat disarankan (terutama Samsung, Xiaomi, OPPO). '
              'Penghemat baterai agresif mematikan service di latar belakang.',
          granted: store.batteryIgnored,
          actionLabel: 'Tandai MyPresence tidak dibatasi',
          onAction: () async {
            await SystemChannel().openBatterySettings();
            await Future<void>.delayed(const Duration(seconds: 1));
            await _refresh();
          },
        ),
        const SizedBox(height: 12),
        _PermissionCard(
          title: '4. Aplikasi Discord',
          description:
              'Discord harus terpasang dan kamu sudah masuk. Presence '
              'dikirim ke aplikasi Discord yang terpasang — tanpa login '
              'di MyPresence dan tanpa token.',
          granted: store.discordInstalled,
          actionLabel: 'Buka aplikasi Discord',
          onAction: () async {
            await SystemChannel().isDiscordInstalled();
            await _refresh();
          },
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _refresh,
          icon: const Icon(Icons.refresh),
          label: const Text('Periksa ulang status'),
        ),
      ],
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.title,
    required this.description,
    required this.granted,
    required this.actionLabel,
    required this.onAction,
    this.secondaryLabel,
    this.onSecondaryAction,
  });

  final String title;
  final String description;
  final bool? granted; // null = status tidak dipantau
  final String actionLabel;
  final VoidCallback onAction;
  final String? secondaryLabel;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                if (granted != null)
                  Chip(
                    label: Text(granted! ? 'Sudah' : 'Belum'),
                    backgroundColor: granted!
                        ? DiscordTheme.green.withValues(alpha: 0.2)
                        : DiscordTheme.surfaceHover,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(description, style: const TextStyle(color: DiscordTheme.textMuted)),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: onAction,
              child: Text(actionLabel),
            ),
            if (secondaryLabel != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton(
                  onPressed: onSecondaryAction,
                  child: Text(secondaryLabel!),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
