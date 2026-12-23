import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Komponen "Liquid Glass" bersama MyPresence.
///
/// Kaca = BackdropFilter blur + isi semi-transparan + garis tepi terang
/// tipis + pantulan cahaya (fragment shader, dengan fallback blur biasa
/// bila shader tidak tersedia atau sakelar "Kurangi efek" aktif).
/// Semua animasi berhenti saat aplikasi di latar belakang.

const String _glassShaderAsset = 'shaders/glass.frag';

// ---------------------------------------------------------------------
// Latar gradasi bergerak
// ---------------------------------------------------------------------

class AnimatedGradientBackground extends StatefulWidget {
  const AnimatedGradientBackground({super.key, required this.reduced});
  final bool reduced;

  @override
  State<AnimatedGradientBackground> createState() =>
      _AnimatedGradientBackgroundState();
}

class _AnimatedGradientBackgroundState extends State<AnimatedGradientBackground>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 14),
    );
    if (!widget.reduced) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant AnimatedGradientBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reduced != oldWidget.reduced) {
      if (widget.reduced) {
        _controller.stop();
      } else {
        _controller.repeat();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _controller.stop();
    } else if (state == AppLifecycleState.resumed && !widget.reduced) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  Widget _blob({
    required double left,
    required double top,
    required double size,
    required Color color,
  }) {
    return Positioned(
      left: left,
      top: top,
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              color.withValues(alpha: 0.55),
              color.withValues(alpha: 0.0),
            ],
            stops: const [0.0, 0.7],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        Widget buildBlobs(double t) {
          // Empat "gelembung" warna yang melayang pelan.
          final drift = (phase, amp) =>
              math.sin(t * math.pi * 2 + phase) * amp;
          return Stack(
            children: [
              _blob(
                left: w * 0.15 + drift(0.0, 40),
                top: h * 0.06 + drift(1.3, 30),
                size: w * 0.95,
                color: DiscordTheme.glassPurple,
              ),
              _blob(
                left: w * 0.55 + drift(2.1, 50),
                top: h * 0.28 + drift(0.7, 40),
                size: w * 1.05,
                color: DiscordTheme.glassBlue,
              ),
              _blob(
                left: w * 0.10 + drift(4.0, 45),
                top: h * 0.62 + drift(2.9, 35),
                size: w * 0.9,
                color: DiscordTheme.glassPink,
              ),
              _blob(
                left: w * 0.45 + drift(5.2, 30),
                top: h * 0.85 + drift(3.6, 25),
                size: w * 0.8,
                color: DiscordTheme.glassBlue,
              ),
            ],
          );
        }

        return Stack(
          children: [
            const ColoredBox(color: DiscordTheme.glassBase),
            widget.reduced
                ? buildBlobs(0.25)
                : AnimatedBuilder(
                    animation: _controller,
                    builder: (_, __) => buildBlobs(_controller.value),
                  ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------
// Lapisan shader kaca (lensa + pantulan)
// ---------------------------------------------------------------------

class _GlassShaderLayer extends StatefulWidget {
  const _GlassShaderLayer({required this.radius, required this.tint});
  final double radius;
  final Color tint;

  static ui.FragmentProgram? _program;
  static bool _loadFailed = false;

  @override
  State<_GlassShaderLayer> createState() => _GlassShaderLayerState();
}

class _GlassShaderLayerState extends State<_GlassShaderLayer> {
  @override
  void initState() {
    super.initState();
    _ensureProgram();
  }

  Future<void> _ensureProgram() async {
    if (_GlassShaderLayer._program != null ||
        _GlassShaderLayer._loadFailed) {
      return;
    }
    try {
      _GlassShaderLayer._program =
          await ui.FragmentProgram.fromAsset(_glassShaderAsset);
      if (mounted) setState(() {});
    } catch (_) {
      // Fallback blur biasa: tidak ada lapisan shader.
      _GlassShaderLayer._loadFailed = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final program = _GlassShaderLayer._program;
    if (program == null) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        if (!size.isFinite || size.width <= 0 || size.height <= 0) {
          return const SizedBox.shrink();
        }
        final shader = program.fragmentShader();
        // Urutan uniform harus sama dengan deklarasi di glass.frag.
        shader.setFloat(0, size.width);
        shader.setFloat(1, size.height);
        shader.setFloat(2, widget.radius);
        shader.setFloat(3, widget.tint.r);
        shader.setFloat(4, widget.tint.g);
        shader.setFloat(5, widget.tint.b);
        shader.setFloat(6, widget.tint.a);
        shader.setFloat(7, 1.0); // uOpacity
        shader.setFloat(8, 0.7); // uLightDir
        shader.setFloat(9, 0.7);
        shader.setFloat(10, 0.0); // uTime (statis)
        return CustomPaint(
          size: size,
          painter: _GlassPainter(shader),
        );
      },
    );
  }
}

class _GlassPainter extends CustomPainter {
  _GlassPainter(this.shader);
  final ui.Shader shader;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..shader = shader;
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(covariant _GlassPainter oldDelegate) =>
      oldDelegate.shader != shader;
}

// ---------------------------------------------------------------------
// GlassCard
// ---------------------------------------------------------------------

class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 24,
    this.blur = 18,
    this.reduced = false,
    this.accent,
    this.onTap,
  });

  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final double blur;
  final bool reduced;
  final Color? accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final effectiveBlur = reduced ? 6.0 : blur;
    final tint = accent ?? Colors.white;
    final Widget card = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: reduced ? 0.25 : 0.35),
            blurRadius: reduced ? 12 : 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(
            sigmaX: effectiveBlur,
            sigmaY: effectiveBlur,
          ),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  tint.withValues(alpha: accent == null ? 0.16 : 0.22),
                  tint.withValues(alpha: accent == null ? 0.05 : 0.07),
                ],
              ),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.30),
                width: 1,
              ),
            ),
            child: Stack(
              children: [
                Padding(padding: padding, child: child),
                // Positioned.fill memberi batas ketat & hingga: tanpa ini,
                // LayoutBuilder di dalam Stack dalam ListView mendapat
                // ketinggian tak hingga dan CustomPaint melempar
                // "infinite size during layout" (Beranda kosong).
                if (!reduced)
                  Positioned.fill(
                    child: _GlassShaderLayer(radius: radius, tint: tint),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (onTap == null) return card;
    return GestureDetector(onTap: onTap, child: card);
  }
}

// ---------------------------------------------------------------------
// GlassButton (utama & sekunder, pegas saat ditekan)
// ---------------------------------------------------------------------

class GlassButton extends StatefulWidget {
  const GlassButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.primary = false,
    this.reduced = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool primary;
  final bool reduced;

  @override
  State<GlassButton> createState() => _GlassButtonState();
}

class _GlassButtonState extends State<GlassButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final decoration = widget.primary
        ? BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: DiscordTheme.primaryGradient,
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.45),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: DiscordTheme.blurple.withValues(alpha: 0.4),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          )
        : BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0.16),
                Colors.white.withValues(alpha: 0.05),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.32),
              width: 1,
            ),
          );

    return AnimatedScale(
      scale: _pressed && enabled ? 0.96 : 1.0,
      duration: widget.reduced ? Duration.zero : const Duration(milliseconds: 140),
      curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.5,
        child: GestureDetector(
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onPressed,
          child: Container(
            decoration: decoration,
            child: Stack(
              children: [
                // Pantulan cahaya di atas tombol.
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.center,
                          colors: [
                            Colors.white.withValues(alpha: 0.22),
                            Colors.white.withValues(alpha: 0.0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 13,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (widget.icon != null) ...[
                        Icon(widget.icon, size: 20),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        widget.label,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------
// Segmented control kaca
// ---------------------------------------------------------------------

class GlassSegmentedControl extends StatelessWidget {
  const GlassSegmentedControl({
    super.key,
    required this.options,
    required this.selectedIndex,
    required this.onChanged,
    this.reduced = false,
  });

  final List<String> options;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final bool reduced;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final segmentWidth = width / options.length;
        return Container(
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            color: Colors.white.withValues(alpha: 0.08),
            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          ),
          child: Stack(
            children: [
              AnimatedPositioned(
                duration:
                    reduced ? Duration.zero : const Duration(milliseconds: 280),
                curve: Curves.easeOutBack,
                left: selectedIndex * segmentWidth + 3,
                top: 3,
                bottom: 3,
                width: segmentWidth - 6,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(19),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: DiscordTheme.primaryGradient,
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.35),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < options.length; i++)
                    Expanded(
                      child: GestureDetector(
                        onTap: () => onChanged(i),
                        child: Center(
                          child: Text(
                            options[i],
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: i == selectedIndex
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: i == selectedIndex
                                  ? Colors.white
                                  : DiscordTheme.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------
// Sakelar kaca
// ---------------------------------------------------------------------

class GlassSwitch extends StatelessWidget {
  const GlassSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.reduced = false,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final bool reduced;

  @override
  Widget build(BuildContext context) {
    const trackWidth = 52.0;
    const trackHeight = 32.0;
    const thumbSize = 28.0;
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: reduced ? Duration.zero : const Duration(milliseconds: 240),
        curve: Curves.easeOutBack,
        width: trackWidth,
        height: trackHeight,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(trackHeight / 2),
          gradient: value
              ? const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: DiscordTheme.primaryGradient,
                )
              : null,
          color: value ? null : Colors.white.withValues(alpha: 0.18),
          border: Border.all(
            color: Colors.white.withValues(alpha: value ? 0.45 : 0.28),
          ),
        ),
        child: Stack(
          children: [
            AnimatedPositioned(
              duration:
                  reduced ? Duration.zero : const Duration(milliseconds: 240),
              curve: Curves.easeOutBack,
              left: value ? trackWidth - thumbSize - 2 : 2,
              top: 2,
              child: Container(
                width: thumbSize,
                height: thumbSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.6),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------
// Nav bar kapsul melayang
// ---------------------------------------------------------------------

class GlassNavDestination {
  const GlassNavDestination({required this.icon, required this.label});
  final IconData icon;
  final String label;
}

class GlassNavBar extends StatefulWidget {
  const GlassNavBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.shrunk = false,
    this.reduced = false,
  });

  final List<GlassNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final bool shrunk;
  final bool reduced;

  @override
  State<GlassNavBar> createState() => _GlassNavBarState();
}

class _GlassNavBarState extends State<GlassNavBar> {
  double? _dragLeft;
  double _dragBase = 0;
  bool _dragging = false;

  double _targetLeft(double width) {
    final segmentWidth = width / widget.destinations.length;
    return widget.selectedIndex * segmentWidth + 5;
  }

  void _onDragStart(DragStartDetails details, double width) {
    _dragBase = _dragLeft ?? _targetLeft(width);
    _dragging = true;
    setState(() => _dragLeft = _dragBase);
  }

  void _onDragUpdate(DragUpdateDetails details, double width) {
    final segmentWidth = width / widget.destinations.length;
    final indicatorWidth = segmentWidth - 10;
    final next = (_dragBase + details.delta.dx)
        .clamp(5.0, math.max(5.0, width - indicatorWidth - 5))
        .toDouble();
    if (next != _dragLeft) setState(() => _dragLeft = next);
  }

  void _onDragEnd(double width) {
    final segmentWidth = width / widget.destinations.length;
    final index = ((_dragLeft! - 5) / segmentWidth).round().clamp(
          0,
          widget.destinations.length - 1,
        );
    _dragging = false;
    _dragLeft = null;
    if (index != widget.selectedIndex) {
      widget.onDestinationSelected(index);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final segmentWidth = width / widget.destinations.length;
        final indicatorWidth = segmentWidth - 10;
        final indicatorLeft = _dragLeft ?? _targetLeft(width);
        return AnimatedContainer(
          duration:
              widget.reduced ? Duration.zero : const Duration(milliseconds: 240),
          curve: Curves.easeOut,
          height: widget.shrunk ? 56 : 68,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(34),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.4),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(34),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(
                sigmaX: widget.reduced ? 6 : 20,
                sigmaY: widget.reduced ? 6 : 20,
              ),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.white.withValues(alpha: 0.18),
                      Colors.white.withValues(alpha: 0.06),
                    ],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.32),
                  ),
                ),
                child: Stack(
                  children: [
                    AnimatedPositioned(
                      duration: _dragging || widget.reduced
                          ? Duration.zero
                          : const Duration(milliseconds: 300),
                      curve: Curves.easeOutBack,
                      left: indicatorLeft,
                      top: 6,
                      bottom: 6,
                      width: _dragging ? indicatorWidth + 14 : indicatorWidth,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(28),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Colors.white.withValues(alpha: 0.30),
                              Colors.white.withValues(alpha: 0.12),
                            ],
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.45),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < widget.destinations.length; i++)
                          Expanded(
                            child: GestureDetector(
                              onTap: () =>
                                  widget.onDestinationSelected(i),
                              onHorizontalDragStart: (d) =>
                                  _onDragStart(d, width),
                              onHorizontalDragUpdate: (d) =>
                                  _onDragUpdate(d, width),
                              onHorizontalDragEnd: (_) => _onDragEnd(width),
                              behavior: HitTestBehavior.opaque,
                              child: Column(
                                mainAxisAlignment:
                                    MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    widget.destinations[i].icon,
                                    size: widget.shrunk ? 24 : 22,
                                    color: i == widget.selectedIndex
                                        ? Colors.white
                                        : DiscordTheme.textMuted,
                                  ),
                                  if (!widget.shrunk) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      widget.destinations[i].label,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: i == widget.selectedIndex
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: i == widget.selectedIndex
                                            ? Colors.white
                                            : DiscordTheme.textMuted,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
