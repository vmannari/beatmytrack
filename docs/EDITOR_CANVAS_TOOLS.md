# Track editor canvas tools

## Continuing a road

Select a road section and tap the **+** beside the end you want to extend. Choose a piece from the circular picker, adjust the preview, then use the check mark to place it. Each plus has a 48 × 48 input target and a leader back to its endpoint. The plus stays on the outgoing tangent and moves farther along that line to clear reshape handles and labels. If the target cannot fit ahead of the road, use the footer action. The footer also offers **Add more**. With two open ends, that action uses the last end tapped or defaults to the forward end on a fresh body selection. Double-clicking or double-tapping an open endpoint still opens the picker directly. **ECT01**. [Two open ends at 960 × 432](evidence/editor-canvas-tools/gl_compatibility/06-both-ends-960x432.png)

[Continuation aligned with a 90-degree bend](evidence/editor-canvas-tools/bend-tangent.png)

## Adjusting an S-bend

**Forward span** measures the distance from entry to exit along the road's initial heading, including both straight ends. **Side offset** measures how far the exit shifts sideways. Each arrow follows its drag axis when the piece is rotated or flipped. Adjusting one dimension preserves the other. [S-bend handles in the editor](evidence/editor-canvas-tools/s-bend-handles.png)

## Road editing controls

The yellow check mark and red **Delete** button sit side by side at the active road. Delete discards an unplaced preview. On a placed road it removes the selected piece, and **Undo** restores it. Hover over an adjustment handle to read its name and measurement, or drag it to see the value update. [Road controls at 960 × 432](evidence/editor-canvas-tools/grouped-road-actions.png)

The footer groups the road materials, placement tools and connection tools. **Flip** sits beside **Snap** for curves, S-bends, hairpins and tapers. The illustrated road samples select asphalt or gravel, linked ends connect nearby roads, and stacked decks cycle through overlapping pieces. [Road footer at 960 × 432](evidence/editor-canvas-tools/road-footer-icons.png)

<details>
<summary>Toolbar artwork and ImageGen prompt</summary>

The built-in image generator produced one transparent sheet. Each sprite was cropped, centered in a 192-pixel cell, and imported with mipmaps. [Game-ready icon sheet](../game/assets/editor/road_tool_icons.png)

> Create a single production game UI sprite atlas, transparent background, 4 columns by 2 rows, eight isolated icons. Perfect even grid of equal square cells, one object centered per cell, clear transparent gutters. Landscape 2:1 sheet. Premium realistic 3D motorsport track construction editor inventory icons: physical PBR miniature objects, beautifully machined metal, charcoal rubber, bead-blasted alloy, teal enamel details, warm ivory edge lights, crisp readable silhouettes for a dark dock, restrained color. Close studio orthographic three-quarter camera and soft rim lighting consistent across the set. Fill each cell to 78% with comparable optical weight. Top row left to right: 1. a short slab of black asphalt racing circuit with a white dashed center line and red/ivory kerb on one edge. 2. A short slab of warm compacted gravel rally stage with two visible wheel tracks. 3. A single chunky upright U-shaped magnet made of teal enamel and bright silver metal pole tips. 4. Two opposing thick machined-metal bent directional arrows, one pointing left and one right, signifying mirror/flip. Bottom row left to right: 1. A short track extension piece with a prominent attached raised teal plus symbol. 2. Two clear interlocking oval chain links, one satin alloy, one teal. 3. Three separated stacked rectangular racetrack construction plates, with offset visible gaps and teal edge on top. 4. A compact metal workshop waste bin with a red lid. No words, no letters, no numbers, no frames, no tile backgrounds, no arrows except for the flip symbol, no glow, no floor. Designed to downsample crisply to 40 pixel icons.

</details>

## Painting surfaces

Hover over the canvas to see the selected brush at its actual width and snapped position. Touching the canvas shows the active tip while painting. Round and square brushes follow the ground projection. The square stroke follows the compiler's side bands and end caps, including on diagonals. A translucent fill lets you see road edges and terrain through the stroke. Retracing the same ground during one gesture keeps the tint even. Releasing a freehand stroke creates one Undo entry. **ECT02**. [Sand preview across grass and asphalt](evidence/editor-canvas-tools/gl_compatibility/05-stroke-across-road.png)

## Reading distances

