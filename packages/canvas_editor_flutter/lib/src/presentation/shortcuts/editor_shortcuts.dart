// Path: packages/canvas_editor_flutter/lib/src/presentation/shortcuts/editor_shortcuts.dart
import 'package:canvas_editor_flutter/src/presentation/actions/editor_actions.dart'
    show EditorActionContext;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart'
    show ShortcutActivator, SingleActivator, VoidCallback;

Map<ShortcutActivator, VoidCallback> buildEditorShortcutBindings(
  EditorActionContext actions,
) {
  final bindings = <ShortcutActivator, VoidCallback>{};

  void bind(LogicalKeyboardKey key, VoidCallback invoke, {bool shift = false}) {
    bindings[SingleActivator(key, meta: true, shift: shift)] = invoke;
    bindings[SingleActivator(key, control: true, shift: shift)] = invoke;
  }

  bind(LogicalKeyboardKey.keyZ, actions.undo);
  bind(LogicalKeyboardKey.keyZ, actions.redo, shift: true);
  bind(LogicalKeyboardKey.bracketRight, actions.bringForward);
  bind(LogicalKeyboardKey.bracketLeft, actions.sendBackward);
  bind(LogicalKeyboardKey.bracketRight, actions.bringToFront, shift: true);
  bind(LogicalKeyboardKey.bracketLeft, actions.sendToBack, shift: true);
  return bindings;
}
