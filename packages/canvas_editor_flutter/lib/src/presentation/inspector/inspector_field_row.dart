// Path: packages/canvas_editor_flutter/lib/src/presentation/inspector/inspector_field_row.dart

import 'dart:async';

import 'package:canvas_core/canvas_core_runtime.dart' show ElementId;
import 'package:canvas_editor_flutter/src/editor_api.dart'
    show EditorController;
import 'package:canvas_editor_flutter/src/presentation/inspector/inspector_fields.dart';
import 'package:canvas_editor_flutter/src/presentation/inspector/inspector_ui.dart';
import 'package:material_ui/material_ui.dart';

class InspectorFieldRow<T> extends StatefulWidget {
  const InspectorFieldRow({
    super.key,
    required this.nodeId,
    required this.controller,
    required this.spec,
  });

  final ElementId nodeId;
  final EditorController controller;
  final InspectorFieldSpec<T> spec;

  @override
  State<InspectorFieldRow<T>> createState() => _InspectorFieldRowState<T>();
}

class _InspectorFieldRowState<T> extends State<InspectorFieldRow<T>> {
  Timer? _closeTimer;
  VoidCallback? _endSession;

  @override
  void didUpdateWidget(covariant InspectorFieldRow<T> oldWidget) {
    super.didUpdateWidget(oldWidget);

    final specChanged =
        oldWidget.spec.fieldKey != widget.spec.fieldKey ||
        oldWidget.spec.commitMode != widget.spec.commitMode ||
        oldWidget.spec.debounce != widget.spec.debounce;

    final identityChanged =
        oldWidget.nodeId != widget.nodeId ||
        oldWidget.controller != widget.controller;

    if (specChanged || identityChanged) {
      _closeEditSession(afterFrame: true);
    }
  }

  @override
  void dispose() {
    _closeEditSession(afterFrame: true);
    super.dispose();
  }

  void _openEditSession() {
    _endSession ??= widget.controller.beginEditSession();
  }

  void _closeEditSession({bool afterFrame = false}) {
    _closeTimer?.cancel();
    _closeTimer = null;

    final endSession = _endSession;
    if (endSession == null) return;
    _endSession = null;

    // Closing can rebuild the toolbar. During a rebuild or unmount, defer
    // only the captured session's callback.
    if (afterFrame) {
      WidgetsBinding.instance.addPostFrameCallback((_) => endSession());
    } else {
      endSession();
    }
  }

  @override
  Widget build(BuildContext context) {
    final spec = widget.spec;
    final state = widget.controller.getField<T>(widget.nodeId, spec.fieldKey);
    final disabledHint = state.disabledReason;
    final enabled = disabledHint == null;
    final grouped = spec.commitMode != CommitMode.immediate;
    final drag = spec.commitMode == CommitMode.dragTxn;

    if (!enabled) _closeEditSession(afterFrame: true);

    void onCommit(T next) {
      if (!enabled) return;
      if (grouped) _openEditSession();
      if (spec.commitMode == CommitMode.debounced) {
        _closeTimer?.cancel();
        _closeTimer = Timer(spec.debounce, _closeEditSession);
      }

      widget.controller.commitField<T>(widget.nodeId, spec.fieldKey, next);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        spec.control(
          context,
          enabled: enabled,
          value: state.value,
          commit: onCommit,
          begin: drag ? _openEditSession : null,
          end: drag ? _closeEditSession : null,
          flush: grouped ? _closeEditSession : null,
        ),

        if (disabledHint != null) ...[
          const SizedBox(height: 6),
          HintText(disabledHint),
        ],
      ],
    );
  }
}
