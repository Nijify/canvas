// Path: packages/canvas_core/lib/src/serialization/converters.dart
import 'package:canvas_core/src/foundation/math/affine2d.dart';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:canvas_core/src/foundation/core_types.dart';
import 'package:canvas_core/src/foundation/paint/canvas_fill.dart';

/// ---- Vec2 ----
class Vec2Converter implements JsonConverter<Vec2, Map<String, dynamic>> {
  const Vec2Converter();
  @override
  Vec2 fromJson(Map<String, dynamic> json) => Vec2.fromJson(json);
  @override
  Map<String, dynamic> toJson(Vec2 object) => object.toJson();
}

class NullableVec2Converter
    implements JsonConverter<Vec2?, Map<String, dynamic>?> {
  const NullableVec2Converter();
  @override
  Vec2? fromJson(Map<String, dynamic>? json) =>
      json == null ? null : Vec2.fromJson(json);
  @override
  Map<String, dynamic>? toJson(Vec2? object) => object?.toJson();
}

/// ---- Size2D ----
class Size2DConverter implements JsonConverter<Size2D, Map<String, dynamic>> {
  const Size2DConverter();
  @override
  Size2D fromJson(Map<String, dynamic> json) => Size2D.fromJson(json);
  @override
  Map<String, dynamic> toJson(Size2D object) => object.toJson();
}

class NullableSize2DConverter
    implements JsonConverter<Size2D?, Map<String, dynamic>?> {
  const NullableSize2DConverter();
  @override
  Size2D? fromJson(Map<String, dynamic>? json) =>
      json == null ? null : Size2D.fromJson(json);
  @override
  Map<String, dynamic>? toJson(Size2D? object) => object?.toJson();
}

class CanvasFillConverter
    implements JsonConverter<CanvasFill, Map<String, dynamic>> {
  const CanvasFillConverter();

  @override
  CanvasFill fromJson(Map<String, dynamic> json) =>
      CanvasFill.fromJson(json.cast<String, Object?>());

  @override
  Map<String, dynamic> toJson(CanvasFill object) =>
      object.toJson().cast<String, dynamic>();
}

/// Flat affine coefficients; identity is omitted by the containing node field.
class Affine2DConverter implements JsonConverter<Affine2D, Object?> {
  const Affine2DConverter();

  @override
  Affine2D fromJson(Object? json) => Affine2D.fromJson(json);

  @override
  Object? toJson(Affine2D value) => value.isIdentity ? null : value.toJson();
}
