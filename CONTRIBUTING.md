# Contributing to Canvas

Small fixes, examples, documentation improvements and bug reports are welcome.
For a change to the public API, scene format or package boundaries, please
[open an issue](https://github.com/Nijify/canvas/issues) first so we can
discuss the use case and its effect on existing projects.

## Report a bug

Include the affected package and version, target platform, Dart or Flutter
version, what you expected and what happened. A small Dart example or a
minimal scene that reproduces the problem is especially helpful. For visual
issues, include a screenshot if possible.

## Set up the workspace

Use Flutter with its bundled Dart SDK. For the exact Flutter version and
checks used in CI, see the [workflow](.github/workflows/pages.yml).
Run these commands from the repository root.

```sh
flutter pub get
flutter analyze
```

To explore the editor, run the [example](packages/canvas_editor_flutter/example)
with `flutter run` from its directory.

## Choose a package

- Keep scene data, geometry and serialization in `canvas_core`. It must work
  without Flutter or `dart:ui`.
- Put Flutter painting, image resources, text layout and PNG output in
  `canvas_renderer_flutter`.
- Put interactions, history, tools and extension contracts in
  `canvas_editor_flutter`. Use `material_ui` for Material widgets in the editor.
- Keep historical scene upgrades in `canvas_scene_upgrade`.

Use public entrypoints when crossing package boundaries. Avoid imports from
another package's `lib/src/` directory.

## Test your change

Run the tests for the affected packages. These examples start at the repository
root and run each suite in its own directory.

```sh
(cd packages/canvas_core && dart test)
(cd packages/canvas_renderer_flutter && flutter test)
(cd packages/canvas_editor_flutter && flutter test)
```

If you change a generated core model, edit its source and regenerate the
checked-in files from `packages/canvas_core`.

```sh
dart run build_runner build --delete-conflicting-outputs
```

Review the generated diff and format the Dart files you changed with
`dart format`. For a bug fix, include a regression test when practical.
For serialization changes, check both loading an existing scene and
round-tripping it through the public codecs.

## Send a pull request

Keep the diff focused. Describe the change, how to try it and which checks
you ran. Update examples and the affected package's changelog for user-visible
changes. Flag any breaking changes and explain how callers can migrate.
See [Versioning](VERSIONING.md) for compatibility and release guidance.
