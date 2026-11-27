extends RefCounted
## Reference-based electric fastback; model coordinates use -Z for the nose.
const BODY = preload("res://vehicle/electric_reference_body.gd")
const CABIN = preload("res://vehicle/electric_reference_cabin.gd")
const DETAILS = preload("res://vehicle/electric_reference_details.gd")
static var glass_shader: ShaderMaterial

static func build(car: CarVisual) -> void:
	car.body.name = "ElectricFastback"
	var paint := CompactFinish.paint(Color(VehicleLivery.VOLT_COBALT))
	paint.roughness = 0.28
	paint.metallic = 0.42
	paint.metallic_specular = 0.54
	paint.clearcoat = 0.78
	paint.clearcoat_roughness = 0.16
	var accent := CompactFinish.paint(Color(VehicleLivery.VOLT_VIOLET))
	var alloy := CompactFinish.alloy(Color("9ba8ab"))
	var bright := CompactFinish.alloy(Color("bac6c6"))
	var trim := CompactFinish.rubber(Color("152025"))
	car.paint_materials = {"body":paint,"accent":accent,"detail":alloy}
	if glass_shader == null:
		glass_shader = ShaderMaterial.new()
		glass_shader.shader = preload("res://vehicle/electric_glass.gdshader")
		glass_shader.set_shader_parameter("glass_tint_srgb", Vector3(0.10, 0.15, 0.19))
	BODY.build(car,paint,trim,bright)
	CABIN.build(car,paint,trim,glass_shader)
	DETAILS.build(car,paint,trim,bright,glass_shader)
	for category: String in ["hood","aero","body"]:
		if category=="hood" and str(car.customisation.hood)=="stock": continue
		preload("res://vehicle/electric_kits.gd").build(car,category)

static func night_lens(parent: Node3D, material: Material) -> void:
	var lens := MeshInstance3D.new()
	lens.name = "ReferenceNightLightbar"
	lens.material_override = material
	lens.position.z = -0.001
	preload("res://vehicle/electric_nose.gd").fit_lightbar(lens)
	parent.add_child(lens)
