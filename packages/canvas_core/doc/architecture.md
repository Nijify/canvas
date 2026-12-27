# canvas_core architecture

Core computes scene geometry in pure Dart. Hosts provide synchronous text and
icon services. Renderers draw the result, and editors use the same geometry
for picking, selection and snapping. See the [package guide](../README.md)
for imports and examples.

## Scene evaluation

A `SceneEvaluation` pairs a scene with its `ComputedScene` and optional content
bounds. Keeping them together prevents a renderer from drawing one document
with another document's geometry.

1. The host resolves application data into a `CanvasSceneDocument`.
2. The host can pair the document with a `ScenePreparer` in a `ResolvedScene`.
   After resource loading, `prepare` runs the transformation synchronously.
3. `evaluateScene` calls `computeScene` to derive draw order, world transforms,
   layout bounds and paint bounds. It uses the same `CoreServices` instance
   as the preparer.
4. The renderer consumes this snapshot. Editors derive interaction geometry
   separately so selection rules do not affect document layout.

The caller decides where preparation happens. For example, the
[Flutter PNG renderer](../../canvas_renderer_flutter/README.md) takes a `ResolvedScene`
and calls its `prepare` method once per export.

## Resource identity and layout

`CoreServices` contains a required `TextMeasurer` and an optional `IconResolver`.
Hosts can discover nested text and fallback families with
`collectSceneFontFamilies()` before evaluation. Icons have no font dependency.

Image layout uses the natural size from `CanvasImageAsset.intrinsicSize` and
the editable frame from `ImageNode.size`. Decoding a higher-resolution image
can change the painted pixels without changing fit, crop or layout.

`CanvasImageAssetResolver` provides two asynchronous operations outside layout.

| Operation | When to use it | Result |
| --- | --- | --- |
| `resolveIntrinsicSizes()` | Import or historical upgrade | Natural dimensions to save with the asset |
| `resolveSources()` | Image acquisition | A renderable source such as a signed URL |

Both maps can be partial and use the exact logical `sourceRef` as the key.
Keep that reference in the document even when access URLs rotate.

## Vector icons and paths

`ComputedScene.iconById` stores each resolved icon's `PathIR`,
`sourceToLocal` transform and fill rule in a `ComputedIcon`. The transform centers
the declared view box with uniform `min(sizePx / width, sizePx / height)` scale.
Painting consumes this evaluated result without resolver calls. The
layout square remains stable and does not clip the fitted geometry.
Core checks instance sizes before lookup, even for unresolved references.

Foreground gradients and shadow offsets/blur use node-local coordinates after
source fitting. Source-derived shadows remain independent of foreground color,
alpha, and visibility. Node/group transforms apply to the whole result.

An empty icon path is valid. For a nonempty icon, rendering fills the
geometry with the declared fill rule and implicitly closes open contours.
The node supplies the paint. An icon source has no outline or paint layers.

`PathNode.geometry` supplies layout bounds. `PathNode.appearance` determines
which visible paints contribute to the separate paint bounds, including
conservative allowances for stroke caps and joins. The compiler caches
geometry by source identity, so changing paint can reuse the same `PathIR`.

The SVG path codec uses `path_parsing` to normalize shorthand, curves and arcs
into absolute move, line, cubic and close commands. Drawing after a close
starts an explicit contour. `PathIR` validates command structure and finite
coordinates, then estimates local bounds from endpoints and control points.
The [SVG exporter](../../canvas_svg_export/README.md) shares the path writer
and handles XML and export restrictions separately.

## Affine placement

World transforms compose as `parentWorld * local`. Node transforms remain
independent of bounds, fonts and visibility. `TransformSpace` determines how a
delta changes the local matrix.

| Space | New local matrix |
| --- | --- |
| Local | `local * delta` |
| Parent | `delta * local` |
| World | `inverse(parentWorld) * delta * parentWorld * local` |

A singular matrix can still render. Picking and edits that require a reliable
inverse fail when it is unavailable. `toColumnMajor4x4()` returns a copy so
platform code cannot mutate a node's transform.

## Serialization boundary

Scene v7 stores editable layers, geometry, appearance and resource references.
The host stores project metadata separately. Selection and history belong to
the editor session.

`decodeCanvasScene` checks the version and wire structure before generated
decoding can discard unknown fields. Geometry codecs validate individual
sources. Both public codecs validate scene integrity and prune unused image
assets. The [upgrade package](../../canvas_scene_upgrade/README.md) validates
historical formats separately and passes the final result through core.
