# canvas_editor_flutter architecture

`CanvasEditorSurface` connects widgets and extensions to `EditorRuntime`.
The runtime owns edits and history. It uses an `EditorDocumentAdapter` to
read and replace the scene inside a source document. The application owns
persistence and external services. See the [package guide](../README.md) for
setup and examples.

## Which scene does each operation use?

| State | How it is obtained | Consumers |
| --- | --- | --- |
| Base | `adapter.getBase(source)` | Editable layers, object tree and scene JSON |
| Resolved | `adapter.resolve(source, context)` | Preview preparation and PNG handoff |
| Prepared | `input.prepare(services)` | Evaluation, painting and interaction geometry |

History tracks the full source document, including host metadata. A preview
uses the same `CoreServices` instance for preparation and evaluation.

For PNG export, `resolveSceneForOutput()` resolves the latest source, including
any in-progress edit. It prunes unused image assets and forwards the
`ResolvedScene` with its callback intact. Capture settings in the adapter
when resolving so later edits cannot change pending exports. The final
renderer prepares the snapshot once using its own services. The editor leaves
PNG sizing to the renderer so changes to the artboard during preparation
also affect the automatic output dimensions.

## Mutation model

Choose the operation by what changes. Each one works against the latest
source document in the active session or history.

| Operation | Behavior |
| --- | --- |
| `commitField` | Write a literal value through the registered `FieldCodec`. |
| `updateField` | Read the current base value, run the updater and write through the codec. |
| `applyEdit` | Apply a structural or custom `EditorEdit` to the base scene. |
| `applySourceEdit` | Update host metadata while preserving the base scene. |

`getField()` is a presentation read. It can reflect resolved or prepared
values. Use `updateField()` for changes that depend on the stored value.
A codec checks applicability, normalizes values and returns a transformed
scene without starting another commit.

For example, text and icon underlays are whole-list fields. The inspector
reads authored rows from the base scene and uses `getField()` for editability.
An update locates the underlay by stable ID in the latest list. A delayed
callback cannot edit the wrong item after reordering.

`applySourceEdit()` throws `StateError` if the callback changes the base scene.
A valid metadata change updates source and render listeners so resolution and
editability can refresh. The `document` listenable stays quiet when the base
scene remains equal.

## Transactions and history

The runtime resolves, prepares and evaluates a candidate before adopting it.
If preparation fails during undo or redo, the current document and both
history stacks remain intact.

`beginEditSession()` returns a callback that closes the session. Repeated
gesture updates can repaint while undo and redo are disabled. Closing records
one history entry if the document changed. `updateTransform()` requires an
active session and throws `StateError` outside one.

A gesture captures its target, starting transform, parent frame and anchor at
the start. It applies the total delta from that snapshot, so the result does
not depend on how often frames are published. Icon picking uses the transformed
layout square, including holes and view box margins. Shadows do not enlarge it.

## Resources and lifetime

`CanvasEditorSurface` creates and disposes its `FlutterTextPipeline` and
`FlutterImagePool`. It discovers required font families and asks the host
loader to register them. A font change clears cached measurements and
invalidates layout. Decoded images trigger repaint through the pool's
`revision` while saved image dimensions keep layout stable.

The runtime prunes unused assets when adopting or replacing the base scene
and resolving output. It does this after a complete edit so references in
nested nodes survive. Earlier history entries keep their own registries.
The host manages the underlying files and any references outside the scene.

## Extension order

`CompositeEditorExtension` processes the supplied list in order.

- The surface reads field codecs and surface features before attachment.
- Later codecs override earlier entries with the same field key. Surface
  features merge in order.
- Extensions attach in order. Actions and providers retain that order.
  The last non-null inspector field row builder wins.
- Extensions dispose in reverse order when the session ends.

The surface passes the merged codecs to the runtime. Hooks
that build providers, actions and inspector content can use state initialized
during `attach`.
