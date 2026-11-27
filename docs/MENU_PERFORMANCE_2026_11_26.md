# Menu startup and Garage selection

The first actionable sign-in screen appeared 64% sooner on desktop Compatibility. The longest frame during a Garage car change fell by 62% to 96% across all six cars. The initial review covered Weekly Rivalry, Track of the Day, Free Race, Challenges, biome selection, Drafts, Profile, Settings, Store and Garage. Their first visits after startup took 48–475 ms on Compatibility. Cold startup and car selection accounted for the largest waits.

## What changed

Sign-in can accept input as soon as the local account controller is available. A saved account still restores its identity before choosing a screen. The first race menu and the equipped car's live workshop take priority over inactive pages. Other page scripts warm while the menu is idle. The workshop transfers its original camera, car and two reflections into the Garage. A very early Guest press uses the existing restoring screen until the first destination is ready.

All six cars had been falling back to procedural construction. Four scenery shaders and five files for dust, audio and driving were invalidating the prepared car scenes. The build and runtime now exclude those specific inputs from the model keys and continue to validate geometry, materials and unknown inputs. The 12 stock assemblies, 260 kit modules and compact header model were rebuilt from source. Together the 273 files take 93,505 fewer bytes. A selection still draws its highlighted card before assembling the new car and playing the original 260 ms hide and 380 ms reveal.

## Native timing

Each column is the median of three fresh processes on an RTX 3090, using Godot 4.7.2, desktop Compatibility, a 1280 × 720 window and a 60 FPS cap. The same probe pressed the terms checkbox and Guest on the first rendered sign-in frame, then pressed Garage on the first available header. A usable workshop required the selected model, 4× MSAA and both floor and deck reflections. The table includes the engine's startup time. Runs used isolated returning-Guest records, offline services and disabled music. The first matched pair also saved screenshots.

| From launch | Before | After | Reduction |
|---|---:|---:|---:|
| First interactive sign-in | 14.31 s | 5.22 s | 63.5% |
| Guest reaches the navigation tabs | 14.74 s | 10.34 s | 29.8% |
| Immediate Guest entry reaches the live Garage | 14.93 s | 10.54 s | 29.4% |

With the header on screen, Garage took 194 ms before and 195 ms after. The full cold route still spends time preparing the workshop. The largest gain inside the Garage was Volt, which finished its entire reveal in 0.77 s, down from 3.82 s.

A separate pair with menu music enabled opened sign-in in 4.56 s, down from 12.24 s. Selecting Volt directly from Rally took 0.59 s, down from 3.35 s. Both processes used the dummy audio output. The input probe now stops its test playback before closing. Two verbose music-enabled repeats exited cleanly after an earlier intermittent MP3 decoder warning.

| Garage car | Press to first visible car, before → after | Reduction | Longest frame, before → after | Frame reduction |
|---|---:|---:|---:|---:|
| Kart | 1.45 → 0.65 s | 55% | 1,020 → 391 ms | 62% |
| Forklift | 0.90 → 0.30 s | 67% | 759 → 67 ms | 91% |
| Volt | 3.44 → 0.39 s | 89% | 3,199 → 127 ms | 96% |
| Hovercraft | 0.62 → 0.32 s | 48% | 452 → 151 ms | 67% |
| Super Rally | 0.55 → 0.30 s | 45% | 389 → 89 ms | 77% |
| Rally | 0.55 → 0.30 s | 45% | 386 → 86 ms | 78% |

## Appearance and verification

The sign-in images matched pixel for pixel on Compatibility and desktop Vulkan. On Compatibility, eight matched views cover sign-in, first Garage entry and every car after its reveal. A second set of eight used the Vulkan software driver on both builds and explicitly settled each model, camera and reflection. Across those 16 comparisons, at most 0.010% of pixels in any pair differed by more than eight levels in any 8-bit color channel. The comparisons used original-resolution PNGs. [Matched views](evidence/menu-performance-2026-11-26/matched-views.webp) · [Measurements and pixel differences](evidence/menu-performance-2026-11-26/measurements.json)

The prepared-asset preflight passed 1,188 checks across all 273 resources. The modular-car suite passed 2,065 checks comparing prepared and procedural assemblies. The dependency audit checked 211 builder references. Both desktop renderers passed all 95 navigation checks. Sign-in passed 16 checks, the startup shell passed 23, Rivalry entry passed 52, menu loading passed 27 and fault dialogs passed 95. The live production parser checked 630 scripts. In isolated restoration tests, a valid saved session opened Rivalry and an expired session opened sign-in. Each made one bootstrap request and one refresh against a local fixture.

Desktop Vulkan shared the GPU with another application. The revised build completed all six selections. Three selections in an original-build run exceeded the per-car deadline, and a second original run timed out before sign-in. These runs are recorded separately from the paired Compatibility timings. Physical Android performance remains unmeasured.

The separate 100 ms frame-gap target still failed on some menu slides. In a paired Compatibility repeat, first Garage entry had a 142 ms gap before and 125 ms after. First Weekly Rivalry entry had a 105 ms gap before and 108 ms after. On hardware Vulkan, all 14 race-menu transitions passed that check in the revised build, and first Garage entry recorded a 122 ms gap.

Three older probes also have reproducible control findings. The retired Garage-template test expects six hits from the former model bank. The selection-feedback test fails its zoom assertion in both builds. The popup suite expects the editor's object options to be a `PopupPanel`, while the existing editor provides an `HBoxContainer`.

To repeat the input timings, run the pinned engine with a fresh test profile and the following arguments. Add `--capture-views` for PNGs or `--music-on` to include menu music.

```text
--path game --rendering-method gl_compatibility --resolution 1280x720 --max-fps 60 --audio-driver Dummy --script res://tests/profile_menu_first_input.gd -- --output=<directory>
```

The task-only Git checkpoint is available locally under `build/menu-delay-20261126/review`. Run `git -C build/menu-delay-20261126/review diff HEAD^ HEAD` to review the changes against the original working files.
