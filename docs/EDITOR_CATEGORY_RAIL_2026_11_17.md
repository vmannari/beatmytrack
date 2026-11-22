# Category navigation restored after owner review — 17 November 2026

The owner rejected moving Road / Surfaces / Objects into the bottom dock and prefers the previous left menu. This revision supersedes MW01's category placement. The other MW02–MW04 workflow improvements remain.

| Requirement | Change | Acceptance |
|---|---|---|
| EN01 | Retain the original left-side icon-and-caption buttons and shared selected-card styling; remove bottom category tabs | Three labelled categories, matching preceding appearance at standard landscape sizes, no duplicate bottom navigation, each effective target at least 48 logical units |
| EN02 | Give contextual actions the full footer width and make Fit view avoid the rail again | Header/footer keep matching margins; context actions centre across the footer; rail clears both shelves at 1280×720, 960×540 and 960×432; library and selection remain usable |

The existing controller already constructs the prior rail. `editor_layout.gd` now preserves it instead of replacing its buttons and deleting the panel. Standard buttons retain their former 86×76 logical size and glyphs. On a short landscape with the library open, only their height compresses, using the existing compact glyph presentation and preserving a 48-unit target minimum. No controls are added.

`core/features/editor.gd` reserves the rail in the camera's fit rectangle. Object Done/Add more, labelled secondary selectors, the wider brush slider, thin right-side options, save/undo, geometry and persistence keep their current implementations.

The maintained workflow fixture now asserts the restored owner requirement instead of the rejected bottom-navigation requirement. A focused native fixture captures the four main states and reuses existing object gesture/undo/cancel transactions. Before images are copied from the rejected MW01 delivery; new views use isolated offline task storage. Physical Android and player testing are not performed by this revision. Existing kerb, localization and render-transition findings remain documented in the preceding reports.

Validation results, commands, screenshots and the task checkpoint are recorded below.

## Actual validation and delivery

- Native Compatibility: **513 checks / 0 failures**.
- Native desktop Mobile: **513 checks / 0 failures**.
- Production parser: **598 scripts / 0 failures**.
- Three landscape sizes, all three categories, expanded library, selected objects, caption visibility, centred full-width context, rail-aware camera fit, touch placement/reselection/drag/cancel and exact object Undo/Redo covered.
- 28 canonical native views, including four copied before views from the rejected footer-tab pass. These are desktop captures, not Android device validation.

The first native run found two one-pixel rail/shelf overlap failures due to rounding fractional button heights. Flooring the short-screen height preserves the original bounds assertions and all 48-unit targets. Its log, report and short-screen image remain in `validation/initial-rounding`.

Commands ran serially through `.tmp/editor-category-rail-20261117/validate.ps1`:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_category_rail_2026_11_17.gd -Graphical -RenderingMethod gl_compatibility -CommandTimeoutSeconds 240
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_category_rail_2026_11_17.gd -Graphical -RenderingMethod mobile -CommandTimeoutSeconds 240
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_shipping_parse.gd -CommandTimeoutSeconds 180
python .tmp/editor-category-rail-20261117/finalize.py
python scripts/checkpoint_editor_category_rail.py
```

[Rejected footer tabs](evidence/editor-category-rail-2026-11-17/before/02-surfaces-960x540.png) → [restored left menu](evidence/editor-category-rail-2026-11-17/gl_compatibility/02-surfaces-960x540.png). Also see [library](evidence/editor-category-rail-2026-11-17/gl_compatibility/03-library-960x540.png), [selection](evidence/editor-category-rail-2026-11-17/gl_compatibility/04-selection-960x540.png), and [short-screen library](evidence/editor-category-rail-2026-11-17/gl_compatibility/03-library-960x432.png).

[Delivery](evidence/editor-category-rail-2026-11-17/delivery.json), [image hashes](evidence/editor-category-rail-2026-11-17/native-images.json), [exact task checkpoint](evidence/editor-category-rail-2026-11-17/source-checkpoint.json) and [reversible patch](evidence/editor-category-rail-2026-11-17/source.patch) preserve the task's scope and validation limits. The shared Git index and preceding/concurrent work remain preserved. No task pin; wrapper standard retention applies.
