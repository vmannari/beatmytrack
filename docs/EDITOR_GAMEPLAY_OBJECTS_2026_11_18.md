# Editor gameplay objects

## Models and racing behavior

| Requirement | Delivered |
| --- | --- |
| EO01 Review and refine the existing models | Fixed the clipped arrow faces on the chevron and gave it a high-contrast amber panel. Added wood grain, flatter braces and metal straps to the crate. Gave the barrel a rolled rim, recessed lid fittings and a painted band and stencil. The three models fit their previous memory estimates and keep their saved footprints and impact behavior. |
| EO02 Add a breakable obstacle | **Objects → Barriers → Foam block**. A light touch pushes it. A faster hit breaks it into eight short-lived pieces that have no collision. Retry restores the block, and replay and rewind preserve its damage state. Available in Grass, Storm, Night and Winter. |
| EO03 Add a new jump | **Objects → Props → Timber ramp**. A 7 × 6 m planked deck rises to a 40 cm lip and gives a short forward hop. The painted arrows mark the takeoff direction. At the standard size, the test runs measured a maximum height of about 57 cm and 63 airborne ticks at the tested speeds. Available in Grass, Storm and Night. |
| EO04 Add another way to shape a racing line | **Objects → Props → Gravel trap**. A low 10 × 6 m aggregate bed reduces grip to 66% of the underlying surface and adds drag while the car is on it. The edge follows the rotated stamp. Airborne cars and cars on a bridge above it retain the underlying surface behavior. Available in Grass, Storm and Night. |

The object cards render the same meshes used on the track. The new items are manual placements. The catalog preserves the existing Desert jump collection and Winter still uses its curated set. The title and behavior copy is available in all twelve shipped languages. The new document choices are allowlisted in the Godot validator and the creator-track schema. Gravel uses the same query in the client and standalone verifier. The new object data itself contributes to the track hash.

## Validation

| Check | Outcome |
| --- | --- |
| Native editor through the actual App at 960 × 540 | 35 checks, 0 failures each on desktop Compatibility and Mobile. Picker navigation, rendered cards, touch placement, Undo, Redo and local save/reload passed. |
| Native model and course review | Matched old-prop views, previews of the new objects and intact and broken course views on both desktop renderers. The scene verifies debris presentation and restoration in a prepared world. |
| Creator gameplay and rewind | 42 checks with 3,390 exact live, frozen and rewound replay ticks across six cars. Passed in the client and the staged verifier. |
| Staged jump worker | 10,800 exact replay ticks across all six jump profiles and six cars. |
| Existing gameplay and parser | Hazards 218/0, breakables 48/0, driving 72/0 and production parse 599/0. |
| Legacy suite controls | The old jump suite retained 12 editor-interaction failures with and without the patch. Its candidate run added 516 checks for the Timber ramp with no added failures. The older breakable contract suite retained the same 689 failures against its historical simulation fixture in both runs. |
| Copy and schema | All 72 new strings across the shipped languages match their authored rows. Five schema checks cover the added kinds, profile allowlist and jump-only restriction. The full translation generator encounters an existing malformed first row in `track_editor_review_fixes.tsv`. |

The initial replay test exposed a missing gravel lookup on the frozen verifier path. After that lookup was shared, the replay matched exactly. A later foam-only batch optimization exposed a typed-array assignment error during cost baking. The corrected build passed the bake and native review. Estimated authoring costs are 161,336 bytes for a foam block and 323,776 bytes for a gravel patch. The track-local foam debris cap is 96 pieces. These estimates are separate from process memory and device performance.

One concurrent desktop Mobile capture reported success and stalled during shutdown. The owned test process was stopped after it wrote the views. A fresh serial run of the same sources captured the views and exited cleanly.

## Commands and evidence

The native and headless reviews used the pinned Godot 4.7.2 console build and disposable user storage. The App runs used an empty backend URL and development auth key.

```powershell
$engine = 'C:/apps/Godot 4.7.2/Godot_v4.7.2-stable_win64_console.exe'
& $engine --path game --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/review_editor_gameplay_objects.gd
& $engine --path game --audio-driver Dummy --rendering-method mobile --script res://tests/review_editor_gameplay_objects.gd
& $engine --path game --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/test_editor_gameplay_object_placement.gd
& $engine --path game --audio-driver Dummy --rendering-method mobile --script res://tests/test_editor_gameplay_object_placement.gd
& $engine --headless --path game --script res://tests/test_creator_gameplay_objects.gd
& $engine --headless --path game --script res://tests/test_editor_shipping_parse.gd
python backend/deploy/stage_verifier.py --destination .tmp/editor-gameplay-objects-20261118/verifier-delivery
```

The staged verifier was imported headlessly and ran `test_creator_gameplay_objects.gd` and `test_jump_profiles_worker.gd` inside the resulting project. The 41-file source checkpoint `16737ea` includes the exact changed authoring, rendering, simulation, verifier, schema, translation and test files. It passed forward and reverse checks in a private repository. [Source patch](../.tmp/editor-gameplay-objects-20261118/editor-gameplay-objects.patch) · [Git bundle](../.tmp/editor-gameplay-objects-20261118/editor-gameplay-objects.bundle).

- [Old models before](evidence/editor-gameplay-objects-2026-11-18/gl_compatibility/props-before.png) and [after](evidence/editor-gameplay-objects-2026-11-18/gl_compatibility/props-after.png)
- [New models](evidence/editor-gameplay-objects-2026-11-18/gl_compatibility/new-objects.png), [intact course](evidence/editor-gameplay-objects-2026-11-18/gl_compatibility/course-intact.png) and [foam after impact](evidence/editor-gameplay-objects-2026-11-18/gl_compatibility/course-broken.png)
- [Timber ramp in the editor picker](evidence/editor-gameplay-objects-2026-11-18/gl_compatibility/picker-jump_timber_ramp.png) and [all three placed](evidence/editor-gameplay-objects-2026-11-18/gl_compatibility/objects-placed.png)

Physical Android testing was not performed. Publishing tracks with these objects requires the matching verifier rollout. Owner playtesting of the new jump and gravel feel remains open.
