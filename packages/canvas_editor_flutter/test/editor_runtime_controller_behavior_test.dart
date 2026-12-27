// Path: packages/canvas_editor_flutter/test/editor_runtime_controller_behavior_test.dart
import 'package:canvas_editor_flutter/src/interaction/transform_gesture.dart';

import 'package:canvas_core/canvas_core_runtime.dart' as rt;
import 'package:canvas_editor_flutter/src/editor_api.dart';
import 'package:canvas_editor_flutter/src/editor_field_codecs.dart';
import 'package:canvas_editor_flutter/src/editor_edits.dart';
import 'package:canvas_editor_flutter/src/runtime/editor_runtime.dart';
import 'package:flutter_test/flutter_test.dart';

const _testImageSize = rt.Size2D(200, 160);

final class _FakeTextMeasurer implements rt.TextMeasurer {
  @override
  rt.Size2D measure({
    required String text,
    required String fontFamily,
    required int fontWeight,
    required double fontSize,
    required double letterSpacing,
  }) {
    return rt.Size2D(text.length * fontSize * 0.6, fontSize);
  }
}

const _baseTextNode = rt.TextNode(
  id: 't1',
  text: 'Original title',
  fontFamily: 'Inter',
  fontWeight: 400,
  fontSize: 24,
  letterSpacing: 0.0,
  appearance: rt.CanvasAppearance(foreground: rt.CanvasFill.solid(0xFF111111)),
);

rt.CanvasSceneDocument _sceneWithText(String text) {
  return rt.CanvasSceneDocument(
    artboardSize: const rt.Size2D(300, 200),
    backgroundFill: const rt.CanvasFill.none(),
    backgroundOpacity: 1.0,
    children: <rt.Node>[
      _baseTextNode.copyWith(xf: rt.Affine2D.translation(20, 20), text: text),
    ],
  );
}

double _letterSpacingOf(rt.CanvasSceneDocument scene) {
  final node = rt.findById(scene, 't1');
  return (node as rt.TextNode).letterSpacing;
}

String _textOf(rt.CanvasSceneDocument scene) {
  final node = rt.findById(scene, 't1');
  return (node as rt.TextNode).text;
}

rt.CanvasSceneDocument _emptyScene() {
  return rt.CanvasSceneDocument(
    artboardSize: const rt.Size2D(300, 200),
    backgroundFill: const rt.CanvasFill.none(),
    backgroundOpacity: 1.0,
    children: const <rt.Node>[],
  );
}

rt.CanvasSceneDocument _sceneWithIcon(String iconRef) {
  return rt.CanvasSceneDocument(
    artboardSize: const rt.Size2D(300, 200),
    backgroundFill: const rt.CanvasFill.none(),
    backgroundOpacity: 1.0,
    children: <rt.Node>[rt.Node.icon(id: 'i1', iconRef: iconRef)],
  );
}

rt.CanvasSceneDocument _sceneWithImage({
  rt.Size2D size = const rt.Size2D(200, 200),
}) {
  return rt.CanvasSceneDocument(
    artboardSize: const rt.Size2D(300, 200),
    backgroundFill: const rt.CanvasFill.none(),
    backgroundOpacity: 1.0,
    children: <rt.Node>[rt.Node.image(id: 'img1', size: size)],
  );
}

const _originalImageAssetId = 'asset-original';

rt.CanvasSceneDocument _sceneWithBoundImage(String sourceRef) {
  return rt.CanvasSceneDocument(
    artboardSize: const rt.Size2D(300, 200),
    backgroundFill: const rt.CanvasFill.none(),
    backgroundOpacity: 1.0,
    assets: <rt.CanvasAssetId, rt.CanvasImageAsset>{
      _originalImageAssetId: rt.CanvasImageAsset(
        intrinsicSize: _testImageSize,
        sourceRef: sourceRef,
      ),
    },
    children: const <rt.Node>[
      rt.Node.image(
        id: 'img1',
        assetId: _originalImageAssetId,
        size: rt.Size2D(200, 200),
      ),
    ],
  );
}

String _imageSourceOf(rt.CanvasSceneDocument scene) {
  final image = rt.findById(scene, 'img1') as rt.ImageNode;
  final assetId = image.assetId;

  return assetId == null ? '' : scene.assets[assetId]?.sourceRef ?? '';
}

String _iconRefOf(rt.CanvasSceneDocument scene) {
  final node = rt.findById(scene, 'i1');
  return (node as rt.IconNode).iconRef;
}

rt.Size2D _imageSizeOf(rt.CanvasSceneDocument scene) {
  final node = rt.findById(scene, 'img1');
  return (node as rt.ImageNode).size;
}

EditorRuntime<rt.CanvasSceneDocument> _buildSceneRuntime(
  rt.CanvasSceneDocument initial, {
  EditorDocumentAdapter<rt.CanvasSceneDocument> adapter =
      const CanvasSceneDocumentAdapter(),
  Map<rt.CanvasFieldKey, FieldCodec> extraFieldCodecs =
      const <rt.CanvasFieldKey, FieldCodec>{},
}) {
  return EditorRuntime<rt.CanvasSceneDocument>(
    initial: initial,
    adapter: adapter,
    services: rt.CoreServices(textMeasurer: _FakeTextMeasurer()),
    extraFieldCodecs: extraFieldCodecs,
  );
}

final class _MetadataDocument {
  const _MetadataDocument({required this.base, required this.metadata});

  final rt.CanvasSceneDocument base;
  final String metadata;

  _MetadataDocument copyWith({rt.CanvasSceneDocument? base, String? metadata}) {
    return _MetadataDocument(
      base: base ?? this.base,
      metadata: metadata ?? this.metadata,
    );
  }
}