In Road mode, the major grid interval equals the distance on the scale bar. Both axes follow the tilted ground plane, and the grid stays anchored to the world as you pan. The bar uses distances in steps of 1, 2 and 5 times a power of ten. Its measured span stays between 55 and 140 logical pixels across the supported zoom range. **ECT03**. [Road grid and scale](evidence/editor-canvas-tools/gl_compatibility/01-grid-1280x720.png)

## Matched desktop views

| State | Before | After |
|---|---|---|
| Selected road, 1280 × 720 | [Earlier controls](evidence/editor-canvas-tools/before/02-select-road-1280x720.png) | [Open-end control and footer action](evidence/editor-canvas-tools/gl_compatibility/02-select-road-1280x720.png) |
| Round brush hover, 960 × 432 | [Earlier canvas](evidence/editor-canvas-tools/before/03-round-brush-960x432.png) | [Projected brush outline](evidence/editor-canvas-tools/gl_compatibility/03-round-brush-960x432.png) |
| Square touch stroke, 1280 × 720 | [Earlier round caps](evidence/editor-canvas-tools/before/04-touch-stroke-1280x720.png) | [Square stroke and active tip](evidence/editor-canvas-tools/gl_compatibility/04-touch-stroke-1280x720.png) |
| Road grid, 1280 × 720 | [Earlier grid and ruler](evidence/editor-canvas-tools/before/01-grid-1280x720.png) | [Metric grid and scale](evidence/editor-canvas-tools/gl_compatibility/01-grid-1280x720.png) |

## Verification

| Check | Result |
|---|---|
| Canvas tools in the actual App, Compatibility and desktop Vulkan Mobile, 1280 × 720 and 960 × 432 | 251 checks passed per renderer |
| Road picker, both desktop renderers at both sizes | 240 checks passed per renderer |
| Brush preview compared with compiled square-brush raster | 154,880 cell comparisons, zero mismatches |
| Editor construction, Undo and practice workflow | 253 checks passed |
| Surface tools and paint modes | 53 checks passed |
| Illustrated category rail and compact footer, Compatibility | 503 checks passed |
| Production GDScript parsing | 622 scripts passed |

The graphical tests use disposable offline profiles and native mouse events and synthetic finger events. Pixel checks cover projected grid lines, scale length, brush extent, visible texture under the stroke, and even opacity on retracing. The before views use the task-start canvas, controller and paint code on the same fixture. Physical Android touch, rendering and performance remain unmeasured. [Compatibility checks](evidence/editor-canvas-tools/gl_compatibility/report.json) · [Vulkan checks](evidence/editor-canvas-tools/mobile/report.json)

The November 14 interaction fixture still fails three checks while looking for the former object-picker controls. The same three checks and subsequent missing-control error reproduced against the task-start sources. During development, the first canvas fixture used a dictionary key rejected by the document validator. The final fixture validates its input before opening the editor. Intermediate test runs also caught incomplete edits and changes to the shared App source during capture.

### Files and commands

Road continuation and brush drawing live in `game/editor/editor_canvas.gd`. The controller wires the footer action in `game/core/features/editor.gd`. Square brush geometry lives in `game/editor/surface_paint.gd`, and the grid and scale share `game/editor/canvas_scale.gd`. Focused tests are `test_editor_canvas_tools.gd`, `test_editor_road_picker.gd` and `test_editor_brush_footprint.gd`.

These commands use the pinned Godot 4.7.2 console executable with separate temporary `APPDATA` and `LOCALAPPDATA` folders. The road-picker runs redirected screenshots to a task-specific folder.

```powershell
$godot = 'C:/apps/Godot 4.7.2/Godot_v4.7.2-stable_win64_console.exe'
foreach ($renderer in 'gl_compatibility','mobile') {
    & $godot --path game --rendering-method $renderer --script res://tests/test_editor_canvas_tools.gd
    $out = [IO.Path]::GetFullPath(".tmp/editor-canvas-tools-20261122/road-picker/$renderer")
    & $godot --path game --rendering-method $renderer --script res://tests/test_editor_road_picker.gd -- "--review-out=$out"
}
foreach ($fixture in 'test_editor_brush_footprint','test_surface_modes','test_editor_workflow','test_editor_shipping_parse') {
    & $godot --headless --path game --script "res://tests/$fixture.gd"
}
```

The existing rail and footer fixture also ran through a scratch subclass redirecting its pictures to a temporary folder. The repository wrapper ran `-Action TestScript -ScriptPath res://tests/test_editor_shipping_parse.gd` for the pinned-engine parse check. [Scoped source checkpoint](evidence/editor-canvas-tools/source.patch)
