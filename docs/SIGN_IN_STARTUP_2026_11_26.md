# Time to first sign-in input

The first sign-in click took a median of **1.45 seconds on Compatibility** and **1.53 seconds on desktop Vulkan**. Seventeen of 18 fresh-profile launches met the two-second target. The one miss was 2.04 seconds on Compatibility. Four before-and-after pairs of the sign-in screen matched pixel for pixel.

| Windows renderer | Before, median of 4 | After, median of 9 | Reduction | Slowest after |
|---|---:|---:|---:|---:|
| OpenGL Compatibility | 4.21 s | 1.45 s | 65.7% | 2.04 s |
| Vulkan Mobile | 4.83 s | 1.53 s | 68.2% | 1.79 s |

The clock started immediately before creating the game process. On the first drawn frame, the probe sent a mouse press and release through the native viewport and checked that the consent checkbox toggled. The measurement ended when the parent process received that acknowledgment. Each run had fresh Windows user-data directories. The file system and graphics driver could reuse their system caches. Both versions used Godot 4.7.2, an i7-11700K, an RTX 3090, the normal Windows audio output and a 1280 × 720 window at 60 FPS. [Individual timings and test results](evidence/sign-in-startup-2026-11-26/measurements.json)

## What changed

A small entry scene draws the existing account panel and accepts input before loading the race, editor, Garage and other menu services. It retains the same form, account controller, consent and keyboard focus while the rest of the application starts. Guest can continue immediately. A saved session takes the original restoration route before the game chooses its destination.

The original artwork, fonts and translation catalogues load concurrently. The Windows project also supplies 36 of the pinned engine's compiled Vulkan shaders. The archive occupies 579 KiB. A private editor import installed all 36 entries byte for byte. A Windows test pack contained all 36, and a separate export fixture loaded all 12 shipping languages. These packaging checks used small test projects.

## Provider input and slow launches

With a loopback service holding its response for 2.30 seconds, all five sequential runs accepted the provider choice in **1.31–1.54 seconds**. A successful check dispatched one Google request. Choosing Guest, unchecking consent or receiving a service failure dispatched none. The fixtures exercised the normal controller and HTTP transport. Browser handoff used a local callback. Time spent in Google's account picker or completing authentication is outside the input measurement.

Under concurrent testing, one of five additional provider clicks took **2.21 seconds**. Separate diagnostic runs measured 2.29 seconds on Compatibility and 2.46 seconds on Vulkan. The slowest diagnostic launch took **7.07 seconds**, including **5.67 seconds in NVIDIA profile setup before any project script ran**. Godot enters this driver setup with either value of its OpenGL threading option. These observations leave the two-second target open under heavy contention. Physical Android timing remains unmeasured. [Godot's Windows OpenGL startup code](https://github.com/godotengine/godot/blob/4.7-stable/platform/windows/gl_manager_windows_native.cpp#L139)

## Appearance and navigation

Each original-resolution comparison covered 921,600 pixels. English and Finnish both matched exactly on both renderers. The Guest route opened the live Garage with its selected car, 4× MSAA, floor reflection and deck reflection. [Matched sign-in screens](evidence/sign-in-startup-2026-11-26/matched-sign-in.webp)

Two paired runs per renderer drove Guest and Garage with the off-screen test window kept eligible for foreground preparation. On Compatibility, launch to the live workshop took 7.14–7.75 seconds, down from 7.83–11.59 seconds. On Vulkan, it took 9.39–12.15 seconds, up from 8.42–10.24 seconds. Once the tabs appeared, the revised workshop was ready in 45–112 ms across the four runs. Other off-screen runs lost focus to concurrent workloads, which can pause Garage preparation. The measurements include both sets.

Native navigation passed 95 checks, consent and keyboard input passed 35, and the startup shell passed 23. Sign-in, outage handling, native Google callbacks, community safety and asynchronous saves passed another 101 checks. The production parser accepted 636 scripts. A valid test session reopened Rivalry without flashing sign-in. An expired session returned to the account page. Each made one local service check and one refresh.

The language suite reproduced the same 11 catalogue-count failures before and after. English has 2,995 entries and each other catalogue has 2,968. The remaining 291 checks passed. A fast-exit probe occasionally retained its final button sound at shutdown. The probe now stops its interface sounds while the mixer is running, and both renderer repeats exited cleanly.

## Repeating the input check

Run the pinned engine from the repository root. The test writes Guest records in its own fresh data directories. It clicks the first visible control and exits with a failure if the engine-start-to-input interval reaches 2,000 ms. To test the complete Guest route, replace `--sign-in-only` with `--cars=`. Add `--wait-at-sign-in` to check focus and consent across idle preparation.

```powershell
$run = Join-Path $PWD ("build/sign-in-check-" + [guid]::NewGuid())
$env:APPDATA = Join-Path $run 'roaming'
$env:LOCALAPPDATA = Join-Path $run 'local'
New-Item -ItemType Directory -Path $env:APPDATA,$env:LOCALAPPDATA -Force | Out-Null
& 'C:/apps/Godot 4.7.2/Godot_v4.7.2-stable_win64_console.exe' --path game --rendering-method gl_compatibility --resolution 1280x720 --max-fps 60 --script res://tests/profile_menu_first_input.gd -- "--output=$run" --sign-in-only --first-input-budget-ms=2000
```

Use `--rendering-method mobile` for desktop Vulkan. For an off-screen Garage test, add `--simulate-foreground` to exercise foreground preparation. The local task checkpoint can be reviewed with `git -C build/signin-two-seconds-20261126/review diff HEAD^ HEAD`. [Earlier menu and Garage improvements](MENU_PERFORMANCE_2026_11_26.md)
