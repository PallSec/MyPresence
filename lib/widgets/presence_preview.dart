import 'dart:async';

import 'package:flutter/material.dart';

import '../models/app_config.dart';
import '../theme.dart';

/// Kartu pratinjau mirip tampilan Rich Presence di profil Discord.
/// Gambar: URL http(s) dimuat langsung; kunci aset ditampilkan sebagai
/// placeholder berlabel kunci (karena aset portal hanya dapat dimuat
/// Discord, bukan aplikasi ini).
class PresencePreview extends StatefulWidget {
  const PresencePreview({
    super.key,
    required this.payload,
    this.startMillis,
    this.showTimer,
  });

  final PresencePayload payload;
  final int? startMillis;
  final bool? showTimer;

  @override
  State<PresencePreview> createState() => _PresencePreviewState();
}

class _PresencePreviewState extends State<PresencePreview> {
  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    final show = widget.showTimer ?? widget.payload.startMillis > 0;
    if (show) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _now = DateTime.now());
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _elapsed {
    final start = widget.startMillis ?? widget.payload.startMillis;
    if (start <= 0) return '';
    final diff = _now.difference(DateTime.fromMillisecondsSinceEpoch(start));
    if (diff.isNegative) return '0:00';
    final h = diff.inHours;
    final m = diff.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = diff.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.payload;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.20)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _LargeImage(payload: p),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${p.type.verb} ${p.name.isEmpty ? '(nama kosong)' : p.name}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: DiscordTheme.textPrimary,
                  ),
                ),
                if (p.details.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      p.details,
                      style: const TextStyle(color: DiscordTheme.textPrimary),
                    ),
                  ),
                if (p.state.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      p.state,
                      style: const TextStyle(color: DiscordTheme.textPrimary),
                    ),
                  ),
                if (p.startMillis > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.access_time,
                          size: 14,
                          color: DiscordTheme.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _elapsed,
                          style: const TextStyle(color: DiscordTheme.textMuted),
                        ),
                      ],
                    ),
                  ),
                if (p.buttons.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Wrap(
                      spacing: 8,
                      children: p.buttons.take(2).map((b) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: DiscordTheme.backgroundDeep,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            b.label,
                            style: const TextStyle(fontSize: 12),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Text(
                    'Pratinjau — tombol hanya terlihat pengguna lain di Discord.',
                    style: TextStyle(
                      fontSize: 11,
                      color: DiscordTheme.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LargeImage extends StatelessWidget {
  const _LargeImage({required this.payload});
  final PresencePayload payload;

  @override
  Widget build(BuildContext context) {
    final image = payload.largeImage;
    Widget child;
    if (image.isEmpty) {
      child = const Icon(Icons.apps, color: Colors.white70, size: 36);
    } else if (image.startsWith('http://') || image.startsWith('https://')) {
      child = Image.network(
        image,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            const Icon(Icons.broken_image, color: Colors.white54, size: 36),
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : const SizedBox.shrink(),
      );
    } else {
      child = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.image_outlined, color: Colors.white70, size: 28),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              image,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 10),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 88,
          height: 88,
          decoration: BoxDecoration(
            color: DiscordTheme.backgroundDeep,
            borderRadius: BorderRadius.circular(8),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: child,
          ),
        ),
        if (payload.smallImage.isNotEmpty)
          Positioned(
            right: -6,
            bottom: -6,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: DiscordTheme.background,
                shape: BoxShape.circle,
                border: Border.all(color: DiscordTheme.surface, width: 3),
              ),
              child: ClipOval(
                child: payload.smallImage.startsWith('http')
                    ? Image.network(
                        payload.smallImage,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.apps,
                          size: 18,
                          color: Colors.white70,
                        ),
                      )
                    : const Icon(
                        Icons.apps,
                        size: 18,
                        color: Colors.white70,
                      ),
              ),
            ),
          ),
      ],
    );
  }
}
