extends RefCounted
## Finish the live Rally after assembly so fitted panels and livery layers agree.

static func apply_paint(car: CarVisual) -> void:
	if car.vehicle_id != "compact": return
	var surfaces: Array = car.paint_materials.values()
	if car.accent_roof != null: surfaces.append(car.accent_roof)
	for variant: Dictionary in car.paint_variants: surfaces.append(variant.material)
	for paint: StandardMaterial3D in surfaces:
		paint.roughness = 0.36
		paint.metallic_specular = 0.49
		paint.clearcoat_enabled = true
		paint.clearcoat = 0.38
		paint.clearcoat_roughness = 0.25
	# Decorated liveries have their own shader and share the base paint response.
	for binding: Dictionary in car.graphics.bindings:
		LiveryGraphics.paint_finish(binding.finish, binding.source)

static func apply_driving_glass(car: CarVisual) -> void:
	if car.vehicle_id != "compact": return
	var glass: ShaderMaterial
	for node: MeshInstance3D in car.body.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null: continue
		for index: int in range(1 if node.material_override != null else node.mesh.get_surface_count()):
			var source := node.get_active_material(index) as ShaderMaterial
			if source == null or source.shader != preload("res://vehicle/window_reflection.gdshader"): continue
			if glass == null:
				glass = source.duplicate() as ShaderMaterial
				glass.set_shader_parameter("glass_tint", Color("101d27"))
				glass.set_shader_parameter("sky_tint", Color("465f70"))
				glass.set_shader_parameter("cloud_tint", Color("acb9c0"))
			if node.material_override != null: node.material_override = glass
			else: node.set_surface_override_material(index, glass)
