# Thin editor command strips — 2026-11-17

The owner rejected the dominant right-side windows and requested a thin icon strip. This supersedes the expanded right popovers from EF04.

Plan before implementation:

| ID | Change | Acceptance |
|---|---|---|
| ER01 | Replace both right-side settings/document windows with one-column icon strips. | Width <=64 logical units; icon targets >=48; bounded between header/footer; no persistent headings, paragraphs or form rows. |
| ER02 | Material and shape icons open small labelled choice menus only on demand. Reuse existing command handlers/state. | Choice, cancellation, checked/disabled state and tooltips remain correct; no track change on opening/dismissing a menu. |
| ER03 | Remove duplicated Paint/Pan and document Save actions from the strip; retain the existing prominent header controls. Confirm destructive Clear. | Pan/Save remain available in the header; Clear cancel preserves exact document/history; confirmed Clear uses one Undo transaction. |

The strip uses the existing opaque shell and quiet icons. Bottom menus, labels, geometry, persistence and editor input remain. Source controls can remain hidden as command/state adapters, avoiding duplicated authoring logic. Before images are retained from the preceding native review, not a new device capture.

Implementation, native screenshots, exact commands/results and remaining limits will be recorded after validation. Physical Android touch size, cutouts and usability remain untested.

## Implemented presentation

The previous 306-unit right windows are replaced by 64-unit strips (about 79% narrower). The same 48x48 icon targets sit in one column with no permanent headings, paragraphs or input forms. Free-brush settings occupy four icons plus Close; document commands fit between the existing bars at the tested standard sizes. If a biome adds commands or the available height is shorter, the strip scrolls vertically.

Only one right strip can be open. Material and shape icons open labelled choice lists to the left, then dismiss after selection or cancellation. Their values, tooltips, accessible names and disabled/checked state mirror the existing controls. Scenery retains biome information in its tooltip. Save and Move view remain in the prominent header, avoiding duplicate controls in the strip.

`editor_icon_strip.gd` is a presentation adapter over the existing command controls. Their authoring callbacks remain on the editor controller; no new placement, painting, snapping or serialization path was added. The source controls are hidden and do not contribute to panel dimensions. Clear uses a distinct trash icon and confirmation; cancellation leaves the document/history unchanged, confirmation is a single Undo transaction. Clear is disabled while previews are pending. Preview-point removal/cancellation now refreshes admission immediately.

The popup placement handles embedded and desktop-native windows using the coordinate spaces documented for [Window.popup](https://docs.godotengine.org/en/stable/classes/class_window.html#class-window-method-popup). A moved desktop test window exercises native placement separately from the embedded screenshot review. This is not Android device validation.

## Validation and review

The native sequences pass **1,010 checks / 0 failures on each desktop renderer**. Surface editing passes **53 / 0**, the construction/practice-return workflow passes **253 / 0**, and the production parser passes **598 scripts / 0 failures**. The final five-input task fence is stable. All command/geometry/history assertions remain unchanged; task fixture corrections are recorded. Native tests exercise strip dimensions, touch targets, tooltips/accessibility names, choice opening/dismissal, actual brush changes, road-protection state, Clear cancel/confirm/Undo, pending-preview admission, mutual exclusion, scenery toggling and publication eligibility. The prior complete editing/naming/object transaction sequences are retained through the existing fixture inheritance.

Development controls are retained under `validation/`: the synthetic preview point initially used a Vector2 instead of the authored array representation; an initial native-popup test relied on a synthetic click after moving the OS window; a corrected fixture had an indentation error. No production geometry assertion or target limit was relaxed.

Native before views are retained from the preceding EF04 review. World/surface-art/controller changes outside the snapshotted task sources are not attributed to this strip revision.

Runtime scope: `game/editor/editor_icon_strip.gd` (new), `game/editor/editor_layout.gd`, `game/editor/editor_button.gd` (strip glyphs), and `game/core/features/editor.gd` (named command adapters and safe Clear). Supporting files: native strip fixture, report, status/plan notes and private source-checkpoint helper. The track format, geometry and input ownership remain unchanged.

P1: owner appearance and actual phone acceptance remain. Physical Android dp, cutouts, touch behaviour and keyboard interaction were not tested. P1: icon recognition and first-player usability require player testing. No AAA, phone-performance or game-wide menu acceptance is claimed. Existing unrelated findings remain in preceding reports. No owner-save/process, live service, confirmed import/export or deployment action is performed; standard retention remains and no task pin is added.

## Native evidence and commands

Before: [brush window](evidence/editor-strip-2026-11-17/before/13-brush-options-960.png), [document window](evidence/editor-strip-2026-11-17/before/12-document-menu-960.png).

After: [thin brush strip](evidence/editor-strip-2026-11-17/gl_compatibility/12-brush-strip-960.png), [on-demand material list](evidence/editor-strip-2026-11-17/gl_compatibility/13-material-choices-960.png), [Area strip](evidence/editor-strip-2026-11-17/gl_compatibility/14-area-strip-960.png), [document strip](evidence/editor-strip-2026-11-17/gl_compatibility/15-document-strip-960.png). Both 1280x720 and 960x540 are captured; the retained wide-landscape fixture also checks the workspace at 1560x720.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_strip_2026_11_17.gd -Graphical -RenderingMethod gl_compatibility -CommandTimeoutSeconds 300
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_strip_2026_11_17.gd -Graphical -RenderingMethod mobile -CommandTimeoutSeconds 300
# Headless regression entry points through the same wrapper:
# res://tests/test_surface_modes.gd
# res://tests/test_editor_workflow.gd
# res://tests/test_editor_shipping_parse.gd
python scripts/checkpoint_editor_strip.py
```

The native strip fixture includes embedded choice menus and a moved desktop window with native popups. The latter is opened programmatically for coordinate verification; it does not establish physical mouse/touch usability. No owner window or process is moved. Task-scoped source/image hashes and a reversible private checkpoint preserve preceding work and the shared index. Reopen the editor screen to build the new strips.

An intermediate reused-fixture desktop Mobile image lost the road visuals after a sequence combining Clear/Undo, window embedding changes and scenery preview toggling; exact document restoration still passed. The image is retained as `validation/intermediate-mobile-reused-fixture.png`. Final composition captures use a fresh valid fixture after the transaction test and restore the original scenery state. This task makes no geometry/render-transition repair claim; that transition remains a separate P1 qualification item.

Final evidence: 58 PNGs, including two retained before views, with hashes in `native-images.json`. Exact forward/reverse source checkpoint receipts and the task patch are provided alongside `delivery.json`.
