import 'package:flutter/material.dart';

import '../models/app_config.dart';
import '../services/channels.dart';
import '../services/presence_store.dart';
import '../theme.dart';
import '../widgets/presence_preview.dart';

/// Editor per-aplikasi: mode Otomatis atau Custom, dengan pratinjau
/// sebelum disimpan. Tidak ada penyimpanan parsial.
class AppEditorScreen extends StatefulWidget {
  const AppEditorScreen({
    super.key,
    required this.store,
    required this.info,
    required this.initial,
  });

  final PresenceStore store;
  final InstalledAppInfo info;
  final AppConfig initial;

  @override
  State<AppEditorScreen> createState() => _AppEditorScreenState();
}

class _AppEditorScreenState extends State<AppEditorScreen> {
  late String _mode;
  late PresenceType _type;
  late bool _enabled;
  late bool _showTimer;
  final _nameController = TextEditingController();
  final _detailsController = TextEditingController();
  final _stateController = TextEditingController();
  final _largeImageController = TextEditingController();
  final _largeTextController = TextEditingController();
  final _smallImageController = TextEditingController();
  final _smallTextController = TextEditingController();
  late final TextEditingController _globalImageController;
  final List<PresenceButton> _buttons = [];

  PresenceStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    _mode = widget.initial.mode;
    _type = widget.initial.type;
    _enabled = widget.initial.enabled;
    _showTimer = widget.initial.showTimer;
    _nameController.text = widget.initial.name;
    _detailsController.text = widget.initial.details;
    _stateController.text = widget.initial.state;
    _largeImageController.text = widget.initial.largeImage;
    _largeTextController.text = widget.initial.largeText;
    _smallImageController.text = widget.initial.smallImage;
    _smallTextController.text = widget.initial.smallText;
    _globalImageController =
        TextEditingController(text: widget.store.global.defaultLargeImage);
    _buttons.addAll(widget.initial.buttons);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _detailsController.dispose();
    _stateController.dispose();
    _largeImageController.dispose();
    _largeTextController.dispose();
    _smallImageController.dispose();
    _smallTextController.dispose();
    _globalImageController.dispose();
    super.dispose();
  }

  AppConfig _buildConfig() => AppConfig(
        packageName: widget.info.packageName,
        enabled: _enabled,
        mode: _mode,
        activityType: _type.sdkValue,
        name: _nameController.text.trim(),
        details: _detailsController.text.trim(),
        state: _stateController.text.trim(),
        largeImage: _largeImageController.text.trim(),
        largeText: _largeTextController.text.trim(),
        smallImage: _smallImageController.text.trim(),
        smallText: _smallTextController.text.trim(),
        showTimer: _showTimer,
        buttons: List.unmodifiable(_buttons.take(2)),
      );

  @override
  Widget build(BuildContext context) {
    final preview = resolvePresence(
      _buildConfig(),
      widget.info.label,
      store.global,
      startMillis: DateTime.now().millisecondsSinceEpoch,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.info.label),
        actions: [
          TextButton(
            onPressed: () => _save(context),
            child: const Text('Simpan'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchListTile(
            title: const Text('Aktifkan status untuk aplikasi ini'),
            subtitle: const Text('Default semua aplikasi mati.'),
            value: _enabled,
            onChanged: (v) => setState(() => _enabled = v),
          ),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'auto', label: Text('Otomatis')),
              ButtonSegment(value: 'custom', label: Text('Custom')),
            ],
            selected: {_mode},
            onSelectionChanged: (v) => setState(() => _mode = v.first),
          ),
          const SizedBox(height: 16),
          if (_mode == 'auto') ...[
            const Text(
              'Mode Otomatis: nama asli aplikasi, tipe Playing, timer '
              'berjalan, dan gambar default global. Gambar default diatur '
              'di Pengaturan.',
              style: TextStyle(color: DiscordTheme.textMuted),
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(
                labelText: 'Gambar default global (opsional)',
                hintText: 'https://… atau kunci aset dari Portal',
              ),
              controller: _globalImageController,
              onChanged: (value) async {
                await store.setGlobal(store.global.copyWith(defaultLargeImage: value));
                if (mounted) setState(() {});
              },
            ),
          ] else ...[
            const Text(
              'Tipe aktivitas',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: PresenceType.values.map((type) {
                return ChoiceChip(
                  label: Text(type.label),
                  selected: type == _type,
                  onSelected: (_) => setState(() => _type = type),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Nama'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _detailsController,
              decoration: const InputDecoration(
                labelText: 'Judul (details)',
                hintText: 'Baris utama di bawah nama',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _stateController,
              decoration: const InputDecoration(
                labelText: 'Keterangan (state)',
                hintText: 'Baris kedua',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _largeImageController,
              decoration: const InputDecoration(
                labelText: 'Link foto besar',
                hintText: 'https://… atau kunci aset',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _largeTextController,
              decoration: const InputDecoration(
                labelText: 'Teks foto besar (opsional)',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _smallImageController,
              decoration: const InputDecoration(
                labelText: 'Link foto kecil',
                hintText: 'https://… atau kunci aset',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _smallTextController,
              decoration: const InputDecoration(
                labelText: 'Teks foto kecil (opsional)',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Tampilkan timer'),
              value: _showTimer,
              onChanged: (v) => setState(() => _showTimer = v),
            ),
            const SizedBox(height: 8),
            const Text(
              'Tombol (maksimal 2)',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < _buttons.length; i++)
              _ButtonEditor(
                key: ValueKey('btn-$i'),
                initial: _buttons[i],
                onChanged: (button) => setState(() => _buttons[i] = button),
                onRemove: () => setState(() => _buttons.removeAt(i)),
              ),
            if (_buttons.length < 2)
              OutlinedButton.icon(
                onPressed: () => setState(
                  () => _buttons.add(const PresenceButton(label: '', url: '')),
                ),
                icon: const Icon(Icons.add),
                label: const Text('Tambah tombol'),
              ),
          ],
          const SizedBox(height: 20),
          const Text(
            'Pratinjau sebelum disimpan',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          PresencePreview(
            payload: preview,
            showTimer: _mode == 'auto' || _showTimer,
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => _save(context),
            icon: const Icon(Icons.save),
            label: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Future<void> _save(BuildContext context) async {
    final config = _buildConfig();
    if (config.isCustom) {
      final errors = config.validateCustom();
      if (errors.isNotEmpty) {
        await showDialog<void>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Periksa dulu'),
            content: Text(errors.join('\n')),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
        return;
      }
    }
    await store.saveConfig(config);
    if (context.mounted) Navigator.of(context).pop();
  }
}

class _ButtonEditor extends StatefulWidget {
  const _ButtonEditor({
    super.key,
    required this.initial,
    required this.onChanged,
    required this.onRemove,
  });

  final PresenceButton initial;
  final ValueChanged<PresenceButton> onChanged;
  final VoidCallback onRemove;

  @override
  State<_ButtonEditor> createState() => _ButtonEditorState();
}

class _ButtonEditorState extends State<_ButtonEditor> {
  late final TextEditingController _label;
  late final TextEditingController _url;

  @override
  void initState() {
    super.initState();
    _label = TextEditingController(text: widget.initial.label);
    _url = TextEditingController(text: widget.initial.url);
  }

  @override
  void dispose() {
    _label.dispose();
    _url.dispose();
    super.dispose();
  }

  void _emit() => widget.onChanged(
        PresenceButton(label: _label.text, url: _url.text),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _label,
              decoration: const InputDecoration(labelText: 'Label tombol'),
              onChanged: (_) => _emit(),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: TextField(
              controller: _url,
              decoration: const InputDecoration(labelText: 'URL https://…'),
              onChanged: (_) => _emit(),
              keyboardType: TextInputType.url,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: widget.onRemove,
          ),
        ],
      ),
    );
  }
}
