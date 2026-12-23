import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/app_config.dart';
import '../services/channels.dart';
import '../services/presence_store.dart';
import '../theme.dart';
import 'app_editor_screen.dart';

/// Daftar semua aplikasi terpasang (ikon, nama, pencarian, on/off).
/// Default semua aplikasi mati.
class AppsScreen extends StatefulWidget {
  const AppsScreen({super.key, required this.store});
  final PresenceStore store;

  @override
  State<AppsScreen> createState() => _AppsScreenState();
}

class _AppsScreenState extends State<AppsScreen> {
  List<InstalledAppInfo> _apps = [];
  bool _loading = true;
  String _query = '';

  PresenceStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final apps = await SystemChannel().getInstalledApps();
    if (!mounted) return;
    setState(() {
      _apps = apps;
      _loading = false;
    });
  }

  List<InstalledAppInfo> get _filtered {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return _apps;
    return _apps.where((app) {
      return app.label.toLowerCase().contains(query) ||
          app.packageName.toLowerCase().contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Cari aplikasi…',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
        ),
        if (_loading)
          const Expanded(
            child: Center(child: CircularProgressIndicator()),
          )
        else if (filtered.isEmpty)
          const Expanded(
            child: Center(
              child: Text(
                'Tidak ada aplikasi ditemukan.\nPeriksa apakah build mendukung QUERY_ALL_PACKAGES.',
                textAlign: TextAlign.center,
                style: TextStyle(color: DiscordTheme.textMuted),
              ),
            ),
          )
        else
          Expanded(
            child: ListView.builder(
              itemCount: filtered.length,
              itemBuilder: (context, index) {
                final app = filtered[index];
                final config = store.configFor(app.packageName);
                return ListTile(
                  leading: _AppIcon(info: app),
                  title: Text(
                    app.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    app.packageName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: DiscordTheme.textMuted),
                  ),
                  trailing: Switch(
                    value: config.enabled,
                    onChanged: (value) => store.setEnabled(app.packageName, value),
                  ),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => AppEditorScreen(
                          store: store,
                          info: app,
                          initial: config,
                        ),
                      ),
                    );
                    if (mounted) setState(() {});
                  },
                );
              },
            ),
          ),
      ],
    );
  }
}

class _AppIcon extends StatelessWidget {
  const _AppIcon({required this.info});
  final InstalledAppInfo info;

  @override
  Widget build(BuildContext context) {
    if (info.iconBase64.isNotEmpty) {
      try {
        final bytes = Uint8List.fromList(base64Decode(info.iconBase64));
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.memory(bytes, width: 40, height: 40, fit: BoxFit.cover),
        );
      } catch (_) {
        // Fallback ikon generik.
      }
    }
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: DiscordTheme.surfaceHover,
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Icon(Icons.apps, color: DiscordTheme.textMuted),
    );
  }
}
