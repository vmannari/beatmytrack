# Continue a road from its endpoint

Double-click or double-tap the small ring at an open road end. The circular picker shows all seven road pieces using the existing artwork and names. Choose a piece to preview it from that end. Use the existing check mark to place it, or cancel the preview. Close the picker with its centre button, Escape, or a click outside it.

| Requirement | Implementation |
|---|---|
| RP01 | Recognise two short taps at the same open endpoint in Road mode. Single taps keep selecting roads. Moving the pointer, a second finger, camera intent or a cancelled touch interrupts tap recognition. |
| RP02 | Place seven labelled choices around the point under the pointer. Shift the picker inward near screen edges and mark the actual endpoint if the picker moves. |
| RP03 | Use the selected endpoint's exact position, outward tangent and width. Recheck the endpoint when the user chooses a piece. Leave placement, validation and Undo to the existing road preview workflow. |

`editor_canvas.gd` recognises the gesture using the existing open-end data. `road_picker.gd` draws the circular menu and routes its controls. `core/features/editor.gd` opens the picker and passes the verified continuation pose to the canvas. At 960×432, the native preview exposed a clipped header when open-end issues were visible. `editor_layout.gd` now lets the track title shorten so Close stays on screen.

Translation uses the existing road names and Cancel label. The default double-tap interval is 400 ms. A completed circuit has no open ends for the picker, and a pending road preview must be placed or cancelled before opening another picker.

## Validation

| Check | Result |
|---|---|
| Actual desktop App with Compatibility | 173 checks passed |
| Actual desktop App with Mobile | 173 checks passed |
| Editor construction and practice workflow | 253 checks passed |
| Production script parsing | 599 scripts passed |

The native fixture uses disposable offline storage and exercises mouse input and synthetic native finger events at 1280×720 and 960×432. It checks all seven labelled choices and their bounds, exact tangent and width at both ends of a taper, cancellation, pinch interruption, placement through the check mark, connected ends and exact Undo. Physical Android testing was not performed.

The initial short-screen capture showed a clipped Close button when open-end issues were visible. The track title now shortens in that state. A later test clicked the actual check mark at low zoom and found that a nearby edit handle could take the press. The check mark now receives taps at its centre, while the surrounding adjustment targets remain available. The original capture and failed result are in `validation/`.

The pinned Godot wrapper ran these commands serially via `.tmp/editor-road-picker/validate.ps1`.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_road_picker.gd -Graphical -RenderingMethod gl_compatibility -CommandTimeoutSeconds 240
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_road_picker.gd -Graphical -RenderingMethod mobile -CommandTimeoutSeconds 240
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_workflow.gd -CommandTimeoutSeconds 240
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_shipping_parse.gd -CommandTimeoutSeconds 240
```

[Circular picker](evidence/editor-road-picker/gl_compatibility/01-open-end-1280x720.png) · [Short landscape](evidence/editor-road-picker/gl_compatibility/01-open-end-960x432.png) · [Continuation preview](evidence/editor-road-picker/gl_compatibility/02-continuation-preview-1280x720.png)

[Delivery receipt](evidence/editor-road-picker/delivery.json) · [Task checkpoint](evidence/editor-road-picker/source-checkpoint.json) · [Reversible source patch](evidence/editor-road-picker/source.patch)
