# Rally windows and bodywork

The Rally keeps its three-door hatch profile, two-tone roof and upright windscreen. Its six windows now use Volt’s laminated glass shader. The side panes have a shared cross-car curve, narrow satin mouldings, black seals and a split black pillar at the door shut. The simulated dashboard, seats and headrests sit higher in the Rally cabin. The mirrors use a separate reflective finish.

![Previous Rally and revised Rally in the same Garage views](evidence/rally-coachwork/garage-comparison.jpg)

[Studio view](evidence/rally-coachwork/studio.png) · [Production race view](evidence/rally-coachwork/race.png)

## Model changes

| ID | Change | Measurement |
|---|---|---|
| RCW01 | Fitted laminated glass, side mouldings, pillar facings and windscreen wipers. Front and rear screens keep their original openings and cross-car crowns. | All six panes passed winding, day/night isolation and restoration checks. The door and rear quarter windows share their sill and roof heights. |
| RCW02 | Pressed a rising shoulder into the doors toward the rear arches, tucked in the lower flank, and fitted rounded latch cups and convex mirror glass. | 622 side-skin render vertices moved over 0.1 mm. The maximum rise was 13.17 mm and the maximum recess was 32.42 mm in model coordinates before the vehicle’s 0.88 scale. |
| RCW03 | Rebuilt the body shadow, ten close-range reductions, stock and fitted assemblies, menu header, all 49 livery previews, catalogue and portraits. | The closest stock car went from 13,100 to 18,708 visible triangles (+5,608 or 42.8%). The Garage and the race both used the prepared geometry. |

The production sources are `compact_glazing.gd`, `compact_coachwork.gd`, `compact_detail.gd` and `car_visual.gd` under `game/vehicle`. The shared shader gained a cabin offset that defaults to zero. Its reviewed signature, prepared asset dependencies and race glass binding were updated with it. The 12 fitted source meshes live under `game/assets/vehicles/racing_simple_v1/compact/`. The source checkpoint includes the exact file inventory.

## Verification

| Check | Result |
|---|---|
| Garage, race, direct-construction comparison and prepared day/night materials | 15 checks passed on Compatibility and 15 on desktop Vulkan |
| Window geometry, clearances and lighting | 103 checks passed on Compatibility and 103 on desktop Vulkan |
| Shared-material regression | 139 Volt and 21 Super Rally checks passed headless |
| Prepared and source modular assemblies | 1,439 checks passed across the Rally kit catalogue |
| Fitted geometry, articulation, limits and wash mapping | 4,023 checks passed using the installed part meshes and 2,703 using the prepared assemblies |
| Prepared assets | 171 Rally checks and 1,188 full-bank checks passed |
| Native panel reproduction | All 12 meshes matched their surface buffers and bounds on a second bake. Every measured vertex was inside the published bounds. |
| Driving, parsing and pictures | 72 driving checks passed, 625 production scripts parsed and 67 imported textures matched their source digests. |

The first inspection found collapsed triangles at the middle of two side panes and undersized bounds on the mirror inserts. The final windows use an exact common center vertex. The revised panels and mirrors take their bounds from the finished mesh. An optional ducktail blade also had one face whose shading normals disagreed with its contour near the tip. The previous mesh reproduced the finding. The revised blade samples 20 stations around the section to match its end caps, increasing the fitted blade from 480 to 960 triangles. Physical Android rendering and performance remain unmeasured.

[Recorded commands, geometry measurements and local checkpoint](evidence/rally-coachwork/verification.json)
