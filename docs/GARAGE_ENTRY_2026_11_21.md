# Garage entry and first-frame quality

On the tested desktop, the fully prepared Garage now opens in 135 ms in Compatibility and 150 ms in Vulkan Mobile. These are times from pressing the real Garage tab to seeing the live, interactive workshop with the menu transition finished. An immediate first visit after launch still takes several seconds.

| First visit | Compatibility before | Compatibility after | Vulkan Mobile before | Vulkan Mobile after |
| --- | ---: | ---: | ---: | ---: |
| First available click | 2,677 ms | 2,393 ms | 3,370 ms | 3,108 ms |
| Click after a short menu visit | 1,718 ms | 517 ms | 2,257 ms | 622 ms |
| Click after background preparation finished | 694 ms | 135 ms | 732 ms | 150 ms |

Each cell is the median of three fresh processes on an RTX 3090 at 1280 × 720. The prepared room first drew at 85 and 134 ms. Preparing it in the menu took 1.97 and 2.83 seconds respectively. Returning from Settings took 14–20 ms. The short-visit probe requested a click at 1.5 seconds. Main-thread preparation delayed its dispatch until about 2.00 and 2.58 seconds in the updated project, compared with about 1.53 seconds previously. A cold click still pays for loading the Garage scripts and the renderer's first draws. Physical Android performance has not been measured. [Individual measurements, equipment and method](evidence/garage-immediate-2026-11-21/measurements.json)

## Implementation

- **GE01 — Reduce entry latency.** The menu starts bounded reads for the selected car, fitted parts and workshop after its first draw. Once input is idle, it builds one live showroom and compiles the page during native rendering. A tap transfers the existing car, room and reflection targets, including when the geometry is complete but its first draws are still in progress. Wash loads its tool photographs when opened. Tapping Garage uses a 120 ms menu slide.
- **GE02 — Preserve the workshop and car.** Background preparation uses the visible page's selection camera, statistics panel width and viewport dimensions. The main view and both reflection targets use 4× MSAA. Compatibility settles in two draws and Vulkan in four. A resize that invalidates the prepared frame keeps the loading cover in place until the new target is ready.
- **GE03 — Preserve interaction and ownership.** Held input, text entry, loss of foreground, profile and car changes, race startup and memory pressure interrupt optional work. A player who switches cars during entry receives the latest selection. An early tap does not need to wait for the other five car pictures.

The 18 final benchmark entries used the same prepared Rally base and workshop as their controls. All matched the original full-quality camera, 181 mesh nodes, 1172 × 423 main viewport and two 586 × 212 reflection targets. Separate first-frame checks covered all six fitted cars. The matched Compatibility images show the old settled workshop and the new first prepared frame. [Before](evidence/garage-immediate-2026-11-21/before-room.png) · [After](evidence/garage-immediate-2026-11-21/after-room.png)

## Verification

| Check | Result |
| --- | --- |
| First capture of all six fitted cars | 90 passed on each desktop renderer |
| Preload, transfer, input and ownership | 47 passed on each renderer and 48 headless, including the same-tick resize |
| Selected asset paths and changes, startup shell, Daily idle, worker cleanup | 122, 22, 27 and 29 passed |
| Opening tools, Super Wash, production script parsing | 15, 299 and 618 passed |
| Shared stock and customised car pictures in the final live project | 69 passed on each desktop renderer |
| Resized 1000 × 600 window | First adopted frame matched the settled frame on both renderers |
| Prepared workshop, catalogue and selection portraits | Source and image receipts passed |

Two older regression checks also failed with the preceding sources. The sidebar fixture expects the same orbit and zoom across three Workshop tab changes, and the legacy thumbnail-cache fixture expects an older Volt picture identity. Both controls and the updated run are retained under `build/garage-immediate-2026-11-21`.

The benchmark used `python run.py LABEL --renderer gl_compatibility mobile --dwell 0 1500 -1 --project SNAPSHOT` on matched source snapshots with the same car assets. The equivalent launcher and Godot probe can measure the current checkout. The renderer tests used the pinned Godot 4.7.2 binary with disposable offline storage. Final asset checks used `python scripts/check_garage_workshop.py`, `python scripts/check_garage_previews.py` and `python scripts/check_garage_selection_pictures.py`. [Benchmark launcher](evidence/garage-immediate-2026-11-21/run.py) · [Entry probe](evidence/garage-immediate-2026-11-21/probe.gd)

Runtime changes are in `game/core/app.gd`, `game/core/features/garage.gd` and the Garage page, preloader, opening and preloaded showroom, studio assets and style, car statistics, selection camera and preview cache under `game/ui`. The preload and warm-scheduling regressions live under `game/tests`. The project and client build identities and the six selection portrait receipts were refreshed. Four portrait PNGs were byte-identical. The two refreshed PNGs differed by at most one 8-bit RGB level and both texture imports were verified. The private source checkpoint, reversible patch, generated-version inputs and run logs are under `build/garage-immediate-2026-11-21`.
