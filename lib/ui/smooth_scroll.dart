import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Mouse-wheel / touchpad scrolling with momentum instead of fixed steps: the distance grows when the wheel is spun quickly
/// and the view glides to a stop. Dragging the scrollbar still works (the child gets [NeverScrollableScrollPhysics] only so
/// the built-in step scrolling is switched off).
class SmoothScroll extends StatefulWidget {
  const SmoothScroll({super.key, required this.builder});
  final Widget Function(BuildContext context, ScrollController controller, ScrollPhysics physics) builder;
  @override
  State<SmoothScroll> createState() => _SmoothScrollState();
}

class _SmoothScrollState extends State<SmoothScroll> with SingleTickerProviderStateMixin {
  final ScrollController _c = ScrollController();
  late final Ticker _ticker = createTicker(_tick);
  double _target = 0;
  double _expected = 0;
  bool _running = false;
  Duration _prev = Duration.zero;
  int _lastEventMs = 0;

  @override
  void dispose() {
    _ticker.dispose();
    _c.dispose();
    super.dispose();
  }

  void _onSignal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent || !_c.hasClients) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (ev) => _push(ev as PointerScrollEvent));
  }

  void _push(PointerScrollEvent e) {
    final pos = _c.position;
    final dy = e.scrollDelta.dy;
    if (dy == 0) return;
    if (!_running || (pos.pixels - _expected).abs() > 2) _target = pos.pixels;
    // spinning the wheel quickly travels further: events close together count up to 3x
    final now = DateTime.now().millisecondsSinceEpoch;
    final gap = (now - _lastEventMs).clamp(0, 400);
    _lastEventMs = now;
    final boost = 1 + 2.0 * (1 - gap / 400.0) * (1 - gap / 400.0);
    _target = (_target + dy * boost).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if (!_running) {
      _running = true;
      _prev = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration t) {
    if (!_c.hasClients) {
      _stop();
      return;
    }
    final dt = _prev == Duration.zero ? 1 / 60 : math.min(0.05, (t - _prev).inMicroseconds / 1e6);
    _prev = t;
    final pos = _c.position;
    if ((pos.pixels - _expected).abs() > 2) {
      // moved by something else (scrollbar thumb, keyboard): follow it
      _target = pos.pixels;
    }
    final diff = _target - pos.pixels;
    if (diff.abs() < 0.3) {
      if (diff != 0) _c.jumpTo(_target);
      _stop();
      return;
    }
    // ease-out glide: fast at first, decelerating as it arrives
    final next = pos.pixels + diff * (1 - math.exp(-dt * 9.5));
    _c.jumpTo(next.clamp(pos.minScrollExtent, pos.maxScrollExtent));
    _expected = _c.position.pixels;
  }

  void _stop() {
    _running = false;
    _ticker.stop();
  }

  @override
  Widget build(BuildContext context) => Listener(onPointerSignal: _onSignal, child: widget.builder(context, _c, const NeverScrollableScrollPhysics()));
}
