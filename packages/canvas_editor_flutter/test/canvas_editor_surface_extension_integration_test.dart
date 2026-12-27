// Path: packages/canvas_editor_flutter/test/canvas_editor_surface_extension_integration_test.dart

import 'dart:async';

import 'package:canvas_core/canvas_core_runtime.dart' as rt;
import 'package:canvas_editor_flutter/extensions.dart';
import 'package:canvas_editor_flutter/src/runtime/editor_runtime.dart';
import 'package:canvas_editor_flutter/src/presentation/widgets/canvas_viewport_surface.dart';
import 'package:canvas_renderer_flutter/canvas_renderer_flutter.dart'
    show FlutterFontLoader;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'editor_runtime_fakes.dart';

const _nodeId = 't1';
const _customFieldValue = 'Value from surface extension codec';
const _contentBoundsPaddingPx = 37.0;

rt.CanvasSceneDocument _fixtureScene() {
  return rt.CanvasSceneDocument(
    artboardSize: rt.Size2D(300, 200),
    backgroundFill: rt.CanvasFill.none(),
    backgroundOpacity: 1.0,
    children: <rt.Node>[
      rt.Node.text(
        id: _nodeId,
        xf: rt.Affine2D.translation(20, 20),
        text: 'Original title',
        fontFamily: 'Inter',
        fontWeight: 400,
        fontSize: 24,
        letterSpacing: 0,
        appearance: rt.CanvasAppearance(
          foreground: rt.CanvasFill.solid(0xFF111111),
        ),
      ),
    ],
  );
}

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

final class _ResolvingAdapter extends CanvasSceneDocumentAdapter {
  const _ResolvingAdapter({required super.preparer});

  @override
  rt.ResolvedScene resolve(rt.CanvasSceneDocument doc, Object? context) {
    return super.resolve(doc.copyWith(backgroundOpacity: 0.4), context);
  }
}

final class _SurfaceSeamExtension
    extends EditorExtension<rt.CanvasSceneDocument> {
  EditorRuntime<rt.CanvasSceneDocument>? runtime;

  int scenePreparerCalls = 0;
  int codecReadCalls = 0;
  rt.CoreServices? lastServices;

  rt.CanvasSceneDocument prepare(
    rt.CanvasSceneDocument scene,
    rt.CoreServices services,
  ) {
    scenePreparerCalls += 1;
    lastServices = services;
    return scene;
  }

  @override
  Map<rt.CanvasFieldKey, FieldCodec> get fieldCodecs {
    return <rt.CanvasFieldKey, FieldCodec>{
      rt.CanvasFields.textContent: FieldCodec(
        fallback: _customFieldValue,
        readNode: (_, _) {
          codecReadCalls += 1;
          return _customFieldValue;
        },
        canReadCanonicalNode: (_, node) => node is rt.TextNode,
        readCanonicalNode: (_, node) {
          return (node as rt.TextNode).text;
        },
        writeCanonical: (base, nodeId, value) {
          final node = rt.findById(base, nodeId);
          if (node is! rt.TextNode) return base;

          final text = value as String;
          if (node.text == text) return base;

          return rt.replaceById(base, nodeId, node.copyWith(text: text));
        },
      ),
    };
  }

  @override
  EditorSurfaceFeatures get surfaceFeatures {
    return const EditorSurfaceFeatures(
      viewportFraming: EditorViewportFraming.contentBounds(
        contentBoundsSpec: rt.ContentBoundsSpec(
          paddingPx: _contentBoundsPaddingPx,
        ),
      ),
    );
  }

  @override
  void attach(EditorExtensionContext<rt.CanvasSceneDocument> context) {
    runtime = context.documentHost as EditorRuntime<rt.CanvasSceneDocument>;
  }
}

final class _RecordingFonts implements FlutterFontLoader {
  final requests = <Set<String>>[];
  final completion = Completer<bool>();

  @override
  Iterable<String> get fallbackFontFamilies => const ['TestFont'];

  @override
  Future<bool> ensureLoaded(Iterable<String> families) {
    requests.add(families.toSet());
    return completion.future;
  }
}

final class _RecordingImages implements rt.CanvasImageAssetResolver {
  final requests = <String>[];
  final dimensionRequests = <String>[];

  @override
  Future<Map<String, String>> resolveSources(List<String> refs) async {
    requests.addAll(refs);
    return const {};
  }

  @override
  Future<Map<String, rt.Size2D>> resolveIntrinsicSizes(
    List<String> refs,
  ) async {
    dimensionRequests.addAll(refs);
    return const {};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'resolves before preparation and preserves the canonical scene boundary',
    () {
      final canonicalScene = _fixtureScene();
      final pipeline = rt.CoreServices(textMeasurer: _FakeTextMeasurer());

      var preparerCalls = 0;
      rt.CanvasSceneDocument? receivedScene;
      rt.CoreServices? receivedServices;

      final runtime = EditorRuntime<rt.CanvasSceneDocument>(
        initial: canonicalScene,
        adapter: _ResolvingAdapter(
          preparer: (scene, services) {
            preparerCalls += 1;
            receivedScene = scene;
            receivedServices = services;
            return scene.copyWith(backgroundOpacity: 0.8);
          },
        ),
        services: pipeline,
      );

      addTearDown(runtime.dispose);

      expect(preparerCalls, 1);
      expect(receivedScene?.backgroundOpacity, 0.4);
      expect(identical(receivedServices, pipeline), isTrue);

      expect(identical(runtime.document.value, canonicalScene), isTrue);
      expect(runtime.document.value.backgroundOpacity, 1.0);
      expect(runtime.render.value.scene.backgroundOpacity, 0.8);

      final outputScene = runtime.resolveSceneForOutput();

      expect(outputScene.scene.backgroundOpacity, 0.4);
      expect(
        preparerCalls,
        1,
        reason:
            'Resolving the final-output scene must not invoke ScenePreparer.',
      );
    },
  );

