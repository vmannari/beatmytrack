# Menu navigation and first-frame latency

Settings, Profile, Track of the Day and Challenges showed their first moving frame within 2 to 5 ms of input on both desktop renderers. The previous menu took 224 to 394 ms to present the first frame on those routes. The player can change their selection again while a cold destination is preparing.

| Destination | First frame before, Compatibility / Vulkan | First frame after, Compatibility / Vulkan | Settled after, Compatibility / Vulkan |
| --- | ---: | ---: | ---: |
| Settings | 314 / 309 ms | 2 / 2 ms | 309 / 338 ms |
| Profile | 308 / 362 ms | 2 / 4 ms | 196 / 218 ms |
| Track of the Day | 239 / 224 ms | 5 / 5 ms | 203 / 202 ms |
| Challenges | 394 / 341 ms | 3 / 3 ms | 259 / 242 ms |

Times come from real button presses in a 1280 × 720 window on an RTX 3090. Each column uses one fresh offline process per renderer and the same ten-route sequence. **First frame** is the first completed draw after input. The test checks that the outgoing page has moved and the empty destination is still outside the viewport on cold entries. **Settled** requires the visible destination controls and a finished transition. The measurements also record time to first destination content and the largest frame interval. Individual cold script imports can still interrupt the animation. [All ten routes and Garage timings](evidence/menu-transitions-2026-11-22/timings.json) · [Compatibility first frames](evidence/menu-transitions-2026-11-22/compatibility.png) · [Vulkan first frames](evidence/menu-transitions-2026-11-22/vulkan.png)

Drafts previously showed its loading cover promptly, then took 2.58 / 2.76 seconds to display the browser. The browser now draws in 59 / 55 ms and the slide settles in 276 / 277 ms.

In a separate first-click test, the full Garage, including the interactive car and both reflections, improved from 2.04 / 3.03 seconds to 1.70 / 2.39 seconds. After idle preparation it took 114 / 124 ms. Re-entry reused the same studio. Both the pre-change control and the final run used the verified current prepared car and its matching generated identity key. Mobile Vulkan here ran on the desktop GPU. Physical Android latency and live network response times remain unmeasured.

## Changes

- **MN01.** Tab presses, swipes, race-mode choices and menu subpages share the live header and content viewport. Cached destinations activate during arrival. Cold destinations start moving the outgoing page immediately, load the requested controls after the first draw and count preparation time toward the slide. Replacing a pending selection restores the last drawn page and invalidates stale work.
- **MN02.** Draft browsing uses the lightweight Create controller. Editing, testing and publishing still load their respective tools on demand. Profile achievements, ranking, long licence documents and the Challenge creation form can acknowledge selection before constructing their contents. Rivalry preserves its standings position and waits for a presentable podium. An outstanding membership request shows progress on the originating control.
- **MN03.** Garage workshop panes and News open while the model or article prepares. On departure the actual showroom cancels pending camera and reflection draws. On return it resumes with its existing model and camera. A draw interrupted during preparation is repeated before the studio is marked ready.
- **MN04.** Native input tests cover both directions, multiple selections before one draw, cancellation, outgoing input isolation and a deliberately armed Garage camera with both reflection targets. The [scoped source and test patch](evidence/menu-transitions-2026-11-22/changes.patch) includes the changed file list and can be checked in reverse against the delivered sources.

## Verification

The ten-route test passed 92 checks in Compatibility and 94 in desktop Vulkan. Its headless run passed 88. Some checks apply only when a cold workshop has already allocated its reflection targets at the instant of departure. A separate case waits for all three targets on every native run. Race-mode input passed 104 checks per desktop renderer and Rivalry entry passed 61 per renderer. Other successful checks included the 68-check cold Garage workshop suite on both renderers, both disposable-backend Challenge workflows, 82 biome-selection checks, 17 headless swipe checks, 15 feature-lifetime checks and parsing all 621 shipping scripts.

The older Garage sidebar suite continues to report three camera-framing assertions also seen in its prior control. The navigation runs used isolated profiles. Reproduce the desktop route measurements from the repository root with Godot 4.7.2 and a separate test profile directory.

```powershell
$godot = 'C:/apps/Godot 4.7.2/Godot_v4.7.2-stable_win64_console.exe'
$results = Join-Path $env:TEMP ('bmt-menu-' + [guid]::NewGuid())
$env:APPDATA = Join-Path $results 'user'
$env:LOCALAPPDATA = Join-Path $results 'local'
New-Item -ItemType Directory -Path $env:APPDATA,$env:LOCALAPPDATA -Force | Out-Null
foreach ($renderer in 'gl_compatibility','mobile') {
    & $godot --path game --rendering-method $renderer --script res://tests/test_menu_transition_loading.gd -- "--output=$results/$renderer"
}
& $godot --headless --path game --script res://tests/test_editor_shipping_parse.gd
```
