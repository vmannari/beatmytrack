# Volt cabin proportions

CP01 advances the windscreen base by 160 mm at five stations across its width, measured at the game's body scale. The front edge of the panoramic roof moves forward 146 mm. CP02 raises the roof peak by 45 mm and blends the change into the rear glass. The mirrors move with their mounting points.

CP03 preserves the stock mesh budget. Both the fixed and editable assemblies have 19,326 visible triangles before and after. Each of the 15 optional hoods drops four triangles when its shut line is fitted to the shorter surface. The 45 other modules retain their counts.

The source change is in `game/vehicle/electric_nose.gd`. Generated outputs include the Volt body shadow and its manifest, the prepared scenes, and the Garage, menu and livery pictures. The [side comparison](side-comparison.jpg) uses the same Garage camera, silver paint and image crop for each model.

## Verification

The following commands run from the repository root with Godot 4.7.2.

```powershell
python build/volt-cabin-proportions/run.py verified-geometry res://../build/volt-cabin-proportions/fit.gd --headless
python build/volt-cabin-proportions/run.py arch4 res://../build/volt-cabin-proportions/clearance.gd --headless
python build/volt-cabin-proportions/run.py wheelfit res://tests/test_volt_body_kit_wheel_fit.gd --headless
python build/volt-cabin-proportions/run.py actual-counts res://../build/volt-cabin-proportions/count.gd --headless
python build/volt-cabin-proportions/publish.py
python build/volt-cabin-proportions/refresh.py
```

Geometry passed 21,664 checks, including face orientation and bonnet seam seating. Steering and suspension cleared the front arches in all 12 stock checks. All 181 body-kit wheel checks passed. The upper bumper returned hits on all 6,426 seam probes. Early shapes folded small faces at the front window join or the wheel arch. The final shape tapers the forward displacement over the fender shoulder.

The first prepared-asset check found stale dependencies after concurrent edits to the shared vehicle audio scripts. The refresh rebuilt the dependent caches. The final preflight passed all 1,188 checks, and the comparison capture confirmed a prepared Volt cache hit. The in-game Garage and race passed eight checks on each desktop renderer. All 65 refreshed pictures passed import verification. Physical Android appearance and performance remain untested.