  testWidgets(
    'uses adapter preparation and extension codecs in the mounted editor',
    (tester) async {
      final extension = _SurfaceSeamExtension();

      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox.expand(
            child: CanvasEditorSurface<rt.CanvasSceneDocument>(
              initialDocument: _fixtureScene(),
              adapter: CanvasSceneDocumentAdapter(preparer: extension.prepare),
              resources: canvasRuntimeResourcesForTest(),
              extensions: <EditorExtension<rt.CanvasSceneDocument>>[extension],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(extension.runtime, isNotNull);
      expect(extension.scenePreparerCalls, greaterThanOrEqualTo(1));
      expect(
        identical(extension.lastServices, extension.runtime!.services),
        isTrue,
      );
      expect(extension.runtime!.render.value.contentBounds, isNotNull);

      final field = extension.runtime!.getField<String>(
        _nodeId,
        rt.CanvasFields.textContent,
      );

      expect(field.value, _customFieldValue);
      expect(field.disabledReason, isNull);
      expect(extension.codecReadCalls, 1);
    },
  );

  testWidgets('loads image requirements independently of fonts', (
    tester,
  ) async {
    final extension = _SurfaceSeamExtension();
    final fonts = _RecordingFonts();
    final images = _RecordingImages();
    final base = _fixtureScene();
    final scene = base.copyWith(
      assets: const {
        'asset-0': rt.CanvasImageAsset(
          sourceRef: 'media:one',
          intrinsicSize: rt.Size2D(200, 160),
        ),
      },
      children: [
        ...base.children,
        const rt.Node.image(
          id: 'image-0',
          assetId: 'asset-0',
          size: rt.Size2D(100, 100),
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox.expand(
          child: CanvasEditorSurface<rt.CanvasSceneDocument>(
            initialDocument: scene,
            adapter: CanvasSceneDocumentAdapter(preparer: extension.prepare),
            resources: canvasRuntimeResourcesForTest(
              fonts: fonts,
              images: images,
            ),
            extensions: [extension],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(fonts.completion.isCompleted, isFalse);
    expect(fonts.requests, hasLength(1));
    expect(images.requests, contains('media:one'));
    expect(images.dimensionRequests, isEmpty);

    final runtime = extension.runtime!;
    final endSession = runtime.beginEditSession();
    try {
      runtime.updateTransform(_nodeId, rt.Affine2D.translation(80, 20));
    } finally {
      endSession();
    }
    await tester.pump();
    expect(fonts.requests, hasLength(1));

    final preparerCalls = extension.scenePreparerCalls;
    fonts.completion.complete(true);
    await tester.pumpAndSettle();
    expect(extension.scenePreparerCalls, greaterThan(preparerCalls));
    expect(fonts.requests, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('system font changes invalidate mounted editor text layout', (
    tester,
  ) async {
    final extension = _SurfaceSeamExtension();

    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox.expand(
          child: CanvasEditorSurface<rt.CanvasSceneDocument>(
            initialDocument: _fixtureScene(),
            adapter: CanvasSceneDocumentAdapter(preparer: extension.prepare),
            resources: canvasRuntimeResourcesForTest(),
            extensions: <EditorExtension<rt.CanvasSceneDocument>>[extension],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final callsBefore = extension.scenePreparerCalls;

    await PaintingBinding.instance.handleSystemMessage(<String, dynamic>{
      'type': 'fontsChange',
    });
    await tester.pump();

    expect(extension.scenePreparerCalls, greaterThan(callsBefore));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    await PaintingBinding.instance.handleSystemMessage(<String, dynamic>{
      'type': 'fontsChange',
    });
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('content-bounds render changes force a camera refit', (
    tester,
  ) async {
    final extension = _SurfaceSeamExtension();

    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox.expand(
          child: CanvasEditorSurface<rt.CanvasSceneDocument>(
            initialDocument: _fixtureScene(),
            adapter: CanvasSceneDocumentAdapter(preparer: extension.prepare),
            resources: canvasRuntimeResourcesForTest(),
            extensions: <EditorExtension<rt.CanvasSceneDocument>>[extension],
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final runtime = extension.runtime!;

    expect(runtime.render.value.contentBounds, isNotNull);

    final viewportSurface = tester.widget<CanvasViewportSurface>(
      find.byType(CanvasViewportSurface).first,
    );

    final camera = viewportSurface.camera;
    final panBefore = camera.value.pan;
    final scenePreparerCallsBefore = extension.scenePreparerCalls;

    final endSession = runtime.beginEditSession();

    try {
      runtime.updateTransform(
        _nodeId,
        rt.Affine2D.translation(80, 0) *
            rt.findById(runtime.document.value, _nodeId)!.xf,
      );
    } finally {
      endSession();
    }

    await tester.pumpAndSettle();

    expect(extension.scenePreparerCalls, greaterThan(scenePreparerCallsBefore));

    expect(camera.value.pan, isNot(panBefore));
  });
}