final class _MetadataDocumentAdapter
    extends EditorDocumentAdapter<_MetadataDocument> {
  const _MetadataDocumentAdapter();

  @override
  rt.CanvasSceneDocument getBase(_MetadataDocument document) {
    return document.base;
  }

  @override
  _MetadataDocument replaceBase(
    _MetadataDocument document,
    rt.CanvasSceneDocument base,
  ) {
    return document.copyWith(base: base);
  }

  @override
  rt.ResolvedScene resolve(_MetadataDocument document, Object? context) {
    return rt.ResolvedScene(document.base);
  }
}

EditorRuntime<_MetadataDocument> _buildMetadataRuntime(
  _MetadataDocument initial,
) {
  return EditorRuntime<_MetadataDocument>(
    initial: initial,
    adapter: const _MetadataDocumentAdapter(),
    services: rt.CoreServices(textMeasurer: _FakeTextMeasurer()),
  );
}

final class _ResolvedTextAdapter
    extends EditorDocumentAdapter<rt.CanvasSceneDocument> {
  const _ResolvedTextAdapter();

  @override
  rt.CanvasSceneDocument getBase(rt.CanvasSceneDocument document) {
    return document;
  }

  @override
  rt.CanvasSceneDocument replaceBase(
    rt.CanvasSceneDocument document,
    rt.CanvasSceneDocument base,
  ) {
    return base;
  }

  @override
  rt.ResolvedScene resolve(
    rt.CanvasSceneDocument document,
    Object? context,
  ) {
    final node = rt.findById(document, 't1');
    if (node is! rt.TextNode) return rt.ResolvedScene(document);

    final resolved = rt.replaceById(
      document,
      't1',
      node.copyWith(text: 'Resolved title'),
    );
    return rt.ResolvedScene(resolved);
  }
}

final class _OmitNodesFromRenderAdapter
    extends EditorDocumentAdapter<rt.CanvasSceneDocument> {
  const _OmitNodesFromRenderAdapter();

  @override
  rt.CanvasSceneDocument getBase(rt.CanvasSceneDocument document) {
    return document;
  }

  @override
  rt.CanvasSceneDocument replaceBase(
    rt.CanvasSceneDocument document,
    rt.CanvasSceneDocument base,
  ) {
    return base;
  }

  @override
  rt.ResolvedScene resolve(
    rt.CanvasSceneDocument document,
    Object? context,
  ) {
    return rt.ResolvedScene(document.copyWith(children: const <rt.Node>[]));
  }
}

final class _DerivedNodeAdapter
    extends EditorDocumentAdapter<rt.CanvasSceneDocument> {
  const _DerivedNodeAdapter();

  @override
  rt.CanvasSceneDocument getBase(rt.CanvasSceneDocument document) {
    return document;
  }

  @override
  rt.CanvasSceneDocument replaceBase(
    rt.CanvasSceneDocument document,
    rt.CanvasSceneDocument base,
  ) {
    return base;
  }

  @override
  rt.ResolvedScene resolve(
    rt.CanvasSceneDocument document,
    Object? context,
  ) {
    final resolved = document.copyWith(
      children: <rt.Node>[
        _baseTextNode.copyWith(id: 'derived', text: 'Derived title'),
      ],
    );
    return rt.ResolvedScene(resolved);
  }
}

