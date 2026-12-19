import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../state/app_state.dart';

/// Square cover thumbnail of a song (loaded lazily, cached), with a music-note placeholder.
class CoverImage extends StatelessWidget {
  const CoverImage({super.key, required this.app, required this.path, this.radius = 14, this.iconSize = 26});
  final AppState app;
  final String path;
  final double radius;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final placeholder = Container(color: cs.surfaceContainerHighest, alignment: Alignment.center, child: Icon(Symbols.music_note_rounded, size: iconSize, color: cs.onSurfaceVariant));
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: FutureBuilder<Uint8List?>(
        future: app.coverThumb(path),
        builder: (context, snap) => AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: snap.data == null ? SizedBox.expand(key: const ValueKey('none'), child: placeholder) : SizedBox.expand(key: ValueKey(path), child: Image.memory(snap.data!, fit: BoxFit.cover, gaplessPlayback: true, filterQuality: FilterQuality.medium)),
        ),
      ),
    );
  }
}
