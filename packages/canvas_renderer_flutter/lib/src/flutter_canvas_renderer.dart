// Path: packages/canvas_renderer_flutter/lib/src/flutter_canvas_renderer.dart

import 'dart:ui' as ui;

import 'package:canvas_core/canvas_core_runtime.dart';
import 'package:canvas_renderer_flutter/src/flutter_linear_shader.dart';
import 'package:canvas_renderer_flutter/src/flutter_mappers.dart';
import 'package:canvas_renderer_flutter/src/flutter_text_pipeline.dart';
import 'package:canvas_renderer_flutter/src/flutter_source_underlay_renderer.dart';
import 'package:canvas_renderer_flutter/src/images/flutter_image_pool.dart'
    show FlutterSceneFrame;

enum MissingImageBehavior { placeholder, skip }

class CanvasRendererOptions {
  const CanvasRendererOptions({
    this.imageFilterQuality = ui.FilterQuality.none,
    this.missingImageBehavior = MissingImageBehavior.placeholder,
  });

  final ui.FilterQuality imageFilterQuality;
  final MissingImageBehavior missingImageBehavior;
}

class CanvasRenderer {
  final Map<ElementId, ui.Image?> images;

  /// Borrowed from the caller and never disposed by this renderer.
  final FlutterTextPipeline text;

  final CanvasRendererOptions options;

  CanvasRenderer({
    Map<ElementId, ui.Image?>? images,
    required this.text,
    this.options = const CanvasRendererOptions(),
  }) : images = images ?? <ElementId, ui.Image?>{};

  ui.Rect _mapSrcToDecoded({
    required Size2D sourceSize,
    required ui.Image img,
    required Rect2D srcIntrinsic,
  }) {
    final sx = img.width / sourceSize.w;
    final sy = img.height / sourceSize.h;
    return ui.Rect.fromLTRB(
      (srcIntrinsic.left * sx).clamp(0.0, img.width.toDouble()),
      (srcIntrinsic.top * sy).clamp(0.0, img.height.toDouble()),
      (srcIntrinsic.right * sx).clamp(0.0, img.width.toDouble()),
      (srcIntrinsic.bottom * sy).clamp(0.0, img.height.toDouble()),
    );
  }

  /// Paints the evaluated scene in computed paint order.
  void paintScene(ui.Canvas canvas, SceneEvaluation evaluation) {
    _paintScene(canvas, evaluation, images);
  }

  /// Paints an evaluated scene with the resources retained for that frame.
  void paintFrame(ui.Canvas canvas, FlutterSceneFrame frame) {
    _paintScene(canvas, frame.evaluation, frame.images);
  }

  void _paintScene(
    ui.Canvas canvas,
    SceneEvaluation evaluation,
    Map<ElementId, ui.Image?> frameImages,
  ) {
    final scene = evaluation.scene;
    final computed = evaluation.computed;
    final artboard = ui.Size(scene.artboardSize.w, scene.artboardSize.h);
    final background = ui.Rect.fromLTWH(0, 0, artboard.width, artboard.height);

    if (scene.backgroundOpacity > 0) {
      switch (scene.backgroundFill) {
        case CanvasFillNone():
          break;
        case CanvasFillSolid(:final color):
          final alpha = (color >> 24) & 0xFF;
          final merged = (alpha * scene.backgroundOpacity)
              .clamp(0, 255)
              .round();
          canvas.drawRect(
            background,
            ui.Paint()..color = ui.Color((merged << 24) | (color & 0x00FFFFFF)),
          );
        case CanvasFillGradient(:final grad):
          canvas.drawRect(
            background,
            ui.Paint()
              ..shader = buildLinearShaderFlutter(
                grad,
                opacity: scene.backgroundOpacity,
              ),
          );
      }
    }

    for (final item in computed.drawList) {
      final id = item.leafId;
      final node = computed.nodeById[id];
      final world = computed.worldById[id];
      if (node == null || world == null) continue;

      canvas.save();
      try {
        canvas.transform(world.toColumnMajor4x4());
        switch (node) {
          case TextNode():
            _drawText(
              canvas,
              textValue: node.text,
              family: node.fontFamily,
              weight: node.fontWeight,
              size: node.fontSize,
              letterSpacing: node.letterSpacing,
              appearance: node.appearance,
            );
          case IconNode():
            final icon = computed.iconById[id];
            if (icon != null && icon.pathIR.cmds.isNotEmpty) {
              final path = _buildUiPath(
                icon.pathIR,
                fillRule: icon.fillRule,
              ).transform(icon.sourceToLocal.toColumnMajor4x4());
              _drawPathUnderlays(canvas, path, node.appearance.underlays);
              _drawPathFill(canvas, path, node.appearance.foreground);
            }
          case ImageNode():
            // A null asset is an intentionally empty frame.
            if (node.assetId == null) break;
            final placement = computed.imagePlacementById[id];
            if (placement != null) {
              _drawImage(
                canvas,
                frameImages[id],
                placement.src,
                placement.dst,
                scene.assets[node.assetId]!.intrinsicSize,
              );
            }
          case PathNode():
            final ir = computed.pathIRById[id];
            if (ir != null) {
              final path = _buildUiPath(ir, fillRule: node.fillRule);
              _drawPathFill(canvas, path, node.appearance.foreground);
              _drawPathStroke(canvas, path, node.appearance.stroke);
            }
          case GroupNode():
            break;
        }
      } finally {
        canvas.restore();
      }
    }
  }

