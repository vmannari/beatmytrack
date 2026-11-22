# Original five cars and redesigned Hovercraft

Rally, Super Rally, Volt, Kart and Forklift again use the models from immediately before the six-car redesign. Hovercraft keeps its redesigned hull, cockpit, twin fans and rudders. [Current lineup rendered in Godot](evidence/hover-retained/lineup.jpg)

**HR01.** Restored both original detail tiers, body kits, wheels, light geometry and sticker placement for the five cars. The Volt again uses its original wheel-arch suspension clearance and glazing. The Rally retains the bonnet repair that preceded the redesign.

**HR02.** Restricted the replacement model builder, mesh bank and offline authoring tools to Hovercraft. Its two source geometry streams and cockpit artwork reproduce byte-for-byte against the redesign checkpoint. Its canopy keeps the redesigned shader and studio reflection.

**HR03.** Rebuilt the prepared models and menu pictures for the mixed roster. Validation uses the previous five cars and the redesigned Hovercraft as separate references.

| Vehicle | Racing master triangles | Full-detail master triangles |
| --- | ---: | ---: |
| Rally | 13,100 | 97,668 |
| Super Rally | 45,150 | 80,892 |
| Volt | 19,037 | 114,644 |
| Kart | 16,322 | 72,544 |
| Forklift | 17,445 | 148,048 |
| Hovercraft | 19,934 | 46,976 |

All 551 prepared vehicle resources match their selected reference across 4,552 mesh instances. The comparison covers stored vertex and index buffers, distance levels, transforms, shadow settings and blend shape names. It covers the stock cars, fitted modules, Garage assemblies and Rally header template. The complete prepared-asset preflight also passed 2,267 checks.

The reference checker first reported 312 different kit paths because Godot assigns process-specific serial numbers to anonymous nodes. Matching those children by class and sibling index under their authored parent gave exact geometry with the same buffer and placement checks. [Comparison and commands](evidence/hover-retained/verification.json)

The actual Garage and race passed 56 checks on desktop Compatibility and 56 on desktop Mobile. The presentation suite passed 194 checks across both detail tiers, driving passed 72 checks and 600 production scripts parsed. All six stock header icons use the exact PNGs from their selected checkpoints, including the separately lit Super Rally icon. Catalogue and selection pictures were rendered from the restored roster. Physical Android testing was not performed.
