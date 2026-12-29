import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Material 3 Expressive tokens, isolated so every platform uses the same values.
class Ex {
  static const seed = Color(0xFF3D7BFF);
  static const pill = 28.0;
  static const squircle = 16.0;
  static const pressed = 10.0;
  static const medium = Duration(milliseconds: 420);
  static const spring = SpringCurve();

  /// Single warm accent used only for selection/focus; everything else is one blue family.
  static const accent = Color(0xFFFFC857);
  static const font = 'GoogleSans';

  static ThemeData theme(Brightness b, {bool oled = false}) {
    var scheme = ColorScheme.fromSeed(seedColor: seed, brightness: b);
    if (oled) {
      // pure black surfaces for OLED screens
      scheme = scheme.copyWith(
        surface: Colors.black,
        surfaceDim: Colors.black,
        surfaceContainerLowest: Colors.black,
        surfaceContainerLow: const Color(0xFF080809),
        surfaceContainer: const Color(0xFF0F0F11),
        surfaceContainerHigh: const Color(0xFF161618),
        surfaceContainerHighest: const Color(0xFF1D1D20),
      );
    }
    final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: font);
    final t = base.textTheme;
    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      // Material Symbols are a variable font: heavier strokes (weight/grade) and the optical size of a 24px icon, so they stay
      // readable on 4K screens (the default optical size 48 draws them thin).
      iconTheme: base.iconTheme.copyWith(weight: 500, grade: 50, opticalSize: 24, fill: 0),
      splashFactory: InkSparkle.splashFactory,
      // every Material button morphs from its resting shape to a squarer one while pressed
      filledButtonTheme: FilledButtonThemeData(style: _morph(StadiumBorder(), 14)),
      elevatedButtonTheme: ElevatedButtonThemeData(style: _morph(StadiumBorder(), 14)),
      outlinedButtonTheme: OutlinedButtonThemeData(style: _morph(StadiumBorder(), 14)),
      textButtonTheme: TextButtonThemeData(style: _morph(StadiumBorder(), 14)),
      iconButtonTheme: IconButtonThemeData(style: _morph(StadiumBorder(), 12)),
      popupMenuTheme: PopupMenuThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      textTheme: t.copyWith(
        headlineMedium: t.headlineMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.4),
        titleLarge: t.titleLarge?.copyWith(fontWeight: FontWeight.w600),
        titleMedium: t.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        labelLarge: t.labelLarge?.copyWith(fontWeight: FontWeight.w600),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      ),
      sliderTheme: base.sliderTheme.copyWith(trackHeight: 10, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10)),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant.withValues(alpha: 0.4), space: 1),
    );
  }
}

ButtonStyle _morph(OutlinedBorder rest, double pressedRadius) => ButtonStyle(
  animationDuration: const Duration(milliseconds: 260),
  shape: WidgetStateProperty.resolveWith<OutlinedBorder>(
    (s) => s.contains(WidgetState.pressed) ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(pressedRadius)) : rest,
  ),
);

/// Under-damped spring easing (slight overshoot), used for shape morphing and motion.
class SpringCurve extends Curve {
  const SpringCurve({this.damping = 7.0, this.frequency = 2.4});
  final double damping;
  final double frequency;
  @override
  double transformInternal(double t) => 1 - math.exp(-damping * t) * math.cos(frequency * math.pi * t);
}

/// Pill button that morphs to a squarer shape when pressed or selected.
class ExButton extends StatefulWidget {
  const ExButton({super.key, required this.label, this.icon, this.onPressed, this.selected = false, this.tonal = true, this.compact = false});
  final String? label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool selected;
  final bool tonal;
  final bool compact;
  @override
  State<ExButton> createState() => _ExButtonState();
}

