// Path: packages/canvas_renderer_flutter/lib/src/canvas_png_renderer.dart

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:canvas_core/canvas_core_runtime.dart';

/// Output configuration for canonical PNG rendering.
final class CanvasPngSpec {
  const CanvasPngSpec({
    required this.widthPx,
    required this.heightPx,
    this.pixelRatio = 2.0,
    this.transparent = true,
    this.cropToContent = false,
    this.contentPaddingPx = 0,
    this.tight = false,
    this.contentBoundsPolicy,
  });

  /// Match the prepared artboard, including its background, at 2x density.
  factory CanvasPngSpec.forArtboard(CanvasSceneDocument scene) {
    final size = scene.artboardSize;
    final longest = math.max(size.w, size.h);
    int pixels(double side) => math.max(1, (side / longest * 2048).round());

    return CanvasPngSpec(
      widthPx: pixels(size.w),
      heightPx: pixels(size.h),
      transparent:
          scene.backgroundFill is CanvasFillNone ||
          scene.backgroundOpacity == 0,
    );
  }

  final int widthPx;
  final int heightPx;
  final double pixelRatio;
  final bool transparent;

  /// Computes content bounds from the prepared final scene and uses usable
  /// positive-size bounds as the export viewport. Otherwise the artboard is
  /// used.
  final bool cropToContent;

  /// Additional document-space padding around computed content bounds.
  final double contentPaddingPx;

  /// When cropping to usable content bounds, allows the output dimensions to
  /// tighten around those bounds while remaining within [widthPx] and
  /// [heightPx].
  final bool tight;

  /// Optional generic content-selection policy used for content bounds.
  final ContentBoundsPolicy? contentBoundsPolicy;
}

/// Canonical final-output PNG rendering boundary.
///
/// Each request supplies a resolved scene with its own optional preparation.
/// The renderer owns resource preflight, preparation, layout and encoding.
abstract interface class CanvasPngRenderer {
  /// When [spec] is omitted, use [CanvasPngSpec.forArtboard] after preparation.
  Future<Uint8List> renderPng({
    required ResolvedScene input,
    CanvasPngSpec? spec,
  });
}
