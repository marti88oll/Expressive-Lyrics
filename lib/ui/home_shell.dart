import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/services.dart';

import '../state/app_state.dart';
import '../theme/expressive.dart';
import 'dialogs.dart';
import 'editor_pane.dart';
import 'library_pane.dart';
import 'player_pane.dart';
import 'settings_dialog.dart';

/// True while a text field has keyboard focus. The focused node belongs to the `Focus` inside
/// EditableText, so look for an EditableText ancestor (checking the node's own widget never matches).
bool _typing() => FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() != null;

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.app});
  final AppState app;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  bool _dragging = false;
  AppState get app => widget.app;

  @override
  void initState() {
    super.initState();
    app.addListener(_toast);
  }

  @override
  void dispose() {
    app.removeListener(_toast);
    super.dispose();
  }

  void _toast() {
    final m = app.message;
    if (m == null) return;
    app.clearMessage();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 6)));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget body = Scaffold(
      body: SafeArea(
        child: Column(children: [
          _TopBar(app: app),
          Expanded(
            child: ListenableBuilder(
              listenable: app,
              builder: (context, _) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: SlideTransition(position: Tween<Offset>(begin: const Offset(0.015, 0), end: Offset.zero).animate(anim), child: child),
                ),
                child: KeyedSubtree(key: ValueKey(app.tab), child: app.tab == 0 ? LibraryPane(app: app) : (app.tab == 1 ? EditorPane(app: app) : PlayerPane(app: app))),
              ),
            ),
          ),
        ]),
      ),
    );

    {
      body = DropTarget(
        onDragEntered: (_) => setState(() => _dragging = true),
        onDragExited: (_) => setState(() => _dragging = false),
        onDragDone: (d) {
          setState(() => _dragging = false);
          app.importPaths([for (final f in d.files) f.path]);
        },
        child: Stack(children: [
          body,
          if (_dragging)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  margin: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.16), border: Border.all(color: cs.primary, width: 3), borderRadius: BorderRadius.circular(32)),
                  child: Center(child: Text('Drop to import', style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: cs.primary))),
                ),
              ),
            ),
        ]),
      );
    }

    return _focusWrap(body);
  }

  Widget _focusWrap(Widget body) {
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Builder(builder: (ctx) {
        _focusCtx = ctx;
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerUp: (_) => Future.microtask(() {
            final c = _focusCtx;
            if (mounted && c != null && c.mounted && !_typing()) Focus.of(c).requestFocus();
          }),
          child: body,
        );
      }),
    );
  }

  BuildContext? _focusCtx;

  /// Global shortcuts. Never active while a text field has focus, so typing is unaffected.
  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent || _typing()) return KeyEventResult.ignored;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final k = e.logicalKey;
    if (ctrl && k == LogicalKeyboardKey.keyZ) {
      shift ? app.redo() : app.undo();
      return KeyEventResult.handled;
    }
    if (ctrl && k == LogicalKeyboardKey.keyY) {
      app.redo();
      return KeyEventResult.handled;
    }
    if (ctrl && k == LogicalKeyboardKey.keyS) {
      app.export();
      return KeyEventResult.handled;
    }
    if (ctrl) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight) {
      final step = (shift ? 1 : app.seekStepSec) * 1000;
      app.seekBy(k == LogicalKeyboardKey.arrowLeft ? -step : step);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.keyL) {
      app.toggleLoop();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.home) {
      app.seek(0);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.escape) {
      app.clearSelection();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.space) {
      app.togglePlay();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.keyT && app.tab == 1) {
      app.tapStamp();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.delete && app.tab == 1) {
      app.deleteSelected();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final editor = app.tab == 1 && app.current != null;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              ExButtonGroup<int>(items: const [(0, 'Library'), (1, 'Editor'), (2, 'Player')], value: app.tab, onChanged: app.setTab, compact: false),
              const SizedBox(width: 16),
              if (editor) ...[
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 120, maxWidth: 380),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${app.dirty ? '● ' : ''}${app.current!.title ?? app.current!.fileName}', maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium),
                    Text(app.current!.artist ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  ]),
                ),
                const SizedBox(width: 16),
                IconButton(tooltip: 'Undo (Ctrl+Z)', onPressed: app.canUndo ? app.undo : null, icon: const Icon(Symbols.undo_rounded)),
                IconButton(tooltip: 'Redo (Ctrl+Y)', onPressed: app.canRedo ? app.redo : null, icon: const Icon(Symbols.redo_rounded)),
                IconButton(tooltip: 'Edit metadata', onPressed: () => showMetadataDialog(context, app), icon: const Icon(Symbols.sell_rounded)),
                const SizedBox(width: 8),
                ExSplitButton<String>(
                  label: 'Export',
                  icon: Symbols.download_rounded,
                  onPressed: app.export,
                  menuItems: const [
                    PopupMenuItem(value: 'both', child: Text('Embed + .lrc now')),
                    PopupMenuItem(value: 'embed', child: Text('Embed in tags only')),
                    PopupMenuItem(value: 'lrc', child: Text('.lrc file only')),
                    PopupMenuDivider(),
                    PopupMenuItem(value: 'settings', child: Text('Export settings…')),
                  ],
                  onMenu: (v) {
                    if (v == 'settings') {
                      showExportDialog(context, app);
                      return;
                    }
                    app.setExport(embed: v != 'lrc', sidecar: v != 'embed');
                    app.export();
                  },
                ),
              ],
              const SizedBox(width: 8),
              IconButton(tooltip: 'Settings', onPressed: () => showSettingsDialog(context, app), icon: const Icon(Symbols.settings_rounded)),
            ]),
          ),
        );
      },
    );
  }
}
