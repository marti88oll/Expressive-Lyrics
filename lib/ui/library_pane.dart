import 'package:flutter/material.dart';

<<<<<<< HEAD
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
=======
import '../src/rust/tags.dart';
import '../state/app_state.dart';
import '../theme/expressive.dart';
import 'cover_image.dart';
import 'menus.dart';

String _norm(String p) => p.replaceAll('\\', '/');
bool _under(String child, String parent) => child.toLowerCase().startsWith('${parent.toLowerCase()}/');
String _nameOf(String path) {
  final parts = path.split('/').where((e) => e.isNotEmpty).toList();
  return parts.isEmpty ? path : parts.last;
}

class _Album {
  _Album(this.title, this.artist);
  final String title;
  final String artist;
  final List<TrackInfo> tracks = [];
}

/// Library: all songs (list), albums (grid) or folders (grid, navigable like a file browser).
class LibraryPane extends StatefulWidget {
  const LibraryPane({super.key, required this.app});
  final AppState app;
  @override
  State<LibraryPane> createState() => _LibraryPaneState();
}

class _LibraryPaneState extends State<LibraryPane> {
  String? _album; // key of the open album
  String? _folder; // normalised path of the open folder ('::files' = individually added files)

  AppState get app => widget.app;
  static const _virtualFiles = '::files';

  List<_Album> _albums(List<TrackInfo> list) {
    final map = <String, _Album>{};
    for (final t in list) {
      final title = (t.album ?? '').trim().isEmpty ? 'Unknown album' : t.album!.trim();
      final artist = (t.albumArtist ?? t.artist ?? '').trim();
      map.putIfAbsent('${title.toLowerCase()}|${artist.toLowerCase()}', () => _Album(title, artist)).tracks.add(t);
    }
    final out = map.entries.toList()..sort((a, b) => a.value.title.toLowerCase().compareTo(b.value.title.toLowerCase()));
    return [for (final e in out) e.value..tracks.sort((a, b) => (a.title ?? a.fileName).toLowerCase().compareTo((b.title ?? b.fileName).toLowerCase()))];
  }

  String _albumKey(_Album a) => '${a.title.toLowerCase()}|${a.artist.toLowerCase()}';

  Future<void> _open(TrackInfo t) => app.openTrack(t);

  void _menu(TapUpDetails d, TrackInfo t) => showTrackMenu(context, app, d.globalPosition, t);

