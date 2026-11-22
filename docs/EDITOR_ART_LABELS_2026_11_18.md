# Illustrated category icons and quieter footer — 18 November 2026

The owner's marked screenshot rejects the monoline replacements for the original side-menu artwork and the persistent instruction line above the road palette. Keep the left rail and the necessary category/tool names.

| ID | Change | Acceptance |
|---|---|---|
| AL01 | Reconnect the existing road, surfaces and objects PNG illustrations | Original coloured road, terrain-stack and tree/object artwork on the left; category captions and selected states remain; existing assets unchanged |
| AL02 | Remove routine guidance from the footer | Idle, preview, library and surface states have no persistent instruction row; normal tool footer is 64 logical units; temporary camera feedback, explicit hints, preparation status and save-error/Retry remain available |

Two runtime components change: `editor_button.gd` registers the existing surfaces illustration and fits compact category art above its caption; `editor_layout.gd` selects the original category assets and shows text feedback only when relevant to an active action/error. Loading can show its existing preparation status without repeating general road instructions. Header, left rail placement, tool captions, material previews, object workflows, input, history, geometry and persistence keep their existing implementations.

This supersedes EF03's monoline category direction and the earlier persistent road-guidance row. The original assets are reused; no raster editing, new artwork or dependencies are needed. No new player-facing strings or localization changes.

Native review uses an actual blank new track matching the owner's screenshot, road preview, short-screen expanded library, surface tools, explicit camera intent and a simulated save failure. It uses disposable offline storage and verifies no document/history changes from tool navigation. Device and player acceptance remain separate from desktop captures. Existing geometry, localization and render-transition findings are retained.

Validation, views and the exact task checkpoint are recorded below.

## Actual validation and delivery

| Check | Result |
|---|---|
| Actual offline App, Compatibility | 503 checks / 0 failures |
| Actual offline App, desktop Mobile | 503 checks / 0 failures |
| Production parsing | 598 scripts / 0 failures |
| Source/asset fence | Six unchanged final inputs across review: two runtime sources, native fixture and three reused PNGs |
| Native views | 21 canonical views: one preceding native before and ten after views per desktop renderer |

Review sizes: 1280×720 and 960×432. States: actual blank new track, curve preview, expanded object library, surface tools and simulated save error. Category buttons are clicked through the actual GUI; drawing resources/captions, viewport bounds, normal 64-unit footer, absence of persistent guidance, explicit camera feedback and save-error/Retry are checked. Tool changes leave the document and history exact. No physical Android, cutout/dp, performance or real-player validation is claimed.

The initial native review retained eight failures because the now-hidden feedback Label kept legacy geometry instead of its compact themed size. Eager sizing before theme/layout completion did not resolve them. Resetting hidden feedback to its current themed minimum in layout does; existing single-line and bounds assertions remain unchanged. Both failed logs/reports are retained in `validation/initial-hidden-label` and `validation/second-hidden-label`.

Commands ran serially through `.tmp/editor-art-labels-20261118/validate.ps1` using pinned Godot 4.7.2:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/review_editor_art_labels_2026_11_18.gd -Graphical -RenderingMethod gl_compatibility -CommandTimeoutSeconds 240
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/review_editor_art_labels_2026_11_18.gd -Graphical -RenderingMethod mobile -CommandTimeoutSeconds 240
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_shipping_parse.gd -CommandTimeoutSeconds 180
python .tmp/editor-art-labels-20261118/finalize.py
python scripts/checkpoint_editor_art_labels.py
python .tmp/editor-art-labels-20261118/verify_artifacts.py
```

[Before: monoline categories and routine road guidance](evidence/editor-art-labels-2026-11-18/before/01-road-960x540.png). This copied preceding review uses a closed track; it is not a matched blank-track/device control. [After: original icons, blank new track and one footer row](evidence/editor-art-labels-2026-11-18/gl_compatibility/01-new-road-1280x720.png), [compact library](evidence/editor-art-labels-2026-11-18/gl_compatibility/03-library-960x432.png), [surfaces](evidence/editor-art-labels-2026-11-18/gl_compatibility/04-surfaces-1280x720.png), [save-error feedback](evidence/editor-art-labels-2026-11-18/gl_compatibility/05-save-error-1280x720.png).

[Delivery](evidence/editor-art-labels-2026-11-18/delivery.json), [image hashes](evidence/editor-art-labels-2026-11-18/native-images.json), [source checkpoint](evidence/editor-art-labels-2026-11-18/source-checkpoint.json) and [reversible patch](evidence/editor-art-labels-2026-11-18/source.patch) record the task scope and limits. The shared Git index and preceding/concurrent work are preserved. Wrapper standard retention applies; recent/protected build data is not force-deleted and no task pin is added.
