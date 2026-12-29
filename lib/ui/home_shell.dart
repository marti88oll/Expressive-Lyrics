import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/legacy.dart';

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

class _HomeShellState extends State<HomeShell> with SingleTickerProviderStateMixin {
  bool _dragging = false;
  int _curTab = 0;
  late final AnimationController _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 90), value: 1);
  late final Animation<double> _fadeIn = Tween<double>(begin: 0.55, end: 1).animate(CurvedAnimation(parent: _fade, curve: Curves.easeOut));
  late final List<Widget> _panes = [LibraryPane(app: app), EditorPane(app: app), PlayerPane(app: app)];
  AppState get app => widget.app;

  @override
  void initState() {
    super.initState();
    app.addListener(_toast);
  }

  @override
  void dispose() {
    app.removeListener(_toast);
    _fade.dispose();
    super.dispose();
  }

  void _toast() {
    if (app.tab != _curTab) {
      _curTab = app.tab;
      _fade.forward(from: 0);
    }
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
        child: Column(
          children: [
            _TopBar(app: app),
            Expanded(
              // all three tabs stay mounted (state, scroll positions and loaded data are kept) and the switch is instant;
              // inactive tabs have their tickers paused
              child: ListenableBuilder(
                listenable: app,
                builder: (context, _) => FadeTransition(
                  opacity: _fadeIn,
                  child: IndexedStack(
                    index: app.tab,
                    sizing: StackFit.expand,
                    children: [
                      for (var i = 0; i < _panes.length; i++) TickerMode(enabled: app.tab == i, child: RepaintBoundary(child: _panes[i])),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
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
        child: Stack(
          children: [
            body,
            if (_dragging)
              Positioned.fill(
                child: IgnorePointer(
                  child: Container(
                    margin: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: 0.16),
                      border: Border.all(color: cs.primary, width: 3),
                      borderRadius: BorderRadius.circular(32),
                    ),
                    child: Center(
                      child: Text('Drop to import', style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: cs.primary)),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return _focusWrap(body);
  }

  Widget _focusWrap(Widget body) {
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Builder(
        builder: (ctx) {
          _focusCtx = ctx;
          return Listener(
            behavior: HitTestBehavior.translucent,
            onPointerUp: (_) => Future.microtask(() {
              final c = _focusCtx;
              if (mounted && c != null && c.mounted && !_typing()) Focus.of(c).requestFocus();
            }),
            child: body,
          );
        },
      ),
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
    if (k == LogicalKeyboardKey.keyY && app.tab == 1) {
      app.startLine();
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
          padding: const EdgeInsets.fromLTRB(16, 6, 0, 6),
          child: Row(
            children: [
              // the whole bar drags the window (buttons on top keep working); double-click maximizes
              Expanded(
                child: DragToMoveArea(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onDoubleTap: () async => await windowManager.isMaximized() ? windowManager.unmaximize() : windowManager.maximize(),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const NeverScrollableScrollPhysics(),
                  child: Row(
                    children: [
                      ExButtonGroup<int>(items: const [(0, 'Library'), (1, 'Editor'), (2, 'Player')], value: app.tab, onChanged: app.setTab, compact: false),
                      const SizedBox(width: 16),
                      if (editor) ...[
                        ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 120, maxWidth: 380),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${app.dirty ? '● ' : ''}${app.current!.title ?? app.current!.fileName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                app.current!.artist ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                              ),
                            ],
                          ),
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
                    ],
                  ),
                ),
                    ),
                  ),
                ),
              ),
              IconButton(tooltip: 'Settings', onPressed: () => showSettingsDialog(context, app), icon: const Icon(Symbols.settings_rounded)),
              const SizedBox(width: 6),
              const _WindowControls(),
            ],
          ),
        );
      },
    );
  }
}

/// Minimize / maximize / close, drawn by the app (the OS title bar is hidden).
class _WindowControls extends StatefulWidget {
  const _WindowControls();
  @override
  State<_WindowControls> createState() => _WindowControlsState();
}

class _WindowControlsState extends State<_WindowControls> with WindowListener {
  bool _max = false;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    windowManager.isMaximized().then((v) {
      if (mounted) setState(() => _max = v);
    });
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowMaximize() => setState(() => _max = true);

  @override
  void onWindowUnmaximize() => setState(() => _max = false);

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _CapButton(icon: Symbols.remove_rounded, tooltip: 'Minimize', onTap: windowManager.minimize),
      _CapButton(
        icon: _max ? Symbols.filter_none_rounded : Symbols.crop_square_rounded,
        tooltip: _max ? 'Restore' : 'Maximize',
        onTap: () => _max ? windowManager.unmaximize() : windowManager.maximize(),
      ),
      _CapButton(icon: Symbols.close_rounded, tooltip: 'Close', danger: true, onTap: windowManager.close),
      const SizedBox(width: 6),
    ],
  );
}

class _CapButton extends StatefulWidget {
  const _CapButton({required this.icon, required this.tooltip, required this.onTap, this.danger = false});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool danger;
  @override
  State<_CapButton> createState() => _CapButtonState();
}

class _CapButtonState extends State<_CapButton> {
  bool _hover = false, _down = false;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = widget.danger ? const Color(0xFFE81123) : cs.onSurface;
    final a = _down ? (widget.danger ? 1.0 : 0.18) : (_hover ? (widget.danger ? 0.92 : 0.1) : 0.0);
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _down = true),
          onTapCancel: () => setState(() => _down = false),
          onTapUp: (_) => setState(() => _down = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _down ? 0.9 : 1,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutBack,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              width: 46,
              height: 38,
              margin: const EdgeInsets.symmetric(horizontal: 1),
              decoration: BoxDecoration(
                color: bg.withValues(alpha: a),
                borderRadius: BorderRadius.circular(_hover || _down ? 12 : 19),
              ),
              child: Icon(widget.icon, size: 18, color: widget.danger && (_hover || _down) ? Colors.white : cs.onSurface),
            ),
          ),
        ),
      ),
    );
  }
}
