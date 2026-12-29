import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../palette.dart';
import '../src/rust/tags.dart';
import '../state/app_state.dart';
import '../theme/expressive.dart';
import 'lyrics_stage.dart';

String _clock(int ms) {
  final s = (ms / 1000).floor();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

String _formatLine(TrackInfo t) {
  final parts = <String>[];
  if (t.format.isNotEmpty) parts.add(t.format);
  if (t.bitDepth > 0) {
    parts.add('${t.bitDepth}-bit');
  } else if (t.bitrateKbps > 0) {
    parts.add('${t.bitrateKbps} kbps');
  }
  if (t.sampleRate > 0) parts.add('${(t.sampleRate / 1000).toStringAsFixed(t.sampleRate % 1000 == 0 ? 0 : 1)} kHz');
  return parts.join(' · ');
}

/// Preview of the song being edited: cover, controls and animated lyrics.
class PlayerPane extends StatelessWidget {
  const PlayerPane({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final t = app.current;
        if (app.loading) return const Center(child: ExLoading(label: 'Loading song'));
        if (t == null) {
          return Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Open a song to preview its lyrics', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 16),
              ExButton(label: 'Go to Library', icon: Symbols.library_music_rounded, onPressed: () => app.setTab(0)),
            ]),
          );
        }
        return LayoutBuilder(builder: (context, c) {
          final leftW = (c.maxWidth * 0.34).clamp(300.0, 460.0).toDouble();
          return ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: Stack(children: [
              Positioned.fill(child: _Backdrop(app: app)),
              Row(children: [
                SizedBox(width: leftW, child: _Controls(app: app, track: t)),
                Expanded(child: Padding(padding: const EdgeInsets.only(right: 12), child: LyricsStage(app: app))),
              ]),
            ]),
          );
        });
      },
    );
  }
}

/// Backdrop behind everything: blurred cover, flat app colour, flat cover colour or a cover-colour gradient.
class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.app});
  final AppState app;

  Widget _layer(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final colors = app.coverColors;
    switch (app.playerBg) {
      case 'app':
        return ColoredBox(color: cs.surface);
      case 'cover':
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-0.7, -0.4),
              radius: 1.4,
              colors: [darkened(colors.isEmpty ? cs.primary : colors.first, lightness: 0.2), darkened(colors.isEmpty ? cs.primary : colors.first, lightness: 0.11)],
            ),
          ),
        );
      case 'gradient':
        final c = colors.isEmpty ? [cs.primary, cs.tertiary] : colors;
        final a = darkened(c[0], lightness: 0.24);
        final b = darkened(c.length > 1 ? c[1] : c[0], lightness: 0.17);
        final d = darkened(c.length > 2 ? c[2] : c[0], lightness: 0.1);
        return Stack(fit: StackFit.expand, children: [
          DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a, b, d]))),
          DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(center: const Alignment(0.8, -0.7), radius: 1.0, colors: [b.withValues(alpha: 0.55), Colors.transparent]))),
        ]);
      default:
        return Stack(fit: StackFit.expand, children: [
          const ColoredBox(color: Colors.black),
          if (app.cover != null)
            Opacity(
              opacity: 0.6,
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                child: Image.memory(app.cover!, fit: BoxFit.cover, cacheWidth: 96, filterQuality: FilterQuality.high, gaplessPlayback: true),
              ),
            )
          else
            DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(center: const Alignment(-0.6, -0.3), radius: 1.2, colors: [cs.primary.withValues(alpha: 0.35), Colors.black]))),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.black.withValues(alpha: 0.35), Colors.black.withValues(alpha: 0.62)]),
            ),
          ),
        ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 700),
        child: KeyedSubtree(key: ValueKey('${app.current?.path}|${app.playerBg}|${app.coverColors.length}|${app.cover?.length}'), child: _layer(context)),
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.app, required this.track});
  final AppState app;
  final TrackInfo track;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final sub = [track.artist, track.album].whereType<String>().join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(36, 20, 28, 20),
      child: LayoutBuilder(
        builder: (context, c) {
          // the cover sets the width of the whole group; the group is centred as one block
          final side = math.min(c.maxWidth, math.max(140.0, c.maxHeight - 250));
          return Center(
            child: SizedBox(
              width: side,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(height: side, child: _Cover(app: app)),
                const SizedBox(height: 18),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 350),
                  transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween<Offset>(begin: const Offset(0, 0.15), end: Offset.zero).animate(a), child: c)),
                  child: Column(
                    key: ValueKey(track.path),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(track.title ?? track.fileName, maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.bodyMedium?.copyWith(color: Colors.white70)),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _SeekBar(app: app),
                const SizedBox(height: 2),
                Row(children: [
                  ValueListenableBuilder<int>(valueListenable: app.pos, builder: (_, p, __) => Text(_clock(p), style: tt.bodySmall?.copyWith(color: Colors.white70))),
                  const Spacer(),
                  if (_formatLine(track).isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
                      child: Text(_formatLine(track), style: tt.labelMedium?.copyWith(color: Colors.white70)),
                    ),
                  const Spacer(),
                  Text(_clock(app.durationMs), style: tt.bodySmall?.copyWith(color: Colors.white70)),
                ]),
                const SizedBox(height: 12),
                _Buttons(app: app),
              ]),
            ),
          );
        },
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (c, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween<double>(begin: 0.93, end: 1).animate(a), child: c)),
      child: Container(
        key: ValueKey('${app.current?.path}|${app.cover?.length}'),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.55), blurRadius: 40, offset: const Offset(0, 18))],
        ),
        child: app.cover != null ? Image.memory(app.cover!, fit: BoxFit.cover, gaplessPlayback: true) : Center(child: Icon(Symbols.music_note_rounded, size: 64, color: cs.onSurfaceVariant)),
      ),
    );
  }
}

