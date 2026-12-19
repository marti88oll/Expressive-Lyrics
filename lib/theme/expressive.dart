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
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final radius = _down ? Ex.pressed : (widget.selected ? Ex.squircle : Ex.pill);
    final bg = widget.selected ? cs.primary : (widget.tonal ? cs.secondaryContainer : cs.surfaceContainerHighest);
    final fg = widget.selected ? cs.onPrimary : (widget.tonal ? cs.onSecondaryContainer : cs.onSurface);
    final shape = BorderRadius.circular(radius);
    final pad = widget.compact ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8) : const EdgeInsets.symmetric(horizontal: 18, vertical: 12);
    return AnimatedContainer(
      duration: Ex.medium,
      curve: Ex.spring,
      decoration: BoxDecoration(color: widget.onPressed == null ? cs.onSurface.withValues(alpha: 0.12) : bg, borderRadius: shape),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: shape,
          onTap: widget.onPressed,
          onHighlightChanged: (v) => setState(() => _down = v),
          child: Padding(
            padding: pad,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (widget.icon != null) Icon(widget.icon, size: 20, color: fg),
              if (widget.icon != null && widget.label != null) const SizedBox(width: 8),
              if (widget.label != null) Text(widget.label!, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: fg)),
            ]),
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
    return Row(mainAxisSize: MainAxisSize.min, children: [
      ClipRRect(
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(Ex.pill), right: Radius.circular(6)),
        child: Material(
          color: cs.primary,
          child: InkWell(
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 20, color: cs.onPrimary),
                const SizedBox(width: 8),
                Text(label, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: cs.onPrimary)),
              ]),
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
    ]);
  }
}
