// Path: packages/canvas_core/lib/canvas_core_runtime.dart
//
// canvas_core_runtime – Public RUNTIME API (generic core / source of truth)
//
// Mental model:
// Runtime is the renderer-independent scene layer for the generic canvas engine.
// It defines the concrete scene objects and everything needed to operate/render
// them in a renderer-agnostic way (scene model, compute, geometry,
// traversal, and host service contracts).
//
// Dependency direction:
//   • Editor helpers build ON TOP of runtime.
//   • Extension packages build ON TOP of runtime and should NOT be
//     required by core consumers.
//
// External packages (renderers/apps) should import this file when they need the
// generic runtime surface.
//
// Generic runtime evaluation:
//   evaluateScene(preparedScene, services) → SceneEvaluation
//
// Runtime evaluation guidance:
//   • evaluateScene computes an already-prepared runtime scene.
//   • It does not hardcode application-provided behavior.
//
// Higher-level subsystems should consume ComputedScene as the canonical
// document/render computation and derive domain-specific geometry from it
// without reinterpreting document layout or transform semantics.
//
// Editor interaction concerns such as history, picking, and snapping
// belong to canvas_editor_flutter and are intentionally not part of canvas_core.
// ─────────────────────────────────────────────────────────────────────────────

/// Runtime scene models, geometry, evaluation, and host resource contracts.
library;

// ============================================================================
// 2) Runtime models (scene graph)
// ============================================================================
export 'src/runtime/model/scene_document.dart'
    show CanvasImageAsset, CanvasSceneDocument;

export 'src/runtime/model/canvas_appearance.dart'
    show CanvasAppearance, CanvasSourceUnderlay, ShadowEffect;
export 'src/runtime/model/canvas_stroke.dart' show CanvasStroke;

export 'src/algorithms/layout/appearance_bounds.dart'
    show
        shadowBlurExtentInSigmas,
        fillContributesToPaint,
        strokeContributesToPaint,
        shadowContributesToPaint,
        sourceUnderlayContributesToPaint,
        estimateSourceUnderlayPaintBounds,
        estimateAppearancePaintBounds;

export 'src/runtime/model/node_model.dart'
    show
        Node,
        TextNode,
        IconNode,
        ImageNode,
        PathNode,
        GroupNode,
        ImageFit,
        NodeFields;

// ============================================================================
// 3) Compute / geometry helpers
// ============================================================================
export 'src/algorithms/layout/computed_scene.dart'
    show ComputedScene, DrawItem, computeScene;
export 'src/algorithms/layout/image_fit.dart' show ImagePlacement, imageSrcDst;
export 'src/algorithms/layout/node_geometry.dart' show NodeGeometry;

// ============================================================================
// 4) Shared path geometry and style
// ============================================================================

// Shared fill and stroke enums used by authored models and icon coverage.
export 'src/foundation/style/style_types.dart'
    show FillRule, StrokeCap, StrokeJoin;

// Path IR + declarative sources (runtime reads these; geometry can be compiled independently of nodes)
export 'src/path/path_compile.dart' show compilePath;
export 'src/path/path_ir.dart' show PathCmd, PathIR, PathVerb;
export 'src/algorithms/layout/computed_icon.dart' show ComputedIcon;
export 'src/path/path_source.dart'
    show
        PathSource,
        GeneralPathSource,
        RectSource,
        CircleSource,
        EllipseSource,
        LineSource,
        PolylineSource,
        PolygonSource;
export 'src/path/svg_path_codec.dart'
    show parseSvgPathData, writeSvgPathData, parseSvgPoints, writeSvgPoints;

// ============================================================================
// 5) Geometry primitives + derived helpers (renderer-agnostic)
// ============================================================================

export 'src/foundation/core_types.dart'
    show Color32, GradientStop, LinearGradientSpec, Size2D, Vec2, FontWeightNum;
export 'src/foundation/assets/canvas_asset_ref.dart'
    show
        CanvasAssetRef,
        CanvasSchemeAssetRef,
        CanvasUrlAssetRef,
        CanvasDataUriAssetRef,
        CanvasBlobUrlAssetRef,
        CanvasFileAssetRef,
        CanvasRawAssetRef,
        parseCanvasAssetRef;
export 'src/foundation/fields/canvas_field_key.dart'
    show CanvasFieldKey, CanvasFields, CanvasFieldKeyConverter;
export 'src/foundation/geometry/geometry.dart' show Rect2D;
export 'src/foundation/geometry/geometry_ext.dart';
export 'src/runtime/geometry/scene_math.dart'
    show aabbOfTransformedRect, transformedRectCorners;
export 'src/foundation/ids.dart' show CanvasAssetId, ElementId;

// ============================================================================
// 7) Serde (JSON I/O boundary) + host service contracts
// ============================================================================
export 'src/serialization/serializers.dart';

export 'src/services/services.dart' show CanvasImageAssetResolver, TextMeasurer;
export 'src/services/services_context.dart' show CoreServices;

export 'src/services/icon_resolver.dart' show IconResolver, ResolvedIcon;

export 'src/runtime/resources/scene_font_families.dart'
    show collectSceneFontFamilies;
export 'src/runtime/resources/scene_image_assets.dart'
    show pruneUnusedImageAssets;

// ============================================================================
// 8) Traversal / query helpers (headless, deterministic)
// ============================================================================
export 'src/runtime/traversal/traversal.dart'
    show findById, findParentOf, visitSceneNodes, collectAllNodeIds;
export 'src/runtime/traversal/rewrite.dart'
    show replaceById, rewriteSceneDocument, rewritePostOrder;
// Common immutable node edits that preserve identity and tree structure.
export 'src/runtime/model/node_editing.dart' show NodeEditingX;
export 'src/runtime/traversal/scene_tree_ops.dart' show SceneTreeOps;
export 'src/runtime/traversal/stack_order.dart'
    show nodesInPaintOrder, nodesInFrontToBackOrder;

// ============================================================================
// 9) Validation (headless, deterministic, domain-neutral)
// ============================================================================
export 'src/runtime/validation/scene_document_validation.dart'
    show requireCanvasSceneIntegrity;

// ============================================================================
// 10) Viewport + export helpers (renderer-agnostic)
// ============================================================================
export 'src/algorithms/viewport/viewport_math.dart'
    show CanvasViewportTransform, computeViewport;

// Crop-to-content / content bounds helpers
export 'src/algorithms/export/content_bounds_policy.dart'
    show
        ContentBoundsPolicy,
        ContentBoundsSpec,
        ContentBoundsElementSelector,
        ContentBoundsFallbackSelector;

export 'src/algorithms/export/content_bounds.dart'
    show computePaddedContentBounds;

// ============================================================================
// 11) Misc paint helpers
// ============================================================================
export 'src/foundation/paint/canvas_fill.dart';

// ============================================================================
// 12) Runtime scene evaluation
// ============================================================================
// Scene preparers transform runtime scenes. Evaluation computes geometry and
// optional content bounds. Flutter paints the evaluated scene directly.
export 'src/runtime/render/scene_evaluation.dart';

export 'src/foundation/math/affine2d.dart' show Affine2D;
export 'src/runtime/geometry/transform_operations.dart';
