# Rally camera, lighting and finish

November 22, 2026. The playable game now uses a 48° fixed Overhead camera. Woodland is the daylight reference and the stock Rally is the material reference. The same Rally, livery, track and simulation inputs appear on both sides of the comparisons.

[Compare the stills](evidence/rally-art-2026-11-22/comparison.jpg) · [Watch the 360° Garage rotation](evidence/rally-art-2026-11-22/garage-turntable.mp4) · [Watch a complete Woodland lap](evidence/rally-art-2026-11-22/woodland-lap.mp4)

## Art direction

* Lowering the race view from 56° to 48° exposes more of the car flank and marshal hut wall. The fixed 18° world yaw, orthographic projection and speed zoom preserve a steady approach to each corner. The separate Look ahead view still uses 56°.
* A warm side light casts the hut and tree shadows across the Pine verge. Cool ambient light at 0.43 lifts the shaded faces. Racing, the creator view and its surface previews share that light.
* The workshop frames the car lower and closer. A long reflection from an overhead light moves across the bonnet and shoulders during rotation. An opaque, dark blue-grey windscreen reflects the softer wall between fixtures. The paint response carries through fitted panels and livery shaders. Existing tyre roughness and wheel-contact shadows ground the car on the deck.
* Open Garage with the Rally selected to see the workshop. Drive a Pine race with the Overhead camera to see the daylight treatment. The supplied local demo also opens Woodland Bend in the current game. [Play Woodland Bend](../build/visual-corner-20261122/showcase/Play%20Woodland%20Bend.cmd)

## Loading and play

Measurements used Godot 4.7.2 and a GeForce RTX 3090. Each race-entry sample began in a fresh process and private offline profile after other desktop runs had warmed filesystem and driver caches. The starting and revised builds both used the refreshed Rally files for this comparison. The race measurement runs from pressing Race on Curvy until the completed countdown view is visible. The Garage measurement starts after the workshop has been prepared during menu idle time.

| Renderer | Previous race entry, two runs | Revised race entry, two runs | Prepared Garage tap to interactive |
|---|---:|---:|---:|
| Compatibility | 2.55, 2.45 s | 2.42, 2.52 s | 131 ms |
| Vulkan Mobile on desktop | 4.20, 4.24 s | 4.16, 4.00 s | 247 ms |

A first visit in the untouched workspace missed the prepared Rally because a driving-audio source hash had changed. Refreshing its two bases, 39 fitted modules and menu header restored reuse. All 42 Rally resources passed 239 source, key and assembly checks. The shipped track was a prepared-world hit in every timing sample. Earlier standalone revised launches also measured 4.63 s on Compatibility and 6.12 s on desktop Vulkan. Two matched launches per renderer cannot establish a cold-start target.

The Woodland film contains 510 native frames at 30 fps. The physics driver completed the lap in 2,040 ticks with zero contacts on both desktop renderers. The following Curvy laps ran in real time through the normal app, from a menu click to a completed lap, with a 60 fps cap. Frame intervals are wall-clock measurements between completed draws.

| Curvy run | Lap | Median frame | 95th percentile | Longest frame |
|---|---:|---:|---:|---:|
| Compatibility, previous look | 57.388 s | 15.8 ms | 30.6 ms | 35.9 ms |
| Compatibility, revised look | 57.388 s | 15.9 ms | 29.9 ms | 34.0 ms |
| Desktop Vulkan, revised look | 57.388 s | 15.8 ms | 30.6 ms | 35.1 ms |

The Garage framing check covered all six vehicles and passed 756 assertions. The camera-mode suite passed 2,875, camera shake passed seven, Garage preload passed 48 and the focused Rally finish and fitting check passed 35. The broader material suite reported the same Hovercraft canopy identification failure before and after. Some capture processes also reported retained resources during shutdown, after the images and lap result had been saved. Physical Android frame pacing and loading still need a device run.

[Raw measurements and media hashes](evidence/rally-art-2026-11-22/measurements.json)
