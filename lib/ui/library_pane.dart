import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/expressive.dart';
import 'menus.dart';

/// Dedicated tab: search, add folders/files (or drag & drop anywhere), open tracks.
class LibraryPane extends StatelessWidget {
  const LibraryPane({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final list = app.filtered;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(children: [
                  Expanded(
                    child: TextField(
                      onChanged: app.setQuery,
                      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
                      decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: 'Search ${app.tracks.length} songs', border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ExButton(label: 'Folder', icon: Icons.folder_open, onPressed: app.addFolder),
                  const SizedBox(width: 8),
                  ExButton(label: 'Files', icon: Icons.audio_file, onPressed: app.addFiles, tonal: false),
                ]),
              ),
              if (app.scanning) const LinearProgressIndicator(),
              Expanded(
                child: app.tracks.isEmpty
                    ? Center(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.library_music_outlined, size: 56, color: cs.onSurfaceVariant),
                          const SizedBox(height: 12),
                          Text('Drop songs or folders here', style: Theme.of(context).textTheme.headlineMedium),
                          const SizedBox(height: 4),
                          Text('MP3 · FLAC · M4A/AAC · OGG · Opus', style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: cs.onSurfaceVariant)),
                        ]),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: list.length,
                        itemBuilder: (context, i) {
                          final t = list[i];
                          final sel = app.current?.path == t.path;
                          return GestureDetector(
                            onSecondaryTapUp: (d) => showTrackMenu(context, app, d.globalPosition, t),
                            child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 2),
                              decoration: BoxDecoration(color: sel ? cs.primaryContainer : cs.surfaceContainer, borderRadius: BorderRadius.circular(20)),
                              child: ListTile(
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                title: Text(t.title ?? t.fileName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                                subtitle: Text([t.artist, t.album].whereType<String>().join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis),
                                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                  if (t.embeddedLyrics != null) const Tooltip(message: 'Embedded lyrics', child: Icon(Icons.lyrics_outlined, size: 20)),
                                  if (t.hasLrcSidecar) const Padding(padding: EdgeInsets.only(left: 8), child: Tooltip(message: '.lrc file', child: Icon(Icons.description_outlined, size: 20))),
                                ]),
                                onTap: () => app.openTrack(t),
                              ),
                            ),
                          );
                        },
                      ),
              ),
              if (app.scanErrors.isNotEmpty)
                TextButton.icon(
                  icon: const Icon(Icons.warning_amber),
                  label: Text('${app.scanErrors.length} files could not be read'),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Unreadable files'),
                      content: SizedBox(width: 480, child: ListView(shrinkWrap: true, children: [for (final e in app.scanErrors) Text(e)])),
                      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
                    ),
                  ),
                ),
            ]),
          ),
        );
      },
    );
  }
}
