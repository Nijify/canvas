# Versioning

Canvas packages follow [Dart package versioning](https://dart.dev/tools/pub/versioning).
Each published package has its own version, changelog and Git tags. A fix in
the editor can ship without a new core or renderer release.

## Compatibility

The public API includes exported Dart declarations, serialized model shapes
and behavior that callers can reasonably depend on. Treat a change as breaking
when in doubt.

Before `1.0.0`, use the Dart convention for pre-1.0 packages.

- `0.(x+1).0` may include breaking API or behavior changes.
- `0.x.(y+1)` adds backward-compatible functionality.
- `0.x.y+1` may be used for changes that leave the public API unchanged.

From `1.0.0` onward, use semantic versioning.

- **Major** releases may include breaking changes.
- **Minor** releases add backward-compatible functionality.
- **Patch** releases contain backward-compatible fixes.

The scene format version is independent of package versions. Dropping support
for a previously readable, valid scene is a breaking change.

## Publishing releases

Update each affected package's `pubspec.yaml` and `CHANGELOG.md` together.
Raise a dependency's minimum version when the package starts relying on a
newer release. Check the constraints in examples and unpublished packages too.

CI validates the workspace and runs publication dry runs. Maintainers publish
from the merged, tested commit. When several packages ship together, publish
only the affected packages in dependency order, starting with `canvas_core`,
then `canvas_renderer_flutter`, then `canvas_editor_flutter`.

For each package, work from its directory.

1. Verify that the required dependency versions are available on pub.dev.
2. Run the relevant analysis and tests, then `dart pub publish --dry-run`.
3. Review the dry run and publish with `dart pub publish`.
4. Tag the exact published commit and push the package-specific tag.

| Package | Tag |
| --- | --- |
| `canvas_core` | `canvas_core-v<version>` |
| `canvas_renderer_flutter` | `canvas_renderer_flutter-v<version>` |
| `canvas_editor_flutter` | `canvas_editor_flutter-v<version>` |

Several tags may point to the same commit. Always include the package name
because version numbers can overlap.

`canvas_scene_upgrade`, `canvas_svg_export` and the background-removal packages
use `publish_to: none` and remain available through Git or the workspace.