  @override
  Widget build(BuildContext context) {
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final list = app.filtered;
        return Center(
          child: ConstrainedBox(
<<<<<<< HEAD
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
=======
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Column(children: [
              _header(context),
              if (app.scanning) const LinearProgressIndicator(),
              Expanded(
                child: app.tracks.isEmpty
                    ? _empty(context)
                    : AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: KeyedSubtree(key: ValueKey('${app.libView}|$_album|$_folder'), child: _body(context, list)),
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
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
<<<<<<< HEAD
=======

  Widget _header(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(children: [
          Row(children: [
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
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: ExButtonGroup<String>(
              items: const [('songs', 'All songs'), ('albums', 'Albums'), ('folders', 'Folders')],
              value: app.libView,
              onChanged: (v) {
                setState(() {
                  _album = null;
                  _folder = null;
                });
                app.setLibView(v);
              },
              compact: false,
            ),
          ),
        ]),
      );

  Widget _empty(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.library_music_outlined, size: 56, color: cs.onSurfaceVariant),
        const SizedBox(height: 12),
        Text('Drop songs or folders here', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 4),
        Text('MP3 · FLAC · M4A/AAC · OGG · Opus', style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: cs.onSurfaceVariant)),
      ]),
    );
  }

  Widget _body(BuildContext context, List<TrackInfo> list) {
    switch (app.libView) {
      case 'albums':
        return _albumsView(context, list);
      case 'folders':
        return _foldersView(context, list);
      default:
        return _songList(context, list);
    }
  }

  // ------------------------------------------------------------ songs list
  Widget _songList(BuildContext context, List<TrackInfo> list, {EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 12)}) {
    final cs = Theme.of(context).colorScheme;
    return ListView.builder(
      padding: padding,
      itemCount: list.length,
      itemBuilder: (context, i) {
        final t = list[i];
        final sel = app.current?.path == t.path;
        return GestureDetector(
          onSecondaryTapUp: (d) => _menu(d, t),
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 2),
            decoration: BoxDecoration(color: sel ? cs.primaryContainer : cs.surfaceContainer, borderRadius: BorderRadius.circular(20)),
            child: ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              leading: SizedBox(width: 52, height: 52, child: CoverImage(app: app, path: t.path)),
              title: Text(t.title ?? t.fileName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text([t.artist, t.album].whereType<String>().join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                if (t.embeddedLyrics != null) const Tooltip(message: 'Embedded lyrics', child: Icon(Icons.lyrics_outlined, size: 20)),
                if (t.hasLrcSidecar) const Padding(padding: EdgeInsets.only(left: 8), child: Tooltip(message: '.lrc file', child: Icon(Icons.description_outlined, size: 20))),
              ]),
              onTap: () => _open(t),
            ),
          ),
        );
      },
    );
  }

  // ----------------------------------------------------------------- albums
  Widget _albumsView(BuildContext context, List<TrackInfo> list) {
    final albums = _albums(list);
    if (_album != null) {
      final a = albums.where((x) => _albumKey(x) == _album).firstOrNull;
      if (a != null) return _albumDetail(context, a);
    }
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 210, mainAxisSpacing: 16, crossAxisSpacing: 16, childAspectRatio: 0.8),
      itemCount: albums.length,
      itemBuilder: (context, i) {
        final a = albums[i];
        return _Tile(
          title: a.title,
          subtitle: [if (a.artist.isNotEmpty) a.artist, '${a.tracks.length} ${a.tracks.length == 1 ? 'song' : 'songs'}'].join(' · '),
          onTap: () => setState(() => _album = _albumKey(a)),
          visual: CoverImage(app: app, path: a.tracks.first.path, radius: 22, iconSize: 48),
        );
      },
    );
  }

  Widget _albumDetail(BuildContext context, _Album a) {
    final tt = Theme.of(context).textTheme;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Row(children: [
          IconButton.filledTonal(onPressed: () => setState(() => _album = null), icon: const Icon(Icons.arrow_back)),
          const SizedBox(width: 14),
          SizedBox(width: 84, height: 84, child: CoverImage(app: app, path: a.tracks.first.path, radius: 18, iconSize: 36)),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.headlineMedium),
              Text([if (a.artist.isNotEmpty) a.artist, '${a.tracks.length} songs'].join(' · '), style: tt.bodyMedium),
            ]),
          ),
        ]),
      ),
      Expanded(child: _songList(context, a.tracks)),
    ]);
  }

  // ---------------------------------------------------------------- folders
  Widget _foldersView(BuildContext context, List<TrackInfo> list) {
    final dirRoots = <String>[];
    for (final r in app.roots) {
      final n = _norm(r).replaceAll(RegExp(r'/+$'), '');
      if (app.tracks.any((t) => _under(_norm(t.path), n)) && !dirRoots.any((d) => d.toLowerCase() == n.toLowerCase())) dirRoots.add(n);
    }
    final loose = [for (final t in list) if (!dirRoots.any((r) => _under(_norm(t.path), r))) t];
    final folders = <(String key, String name, int count)>[];
    final files = <TrackInfo>[];
    final cur = _folder;
    if (cur == null) {
      for (final r in dirRoots) {
        final c = list.where((t) => _under(_norm(t.path), r)).length;
        if (c > 0) folders.add((r, _nameOf(r), c));
      }
      if (loose.isNotEmpty) folders.add((_virtualFiles, 'Individual files', loose.length));
    } else if (cur == _virtualFiles) {
      files.addAll(loose);
    } else {
      final counts = <String, int>{};
      for (final t in list) {
        final p = _norm(t.path);
        if (!_under(p, cur)) continue;
        final rel = p.substring(cur.length + 1);
        final slash = rel.indexOf('/');
        if (slash < 0) {
          files.add(t);
        } else {
          final seg = rel.substring(0, slash);
          counts[seg] = (counts[seg] ?? 0) + 1;
        }
      }
      final names = counts.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      for (final n in names) {
        folders.add(('$cur/$n', n, counts[n]!));
      }
    }
    files.sort((a, b) => (a.title ?? a.fileName).toLowerCase().compareTo((b.title ?? b.fileName).toLowerCase()));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (cur != null) _breadcrumb(context, dirRoots, cur),
      Expanded(
        child: GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 190, mainAxisSpacing: 16, crossAxisSpacing: 16, childAspectRatio: 0.85),
          itemCount: folders.length + files.length,
          itemBuilder: (context, i) {
            if (i < folders.length) {
              final f = folders[i];
              final cs = Theme.of(context).colorScheme;
              return _Tile(
                title: f.$2,
                subtitle: '${f.$3} ${f.$3 == 1 ? 'song' : 'songs'}',
                onTap: () => setState(() => _folder = f.$1),
                visual: Container(
                  decoration: BoxDecoration(color: cs.secondaryContainer, borderRadius: BorderRadius.circular(22)),
                  child: Icon(Icons.folder_rounded, size: 84, color: cs.onSecondaryContainer),
                ),
              );
            }
            final t = files[i - folders.length];
            return GestureDetector(
              onSecondaryTapUp: (d) => _menu(d, t),
              child: _Tile(
                title: t.title ?? t.fileName,
                subtitle: t.artist ?? '',
                selected: app.current?.path == t.path,
                onTap: () => _open(t),
                visual: CoverImage(app: app, path: t.path, radius: 22, iconSize: 48),
              ),
            );
          },
        ),
      ),
    ]);
  }

  Widget _breadcrumb(BuildContext context, List<String> roots, String cur) {
    final crumbs = <(String label, String? key)>[('Folders', null)];
    if (cur == _virtualFiles) {
      crumbs.add(('Individual files', _virtualFiles));
    } else {
      final root = roots.where((r) => cur.toLowerCase() == r.toLowerCase() || _under(cur, r)).fold<String?>(null, (a, b) => a == null || b.length > a.length ? b : a);
      if (root != null) {
        crumbs.add((_nameOf(root), root));
        var path = root;
        for (final seg in cur.substring(root.length).split('/').where((e) => e.isNotEmpty)) {
          path = '$path/$seg';
          crumbs.add((seg, path));
        }
      }
    }
    String? parent() => crumbs.length >= 2 ? crumbs[crumbs.length - 2].$2 : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Row(children: [
        IconButton.filledTonal(tooltip: 'Up', onPressed: () => setState(() => _folder = parent()), icon: const Icon(Icons.arrow_upward)),
        const SizedBox(width: 8),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (var i = 0; i < crumbs.length; i++) ...[
                if (i > 0) const Icon(Icons.chevron_right, size: 18),
                TextButton(onPressed: i == crumbs.length - 1 ? null : () => setState(() => _folder = crumbs[i].$2), child: Text(crumbs[i].$1)),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Grid tile: square visual + title + subtitle; grows a little on hover.
class _Tile extends StatefulWidget {
  const _Tile({required this.title, required this.subtitle, required this.onTap, required this.visual, this.selected = false});
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget visual;
  final bool selected;
  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _hover ? 1.03 : 1,
          duration: const Duration(milliseconds: 260),
          curve: Ex.spring,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: AspectRatio(
                aspectRatio: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: widget.selected ? Border.all(color: cs.primary, width: 3) : null),
                  child: widget.visual,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            if (widget.subtitle.isNotEmpty) Text(widget.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ]),
        ),
      ),
    );
  }
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
}