/// Progress bar: the track grows and the thumb widens while hovering or dragging.
class _SeekBar extends StatefulWidget {
  const _SeekBar({required this.app});
  final AppState app;
  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  bool _hover = false;
  bool _drag = false;
  double? _dragFrac;

  AppState get app => widget.app;

  void _seekTo(double dx, double w) {
    final f = (dx / math.max(1, w)).clamp(0.0, 1.0).toDouble();
    _dragFrac = f;
    app.seek((f * app.durationMs).round());
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final active = _hover || _drag;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _seekTo(d.localPosition.dx, w),
            onHorizontalDragStart: (d) => setState(() => _drag = true),
            onHorizontalDragUpdate: (d) {
              setState(() {});
              _seekTo(d.localPosition.dx, w);
            },
            onHorizontalDragEnd: (_) => setState(() {
              _drag = false;
              _dragFrac = null;
            }),
            child: SizedBox(
              height: 30,
              child: ValueListenableBuilder<int>(
                valueListenable: app.pos,
                builder: (context, p, _) {
                  final frac = _dragFrac ?? (app.durationMs == 0 ? 0.0 : (p / app.durationMs).clamp(0.0, 1.0));
                  final th = active ? 8.0 : 4.0;
                  return Stack(alignment: Alignment.centerLeft, children: [
                    AnimatedContainer(duration: const Duration(milliseconds: 160), curve: Curves.easeOutCubic, height: th, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(8))),
                    AnimatedContainer(duration: const Duration(milliseconds: 160), curve: Curves.easeOutCubic, height: th, width: w * frac, decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(8))),
                    Positioned(
                      left: (w * frac - 3).clamp(0.0, math.max(0.0, w - 6)).toDouble(),
                      child: AnimatedContainer(duration: const Duration(milliseconds: 160), curve: Ex.spring, width: active ? 8 : 4, height: active ? 26 : 20, decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(6))),
                    ),
                  ]);
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Buttons extends StatelessWidget {
  const _Buttons({required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final step = app.seekStepSec;
    final tonal = cs.secondaryContainer.withValues(alpha: 0.55);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        _PressButton(tooltip: 'Loop song', width: 52, height: 52, radius: 26, color: app.songLoop ? cs.primary : Colors.white.withValues(alpha: 0.08), onTap: () => app.setSongLoop(!app.songLoop), child: Icon(Symbols.repeat_rounded, color: app.songLoop ? cs.onPrimary : Colors.white70)),
        const SizedBox(width: 10),
        _PressButton(tooltip: 'Back $step s', width: 76, height: 64, radius: 22, color: tonal, onTap: () => app.seekBy(-step * 1000), child: _SeekIcon(icon: Symbols.fast_rewind_rounded, label: '$step')),
        const SizedBox(width: 10),
        _PressButton(
          tooltip: app.playing ? 'Pause' : 'Play',
          width: 124,
          height: 72,
          radius: app.playing ? 26 : 36,
          color: cs.primaryContainer,
          onTap: app.togglePlay,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: RotationTransition(turns: Tween<double>(begin: 0.85, end: 1).animate(a), child: c)),
            child: Icon(app.playing ? Symbols.pause_rounded : Symbols.play_arrow_rounded, key: ValueKey(app.playing), size: 40, fill: 1, color: cs.onPrimaryContainer),
          ),
        ),
        const SizedBox(width: 10),
        _PressButton(tooltip: 'Forward $step s', width: 76, height: 64, radius: 22, color: tonal, onTap: () => app.seekBy(step * 1000), child: _SeekIcon(icon: Symbols.fast_forward_rounded, label: '$step')),
      ]),
    );
  }
}

class _SeekIcon extends StatelessWidget {
  const _SeekIcon({required this.icon, required this.label});
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: Colors.white, size: 26, fill: 1),
        Text('${label}s', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Colors.white70)),
      ]);
}

/// Button with a spring press (shrinks, shape morphs) and a slight grow on hover.
class _PressButton extends StatefulWidget {
  const _PressButton({required this.onTap, required this.child, required this.width, required this.height, required this.radius, required this.color, this.tooltip});
  final VoidCallback onTap;
  final Widget child;
  final double width, height, radius;
  final Color color;
  final String? tooltip;
  @override
  State<_PressButton> createState() => _PressButtonState();
}

class _PressButtonState extends State<_PressButton> {
  bool _down = false;
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final scale = _down ? 0.9 : (_hover ? 1.05 : 1.0);
    final r = _down ? widget.radius * 0.55 : widget.radius;
    return Tooltip(
      message: widget.tooltip ?? '',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: scale,
            duration: const Duration(milliseconds: 260),
            curve: Ex.spring,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 320),
              curve: Ex.spring,
              width: widget.width,
              height: widget.height,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(r)),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
