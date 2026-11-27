# Volt windshield and roof profile

The windshield foot moved 80 mm forward and the roof crown rose 24 mm over the previous Volt. The A-pillars, front door glass, roof rails and rear edge of the hood follow the same change of shape. The rise tapers out ahead of the rear glass seal. [Matched comparison with the orange guide](profile-comparison.png) · [Garage side view](garage-side.png) · [Garage front three-quarter view](garage-front-quarter.png)

| Requirement | Previous model | Revised model |
| --- | ---: | ---: |
| VC01. Mean vertical distance from the marked curve, in the matched Garage view | 11.9 px | 2.6 px |
| VC01. Largest vertical distance at the same 19 stations | 21.6 px | 6.0 px |
| VC01. Near windshield foot, with the hand-marked endpoint at (849, 279) | (825, 278) | (849, 279) |
| VC02. Visible triangles in each stock Garage and racing assembly | 19,387 | 19,387 |
| VC02. Body shadow triangles | 2,628 | 2,700 |

The camera was fitted to landmarks on the previous car. Both stock cars were then measured from that camera against a hand trace of the supplied image. At each common horizontal station, the check measures the vertical distance to an exposed roof, windshield or near rail edge. The remaining 6 px maximum is on the lower windshield. These are projected distances at the reference image size. The final Garage model loaded from its prepared scene and reproduced the measured source profile.

## Fit checks

The final geometry suite passed 25,250 assertions covering both stock builds, winding, UVs and fitted bonnet options. Across 632 samples near the fitted windshield-to-hood seam, the maximum edge separation measured 1.09 mm before and after. The rear windshield retained its vertex positions. All 12 wheel-clearance checks passed and 6,426 front bumper seam probes found no openings.

All 62 Volt assemblies and optional modules were counted against the previous packed models. Fourteen optional hoods use two extra triangles each for the fitted bonnet seam. The other 46 optional parts retain their previous triangle counts.

The Garage and race each loaded the prepared model on desktop Compatibility and Vulkan. Both renderer runs passed all 10 checks. The prepared-asset validation passed 1,188 checks across 273 resources, and the assembly test passed 346. During the bake, a concurrent edit to bridge and terrain shaders temporarily invalidated the generated source fingerprints. The final refresh verified every other byte of the decompressed scene payloads, and repeat Garage captures matched the published PNGs byte for byte. Verification covered desktop rendering. Physical Android rendering remains untested.

The authored change is in `game/vehicle/electric_nose.gd`. The source checkpoint is `build/volt-marked-cabin/volt-cabin.bundle`, commit `07c14968c8e4`. To reproduce the profile check with the retained inputs, run the following from the repository root.

```powershell
python build/volt-marked-cabin/shape/run.py verify-fit res://../build/volt-marked-cabin/shape/fit.gd --headless
python build/volt-marked-cabin/outline/measure.py before
python build/volt-marked-cabin/outline/measure.py packed-final
```