  void _drawImage(
    ui.Canvas canvas,
    ui.Image? image,
    Rect2D src,
    Rect2D dst,
    Size2D sourceSize,
  ) {
    final destination = dst.toUi;
    if (image == null) {
      if (options.missingImageBehavior == MissingImageBehavior.placeholder) {
        _drawMissingImagePlaceholder(canvas, destination);
      }
      return;
    }

    canvas.drawImageRect(
      image,
      _mapSrcToDecoded(sourceSize: sourceSize, img: image, srcIntrinsic: src),
      destination,
      ui.Paint()..filterQuality = options.imageFilterQuality,
    );
  }

  void _drawPathFill(ui.Canvas canvas, ui.Path path, CanvasFill fill) {
    if (!fillContributesToPaint(fill)) return;
    switch (fill) {
      case CanvasFillNone():
        break;
      case CanvasFillSolid(:final color):
        canvas.drawPath(
          path,
          ui.Paint()
            ..style = ui.PaintingStyle.fill
            ..color = ui.Color(color),
        );
      case CanvasFillGradient(:final grad):
        canvas.drawPath(
          path,
          ui.Paint()
            ..style = ui.PaintingStyle.fill
            ..shader = buildLinearShaderFlutter(grad),
        );
    }
  }

  void _drawPathStroke(ui.Canvas canvas, ui.Path path, CanvasStroke? stroke) {
    if (stroke == null || !strokeContributesToPaint(stroke)) return;
    // Authored dash metadata is retained; dash painting is not yet supported.
    canvas.drawPath(
      path,
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..color = ui.Color(stroke.color)
        ..strokeWidth = stroke.width
        ..strokeCap = _mapCap(stroke.cap)
        ..strokeJoin = _mapJoin(stroke.join)
        ..strokeMiterLimit = stroke.miterLimit,
    );
  }

  static void _drawMissingImagePlaceholder(ui.Canvas canvas, ui.Rect dstRect) {
    final border = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = const ui.Color(0xFF9CA3AF);

    canvas.drawRect(dstRect, border);

    if (dstRect.width <= 20 || dstRect.height <= 20) return;

    final cross = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const ui.Color(0xFFB0B6C2);

    final r = dstRect.deflate(6.0);
    canvas.drawLine(r.topLeft, r.bottomRight, cross);
    canvas.drawLine(r.bottomLeft, r.topRight, cross);
  }

  // --- helpers --------------------------------------------------------------

  static ui.Path _buildUiPath(
    PathIR ir, {
    FillRule fillRule = FillRule.nonZero,
  }) {
    final p = ui.Path()
      ..fillType = switch (fillRule) {
        FillRule.evenOdd => ui.PathFillType.evenOdd,
        FillRule.nonZero => ui.PathFillType.nonZero,
      };
    for (final cmd in ir.cmds) {
      switch (cmd.verb) {
        case PathVerb.moveTo:
          p.moveTo(cmd.p.x, cmd.p.y);
        case PathVerb.lineTo:
          p.lineTo(cmd.p.x, cmd.p.y);
        case PathVerb.cubicTo:
          final c1 = cmd.c1!, c2 = cmd.c2!;
          p.cubicTo(c1.x, c1.y, c2.x, c2.y, cmd.p.x, cmd.p.y);
        case PathVerb.close:
          p.close();
      }
    }
    return p;
  }

  static ui.StrokeCap _mapCap(StrokeCap c) => switch (c) {
    StrokeCap.butt => ui.StrokeCap.butt,
    StrokeCap.square => ui.StrokeCap.square,
    StrokeCap.round => ui.StrokeCap.round,
  };

  static ui.StrokeJoin _mapJoin(StrokeJoin j) => switch (j) {
    StrokeJoin.miter => ui.StrokeJoin.miter,
    StrokeJoin.bevel => ui.StrokeJoin.bevel,
    StrokeJoin.round => ui.StrokeJoin.round,
  };

  void _drawPathUnderlays(
    ui.Canvas canvas,
    ui.Path path,
    List<CanvasSourceUnderlay> underlays,
  ) {
    paintSourceUnderlays(
      canvas,
      underlays: underlays,
      paintSource: (sourceCanvas) {
        // Fitted filled coverage is independent of foreground visibility.
        sourceCanvas.drawPath(
          path,
          ui.Paint()
            ..style = ui.PaintingStyle.fill
            ..color = const ui.Color(0xFF000000),
        );
      },
    );
  }

  void _drawText(
    ui.Canvas canvas, {
    required String textValue,
    required String family,
    required FontWeightNum weight,
    required double size,
    double letterSpacing = 0,
    required CanvasAppearance appearance,
  }) {
    if (textValue.isEmpty) return;
    final spec = TextSpec(
      textValue,
      family,
      weight,
      size,
      letterSpacing: letterSpacing,
    );
    const origin = ui.Offset.zero;
    paintSourceUnderlays(
      canvas,
      underlays: appearance.underlays,
      paintSource: (sourceCanvas) {
        text.paint(
          sourceCanvas,
          origin,
          spec,
          originKind: TextOriginKind.center,
        );
      },
    );

    if (!fillContributesToPaint(appearance.foreground)) return;
    switch (appearance.foreground) {
      case CanvasFillNone():
        break;
      case CanvasFillSolid(:final color):
        text.paint(
          canvas,
          origin,
          spec,
          solid: ui.Color(color),
          originKind: TextOriginKind.center,
        );
      case CanvasFillGradient(:final grad):
        text.paint(
          canvas,
          origin,
          spec,
          shader: buildLinearShaderFlutter(grad),
          originKind: TextOriginKind.center,
        );
    }
  }
}
