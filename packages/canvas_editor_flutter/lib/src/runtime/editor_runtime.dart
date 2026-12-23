// Path: packages/canvas_editor_flutter/lib/src/runtime/editor_runtime.dart

//
// Shared editor document/render state.
//
// - Canvas editor is canonical-document agnostic.
// - Persistent structural scene mutations enter through EditorEdit.
// - Registered field mutations use runtime-owned canonical read/write paths.
// - Custom document behavior is injected through a canonical adapter.
// - Ephemeral transform updates remain runtime-owned for gesture batching.
import 'package:canvas_core/canvas_core_runtime.dart' as rt;
import 'package:canvas_editor_flutter/src/runtime/history/history.dart';
import 'package:canvas_editor_flutter/src/runtime/pipeline/render_pipeline_driver.dart';
import 'package:canvas_editor_flutter/src/editor_api.dart';
import 'package:canvas_editor_flutter/src/editor_field_codecs.dart';
import 'package:canvas_editor_flutter/src/editor_hosts.dart';
import 'package:flutter/foundation.dart';

final class EditorRuntime<TSourceDocument>
    implements EditorController, EditorDocumentHost<TSourceDocument> {
  EditorRuntime({
    required TSourceDocument initial,
    required this._adapter,
    required this.services,
    Object? initialContext,
    rt.ContentBoundsSpec? contentBounds,

    /// Optional scene transformation applied after adapter resolution and
    /// before scene evaluation.
    this.scenePreparer,

    Map<rt.CanvasFieldKey, FieldCodec> extraFieldCodecs =
        const <rt.CanvasFieldKey, FieldCodec>{},

    int maxHistory = 100,
  }) : _ctx = initialContext,
       _extraFieldCodecs = Map<rt.CanvasFieldKey, FieldCodec>.unmodifiable(
         extraFieldCodecs,
       ) {
    final normalizedInitial = _replaceBase(initial, _adapter.getBase(initial));
    _sourceListenable = ValueNotifier<TSourceDocument>(normalizedInitial);

    _history = History<TSourceDocument>(normalizedInitial, limit: maxHistory);

    _documentListenable = ValueNotifier<rt.CanvasSceneDocument>(
      _adapter.getBase(normalizedInitial),
    );

    _pipeline = RenderPipelineDriver<TSourceDocument>(
      initialSourceDocument: normalizedInitial,
      build: (canonical) {
        final resolvedScene = _adapter.resolve(canonical, _ctx);

        final preparedScene =
            scenePreparer?.call(resolvedScene, services) ?? resolvedScene;

        return rt.evaluateScene(
          preparedScene,
          services,
          contentBounds: contentBounds,
        );
      },
      onSourceDocumentApplied: (canonical) {
        _documentListenable.value = _adapter.getBase(canonical);

        if (!identical(_sourceListenable.value, canonical) &&
            _sourceListenable.value != canonical) {
          _sourceListenable.value = canonical;
        }
      },
    );
  }

  // --------------------------------------------------------------------------
  // Deps
  // --------------------------------------------------------------------------

  final rt.CoreServices services;
  final EditorDocumentAdapter<TSourceDocument> _adapter;

  final rt.ScenePreparer? scenePreparer;

  Object? _ctx;

  final Map<rt.CanvasFieldKey, FieldCodec> _extraFieldCodecs;

  bool _disposed = false;

  // --------------------------------------------------------------------------
  // Shared components
  // --------------------------------------------------------------------------

  late History<TSourceDocument> _history;
  _EditSession<TSourceDocument>? _session;
  late final RenderPipelineDriver<TSourceDocument> _pipeline;

  // Render output surface
  @override
  ValueListenable<rt.SceneEvaluation> get render => _pipeline.render;

  // Canonical/base scene surface
  late final ValueNotifier<rt.CanvasSceneDocument> _documentListenable;

  @override
  ValueListenable<rt.CanvasSceneDocument> get document => _documentListenable;

  late final ValueNotifier<TSourceDocument> _sourceListenable;

  @override
  ValueListenable<TSourceDocument> get source => _sourceListenable;

  @override
  TSourceDocument get sourceDocument => _sourceListenable.value;

  rt.CanvasSceneDocument get baseDocument =>
      _adapter.getBase(_sourceListenable.value);

  /// Latest canonical state, including in-flight ephemeral gesture updates.
  TSourceDocument get _presentSourceDocument {
    final session = _session;
    return session == null ? _history.present : session.document;
  }

  @override
  rt.CanvasSceneDocument resolveSceneForOutput() {
    return rt.pruneUnusedImageAssets(
      _adapter.resolve(_presentSourceDocument, _ctx),
    );
  }

  // --------------------------------------------------------------------------
  // Undo/redo surface
  // --------------------------------------------------------------------------

  final ValueNotifier<bool> _canUndoListenable = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _canRedoListenable = ValueNotifier<bool>(false);

  @override
  ValueListenable<bool> get canUndo => _canUndoListenable;

  @override
  ValueListenable<bool> get canRedo => _canRedoListenable;

  // --------------------------------------------------------------------------
  // Lifecycle
  // --------------------------------------------------------------------------

  void scheduleLayoutInvalidation() => _pipeline.scheduleLayoutInvalidation();

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;

    _session?.end();

    _pipeline.dispose();
    _canUndoListenable.dispose();
    _canRedoListenable.dispose();
    _documentListenable.dispose();
    _sourceListenable.dispose();
  }

  // --------------------------------------------------------------------------
  // Undo/redo
  // --------------------------------------------------------------------------

  void _syncHistoryCapabilities() {
    _canUndoListenable.value = _session == null && _history.canUndo;
    _canRedoListenable.value = _session == null && _history.canRedo;
  }

  @override
  void undo() {
    if (_session == null) _applyHistory(_history.undo());
  }

  @override
  void redo() {
    if (_session == null) _applyHistory(_history.redo());
  }

  // History is immutable. Keep the current stacks and published scene intact
  // if resolving, preparing or evaluating the candidate fails.
  void _applyHistory(History<TSourceDocument> next) {
    if (identical(next, _history)) return;
    final prepared = _pipeline.prepare(next.present);
    _history = next;
    _syncHistoryCapabilities();
    _pipeline.applySourceDocument(next.present, prepared: prepared);
  }

  @override
  VoidCallback beginEditSession() {
    final active = _session;
    if (active != null) return active.end;

    _pipeline.flushPending();
    late final _EditSession<TSourceDocument> session;
    session = _EditSession(_history.present, () {
      if (!identical(_session, session)) return;

      _session = null;
      // The session has already prepared each edit. Closing only records the
      // final value, preserving any frame scheduled by the last transform.
      if (session.document != _history.present) {
        _history = _history.withPresent(session.document);
      }
      _syncHistoryCapabilities();
    });
    _session = session;
    _syncHistoryCapabilities();
    return session.end;
  }

  void _commit(
    TSourceDocument Function(TSourceDocument) operation, {
    bool scheduleSnapshot = false,
  }) {
    final previous = _presentSourceDocument;
    final next = operation(previous);
    if (identical(next, previous) || next == previous) return;

    final session = _session;
    if (session == null) {
      _applyHistory(_history.withPresent(next));
      return;
    }

    final prepared = _pipeline.prepare(next);
    session.document = next;
    _pipeline.applySourceDocument(
      next,
      scheduleSnapshot: scheduleSnapshot,
      prepared: prepared,
    );
  }

  @override
  void applySourceEdit(
    TSourceDocument Function(TSourceDocument document) edit,
  ) {
    _commit((before) {
      final beforeBase = _adapter.getBase(before);
      final candidate = edit(before);
      final candidateBase = _adapter.getBase(candidate);

      final baseChanged =
          !identical(candidateBase, beforeBase) && candidateBase != beforeBase;

      if (baseChanged) {
        throw StateError('Source edits must preserve the base scene.');
      }

      return candidate;
    });
  }

  @override
  void setResolveContext(Object? context) {
    _ctx = context;
    _pipeline.scheduleLayoutInvalidation();
  }

  TSourceDocument _replaceBase(
    TSourceDocument document,
    rt.CanvasSceneDocument nextBase,
  ) {
    final normalizedBase = rt.pruneUnusedImageAssets(nextBase);
    final currentBase = _adapter.getBase(document);

    if (identical(normalizedBase, currentBase) ||
        normalizedBase == currentBase) {
      return document;
    }

    return _adapter.replaceBase(document, normalizedBase);
  }

  /// Applies a reusable base-scene edit to the canonical source document.
  ///
  /// This is the preferred path for generic scene-tree operations because it
  /// centralizes:
  /// - history commit
  /// - base-scene replacement
  /// - adapter cleanup/remap hooks
  /// - render invalidation
  @override
  rt.ElementId? applyEdit(EditorEdit edit) {
    rt.ElementId? primaryId;

    _commit((document) {
      final base = _adapter.getBase(document);
      final result = edit(base);

      primaryId = result.primaryId;

      final sceneUnchanged =
          identical(result.scene, base) || result.scene == base;

      if (sceneUnchanged &&
          result.deletedIds.isEmpty &&
          result.duplicatedIds.isEmpty) {
        return document;
      }

      var next = _replaceBase(document, result.scene);

      if (result.deletedIds.isNotEmpty) {
        next = _adapter.onDeleteSubtree(next, result.deletedIds);
      }

      if (result.duplicatedIds.isNotEmpty) {
        next = _adapter.onDuplicateSubtree(next, result.duplicatedIds);
      }

      return next;
    });

    return primaryId;
  }

  // ==========================================================================
  // TRANSFORMS (ephemeral updates write to base; commit writes to history)
  // ==========================================================================

  @override
  void updateTransform(rt.ElementId id, rt.Affine2D local) {
    if (_session == null) {
      throw StateError('Transforms require an active edit session.');
    }
    _commit((document) {
      final base = rt.SceneTreeOps.replaceNodeXf(
        _adapter.getBase(document),
        id,
        local,
      );
      return _replaceBase(document, base);
    }, scheduleSnapshot: true);
  }

  T _readEffectiveOrBase<T>({
    required rt.CanvasSceneDocument effectiveScene,
    required Object? effective,
    required rt.CanvasSceneDocument baseScene,
    required Object? base,
    required T Function(rt.CanvasSceneDocument scene, Object node) read,
    required T fallback,
  }) {
    if (effective != null) {
      try {
        return read(effectiveScene, effective);
      } catch (_) {}
    }

    if (base != null) {
      try {
        return read(baseScene, base);
      } catch (_) {}
    }

    return fallback;
  }

  String? _fieldEditDisabledReason(
    TSourceDocument document,
    rt.ElementId nodeId,
    rt.CanvasFieldKey fieldKey,
  ) {
    final reason = _adapter.fieldEditDisabledReason(document, nodeId, fieldKey);

    if (reason == null) return null;

    assert(
      reason.trim().isNotEmpty,
      'EditorDocumentAdapter.fieldEditDisabledReason must return null '
      'or a non-empty reason.',
    );

    // Treat an invalid empty reason as no denial in release builds rather than
    // disabling a field without a meaningful explanation.
    return reason.trim().isEmpty ? null : reason;
  }

  void _mutateField(
    rt.ElementId nodeId,
    rt.CanvasFieldKey fieldKey,
    Object? Function(Object? currentCanonicalValue) update,
  ) {
    final codec = FieldCatalog.of(fieldKey, extra: _extraFieldCodecs);

    _commit((document) {
      final base = _adapter.getBase(document);

      if (nodeId == kSceneFieldsId) {
        if (!codec.isSceneOnly) {
          return document;
        }

        final readCanonicalScene = codec.readCanonicalScene;

        if (readCanonicalScene == null) {
          throw StateError(
            'Editable scene FieldCodec for $fieldKey '
            'must define readCanonicalScene.',
          );
        }

        if (_fieldEditDisabledReason(document, nodeId, fieldKey) != null) {
          return document;
        }

        final currentCanonicalValue = readCanonicalScene(base);
        final requestedValue = update(currentCanonicalValue);

        final nextBase = codec.writeCanonical(base, nodeId, requestedValue);

        return _replaceBase(document, nextBase);
      }

      if (codec.isSceneOnly) {
        return document;
      }

      final canReadCanonicalNode = codec.canReadCanonicalNode;
      final readCanonicalNode = codec.readCanonicalNode;

      if (canReadCanonicalNode == null || readCanonicalNode == null) {
        throw StateError(
          'Editable node FieldCodec for $fieldKey must define '
          'canReadCanonicalNode and readCanonicalNode.',
        );
      }

      final node = rt.findById(base, nodeId);

      if (node == null) {
        return document;
      }

      if (!canReadCanonicalNode(base, node)) {
        return document;
      }

      if (_fieldEditDisabledReason(document, nodeId, fieldKey) != null) {
        return document;
      }

      final currentCanonicalValue = readCanonicalNode(base, node);
      final requestedValue = update(currentCanonicalValue);

      final nextBase = codec.writeCanonical(base, nodeId, requestedValue);

      return _replaceBase(document, nextBase);
    });
  }

  @override
  FieldState<T> getField<T>(rt.ElementId nodeId, rt.CanvasFieldKey fieldKey) {
    final codec = FieldCatalog.of(fieldKey, extra: _extraFieldCodecs);
    final sceneNow = render.value.scene;

    if (nodeId == kSceneFieldsId) {
      final reader = codec.readScene;

      if (reader == null) {
        return FieldState<T>(
          codec.fallback as T,
          disabledReason: 'Invalid scene field',
        );
      }

      final presentDocument = _presentSourceDocument;

      return FieldState<T>(
        reader(sceneNow) as T,
        disabledReason: _fieldEditDisabledReason(
          presentDocument,
          nodeId,
          fieldKey,
        ),
      );
    }

    if (codec.isSceneOnly) {
      return FieldState<T>(
        codec.fallback as T,
        disabledReason: 'Scene-only field',
      );
    }

    final readNode = codec.readNode;

    if (readNode == null) {
      return FieldState<T>(
        codec.fallback as T,
        disabledReason: 'Unreadable field',
      );
    }

    final presentDocument = _presentSourceDocument;
    final presentBase = _adapter.getBase(presentDocument);

    final effective = rt.findById(sceneNow, nodeId);
    final base = rt.findById(presentBase, nodeId);

    final value = _readEffectiveOrBase<Object?>(
      effectiveScene: sceneNow,
      effective: effective,
      baseScene: presentBase,
      base: base,
      fallback: codec.fallback,
      read: (scene, node) => readNode(scene, node as rt.Node),
    );

    if (base == null) {
      return FieldState<T>(
        value as T,
        disabledReason: 'Missing canonical node',
      );
    }

    return FieldState<T>(
      value as T,
      disabledReason: _fieldEditDisabledReason(
        presentDocument,
        nodeId,
        fieldKey,
      ),
    );
  }

  @override
  void commitField<T>(
    rt.ElementId nodeId,
    rt.CanvasFieldKey fieldKey,
    T value,
  ) {
    _mutateField(nodeId, fieldKey, (_) => value);
  }

  @override
  void updateField<T>(
    rt.ElementId nodeId,
    rt.CanvasFieldKey fieldKey,
    T Function(T currentCanonicalValue) update,
  ) {
    _mutateField(nodeId, fieldKey, (currentCanonicalValue) {
      return update(currentCanonicalValue as T);
    });
  }
}

final class _EditSession<T> {
  _EditSession(this.document, this.end);

  T document;
  final VoidCallback end;
}