void main() {
  test(
    'source-only edit publishes source and render without publishing document',
    () {
      final initialDocument = _MetadataDocument(
        base: _sceneWithText('Original title'),
        metadata: 'before',
      );

      final runtime = _buildMetadataRuntime(initialDocument);
      addTearDown(runtime.dispose);

      final initialBase = initialDocument.base;

      var sourceNotifications = 0;
      var documentNotifications = 0;
      var renderNotifications = 0;

      runtime.source.addListener(() {
        sourceNotifications += 1;
      });

      runtime.document.addListener(() {
        documentNotifications += 1;
      });

      runtime.render.addListener(() {
        renderNotifications += 1;
      });

      runtime.applySourceEdit(
        (document) => document.copyWith(metadata: 'after'),
      );

      expect(runtime.sourceDocument.metadata, 'after');
      expect(runtime.sourceDocument.base, same(initialBase));
      expect(runtime.source.value.metadata, 'after');

      expect(sourceNotifications, 1);
      expect(documentNotifications, 0);
      expect(renderNotifications, 1);

      expect(runtime.canUndo.value, isTrue);

      runtime.undo();

      expect(runtime.sourceDocument.metadata, 'before');
      expect(runtime.sourceDocument.base, same(initialBase));
      expect(documentNotifications, 0);

      runtime.redo();

      expect(runtime.sourceDocument.metadata, 'after');
      expect(runtime.sourceDocument.base, same(initialBase));
      expect(documentNotifications, 0);
    },
  );

  test('source edit cannot change the canonical base scene', () {
    final initialDocument = _MetadataDocument(
      base: _sceneWithText('Original title'),
      metadata: 'before',
    );

    final runtime = _buildMetadataRuntime(initialDocument);
    addTearDown(runtime.dispose);

    final initialRender = runtime.render.value;

    var sourceNotifications = 0;
    var documentNotifications = 0;
    var renderNotifications = 0;

    runtime.source.addListener(() {
      sourceNotifications += 1;
    });

    runtime.document.addListener(() {
      documentNotifications += 1;
    });

    runtime.render.addListener(() {
      renderNotifications += 1;
    });

    expect(
      () => runtime.applySourceEdit(
        (document) => document.copyWith(
          base: _sceneWithText('Illegal replacement'),
          metadata: 'after',
        ),
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'Source edits must preserve the base scene.',
        ),
      ),
    );

    expect(runtime.sourceDocument, same(initialDocument));
    expect(runtime.source.value, same(initialDocument));
    expect(runtime.render.value, same(initialRender));

    expect(sourceNotifications, 0);
    expect(documentNotifications, 0);
    expect(renderNotifications, 0);

    expect(runtime.canUndo.value, isFalse);
    expect(runtime.canRedo.value, isFalse);
  });

  test('value-equal scene edit is a complete no-op', () {
    final initialDocument = _MetadataDocument(
      base: _sceneWithText('Original title'),
      metadata: 'unchanged',
    );

    final runtime = _buildMetadataRuntime(initialDocument);
    addTearDown(runtime.dispose);

    final initialRender = runtime.render.value;

    var sourceNotifications = 0;
    var documentNotifications = 0;
    var renderNotifications = 0;

    runtime.source.addListener(() {
      sourceNotifications += 1;
    });

    runtime.document.addListener(() {
      documentNotifications += 1;
    });

    runtime.render.addListener(() {
      renderNotifications += 1;
    });

    runtime.applyEdit((scene) => EditorEditResult(scene: scene.copyWith()));

    expect(runtime.sourceDocument, same(initialDocument));
    expect(runtime.source.value, same(initialDocument));
    expect(runtime.render.value, same(initialRender));

    expect(sourceNotifications, 0);
    expect(documentNotifications, 0);
    expect(renderNotifications, 0);

    expect(runtime.canUndo.value, isFalse);
  });

  test('unchanged field commit does not publish render', () {
    final runtime = _buildSceneRuntime(_sceneWithText('Original title'));
    addTearDown(runtime.dispose);

    final initialRender = runtime.render.value;
    var renderNotifications = 0;

    runtime.render.addListener(() {
      renderNotifications += 1;
    });

    runtime.commitField<String>(
      't1',
      rt.CanvasFields.textContent,
      'Original title',
    );

    expect(runtime.render.value, same(initialRender));
    expect(renderNotifications, 0);
    expect(runtime.canUndo.value, isFalse);
  });

  testWidgets(
    'ephemeral gesture updates publish source only after scheduled snapshot',
    (tester) async {
      final runtime = _buildSceneRuntime(_sceneWithText('Original title'));
      addTearDown(runtime.dispose);

      final initialSource = runtime.sourceDocument;
      final initialRender = runtime.render.value;
      var sourceNotifications = 0;

      runtime.source.addListener(() {
        sourceNotifications += 1;
      });

      final endSession = runtime.beginEditSession();

      runtime.updateTransform(
        't1',
        rt.Affine2D.translation(10, 0) *
            rt.findById(runtime.document.value, 't1')!.xf,
      );

      expect(runtime.sourceDocument, same(initialSource));
      expect(runtime.source.value, same(initialSource));
      expect(sourceNotifications, 0);
      expect(runtime.render.value, same(initialRender));

      await tester.pump();

      final movedNode =
          rt.findById(runtime.sourceDocument, 't1') as rt.TextNode;

      expect(movedNode.xf.transformPoint(rt.Vec2.zero), const rt.Vec2(30, 20));
      expect(sourceNotifications, 1);
      expect(identical(runtime.render.value, initialRender), isFalse);

      endSession();

      expect(runtime.canUndo.value, isTrue);

      runtime.undo();
      await tester.pump();

      final restoredNode =
          rt.findById(runtime.sourceDocument, 't1') as rt.TextNode;

      expect(
        restoredNode.xf.transformPoint(rt.Vec2.zero),
        const rt.Vec2(20, 20),
      );
      expect(runtime.canRedo.value, isTrue);
    },
  );

  testWidgets('zero drag does not schedule publication', (tester) async {
    final runtime = _buildSceneRuntime(_sceneWithText('Original title'));
    addTearDown(runtime.dispose);

    final initialRender = runtime.render.value;

    var renderNotifications = 0;
    var sourceNotifications = 0;
    var documentNotifications = 0;

    runtime.render.addListener(() {
      renderNotifications += 1;
    });

    runtime.source.addListener(() {
      sourceNotifications += 1;
    });

    runtime.document.addListener(() {
      documentNotifications += 1;
    });

    final endSession = runtime.beginEditSession();

    runtime.updateTransform(
      't1',
      rt.Affine2D.translation(0, 0) *
          rt.findById(runtime.document.value, 't1')!.xf,
    );
    await tester.pump();

    endSession();

    expect(runtime.render.value, same(initialRender));
    expect(renderNotifications, 0);
    expect(sourceNotifications, 0);
    expect(documentNotifications, 0);
    expect(runtime.canUndo.value, isFalse);
  });

  for (final undo in [true, false]) {
    final command = undo ? 'undo' : 'redo';
    test('failed $command preserves the document and can be retried', () {
      var reject = false;
      var preparations = 0;
      final runtime = EditorRuntime<rt.CanvasSceneDocument>(
        initial: _sceneWithText('Before'),
        adapter: CanvasSceneDocumentAdapter(
          preparer: (scene, _) {
            preparations++;
            if (reject) throw StateError('Preparation failed');
            return scene;
          },
        ),
        services: rt.CoreServices(textMeasurer: _FakeTextMeasurer()),
      );
      addTearDown(runtime.dispose);
      runtime.commitField<String>('t1', rt.CanvasFields.textContent, 'After');
      if (!undo) runtime.undo();

      final move = undo ? runtime.undo : runtime.redo;
      final source = runtime.sourceDocument;
      final render = runtime.render.value;
      reject = true;
      expect(move, throwsStateError);
      expect(runtime.sourceDocument, same(source));
      expect(runtime.document.value, same(source));
      expect(runtime.render.value, same(render));
      expect(runtime.resolveSceneForOutput().scene, source);
      expect(runtime.canUndo.value, undo);
      expect(runtime.canRedo.value, !undo);

      reject = false;
      preparations = 0;
      move();
      expect(preparations, 1);
      expect(_textOf(runtime.sourceDocument), undo ? 'Before' : 'After');
      expect(runtime.render.value.scene, runtime.sourceDocument);
      expect(runtime.canUndo.value, !undo);
      expect(runtime.canRedo.value, undo);
    });
  }

  testWidgets('history commands leave a pending gesture intact', (
    tester,
  ) async {
    final runtime = _buildSceneRuntime(_sceneWithText('First'));
    addTearDown(runtime.dispose);
    runtime.commitField<String>('t1', rt.CanvasFields.textContent, 'Second');
    runtime.commitField<String>('t1', rt.CanvasFields.textContent, 'Third');
    runtime.undo();
    final before = runtime.sourceDocument;
    expect(runtime.canUndo.value, isTrue);
    expect(runtime.canRedo.value, isTrue);

    final end = runtime.beginEditSession();
    final moved = rt.Affine2D.translation(50, 25);
    runtime.updateTransform('t1', moved);
    expect(runtime.canUndo.value, isFalse);
    expect(runtime.canRedo.value, isFalse);
    runtime.undo();
    runtime.redo();
    expect(runtime.sourceDocument, same(before));
    end();
    await tester.pump();

    expect(runtime.document.value.children.single.xf, moved);
    expect(_textOf(runtime.sourceDocument), 'Second');
    expect(runtime.canRedo.value, isFalse);
    runtime.undo();
    expect(runtime.sourceDocument, before);
    runtime.undo();
    expect(_textOf(runtime.sourceDocument), 'First');
  });

  test('a transform outside an edit session leaves no untracked edit', () {
    final initial = _sceneWithText('First');
    final runtime = _buildSceneRuntime(initial);
    addTearDown(runtime.dispose);
    expect(
      () => runtime.updateTransform('t1', rt.Affine2D.translation(5, 5)),
      throwsStateError,
    );
    expect(runtime.resolveSceneForOutput().scene, initial);
    expect(runtime.canUndo.value, isFalse);
  });

  test('dispose closes an owned edit session and is idempotent', () {
    final runtime = _buildSceneRuntime(_sceneWithText('Original title'));

    var observedCanUndo = false;

    runtime.canUndo.addListener(() {
      observedCanUndo = runtime.canUndo.value;
    });

    final endSession = runtime.beginEditSession();

    runtime.commitField<String>(
      't1',
      rt.CanvasFields.textContent,
      'Updated title',
    );

    expect(_textOf(runtime.sourceDocument), 'Updated title');
    expect(runtime.canUndo.value, isFalse);

    runtime.dispose();

    expect(
      observedCanUndo,
      isTrue,
      reason: 'Disposal should close and commit the owned transaction.',
    );

    expect(endSession, returnsNormally);
    expect(() => runtime.dispose(), returnsNormally);
  });

  test('edit session coalesces changes into one undo entry', () {
    final runtime = _buildSceneRuntime(_sceneWithText('Original title'));
    addTearDown(runtime.dispose);

    final endSession = runtime.beginEditSession();
    final repeatedEndSession = runtime.beginEditSession();

    expect(repeatedEndSession, same(endSession));

    runtime.commitField<String>(
      't1',
      rt.CanvasFields.textContent,
      'First value',
    );

    runtime.commitField<String>(
      't1',
      rt.CanvasFields.textContent,
      'Final value',
    );

    expect(
      runtime.canUndo.value,
      isFalse,
      reason: 'The active edit session should not publish history yet.',
    );

    expect(_textOf(runtime.sourceDocument), 'Final value');

    endSession();

    expect(runtime.canUndo.value, isTrue);
    expect(_textOf(runtime.sourceDocument), 'Final value');

    runtime.undo();

    expect(_textOf(runtime.sourceDocument), 'Original title');
    expect(runtime.canRedo.value, isTrue);
  });

  test('functional field updates use the latest transaction-present canonical value', () {
    final runtime = _buildSceneRuntime(_sceneWithText('Original title'));
    addTearDown(runtime.dispose);

    final observed = <String>[];
    final endSession = runtime.beginEditSession();

    runtime.updateField<String>('t1', rt.CanvasFields.textContent, (current) {
      observed.add(current);
      return '$current / first';
    });

    runtime.updateField<String>('t1', rt.CanvasFields.textContent, (current) {
      observed.add(current);
      return '$current / second';
    });

    expect(observed, <String>['Original title', 'Original title / first']);

    expect(_textOf(runtime.sourceDocument), 'Original title / first / second');

    expect(runtime.canUndo.value, isFalse);

    endSession();

    expect(runtime.canUndo.value, isTrue);

    runtime.undo();

    expect(_textOf(runtime.sourceDocument), 'Original title');
    expect(runtime.canUndo.value, isFalse);
    expect(runtime.canRedo.value, isTrue);
  });

  test('letter spacing edit session creates one undo entry', () {
    final runtime = _buildSceneRuntime(_sceneWithText('Original title'));
    addTearDown(runtime.dispose);

    final endSession = runtime.beginEditSession();

    runtime.commitField<double>('t1', rt.CanvasFields.textLetterSpacing, 0.25);
    runtime.commitField<double>('t1', rt.CanvasFields.textLetterSpacing, 0.75);
    runtime.commitField<double>('t1', rt.CanvasFields.textLetterSpacing, 1.25);

    expect(_letterSpacingOf(runtime.sourceDocument), 1.25);

    expect(
      runtime.canUndo.value,
      isFalse,
      reason: 'The active slider transaction should not publish history yet.',
    );

    endSession();

    expect(runtime.canUndo.value, isTrue);
    expect(_letterSpacingOf(runtime.sourceDocument), 1.25);

    runtime.undo();

    expect(
      _letterSpacingOf(runtime.sourceDocument),
      0.0,
      reason: 'One undo should revert the complete slider transaction.',
    );
    expect(runtime.canUndo.value, isFalse);
    expect(runtime.canRedo.value, isTrue);

    runtime.redo();

    expect(_letterSpacingOf(runtime.sourceDocument), 1.25);
  });

  test('fractional letter spacing survives commit undo and redo', () {
    final runtime = _buildSceneRuntime(_sceneWithText('Original title'));
    addTearDown(runtime.dispose);

    expect(_letterSpacingOf(runtime.sourceDocument), 0.0);

    runtime.commitField<double>('t1', rt.CanvasFields.textLetterSpacing, 1.25);

    expect(_letterSpacingOf(runtime.sourceDocument), 1.25);
    expect(runtime.canUndo.value, isTrue);

    runtime.undo();

    expect(_letterSpacingOf(runtime.sourceDocument), 0.0);
    expect(runtime.canRedo.value, isTrue);

    runtime.redo();

    expect(_letterSpacingOf(runtime.sourceDocument), 1.25);
  });

  test('unchanged fractional letter spacing commit is a no-op', () {
    final initial = _sceneWithText('Original title');
    final textNode = rt.findById(initial, 't1') as rt.TextNode;

    final scene = rt.replaceById(
      initial,
      't1',
      textNode.copyWith(letterSpacing: 1.25),
    );

    final runtime = _buildSceneRuntime(scene);
    addTearDown(runtime.dispose);

    final initialRender = runtime.render.value;
    var renderNotifications = 0;

    runtime.render.addListener(() {
      renderNotifications += 1;
    });

    runtime.commitField<double>('t1', rt.CanvasFields.textLetterSpacing, 1.25);

    expect(_letterSpacingOf(runtime.sourceDocument), 1.25);
    expect(runtime.render.value, same(initialRender));
    expect(renderNotifications, 0);
    expect(runtime.canUndo.value, isFalse);
  });

  test('edit-session close callback is idempotent', () {
    final runtime = _buildSceneRuntime(_sceneWithText('Original title'));
    addTearDown(runtime.dispose);

    final endSession = runtime.beginEditSession();

    runtime.commitField<String>(
      't1',
      rt.CanvasFields.textContent,
      'Updated title',
    );

    expect(runtime.canUndo.value, isFalse);

    endSession();

    expect(runtime.canUndo.value, isTrue);
    expect(_textOf(runtime.sourceDocument), 'Updated title');
    expect(endSession, returnsNormally);
    expect(runtime.canUndo.value, isTrue);

    runtime.undo();

    expect(_textOf(runtime.sourceDocument), 'Original title');
    expect(runtime.canUndo.value, isFalse);
    expect(runtime.canRedo.value, isTrue);
  });

  test('stale close callback cannot close a newer edit session', () {
    final runtime = _buildSceneRuntime(_sceneWithText('Original title'));
    addTearDown(runtime.dispose);

    final closeFirst = runtime.beginEditSession();

    runtime.commitField<String>(
      't1',
      rt.CanvasFields.textContent,
      'First value',
    );

    expect(runtime.canUndo.value, isFalse);

    closeFirst();

    expect(runtime.canUndo.value, isTrue);
    expect(_textOf(runtime.sourceDocument), 'First value');

    final closeSecond = runtime.beginEditSession();

    runtime.commitField<String>(
      't1',
      rt.CanvasFields.textContent,
      'Second value',
    );

    closeFirst();

    runtime.commitField<String>(
      't1',
      rt.CanvasFields.textContent,
      'Final value',
    );

    expect(_textOf(runtime.sourceDocument), 'Final value');

    closeSecond();

    runtime.undo();

    expect(
      _textOf(runtime.sourceDocument),
      'First value',
      reason: 'Both newer edits must be coalesced into the second session.',
    );

    runtime.undo();

    expect(_textOf(runtime.sourceDocument), 'Original title');
    expect(runtime.canUndo.value, isFalse);
    expect(runtime.canRedo.value, isTrue);
  });

  test(
    'extension codec separates presentation reads from canonical updates',
    () {
      const originalText = 'Canonical title';
      const presentationValue = 'Presentation title';

      var presentationReadCalls = 0;
      var canonicalReadCalls = 0;
      var writerCalls = 0;

      rt.ElementId? writtenNodeId;
      Object? writtenValue;

      final overrideCodec = FieldCodec(
        fallback: 'Custom codec fallback',
        readNode: (_, node) {
          presentationReadCalls += 1;
          expect(node, isA<rt.TextNode>());
          return presentationValue;
        },
        canReadCanonicalNode: (_, node) => node is rt.TextNode,
        readCanonicalNode: (_, node) {
          canonicalReadCalls += 1;
          return (node as rt.TextNode).text;
        },
        writeCanonical: (base, nodeId, value) {
          writerCalls += 1;
          writtenNodeId = nodeId;
          writtenValue = value;

          final node = rt.findById(base, nodeId);
          if (node is! rt.TextNode) return base;

          final text = value as String;

          if (node.text == text) {
            return base;
          }

          return rt.replaceById(base, nodeId, node.copyWith(text: text));
        },
      );

      final runtime = _buildSceneRuntime(
        _sceneWithText(originalText),
        extraFieldCodecs: <rt.CanvasFieldKey, FieldCodec>{
          rt.CanvasFields.textContent: overrideCodec,
        },
      );
      addTearDown(runtime.dispose);

      final field = runtime.getField<String>('t1', rt.CanvasFields.textContent);

      expect(field.value, presentationValue);
      expect(field.disabledReason, isNull);
      expect(presentationReadCalls, 1);

      String? updaterInput;

      runtime.updateField<String>('t1', rt.CanvasFields.textContent, (current) {
        updaterInput = current;
        return '$current / updated';
      });

      expect(updaterInput, originalText);
      expect(canonicalReadCalls, 1);
      expect(writerCalls, 1);
      expect(writtenNodeId, 't1');
      expect(writtenValue, '$originalText / updated');

      expect(_textOf(runtime.sourceDocument), '$originalText / updated');
    },
  );

  test(
    'getField reads resolved state while updateField reads canonical state',
    () {
      final runtime = _buildSceneRuntime(
        _sceneWithText('Base title'),
        adapter: const _ResolvedTextAdapter(),
      );
      addTearDown(runtime.dispose);

      final field = runtime.getField<String>('t1', rt.CanvasFields.textContent);

      expect(field.value, 'Resolved title');
      expect(field.disabledReason, isNull);

      String? updaterInput;

      runtime.updateField<String>('t1', rt.CanvasFields.textContent, (current) {
        updaterInput = current;
        return '$current / saved';
      });

      expect(
        updaterInput,
        'Base title',
        reason: 'Functional updates must start from canonical state.',
      );

      expect(_textOf(runtime.sourceDocument), 'Base title / saved');

      var missingUpdaterCalled = false;

      runtime.updateField<String>('missing', rt.CanvasFields.textContent, (
        current,
      ) {
        missingUpdaterCalled = true;
        return 'Ignored';
      });

      expect(missingUpdaterCalled, isFalse);
      expect(_textOf(runtime.sourceDocument), 'Base title / saved');
    },
  );

  test('wrong-kind field target does not call updater or writer', () {
    var updaterCalls = 0;
    var writerCalls = 0;

    final codec = FieldCodec(
      fallback: '',
      readNode: (_, node) => (node as rt.TextNode).text,
      canReadCanonicalNode: (_, node) => node is rt.TextNode,
      readCanonicalNode: (_, node) => (node as rt.TextNode).text,
      writeCanonical: (base, nodeId, value) {
        writerCalls += 1;
        return base;
      },
    );

    final runtime = _buildSceneRuntime(
      _sceneWithImage(),
      extraFieldCodecs: <rt.CanvasFieldKey, FieldCodec>{
        rt.CanvasFields.textContent: codec,
      },
    );
    addTearDown(runtime.dispose);

    runtime.updateField<String>('img1', rt.CanvasFields.textContent, (current) {
      updaterCalls += 1;
      return 'Should not run';
    });

    expect(updaterCalls, 0);
    expect(writerCalls, 0);
    expect(runtime.canUndo.value, isFalse);
  });

  test('missing canonical reader is a codec configuration error', () {
    final codec = FieldCodec(
      fallback: '',
      readNode: (_, node) => (node as rt.TextNode).text,
      writeCanonical: (base, nodeId, value) => base,
    );

    final runtime = _buildSceneRuntime(
      _emptyScene(),
      extraFieldCodecs: <rt.CanvasFieldKey, FieldCodec>{
        rt.CanvasFields.textContent: codec,
      },
    );
    addTearDown(runtime.dispose);

    expect(
      () => runtime.commitField<String>(
        'missing',
        rt.CanvasFields.textContent,
        'Ignored',
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('must define canReadCanonicalNode and readCanonicalNode'),
        ),
      ),
    );

    expect(runtime.canUndo.value, isFalse);
  });

  test('scene field supports canonical functional updates and undo', () {
    final runtime = _buildSceneRuntime(_sceneWithText('Original title'));
    addTearDown(runtime.dispose);

    double? updaterInput;

    runtime.updateField<double>(
      kSceneFieldsId,
      rt.CanvasFields.sceneBackgroundOpacity,
      (current) {
        updaterInput = current;
        return current * 0.5;
      },
    );

    expect(updaterInput, 1.0);
    expect(runtime.sourceDocument.backgroundOpacity, 0.5);
    expect(runtime.canUndo.value, isTrue);

    runtime.undo();

    expect(runtime.sourceDocument.backgroundOpacity, 1.0);

    runtime.redo();

    expect(runtime.sourceDocument.backgroundOpacity, 0.5);
  });

  test('icon reference is read, committed, undone, and redone as a field', () {
    final runtime = _buildSceneRuntime(_sceneWithIcon('heart'));
    addTearDown(runtime.dispose);

    final field = runtime.getField<String>('i1', rt.CanvasFields.iconRef);

    expect(field.value, 'heart');
    expect(field.disabledReason, isNull);

    runtime.commitField<String>('i1', rt.CanvasFields.iconRef, 'star');

    expect(_iconRefOf(runtime.sourceDocument), 'star');
    expect(runtime.canUndo.value, isTrue);

    runtime.undo();

    expect(_iconRefOf(runtime.sourceDocument), 'heart');
    expect(runtime.canRedo.value, isTrue);

    runtime.redo();

    expect(_iconRefOf(runtime.sourceDocument), 'star');
  });

  test(
    'image source edits commit dimensions even when the source is unchanged',
    () {
      final runtime = _buildSceneRuntime(
        _sceneWithBoundImage('media:original'),
      );
      addTearDown(runtime.dispose);
      runtime.commitField<rt.CanvasImageAsset?>(
        'img1',
        rt.CanvasFields.imageSource,
        const rt.CanvasImageAsset(
          sourceRef: 'media:original',
          intrinsicSize: rt.Size2D(800, 400),
        ),
      );
      final image = rt.findById(runtime.sourceDocument, 'img1') as rt.ImageNode;
      expect(
        runtime.sourceDocument.assets[image.assetId]!.intrinsicSize,
        const rt.Size2D(800, 400),
      );
      runtime.undo();
      final restored =
          rt.findById(runtime.sourceDocument, 'img1') as rt.ImageNode;
      expect(
        runtime.sourceDocument.assets[restored.assetId]!.intrinsicSize,
        _testImageSize,
      );
    },
  );

  test(
    'image source edits prune unused assets and preserve undo snapshots',
    () {
      final runtime = _buildSceneRuntime(
        _sceneWithBoundImage('media:original'),
      );
      addTearDown(runtime.dispose);

      expect(_imageSourceOf(runtime.sourceDocument), 'media:original');

      runtime.commitField<rt.CanvasImageAsset?>(
        'img1',
        rt.CanvasFields.imageSource,
        const rt.CanvasImageAsset(
          sourceRef: 'media:original',
          intrinsicSize: _testImageSize,
        ),
      );

      expect(
        runtime.canUndo.value,
        isFalse,
        reason: 'Committing the current source must remain a no-op.',
      );

      String? updaterInput;

      runtime.updateField<rt.CanvasImageAsset?>(
        'img1',
        rt.CanvasFields.imageSource,
        (current) {
          updaterInput = current?.sourceRef;
          return const rt.CanvasImageAsset(
            sourceRef: 'media:replacement',
            intrinsicSize: _testImageSize,
          );
        },
      );

      expect(updaterInput, 'media:original');

      final replaced = runtime.sourceDocument;
      final replacedImage = rt.findById(replaced, 'img1') as rt.ImageNode;
      final replacementAssetId = replacedImage.assetId!;

      expect(replacementAssetId, isNot(_originalImageAssetId));
      expect(replaced.assets.containsKey(_originalImageAssetId), isFalse);
      expect(replaced.assets, hasLength(1));
      expect(
        replaced.assets[replacementAssetId]?.sourceRef,
        'media:replacement',
      );
      expect(_imageSourceOf(replaced), 'media:replacement');

      runtime.undo();

      expect(_imageSourceOf(runtime.sourceDocument), 'media:original');
      expect(runtime.sourceDocument.assets, hasLength(1));

      runtime.redo();

      expect(_imageSourceOf(runtime.sourceDocument), 'media:replacement');

      runtime.commitField<rt.CanvasImageAsset?>(
        'img1',
        rt.CanvasFields.imageSource,
        null,
      );

      final cleared = runtime.sourceDocument;
      final clearedImage = rt.findById(cleared, 'img1') as rt.ImageNode;

      expect(clearedImage.assetId, isNull);

      expect(cleared.assets, isEmpty);
      expect(
        replaced.assets[replacementAssetId]?.sourceRef,
        'media:replacement',
      );

      runtime.undo();

      expect(_imageSourceOf(runtime.sourceDocument), 'media:replacement');
      expect(runtime.sourceDocument.assets.keys, [replacementAssetId]);
      runtime.redo();
      expect(runtime.sourceDocument.assets, isEmpty);
    },
  );

  test(
    'shared assets survive replacement until the last reference is removed',
    () {
      final initial = _sceneWithBoundImage('media:shared');
      final shared = initial.copyWith(
        children: [
          ...initial.children,
          rt.Node.group(
            id: 'group',
            children: [
              const rt.Node.image(
                id: 'second',
                assetId: _originalImageAssetId,
                size: rt.Size2D(100, 50),
              ),
            ],
          ),
        ],
      );
      final runtime = _buildSceneRuntime(shared);
      addTearDown(runtime.dispose);

      runtime.commitField<rt.CanvasImageAsset?>(
        'img1',
        rt.CanvasFields.imageSource,
        const rt.CanvasImageAsset(
          sourceRef: 'media:B',
          intrinsicSize: _testImageSize,
        ),
      );
      final firstReplacement = runtime.sourceDocument;
      expect(
        firstReplacement.assets.values.map((a) => a.sourceRef),
        unorderedEquals(['media:shared', 'media:B']),
      );

      runtime.commitField<rt.CanvasImageAsset?>(
        'second',
        rt.CanvasFields.imageSource,
        const rt.CanvasImageAsset(
          sourceRef: 'media:C',
          intrinsicSize: _testImageSize,
        ),
      );
      final secondReplacement = runtime.sourceDocument;
      expect(
        secondReplacement.assets.values.map((a) => a.sourceRef),
        unorderedEquals(['media:B', 'media:C']),
      );
      expect(shared.assets.keys, [_originalImageAssetId]);
      expect(
        firstReplacement.assets.containsKey(_originalImageAssetId),
        isTrue,
      );

      runtime.undo();
      expect(runtime.sourceDocument, firstReplacement);
      runtime.redo();
      expect(runtime.sourceDocument, secondReplacement);

      runtime.applyEdit(EditorEdits.deleteSubtree('group'));
      expect(runtime.sourceDocument.assets.values.map((a) => a.sourceRef), [
        'media:B',
      ]);
      runtime.undo();
      expect(runtime.sourceDocument, secondReplacement);
      runtime.redo();
      expect(runtime.sourceDocument.assets, hasLength(1));
    },
  );

  test(
    'initial scene and resolved output normalize without adding history',
    () {
      final initial = _sceneWithBoundImage('media:original');
      final withUnused = initial.copyWith(
        assets: {
          ...initial.assets,
          'unused': initial.assets[_originalImageAssetId]!,
        },
      );
      final source = _MetadataDocument(
        base: withUnused,
        metadata: 'host-owned',
      );
      final hosted = _buildMetadataRuntime(source);
      addTearDown(hosted.dispose);
      expect(hosted.sourceDocument.base, initial);
      expect(hosted.document.value, initial);
      expect(hosted.sourceDocument.metadata, 'host-owned');
      expect(hosted.canUndo.value, isFalse);
      expect(source.base.assets, hasLength(2));

      final runtime = _buildSceneRuntime(
        initial,
        adapter: const _OmitNodesFromRenderAdapter(),
      );
      addTearDown(runtime.dispose);
      expect(runtime.resolveSceneForOutput().scene.assets, isEmpty);
      expect(runtime.sourceDocument.assets, hasLength(1));
      expect(runtime.canUndo.value, isFalse);
    },
  );

  test('custom edits add the asset and its referencing node atomically', () {
    final runtime = _buildSceneRuntime(_emptyScene());
    addTearDown(runtime.dispose);
    runtime.applyEdit(
      EditorEdits.updateScene((_) => _sceneWithBoundImage('media:added')),
    );
    expect(_imageSourceOf(runtime.sourceDocument), 'media:added');
    runtime.applyEdit(
      EditorEdits.updateScene((scene) => scene.copyWith(children: [])),
    );
    expect(runtime.sourceDocument.assets, isEmpty);
    runtime.undo();
    expect(_imageSourceOf(runtime.sourceDocument), 'media:added');
    runtime.undo();
    expect(runtime.sourceDocument.children, isEmpty);
    expect(runtime.sourceDocument.assets, isEmpty);
  });

  test('image dimension fields preserve the canonical opposite dimension', () {
    final runtime = _buildSceneRuntime(
      _sceneWithImage(size: const rt.Size2D(320, 180)),
    );
    addTearDown(runtime.dispose);

    runtime.commitField<double>('img1', rt.CanvasFields.imageWidthPx, 400);

    expect(_imageSizeOf(runtime.sourceDocument), const rt.Size2D(400, 180));

    runtime.commitField<double>('img1', rt.CanvasFields.imageHeightPx, 240);
    expect(_imageSizeOf(runtime.sourceDocument), const rt.Size2D(400, 240));

    runtime.undo();

    expect(_imageSizeOf(runtime.sourceDocument), const rt.Size2D(400, 180));

    runtime.undo();

    expect(_imageSizeOf(runtime.sourceDocument), const rt.Size2D(320, 180));
  });

  test('unchanged required image dimension commit is a no-op', () {
    final runtime = _buildSceneRuntime(_sceneWithImage());
    addTearDown(runtime.dispose);

    expect(_imageSizeOf(runtime.sourceDocument), const rt.Size2D(200, 200));
    expect(runtime.canUndo.value, isFalse);

    runtime.commitField<double>('img1', rt.CanvasFields.imageWidthPx, 200);

    expect(_imageSizeOf(runtime.sourceDocument), const rt.Size2D(200, 200));
    expect(runtime.canUndo.value, isFalse);
  });

  test('field editability and commits use canonical nodes', () {
    final omittedRuntime = _buildSceneRuntime(
      _sceneWithText('Base title'),
      adapter: const _OmitNodesFromRenderAdapter(),
    );
    addTearDown(omittedRuntime.dispose);

    expect(rt.findById(omittedRuntime.render.value.scene, 't1'), isNull);

    omittedRuntime.commitField<String>(
      't1',
      rt.CanvasFields.textContent,
      'Saved while omitted',
    );

    expect(_textOf(omittedRuntime.sourceDocument), 'Saved while omitted');

    final derivedRuntime = _buildSceneRuntime(
      _emptyScene(),
      adapter: const _DerivedNodeAdapter(),
    );
    addTearDown(derivedRuntime.dispose);

    final derivedField = derivedRuntime.getField<String>(
      'derived',
      rt.CanvasFields.textContent,
    );

    expect(derivedField.value, 'Derived title');
    expect(derivedField.disabledReason, 'Missing canonical node');

    derivedRuntime.commitField<String>(
      'derived',
      rt.CanvasFields.textContent,
      'Cannot persist this',
    );

    expect(derivedRuntime.sourceDocument.children, isEmpty);
    expect(derivedRuntime.canUndo.value, isFalse);
  });
  for (final publishBetweenUpdates in [false, true]) {
    testWidgets(
      'gesture uses its starting matrix across publication: $publishBetweenUpdates',
      (tester) async {
        final leaf = _sceneWithText('Title').children.single;
        final initial = _sceneWithText('Title').copyWith(
          children: [
            rt.Node.group(
              id: 'parent',
              xf: rt.Affine2D(2, .3, .6, -1.5, 40, 20),
              children: [leaf],
            ),
          ],
        );
        final runtime = _buildSceneRuntime(initial);
        addTearDown(runtime.dispose);
        final originalWorld = rt.worldTransformOf(initial, 't1')!;
        final gesture = TransformGesture.start(runtime, 't1')!;
        gesture.applyWorldDelta(rt.Affine2D.translation(5, 10));
        if (publishBetweenUpdates) await tester.pump();
        final delta = rt.affineAround(
          const rt.Vec2(30, 15),
          rt.Affine2D.rotation(.3),
        );
        expect(gesture.applyWorldDelta(delta), isTrue);
        gesture.close();
        await tester.pump();
        final expected = (delta * originalWorld).toJson();
        final actual = rt
            .worldTransformOf(runtime.document.value, 't1')!
            .toJson();
        for (var i = 0; i < 6; i++) {
          expect(actual[i], closeTo(expected[i], 1e-9));
        }
        runtime.undo();
        expect(runtime.document.value, initial);
      },
    );
  }
  testWidgets('overflowing candidate leaves document and history unchanged', (
    tester,
  ) async {
    final leaf = _sceneWithText('Title').children.single;
    final initial = _sceneWithText('Title').copyWith(
      children: [
        rt.Node.group(id: 'parent', xf: rt.Affine2D.scale(2), children: [leaf]),
      ],
    );
    final runtime = _buildSceneRuntime(initial);
    addTearDown(runtime.dispose);
    final end = runtime.beginEditSession();
    expect(
      () => runtime.updateTransform('t1', rt.Affine2D.scale(1e308)),
      throwsArgumentError,
    );
    end();
    await tester.pump();
    expect(runtime.document.value, initial);
    expect(runtime.canUndo.value, isFalse);
  });
}
