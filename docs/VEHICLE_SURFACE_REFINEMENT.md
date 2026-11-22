# Vehicle surface refinement

The accepted five wheeled vehicles and the redesigned Hovercraft keep their existing bodywork and kits. This pass gives rubber and rear optics definition at Garage distance and removes rippling on the Hovercraft skirt. [Matched detail views](evidence/vehicle-surface-refinement/details.jpg)

| Stock vehicle | Racing before | Racing after | Full detail before and after |
| --- | ---: | ---: | ---: |
| Rally | 13,100 | 13,100 | 97,668 |
| Super Rally | 45,150 | 45,150 | 80,892 |
| Volt | 19,037 | 19,037 | 114,644 |
| Kart | 16,322 | 16,322 | 72,544 |
| Forklift | 17,445 | 17,445 | 148,048 |
| Hovercraft | 19,934 | 19,406 | 46,976 |
| **Total** | **130,988** | **130,460** | **560,772** |

**VS01. Tyres.** A mipmapped mould profile separates the rim bead, sidewall and contact patch on the four road-tyre models. The Kart uses its own smooth racing compound with a scrub band. Each tyre reads diffuse variation and roughness from one texture sample. Both desktop renderers use the same colour-managed compound. The two reviewed fragment shaders retain their existing geometry-reduction eligibility through exact source digests.

**VS02. Optics.** Rear lamps have staggered reflector cells under an opaque polished lens. The Rally indicator and reverse lenses share the optic at the same physical pitch. In matched brake-off and brake-on renders, all six signals visibly brighten both close to the camera and at distance on each renderer.

**VS03. Hovercraft.** The side skirt inflates between its existing curved bindings. The end panels meet the same profile. The original offline reducer removes 80 triangles from the rubber and 448 from the adjoining trim in the racing master. The full-detail skirt uses its existing topology. The canopy, hull deck, fans and rudders retain their geometry.

**VS04. Verification.** Compared all 551 prepared resources to their task-start counterparts. All 520 fitted modules match their original geometry. Render surface counts and distance-level triangle tables match across every asset. The five changed assemblies are the four Hovercraft bases and its Garage model. Their changed mesh data is confined to the skirt and attached trim, markings and lamps. Rendered and compared 120 pairs of views at five angles or distances across the two tiers and two desktop renderers.

The actual Garage and race passed 56 checks on each desktop renderer. A final Forklift rerun passed eight per renderer. The prepared-asset preflight passed 2,267 checks and the stock presentation suite passed 270. The complete source-versus-prepared kit suites passed 8,977 checks. The catalogue and six selection portraits were rebuilt and all 18 published PNG imports verified. Driving passed 72 checks. The live production parser passed on 601 scripts. Physical Android rendering and frame times have not been measured. [Commands, budgets and check results](evidence/vehicle-surface-refinement/verification.json)

An early candidate changed a Forklift material group and its generated distance levels. The final model restores its original grouping. An initial shader edit also caused three racing cars to miss existing reduction recipes. The final shader signatures preserve their exact mesh buffers. A concurrent track-library parse error was isolated for the before captures, and a later daily-standings parse error cleared before the final live production parse.
