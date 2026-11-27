# Track editor tool dock

## What changed

- **TD01** gives Road, Surfaces, and Objects a shared charcoal dock with clear selection and action styles. The illustrated category rail remains on the left. Road material and construction actions are grouped, and surface swatches sit alongside the brush tools. [Shared layout](../game/editor/editor_layout.gd) · [Theme](../game/editor/editor_style.gd)
- **TD02** gives Objects a library with direct category tabs, adaptive filtering, larger rendered thumbnails, and a visible result range. Closing the library retains the last browsed category and page. Placement shows the active object preview, editable values, snapping, and Done. Selected objects expose labelled Copy, Multi-select, and Next object in a menu attached to Options. [Object library](../game/editor/object_browser.gd) · [Object controls](../game/editor/object_properties.gd) · [Preview rendering](../game/editor/object_thumbnail.gd) · [Options menu](../game/editor/editor_icon_strip.gd)
- **TD03** replaces the bridge style dropdown with six side-by-side cards. The picker highlights the current structure and the preview images show complete spans, baked directly from the production meshes at 256 × 96 per style. Choosing a style uses the existing preview, history, and draft paths. Both pickers permit camera movement while keeping authoring inputs paused. [Bridge gallery](../game/editor/bridge_style_picker.gd) · [Atlas baker](../art_sources/environment/bake_bridge_picker.gd) · [Controller](../game/core/features/editor.gd) · [Canvas input](../game/editor/editor_canvas.gd)

## Native views

| State | Before | After |
| --- | --- | --- |
| Object library at 960 × 432 | [Dropdown and previews](evidence/editor-tool-dock-2026-11-24/before-library.png) | [Category tabs and object cards](evidence/editor-tool-dock-2026-11-24/library.png) |
| Selected object at 960 × 432 | [Previous footer](evidence/editor-tool-dock-2026-11-24/before-selected.png) | [Object preview and editing actions](evidence/editor-tool-dock-2026-11-24/selected.png) |
| Bridge styles | [Previous dropdown](evidence/biome-bridges-2026-11-23/picker.png) | [Gallery on a placed span at 960 × 432](evidence/editor-tool-dock-2026-11-24/bridge-gallery.png) |

[Object placement](evidence/editor-tool-dock-2026-11-24/placement.png) · [Object options](evidence/editor-tool-dock-2026-11-24/options.png) · [Compact bridge toolbar](evidence/editor-tool-dock-2026-11-24/bridge-toolbar.png) · [Road tools](evidence/editor-tool-dock-2026-11-24/road.png) · [Surfaces](evidence/editor-tool-dock-2026-11-24/surfaces.png) · [Vulkan library](evidence/editor-tool-dock-2026-11-24/library-vulkan.png)

## Verification

| Check | Result |
| --- | --- |
| Running editor at 1280 × 720 and 960 × 432 in desktop Compatibility and Vulkan Mobile | 390 checks passed per renderer |
| Road picker and continuation in desktop Compatibility | 279 checks passed |
| Editor workflow | 271 checks passed |
| Bridge geometry and style contracts | 175 checks passed |
| Surface tools | 53 checks passed |
| Production GDScript parser | 630 scripts passed |

The native fixture covers browsing without edits, placement, Copy and Undo, orientation edits, bridge preview and placement, style Undo and Redo, a draft round trip, and a German category layout. All 72 new catalogue entries match the authored copy and preserve its placeholders across twelve languages. The repository-wide localization check still reports stale catalogue entries and encoding issues elsewhere in the workspace. Physical Android touch and rendering remain untested.

The focused regression is [test_editor_tool_dock.gd](../game/tests/test_editor_tool_dock.gd). The local source checkpoint is available at `refs/codex/editor-tool-dock-20261124`.

```powershell
$engine = 'C:/apps/Godot 4.7.2/Godot_v4.7.2-stable_win64_console.exe'
$review = Join-Path $PWD '.tmp/editor-dock-review'
foreach ($renderer in 'gl_compatibility','mobile') {
    $env:APPDATA = Join-Path $review "appdata-$renderer"
    $env:LOCALAPPDATA = Join-Path $review "localappdata-$renderer"
    & $engine --path game --rendering-method $renderer --audio-driver Dummy --script res://tests/test_editor_tool_dock.gd -- "--review-out=$review/$renderer"
}
& $engine --path game --rendering-method gl_compatibility --audio-driver Dummy --script res://tests/test_editor_road_picker.gd -- "--review-out=$review/road-picker"
foreach ($test in 'test_editor_workflow','test_bridge_styles','test_surface_modes','test_editor_shipping_parse') {
    & $engine --headless --path game --audio-driver Dummy --script "res://tests/$test.gd"
}
& $engine --path game --rendering-method gl_compatibility --audio-driver Dummy --script res://../art_sources/environment/bake_bridge_picker.gd -- "$review/bridge-styles.png"
& $engine --headless --path game --import --audio-driver Dummy
python scripts/localization.py check
```