class _ExButtonState extends State<ExButton> {
  bool _down = false;
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final radius = _down ? Ex.pressed : (widget.selected ? Ex.squircle : Ex.pill);
    final bg = widget.selected ? cs.primary : (widget.tonal ? cs.secondaryContainer : cs.surfaceContainerHighest);
    final fg = widget.selected ? cs.onPrimary : (widget.tonal ? cs.onSecondaryContainer : cs.onSurface);
    final shape = BorderRadius.circular(radius);
    final pad = widget.compact ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8) : const EdgeInsets.symmetric(horizontal: 18, vertical: 12);
    final enabled = widget.onPressed != null;
    return AnimatedScale(
      scale: !enabled ? 1 : (_down ? 0.93 : (_hover ? 1.045 : 1)),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutBack,
      child: AnimatedContainer(
        duration: Ex.medium,
        curve: Ex.spring,
        decoration: BoxDecoration(color: widget.onPressed == null ? cs.onSurface.withValues(alpha: 0.12) : bg, borderRadius: shape),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: shape,
            onTap: widget.onPressed,
            onHighlightChanged: (v) => setState(() => _down = v),
            onHover: (v) => setState(() => _hover = v),
            child: Padding(
              padding: pad,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.icon != null) Icon(widget.icon, size: 20, color: fg),
                  if (widget.icon != null && widget.label != null) const SizedBox(width: 8),
                  if (widget.label != null) Text(widget.label!, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: fg)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Connected group of toggle buttons (single selection).
class ExButtonGroup<T> extends StatelessWidget {
  const ExButtonGroup({super.key, required this.items, required this.value, required this.onChanged, this.compact = true});
  final List<(T, String)> items;
  final T? value;
  final ValueChanged<T> onChanged;
  final bool compact;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    runSpacing: 4,
    children: [for (final (v, label) in items) ExButton(label: label, selected: v == value, compact: compact, onPressed: () => onChanged(v))],
  );
}

/// Split button: primary action + a menu for alternatives.
class ExSplitButton<T> extends StatelessWidget {
  const ExSplitButton({super.key, required this.label, required this.icon, required this.onPressed, required this.menuItems, required this.onMenu});
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final List<PopupMenuEntry<T>> menuItems;
  final ValueChanged<T> onMenu;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: const BorderRadius.horizontal(left: Radius.circular(Ex.pill), right: Radius.circular(6)),
          child: Material(
            color: cs.primary,
            child: InkWell(
              onTap: onPressed,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 20, color: cs.onPrimary),
                    const SizedBox(width: 8),
                    Text(label, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: cs.onPrimary)),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 2),
        ClipRRect(
          borderRadius: const BorderRadius.horizontal(left: Radius.circular(6), right: Radius.circular(Ex.pill)),
          child: Material(
            color: cs.primary,
            child: PopupMenuButton<T>(
              tooltip: 'More export options',
              icon: Icon(Symbols.keyboard_arrow_down_rounded, color: cs.onPrimary),
              itemBuilder: (_) => menuItems,
              onSelected: onMenu,
            ),
          ),
        ),
      ],
    );
  }
}

/// Loading animation: a soft blob that morphs between lobed shapes while it turns and its colors flow.
class ExLoading extends StatefulWidget {
  const ExLoading({super.key, this.size = 84, this.label});
  final double size;
  final String? label;
  @override
  State<ExLoading> createState() => _ExLoadingState();
}

class _ExLoadingState extends State<ExLoading> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 8))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: widget.size,
          height: widget.size,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) => CustomPaint(painter: _BlobPainter(_c.value, cs.primary, cs.tertiary, cs.secondary)),
          ),
        ),
        if (widget.label != null) ...[
          const SizedBox(height: 18),
          AnimatedBuilder(
            animation: _c,
            builder: (_, __) {
              final dots = '.' * (1 + (_c.value * 8 * 3).floor() % 3);
              return Opacity(
                opacity: 0.6 + 0.4 * math.sin(_c.value * 2 * math.pi * 8).abs(),
                child: Text('${widget.label}$dots', style: Theme.of(context).textTheme.titleMedium?.copyWith(color: cs.onSurfaceVariant)),
              );
            },
          ),
        ],
      ],
    );
  }
}

class _BlobPainter extends CustomPainter {
  _BlobPainter(this.t, this.a, this.b, this.c);
  final double t;
  final Color a, b, c;

  @override
  void paint(Canvas canvas, Size size) {
    final ctr = size.center(Offset.zero);
    final R = size.shortestSide / 2 * 0.72;
    final ph = t * 2 * math.pi;
    final path = Path();
    const n = 96;
    for (var i = 0; i <= n; i++) {
      final th = i / n * 2 * math.pi;
      // lobes: 3 and 5 trade amplitude while the shape turns
      final a3 = 0.5 + 0.5 * math.sin(ph * 8);
      final r = R * (1 + 0.20 * a3 * math.cos(3 * th + ph * 4) + 0.15 * (1 - a3) * math.cos(5 * th - ph * 6));
      final p = ctr + Offset(math.cos(th + ph * 2) * r, math.sin(th + ph * 2) * r);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..color = a.withValues(alpha: 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    canvas.drawPath(
      path,
      Paint()..shader = SweepGradient(colors: [a, b, c, a], transform: GradientRotation(-ph * 3)).createShader(Rect.fromCircle(center: ctr, radius: R * 1.4)),
    );
  }

  @override
  bool shouldRepaint(_BlobPainter o) => o.t != t || o.a != a;
}
