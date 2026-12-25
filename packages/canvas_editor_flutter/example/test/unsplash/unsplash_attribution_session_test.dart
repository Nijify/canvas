// Path: packages/canvas_editor_flutter/example/test/unsplash/unsplash_attribution_session_test.dart
import 'package:canvas_core/canvas_core_runtime.dart';
import 'package:canvas_editor_flutter_example/unsplash/unsplash_attribution_session.dart';
import 'package:canvas_editor_flutter_example/unsplash/unsplash_photo.dart';
import 'package:flutter_test/flutter_test.dart';

const _testImageSize = Size2D(200, 160);

void main() {
  final photo = UnsplashPhoto(
    id: 'photo-1',
    label: 'Photo',
    width: 1200,
    height: 800,
    thumbnailUrl: Uri.parse('https://images.unsplash.com/thumb?ixid=thumb'),
    imageUrl: Uri.parse('https://images.unsplash.com/photo?ixid=image'),
    credit: UnsplashCredit(
      photographerName: 'Jane Doe',
      photographerUrl: Uri.parse('https://unsplash.com/@jane'),
    ),
    downloadLocation: Uri.parse(
      'https://api.unsplash.com/photos/photo-1/download?ixid=track',
    ),
  );

  test('uses image-node references instead of all registered assets', () {
    final session = UnsplashAttributionSession()..register(photo);
    final scene = CanvasSceneDocument(
      artboardSize: const Size2D(800, 600),
      backgroundFill: const CanvasFill.solid(0xFFFFFFFF),
      backgroundOpacity: 1,
      assets: <CanvasAssetId, CanvasImageAsset>{
        'used': CanvasImageAsset(
          intrinsicSize: _testImageSize,
          sourceRef: photo.sourceRef,
        ),
        'orphan': CanvasImageAsset(
          intrinsicSize: _testImageSize,
          sourceRef: photo.sourceRef,
        ),
      },
      children: <Node>[
        ImageNode(
          id: 'image',
          assetId: 'used',
          size: Size2D(200, 120),
          xf: Affine2D.translation(100, 100),
        ),
      ],
    );

    expect(session.visibleCreditsForScene(scene).keys, <String>[
      photo.sourceRef,
    ]);
  });

  test('deduplicates duplicate nodes that share the same source', () {
    final session = UnsplashAttributionSession()..register(photo);
    final scene = CanvasSceneDocument(
      artboardSize: const Size2D(800, 600),
      backgroundFill: const CanvasFill.solid(0xFFFFFFFF),
      backgroundOpacity: 1,
      assets: <CanvasAssetId, CanvasImageAsset>{
        'a': CanvasImageAsset(
          intrinsicSize: _testImageSize,
          sourceRef: photo.sourceRef,
        ),
        'b': CanvasImageAsset(
          intrinsicSize: _testImageSize,
          sourceRef: photo.sourceRef,
        ),
      },
      children: <Node>[
        ImageNode(
          id: 'image-a',
          assetId: 'a',
          size: Size2D(200, 120),
          xf: Affine2D.translation(100, 100),
        ),
        ImageNode(
          id: 'image-b',
          assetId: 'b',
          size: Size2D(200, 120),
          xf: Affine2D.translation(300, 100),
        ),
      ],
    );

    expect(session.visibleCreditsForScene(scene), hasLength(1));
  });

  test('attributes referenced images in the prepared scene', () {
    final session = UnsplashAttributionSession()..register(photo);
    final scene = CanvasSceneDocument(
      artboardSize: const Size2D(800, 600),
      backgroundFill: const CanvasFill.solid(0xFFFFFFFF),
      backgroundOpacity: 1,
      assets: <CanvasAssetId, CanvasImageAsset>{
        'image': CanvasImageAsset(
          intrinsicSize: _testImageSize,
          sourceRef: photo.sourceRef,
        ),
      },
      children: <Node>[
        ImageNode(
          id: 'image',
          assetId: 'image',
          size: Size2D(200, 120),
          xf: Affine2D.translation(100, 100),
        ),
      ],
    );

    expect(session.visibleCreditsForScene(scene), hasLength(1));
  });
}
