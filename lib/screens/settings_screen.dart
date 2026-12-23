import 'dart:async';

import 'package:flutter/material.dart';

import '../services/presence_store.dart';
import '../theme.dart';
import '../widgets/glass.dart';

/// Pengaturan: gambar default global, ekspor/impor JSON, info SDK.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.store});
  final PresenceStore store;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _imageController;
  late final TextEditingController _textController;
  bool _importing = false;

  PresenceStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    _imageController =
        TextEditingController(text: store.global.defaultLargeImage);
    _textController = TextEditingController(text: store.global.defaultLargeText);
  }

  @override
  void dispose() {
    _imageController.dispose();
    _textController.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    setState(() => _importing = true);
    await store.requestImport();
    String? error;
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final result = await store.pollImport();
      if (result?.done == true) {
        if (result?.content != null) {
          error = await store.applyImport(result!.content!);
        }
        break;
      }
    }
    if (!mounted) return;
    setState(() {
      _importing = false;
      _imageController.text = store.global.defaultLargeImage;
      _textController.text = store.global.defaultLargeText;
    });
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error)),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pengaturan diimpor.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Pengaturan',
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
                  'Gambar default (mode Otomatis)',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Dipakai untuk semua aplikasi mode Otomatis yang tidak '
                  'memiliki foto sendiri. Kosongkan untuk memakai ikon '
                  'aplikasi Discord di Portal.',
                  style: TextStyle(color: DiscordTheme.textMuted),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _imageController,
                  decoration: const InputDecoration(
                    labelText: 'Link / kunci aset foto besar',
                    hintText: 'https://… atau kunci-aset',
                  ),
                  onChanged: (value) async {
                    await store.setGlobal(
                      store.global.copyWith(defaultLargeImage: value),
                    );
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _textController,
                  decoration: const InputDecoration(
                    labelText: 'Teks foto besar (opsional)',
                  ),
                  onChanged: (value) async {
                    await store.setGlobal(
                      store.global.copyWith(defaultLargeText: value),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        GlassCard(
          reduced: store.reduceEffects,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Tampilan',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              const Text(
                'Efek kaca (blur, shader, animasi latar) membuat HP lebih '
                'bekerja. Aktifkan untuk HP yang lemot atau hemat baterai.',
                style: TextStyle(color: DiscordTheme.textMuted),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Expanded(
                    child: Text('Kurangi efek'),
                  ),
                  GlassSwitch(
                    value: store.reduceEffects,
                    onChanged: store.setReduceEffects,
                    reduced: false,
                  ),
                ],
              ),
            ],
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
                  'Ekspor / impor',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Pengaturan tersimpan di HP sebagai JSON. Ekspor untuk '
                  'cadangan atau pindah perangkat; impor untuk memulihkannya.',
                  style: TextStyle(color: DiscordTheme.textMuted),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () async {
                    await store.exportSettings();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Pilih lokasi penyimpanan untuk mypresence-settings.json.',
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.file_download_outlined),
                  label: const Text('Ekspor JSON'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _importing ? null : _import,
                  icon: const Icon(Icons.file_upload_outlined),
                  label: const Text('Impor JSON'),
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
                  'Tentang build',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  store.sdkAvailable
                      ? 'Build FULL: Discord Social SDK 1.10+ terpasang.'
                      : 'Build PREVIEW: SDK tidak terpasang. Presence tidak '
                          'dikirim. Lihat android/app/libs/README.md.',
                ),
                const SizedBox(height: 4),
                Text(
                  'Application ID: ${store.discordAppId > 0 ? store.discordAppId : 'belum terisi'}',
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () async {
                    await store.clearAll();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Semua pengaturan dihapus.'),
                        ),
                      );
                    }
                  },
                  child: const Text('Hapus semua pengaturan'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
