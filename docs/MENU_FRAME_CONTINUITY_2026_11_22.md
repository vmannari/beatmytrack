# Menu transition frame pacing

The first moving frame used to arrive quickly even when most of the slide happened in a single later draw. The native regression measures every presented frame from the button press through arrival, and continues for 350 ms after the destination is ready. It records both page positions, the time between draws, and when the full Garage can take input.

The Garage first-visit check begins at the first available tab after Guest sign-in. A workshop counts as live on the first frame that any part of its page is visible and the selected showroom is ready for interaction. The separate arrival time counts the frame where the slide finishes and the whole page is in place.

## What changed

- The restoring screen prepares menu scripts, the public car photographs, the selected workshop and the weekly podium's first native render. The Garage transfers its existing car, camera and both reflections. Its last image stays on screen during travel, and the native view resumes at the final size. The preloader checks for a change of player, vehicle, foreground state or available memory.
- Daily, Free Race and Challenges keep their real controls between visits. A parked page stops handling input. On return the page reconciles current selections and data. Weekly Rivalry reuses its existing podium and waits for the current membership, standings and car images before crossing into view.
- The two page bodies slide together. On a first Rivalry visit the outgoing page moves through the gap while the podium prepares, then continues from that position. A late draw advances the paired animation by at most one 30 Hz step. Reversing between race modes retains both pages' displayed positions and the fixed mode rail.

## Desktop measurements

Each original run was followed by the changed build on the same RTX 3090 at 1280 × 720 with a 60 FPS cap. The table shows the **longest interval between consecutive draws** on first entry. At 60 FPS the budget for one draw is 16.7 ms. [All paired measurements](evidence/menu-frame-continuity-2026-11-22/measurements.json)

| Destination | Compatibility before | Compatibility after | Vulkan before | Vulkan after |
| --- | ---: | ---: | ---: | ---: |
| Garage from the first available tab | 266 ms | 38 ms | 221 ms | 51 ms |
| Track of the Day | 227 ms | 17 ms | 213 ms | 21 ms |
| Challenges | 176 ms | 21 ms | 176 ms | 20 ms |
| Weekly Rivalry with three podium cars | 406 ms | 54 ms | 765 ms | 55 ms |

The first Weekly Rivalry slide reached its final position in 446 ms on Compatibility and 428 ms on Vulkan, down from 2.35 and 3.85 seconds. Both renderers showed 18 distinct movement steps. The regression also covered two full laps of the four race modes and changing the selection during a slide.

All 58 visits passed the frame and motion checks across twelve fresh processes. The largest jump in a single draw fell from 98.8% of the viewport on both renderers to 9.2% on Compatibility and 9.0% on Vulkan. The longest post-arrival interval across all routes fell from 827 to 35 ms on Compatibility and from 927 to 43 ms on Vulkan.

On the Guest-to-Garage route both renderers showed 17 movement steps, up from two. The arriving workshop first became visible with its real car and both reflections at 48 ms on Compatibility and 63 ms on Vulkan. Previously the live workshop took 2.00 and 4.06 seconds. The new page settled at 315 and 328 ms. Returning to an already visited Garage also uses the longer, smoother slide.

After deliberate eviction of the prepared workshop, the Garage slide still finished in 292 ms on Compatibility and 297 ms on Vulkan. The interactive car and both reflections returned 69 and 101 ms later. The longest draw interval during that recovery was 35 and 34 ms respectively.

Preparing the menu before input adds launch time. On those same two Guest-to-Garage runs, the first interactive sign-in screen appeared in 7.80 seconds versus 4.64 seconds on Compatibility, and 9.41 seconds versus 5.14 seconds on Vulkan. These are Windows source-checkout timings from fresh profiles. Physical Android performance and live service response times remain unmeasured.

One pinned measurement checkout exercised procedural car construction because its vehicle sources and baked model were from different revisions. The live Rally asset passed its source and identity checks at final verification. The podium's stock and fitted Rally comparisons matched the original meshes, material uniforms, transforms and camera framing with both a valid baked car and the current-source fallback.

## Reproducing the measurements

Set `$godot` to the Godot 4.7.2 console executable and run from the repository root. Use a fresh results directory and process for each sample on both `gl_compatibility` and `mobile`. The launch scenario uses the ordinary Guest sign-in control and Garage tab. The evicted scenario exercises recovery after the prepared workshop has been released. The race scenario uses a populated offline week and real mode buttons.

```powershell
$renderer = "gl_compatibility"
$scenario = "race"
$results = Join-Path $PWD "build/menu-frames/$renderer-$scenario"
$env:APPDATA = Join-Path $results "roaming"
$env:LOCALAPPDATA = Join-Path $results "local"
New-Item -ItemType Directory -Path $env:APPDATA,$env:LOCALAPPDATA -Force | Out-Null
& $godot --path game --rendering-method $renderer --resolution 1280x720 --max-fps 60 --script res://tests/test_menu_frame_continuity.gd -- "--scenario=$scenario" "--output=$results"
```

On each renderer, menu navigation passed 95 checks, race-mode input passed 122, Weekly Rivalry first-visible readiness passed 69, and Garage preload and ownership passed 51. The Garage checks exercise saved paint, both reflections, resizing, interrupted preparation and memory eviction. The focused Daily suite passed 40 checks, including account and server changes while a page or a request was parked. All 622 production scripts parsed. Five Free Race list assertions covering score-panel height and scrolling also failed on the pre-change checkout.
