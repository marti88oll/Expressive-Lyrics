import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// Up to three representative, vivid colours of a cover image (most prominent first).
Future<List<Color>> extractPalette(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 32, targetHeight: 32);
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
    frame.image.dispose();
    codec.dispose();
    if (data == null) return [];
    // 3 bits per channel buckets, weighted towards saturated, mid-bright pixels
    final sum = <int, List<double>>{}; // key -> [r, g, b, weight, count]
    for (var i = 0; i + 3 < data.lengthInBytes; i += 4) {
      final r = data.getUint8(i), g = data.getUint8(i + 1), b = data.getUint8(i + 2), a = data.getUint8(i + 3);
      if (a < 128) continue;
      final hsv = HSVColor.fromColor(Color.fromARGB(255, r, g, b));
      final w = (0.2 + hsv.saturation) * (1 - (hsv.value - 0.6).abs()).clamp(0.05, 1.0);
      final key = ((r >> 5) << 6) | ((g >> 5) << 3) | (b >> 5);
      final e = sum.putIfAbsent(key, () => [0, 0, 0, 0, 0]);
      e[0] += r * w;
      e[1] += g * w;
      e[2] += b * w;
      e[3] += w;
      e[4] += 1;
    }
    final bins = sum.values.where((e) => e[3] > 0).toList()..sort((x, y) => y[3].compareTo(x[3]));
    final out = <Color>[];
    for (final e in bins) {
      final c = Color.fromARGB(255, (e[0] / e[3]).round().clamp(0, 255).toInt(), (e[1] / e[3]).round().clamp(0, 255).toInt(), (e[2] / e[3]).round().clamp(0, 255).toInt());
      final h = HSVColor.fromColor(c).hue;
      final distinct = out.every((o) {
        final d = (HSVColor.fromColor(o).hue - h).abs();
        return (d > 180 ? 360 - d : d) >= 35;
      });
      if (distinct) out.add(c);
      if (out.length == 3) break;
    }
    return out;
  } catch (_) {
    return [];
  }
}

/// A dark, backdrop-friendly version of a cover colour.
Color darkened(Color c, {double lightness = 0.16, double maxSaturation = 0.75}) {
  final h = HSLColor.fromColor(c);
  return h.withLightness(lightness).withSaturation(h.saturation.clamp(0.0, maxSaturation).toDouble()).toColor();
}
