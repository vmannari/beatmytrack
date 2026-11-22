# Super Rally panel fit and shading

The stock Super Rally goes from **23,096 to 22,800 visible triangles** in the Garage and race. [Matched views](evidence/super-rally-fit/before-after.jpg)

| Area | Change |
| --- | --- |
| Headlamps and front bumper | Rounded painted returns join the fender to the outer lamps. The existing optical carrier and lower intake backing now extend behind their openings. |
| Bonnet | The offline bake fits a continuous normal field to the dense bonnet surface. All bonnet positions and triangle indices match the previous model. The 95th-percentile change in normal slope across 5 mm steps fell from 0.54° to 0.26° along the sampled scoop sections. |
| Glass and roof | The existing windscreen and side panes overlap the adjacent panels. Recessed cowl and roof returns block sightlines past the glazing. |
| Rear surround | The tail-light pocket overlaps the surrounding paint and a recessed shelf liner backs the corner beneath the spoiler. |
| Factory wheels | A turned rim with 36 angular stations replaces the two 20-station rim surfaces. A continuous inner barrel and recessed brake backing close the view through the inner wheel. The brake caliper uses the existing compact bevelled shape. |

In the fixed diagnostic views, magenta background pixels across the sampled areas fell from 2,720 to 75. The selected intake, cowl, side-glass and inboard wheel regions show zero background pixels. A few hairline traces remain in the low-angle lamp, roof and tail-shelf views. [Background checks](evidence/super-rally-fit/gap-verification.jpg)

The prepared Garage and race passed on desktop Compatibility and Mobile at 22,800 triangles. All 1,434 assembly, 316 kit-fit, 233 prepared-resource, 72 bonnet-fit and 16 normal checks passed. The recipe regenerates byte for byte and the native bake reproduces all 22 installed mesh entries. [Measurements and commands](evidence/super-rally-fit/verification.json)
