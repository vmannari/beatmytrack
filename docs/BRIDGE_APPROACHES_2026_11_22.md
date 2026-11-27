# Bridge approaches and rail detail

## Changes

- **BA01** seats the deck on the adjacent road's cut at each connected end, including offset and angled approaches. The deck meets the road at its surface height with a vertical normal. Matching asphalt grain and lighting carry through the join. Night City keeps the headlight response at road level and rejects light from below the raised deck. [Deck and markings](../game/track/creator_bridge_visual.gd) · [Road cut](../game/track/bridge_mouths.gd) · [Night lighting](../game/track/bridge_road.gdshader)
- **BA02** carries the adjacent ice texture into the first four metres of each Winter ramp, including reversed approaches. Desert retains the existing directional sand and shoulder blend. [Winter bridge texture](../game/track/winter_bridge_uv.gd) · [Sandstone bridge](../game/track/desert_bridge_visual.gd)
- **BA03** uses a narrow bevel and fitted ends on the steel rails, slimmer footed posts, and a continuous concrete fascia. The transverse stripes at the ramp crests are gone. The two-span intersection fixture uses 4,912 structural triangles, down from 7,568, on one mesh surface. [Steel and concrete profiles](../game/track/steel_bridge_visual.gd)

The join adjustments are limited to presentation geometry. The geometry regression verifies both collision grids and the track hash. The authored width and driving elevation come from the original span.

## Matched captures

The desktop captures use the same camera and track in each pair. The Pine, Night City and Winter comparisons show the entry in detail. An Underpass-derived fixture in Pine lighting exposes a triangular gap at a 5.63° join before the deck follows the road cut. The final captures include both ends and the full span in five biomes on Compatibility and desktop Mobile/Vulkan.

[Underpass close-up](evidence/bridge-approaches-2026-11-22/underpass-entry.png) · [Approach comparisons](evidence/bridge-approaches-2026-11-22/bridge-approaches.png) · [Bridge structure comparisons](evidence/bridge-approaches-2026-11-22/bridge-structures.png) · [Lane samples](evidence/bridge-approaches-2026-11-22/metrics.json)

| Largest RGB difference across six lane samples | Compatibility before → after | Desktop Mobile before → after |
| --- | ---: | ---: |
| Pine entry | 0.0974 → 0.0364 | 0.0408 → 0.0068 |
| Pine exit | 0.0590 → 0.0162 | 0.0211 → 0.0096 |
| Winter entry | 0.1336 → 0.0277 | 0.0838 → 0.0251 |
| Winter exit | 0.1837 → 0.0865 | 0.1025 → 0.0344 |

The samples straddle the mouth by 0.10 m on each side. Local texture and light variation contribute to the remaining differences.

## Verification

| Check | Result |
| --- | --- |
| Bridge mouth geometry on five biomes, including reversed and skewed approaches | 60 passed. The original deck fails 20 of the same checks. |
| Winter texture continuity across four headings and all approach directions | 320 passed |
| Winter bank and underpass join | 6 passed per desktop renderer |
| Bridge contacts and construction | 16 and 114 passed. Construction completed five laps without contacts. |
| Headlights, including the approach and underpass | 81 passed headless and on each desktop renderer |
| Road material blends and Winter environment | 117 and 100 passed |
| Production script parsing | 625 passed |
| Shipped race scenery, shader recipes and gate layouts | Regenerated and checked all 130 resources for 32 tracks |
| Installed versus freshly generated race scenes | All four sampled tracks match node, geometry, material and checkpoint signatures on both desktop renderers. Underpass, Slippery, and Over and under also match pixel for pixel. |

The existing Underpass coverage suite has two assertions that fail identically before and after this change. The existing Desert pixel suite has one entry sample over its threshold on each renderer. Its entry maxima match the original sources. The older asphalt ownership harness hits the same out-of-bounds index in both builds. Dusty's installed scene still differs from its freshly generated scene at six Compatibility pixels and five Mobile pixels, with identical difference counts and channel errors in the original bundle. The standalone bundle comparison also emits the same teardown warnings as its control.

Commands use the pinned Godot 4.7.2 console executable in `$engine` and separate local profiles under `build/bridge-visual`.

```powershell
& $engine --headless --path game --script res://tests/test_bridge_approaches.gd --audio-driver Dummy
& $engine --headless --path game --script res://tests/test_bridge_contacts.gd --audio-driver Dummy
& $engine --headless --path game --script res://tests/test_construction.gd --audio-driver Dummy
& $engine --headless --path game --script res://tests/test_headlights.gd --audio-driver Dummy
& $engine --headless --path game --script res://tests/test_editor_shipping_parse.gd --audio-driver Dummy
& $engine --path game --rendering-method mobile --rendering-driver vulkan --script res://tests/capture_winter_bridge.gd --audio-driver Dummy -- --approaches --check-joins --fresh-roads '--output-dir=res://../build/bridge-visual/winter-mobile'
& $engine --path game --rendering-method gl_compatibility --script res://tests/test_bundled_race_worlds.gd --audio-driver Dummy -- underpass slippery dusty 'over and under'
python scripts/bake_race_worlds.py --godot $engine
python scripts/bake_race_worlds.py --godot $engine --check
```

Full-size renders, fixture scripts and logs are in [the local evidence directory](../build/bridge-visual/). The graphical headlight run uses the original assertions with the capture destination set to this directory. The [source checkpoint](../build/bridge-visual/checkpoint/bridge-approaches.patch) passed forward and reverse application checks. Physical Android testing remains open.
