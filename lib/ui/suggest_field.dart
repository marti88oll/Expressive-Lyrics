import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/app_state.dart';

/// Text field that suggests, as grey text, another line of the same song that starts with what you typed.
/// Press Tab to accept it.
class SuggestField extends StatelessWidget {
  const SuggestField({
    super.key,
    required this.app,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    this.excludeLine = -1,
    this.suggest = true,
    this.onTap,
    this.decoration = const InputDecoration(),
    this.style,
    this.noToolbar = false,
  });
  final AppState app;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final int excludeLine;
  final bool suggest;
  final VoidCallback? onTap;
  final InputDecoration decoration;
  final TextStyle? style;

  /// Hide Flutter's own cut/copy/paste toolbar (the caller shows its own menu on right-click).
  final bool noToolbar;

  String? _suggestion() {
    if (!suggest || !focusNode.hasFocus) return null;
    final t = controller.text;
    final sel = controller.selection;
    if (t.isEmpty || !sel.isCollapsed || sel.baseOffset != t.length) return null;
    final s = app.suggestFor(t, excludeLine: excludeLine);
    return (s != null && s.length > t.length) ? s : null;
  }

  void _accept(String s) {
    controller.value = TextEditingValue(text: s, selection: TextSelection.collapsed(offset: s.length));
    onChanged(s);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final base = (style ?? Theme.of(context).textTheme.bodyLarge ?? const TextStyle()).copyWith(fontFamily: Theme.of(context).textTheme.bodyLarge?.fontFamily);
    return AnimatedBuilder(
      animation: Listenable.merge([controller, focusNode]),
      builder: (context, _) {
        final sug = _suggestion();
        return Stack(alignment: Alignment.centerLeft, children: [
          if (sug != null)
            Positioned.fill(
              child: IgnorePointer(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: controller.text, style: base.copyWith(color: Colors.transparent)),
                        TextSpan(text: sug.substring(controller.text.length), style: base.copyWith(color: cs.onSurface.withValues(alpha: 0.38))),
                      ]),
                      softWrap: true,
                    ),
                  ),
                ),
              ),
            ),
          Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: (node, e) {
              if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.tab) {
                final s = _suggestion();
                if (s != null) {
                  _accept(s);
                  return KeyEventResult.handled;
                }
              }
              return KeyEventResult.ignored;
            },
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              style: style,
              minLines: 1,
              maxLines: null, // grows with the text
              keyboardType: TextInputType.text,
              inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'[\r\n]'))],
              contextMenuBuilder: noToolbar ? (c, s) => const SizedBox.shrink() : (c, s) => AdaptiveTextSelectionToolbar.editableText(editableTextState: s),
              onTap: onTap,
              onChanged: onChanged,
              onTapOutside: (_) => focusNode.unfocus(),
              decoration: decoration,
            ),
          ),
          if (sug != null)
            Positioned(
              right: 8,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(6), border: Border.all(color: cs.outlineVariant)),
                  child: Text('Tab', style: Theme.of(context).textTheme.labelSmall),
                ),
              ),
            ),
        ]);
      },
    );
  }
}
