# Minimal editor workflows — 17 November 2026

## Assessment and direction before implementation

This revision responds to the owner's rejection of the editor's usability after the icon-strip pass. It supersedes that pass's navigation composition, not its safe input, history or track data contracts. Findings are heuristic source/native-image assessments, not observed novice behaviour.

The five principal remaining problems are separated navigation islands, competing Select/Place states despite automatic occupied-object selection, too many simultaneous selection actions, equal emphasis for advanced paint modes, and a whole-document destructive command inside brush settings. The corresponding improvements are one bottom workspace, intent through picking/selection, a small set of primary object actions, progressive paint-mode disclosure, and a correctly grouped Clear command.

The governing evidence is [NN/g's progressive disclosure guidance](https://www.nngroup.com/articles/progressive-disclosure/): expose the primary workflow and give secondary features one identifiable entry. [Android's touch-target guidance](https://support.google.com/accessibility/android/answer/7101858?hl=en) recommends at least 48dp effective targets. We retain a 48-logical-unit minimum; physical dp and cutout acceptance require a phone. Whether bottom category placement and the proposed primary/secondary split improve novice performance is a design hypothesis requiring player testing. Existing research and complete journey assessment remain in [the main plan](track_editor_ux_plan.md).

## Cohesive interaction model

- Header: document name/rename, reversible history, camera controls, document actions, save status, Save, prominent Test, exit. Naming and first-save protection remain unchanged.
- Bottom workspace: always-visible Road / Surfaces / Objects navigation at the left, contextual tools centred in the remaining space. Categories retain their bottom position when the temporary object library expands. No independent left-side window.
- Road: choose a section, aim/reshape its preview directly, confirm on the canvas. Selected sections retain their geometry controls and independent-neighbour semantics.
- Surfaces: choose the material; default Free painting is immediate. A single labelled mode selector offers Free, Area and Line. A wider size slider replaces the tiny slider and adjacent step buttons. Area uses one material selector so its point actions stay visible. Advanced brush settings use the existing thin right strip. Point removal and cancellation stay with the visible Area controls (Line retains these in its options strip); Clear belongs to the document menu.
- Objects: enter the library, filter with one labelled category selector, choose an asset, aim/release to place repeatedly. Tap an occupied object to select it without adding a duplicate. Selection exposes size, orientation, Add more, Delete and Done; its asset button opens the library. Copy, multi-select and overlap cycling use one options entry. Done leaves an idle selection tool that cannot stamp empty ground and cancels an unfinished object run. Line assets expose Single / Line / Curve / Road edge in one placement selector rather than four competing tiles. The new Add more action has translations in all twelve current catalogues.
- Adjustments: Back returns to object actions; category buttons remain available. Escape first dismisses an open menu/library or adjustment, then cancels current intent. One dismissal must not also discard unrelated work.
- Camera and undo retain existing single-pointer override, two-finger navigation, preview-aware cancellation and exact committed history.
- Test/return, automatic navigation, publication validation, autosave/recovery and saved-track format retain existing implementations. No local creation restrictions are added.

## Interaction specification

| Initial state | Action | Immediate feedback / result | Cancel | Undo / edge cases |
|---|---|---|---|---|
| Any tool | Choose category | Selected tab and contextual tools change in one dock | Existing pointer transaction rolls back before switch | Tool choice creates no history; existing per-tool pending state remains |
| Objects library | Choose asset | Library collapses; asset, orientation and size identify placement intent | Done ends placement; Escape closes library first | Choosing creates no document/history change |
| Placement | Press/aim/release empty ground | Existing preview follows aim; one object commits on valid release | Cancelled touch, second finger or release over UI rolls back | One Undo per placement; existing admission limits retained |
| Placement/idle | Tap occupied object | Existing selection outline and selected actions replace placement | Cancelled touch does not select | No extra object or history entry |
| Selected object | Add more | Reuses exact selected asset/settings as placement brush | Done returns to idle selection | Selection itself stays exact; subsequent placement gets one history entry |
| Selected object | Options | Thin strip exposes Copy / Multi-select / Next object | Close or Escape dismisses without changing selection | Each command reuses existing handlers and history |
| Placement/selection | Done | Idle selection; no selected object and no empty-ground stamping | No pending edit committed | No history entry; selection can be re-entered by tapping |
| Paint | Choose mode | Label and contextual controls change; preview policy is preserved | Selector dismissal changes nothing | Mode choice creates no history |
| Area preview | Remove point / Cancel / Place | Existing preview updates, disappears or commits | Cancel clears pending area only | Existing preview-aware Undo and single commit retained |
| Document options | Clear map | Existing explicit confirmation; pending preview blocks command | Cancel preserves exact document/history | Confirm is one transaction; Undo restores exact document |
| Menu/adjustment | Escape | Dismiss only top editor layer | Does not cascade into canvas changes | No history change |
| Invalid operation | Existing admission/validation rejects it | Actionable feedback remains in dock | Return to previous valid state | No partial commit |

## Prioritised backlog and acceptance

| ID / priority | Current → proposed | Principle / benefit | Complexity / risk | Acceptance / components |
|---|---|---|---|---|
| MW01 P0 | Separate bulky category rail → categories inside one bottom workspace | Spatial stability, recognition; canvas freed from left window | Medium / layout clipping | Three labelled 48+ targets always available; matching shelf margins; active group centred within context region; no overlap at 960×540, 1280×720 and wide landscape. `editor_layout.gd` |
| MW02 P0 | Select/Place pair and eight simultaneous selection actions → pick/tap intent, Done, Add more, primary edits and one options strip | Consistency, error prevention, economy | Medium / selection regression | Occupied tap never duplicates; Done cannot stamp; Add more retains all settings; advanced commands reachable, undo exact. `object_properties.gd`, controller, layout, strip |
| MW03 P1 | Three paint-mode tiles and duplicated point controls / misplaced Clear → one mode selector, contextual points, document Clear | Progressive disclosure, grouping | Low / preview lifecycle | All three modes work; cancellation exact; 48+ targets; Clear confirmation/Undo unchanged and unavailable during preview. Controller, strip |
| MW04 P1 | Escape clears several intentions at once → dismiss open layer first | Reversibility, predictability | Low / keyboard routing | Options/library/adjustment close without deselecting or editing; subsequent Escape retains existing canvas cancellation. Controller, layout |
| MW05 P2 | Unverified novice speed and phone ergonomics | Evidence over aesthetic claims | Player/device study | Observe first closed track, finding advanced actions, accidental stamps, thumb reach, cutouts and frame pacing; do not claim two-minute or AAA acceptance from scripted checks |

## Validation and delivery

Baseline native images are copied from the preceding strip delivery, with their provenance retained; new captures use an isolated offline App and task-specific storage. Prior kerb, translation and intermittent reused-fixture Mobile preview findings remain open unless separately reproduced and repaired. No phone validation has been performed.

## Before / after task assessment

Counts below refer to visible actions or deliberate scripted inputs, not measured completion time.

| Task | Preceding UI | This revision | Trade-off |
|---|---|---|---|
| Choose category | Separate three-card window on the canvas | Three labelled tabs in the bottom workspace | Road tools may scroll on smaller than tested viewports |
| Edit selected crate | Nine visible controls including Select, Place, Copy, Multi-select and Next object | Seven: asset/library, Add more, Done, size, angle, Delete, options | Copy / multi-select / overlap cycle take one extra options tap |
| Finish object work safely | Select remains selected; deselect by empty tap or keyboard | One explicit Done action | No empty-ground stamp after Done; repeat placement still available through Add more |
| Choose library family | Eight categories in a horizontal scrolling row | One category selector with labelled choices | Two taps to choose a family, with every available family in one list |
| Choose barrier placement | Four simultaneous Single / Line / Curve / Road edge cards | One labelled placement selector | Two taps to choose; existing run geometry unchanged |
| Paint with default brush | Four materials, three modes, size text, minus/tiny slider/plus and options | Four materials, one mode selector, size text, wider slider and options | Area/Line take two taps to choose; default free painting stays immediate |
| Remove point / cancel Area | Visible footer actions repeated in a right menu | Footer actions only | No duplicate entry points |
| Clear entire track | Brush options → Clear → confirm | Document options → Clear → confirm | Same three decisions, correct document grouping and existing admission |
| Dismiss an editor layer | Escape could dismiss UI and discard selection in one action | First Escape dismisses only the open strip/library/adjustment | A second Escape intentionally reaches the canvas |
| Test a valid track | One prominent Test action | Same one action | No new publication or local-creation restriction |

## Implementation boundaries and retained risks

The five runtime files are `core/features/editor.gd`, `editor/editor_layout.gd`, `editor/object_properties.gd`, `editor/object_browser.gd` and `editor/editor_icon_strip.gd`. Commands, authoring state and geometry remain in their existing owners; strip icons still invoke the original handlers. One material-selector factory supplies both context and advanced choices. No geometry, compiler, track serialization or publishing-service format changes are needed. The controller's preceding service refactor and concurrent project/car work are retained.

The new native regression fixture is `tests/test_editor_workflows_2026_11_17.gd`; it reuses the existing real App fixture and touch transaction tests. `tests/test_surface_modes.gd` now drives the labelled mode selector and verifies wider-slider precision/bounds, retaining its original paint/serialization/Undo assertions.

Initial native controls found one reparenting error (library Close was moved in the wrong container) and eight width failures on 960-wide landscapes. The fix derives tool space from the intended viewport width rather than an already-expanded container, reduces size-control chrome and discloses object categories/placement and Area material choices progressively. Initial logs, width screenshot and failed report are retained. The subsequent preliminary native run passed 800 checks before expanded final coverage. No assertion was relaxed to accept overflow.

Expanded coverage then exposed three compact-row failures: an unfinished barrier run's hint survived Done and followed subsequent asset choices. The implementation now clears obsolete hint generations when the tool/placement intent changes, and Done explicitly discards unfinished run state. The original compact-height acceptance is retained; the final native suites pass 1,018 checks with no failures per desktop renderer.

## Acceptance review

| Requirement | Implementation status | Measured result / remaining limit |
|---|---|---|
| MW01 — one minimal workspace | Implemented | No separate category panel; matching header/footer margins; normal object/surface dock 64, library 132, road with guidance 91 logical units. Native checks at 1280×720, 960×540, 1560×720 and 960×432. Active actions centre in their contextual region while category positions retain the bottom baseline. |
| MW02 — clear object intent | Implemented | Pick → placement; occupied tap → selection without duplication; Done → safe idle; Add more retains encoded settings. Copy exact Undo, cancellation, UI-release safety, drag-to-aim, rotation isolation and existing container/jump/span/custom-length transactions covered. |
| MW03 — progressive paint/document controls | Implemented | All three modes retained; Area's material/point controls stay visible; wider 112-unit slider uses the existing 0.5m step and range. Clear moved to document options, blocked during previews, confirmed and exactly undoable. |
| MW04 — one-layer dismissal | Implemented | Escape closes strip, library or property adjustment without losing selection or changing the document; subsequent canvas cancellation remains available. |
| MW05 — player/device acceptance | Pending | No physical Android run, dp/cutout certification, TalkBack trial, performance measurement or observed two-minute novice result. |

## Native visual evidence

The baseline is the preceding Compatibility strip delivery, not a new Android capture.

| State | Before | After (Compatibility) |
|---|---|---|
| Surface editing | [Separate rail and crowded brush controls](evidence/editor-workflows-2026-11-17/before/02-surfaces-960.png) | [One workspace and larger direct slider](evidence/editor-workflows-2026-11-17/gl_compatibility/02-surfaces-960x540.png) |
| Library | [Scrolling category tabs](evidence/editor-workflows-2026-11-17/before/03-object-picker-960.png) | [Category selector and stable bottom navigation](evidence/editor-workflows-2026-11-17/gl_compatibility/03-library-960x540.png) |
| Object selection | [Select/Place and all selection actions together](evidence/editor-workflows-2026-11-17/before/05-object-selected-960.png) | [Asset, Add more, Done, direct properties and secondary options](evidence/editor-workflows-2026-11-17/gl_compatibility/05-selection-960x540.png) |

Additional views cover the [thin object strip](evidence/editor-workflows-2026-11-17/gl_compatibility/06-object-options-960x540.png), [Area preview](evidence/editor-workflows-2026-11-17/gl_compatibility/08-area-preview-960.png), [barrier placement](evidence/editor-workflows-2026-11-17/gl_compatibility/10-place-barrier-960.png), [road preview](evidence/editor-workflows-2026-11-17/gl_compatibility/11-road-preview-960.png), four landscape sizes and the desktop Mobile renderer. Review images preserve the actual game materials; they are not mockups.

## Remaining work by severity

- **P1:** Real Android and first-time-player review of thumb reach, labels, family/placement dropdown discovery and icon-strip scrolling. Determine whether removing primary Copy/Multi-select saves enough attention to justify the extra options tap. Observe mistakes and recovery, not just success time.
- **P1 retained:** The previous reused-fixture Mobile road-visibility observation needs an independent render-transition investigation. This task's final fresh-fixture views contain the road, but that does not establish a repair of the earlier observation. The broader six kerb geometry failures and two localization-suite failures remain outside this menu slice.
- **P2:** At widths below the tested range, unusually long translations and advanced road actions can require horizontal scrolling. Test on actual supported phones before claiming universal readability. New Add more translations have automated coverage, not professional linguistic approval.
- **P2:** Measure first closed track and test/return with new and experienced players; the two-minute target and subjective enjoyment are not established by automated interaction counts.

No geometry/persistence migration, owner-save/process operation, live service call, confirmed import/export, deployment or main-index staging/commit was performed. Wrapper standard retention ran; recent/protected build data remains above its target and was not force-deleted. The private checkpoint verifies exact forward/reverse restoration and preserves concurrent work.

## Commands and actual results

All engine commands use the pinned Godot 4.7.2 through the repository wrapper. The five main cases ran serially through `.tmp/editor-workflows-20261117/validate.ps1` to avoid competing wrapper/import operations.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_workflows_2026_11_17.gd -Graphical -RenderingMethod gl_compatibility -CommandTimeoutSeconds 300
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_workflows_2026_11_17.gd -Graphical -RenderingMethod mobile -CommandTimeoutSeconds 300
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_surface_modes.gd -CommandTimeoutSeconds 300
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_workflow.gd -CommandTimeoutSeconds 300
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_shipping_parse.gd -CommandTimeoutSeconds 300
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_workflow_menus_2026_11_17.gd -Graphical -RenderingMethod gl_compatibility -CommandTimeoutSeconds 180
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_workflow_menus_2026_11_17.gd -Graphical -RenderingMethod mobile -CommandTimeoutSeconds 180
python .tmp/editor-workflows-20261117/check_copy.py
python scripts/test_localization.py
python .tmp/editor-workflows-20261117/check_localization_controls.py
python .tmp/editor-workflows-20261117/finalize.py
python scripts/checkpoint_editor_workflows.py
```

| Check | Actual result |
|---|---|
| Real offline App / Compatibility | 1,018 checks, 0 failures |
| Real offline App / desktop Mobile | 1,018 checks, 0 failures |
| Surface modes, paint transactions and serialization | 53 checks, 0 failures |
| Editor geometry, undo and practice/return workflow | 253 checks, 0 failures; two practice entries complete |
| Production script parsing | 598 scripts, 0 failures |
| Final labelled dropdowns / Compatibility and desktop Mobile | 89 checks, 0 failures each; ten additional native views per renderer |
| New action in all twelve catalogues | 26 scoped checks, 0 failures |
| Full localization suite | 15 tests, 2 failures: stale inventory and Node3D extraction; same failures in the read-only preceding-source control |

The focused dropdown fixture separately captures library family, object placement/variant, paint mode and Area material lists at 960×540 and 960×432. Its exact result and native-image manifest are in [delivery.json](evidence/editor-workflows-2026-11-17/delivery.json). Logs and original rejected controls are under [validation](evidence/editor-workflows-2026-11-17/validation/). These checks do not certify full publication-service operation, all localization or Android hardware.

The first focused dropdown run found Area's material popup using the default yellow style and failing viewport bounds twice. One final `EditorStyle.popup` integration applies the same opaque editor menu style as the other selectors. The focused follow-up passes 89 checks on each desktop renderer. This presentation follow-up occurs after the 1,018-check main suites; both main-suite and final source fences are retained explicitly. The main interaction commands, input handling and document state are unchanged by this final popup styling call. No bounds assertion was weakened.

[Source checkpoint](evidence/editor-workflows-2026-11-17/source-checkpoint.json) records the task-only file hashes, exact forward/reverse patch checks, private commit and shared-index hash check. The [patch](evidence/editor-workflows-2026-11-17/source.patch) contains this slice only; pre-existing editor/controller/vehicle/backend edits remain outside it. [Delivery receipt](evidence/editor-workflows-2026-11-17/delivery.json) records the final source fence and [native images](evidence/editor-workflows-2026-11-17/native-images.json) record dimensions/hashes and provenance.
