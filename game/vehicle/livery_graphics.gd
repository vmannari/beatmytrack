class_name LiveryGraphics
extends RefCounted
## Opaque replacement of existing paint surfaces. No extra meshes or draw passes.
const FINISH: Shader = preload("res://vehicle/livery_finish.gdshader")
static var toon_finish: Shader
static var premium_shaders: Dictionary = {}
var car: CarVisual
var bindings: Array[Dictionary] = []

static func source_material(active: Material) -> Material:
	if active is ShaderMaterial:
		if active.has_meta("livery_source"): return active.get_meta("livery_source")
		if active.has_meta("weathering_source"): return active.get_meta("weathering_source")
	return active

func configure(value: CarVisual) -> void:
	car = value
	var paints: Array = car.paint_materials.values()
	if car.accent_roof != null: paints.append(car.accent_roof)
	for variant: Dictionary in car.paint_variants: paints.append(variant.material)
	var inverse: Transform3D = car.body.global_transform.affine_inverse()
	for node: Node in car.body.find_children("*","MeshInstance3D",true,false):
		for index: int in range(node.mesh.get_surface_count()):
			var source := source_material(node.get_active_material(index)) as StandardMaterial3D
			if source not in paints: continue
			var finish := ShaderMaterial.new()
			if source.diffuse_mode == BaseMaterial3D.DIFFUSE_TOON:
				if toon_finish == null:
					toon_finish = Shader.new()
					toon_finish.code = FINISH.code.replace("diffuse_burley, specular_schlick_ggx","diffuse_toon, specular_schlick_ggx")
				finish.shader = toon_finish
			else: finish.shader = FINISH
			finish.set_meta("livery_source",source)
			finish.set_shader_parameter("mesh_to_body",inverse*node.global_transform)
			paint_finish(finish,source)
			var original: Material = node.material_override if node.material_override != null else node.get_surface_override_material(index)
			bindings.append({"node":node,"index":index,"source":source,"finish":finish,"override":node.material_override != null,"original":source_material(original)})
	apply()

static func paint_finish(finish: ShaderMaterial, source: StandardMaterial3D) -> void:
	finish.set_shader_parameter("paint_color",source.albedo_color)
	finish.set_shader_parameter("paint_roughness",source.roughness)
	finish.set_shader_parameter("paint_metallic",source.metallic)
	finish.set_shader_parameter("paint_specular",0.0 if source.specular_mode == BaseMaterial3D.SPECULAR_DISABLED else source.metallic_specular)
	finish.set_shader_parameter("paint_clearcoat",source.clearcoat if source.clearcoat_enabled else 0.0)
	finish.set_shader_parameter("paint_clearcoat_roughness",source.clearcoat_roughness)

static func _panel_shader(finish: ShaderMaterial, enabled: bool) -> void:
	var base: Shader = finish.shader
	if base.has_meta("premium_livery_base"):
		base = base.get_meta("premium_livery_base") as Shader
	var target: Shader = base
	if enabled:
		if not premium_shaders.has(base):
			var premium := Shader.new()
			premium.code = base.code.replace("res://vehicle/livery_finish.gdshaderinc","res://vehicle/premium_livery_finish.gdshaderinc")
			premium.set_meta("premium_livery_base",base)
			premium_shaders[base] = premium
		target = premium_shaders[base]
	if finish.shader == target: return
	# Shader changes reset material uniforms. Retain mesh frames, paint and the
	# complete live wash state when crossing the premium/released boundary.
	var values: Dictionary = {}
	for uniform: Dictionary in finish.shader.get_shader_uniform_list():
		values[uniform.name] = finish.get_shader_parameter(uniform.name)
	finish.shader = target
	for uniform: Dictionary in target.get_shader_uniform_list():
		if values.has(uniform.name): finish.set_shader_parameter(uniform.name,values[uniform.name])

static func uniforms(finish: ShaderMaterial, value: Dictionary, id: String, enabled: bool = true) -> void:
	var decorated: bool = enabled and VehicleLivery.decorated(value,id)
	var premium: Dictionary = LiveryCatalog.premium_pattern(str(value.pattern))
	var is_panel: bool = decorated and not premium.is_empty() and premium.vehicle == id
	_panel_shader(finish,is_panel)
	if not is_panel:
		finish.set_shader_parameter("volt_factory_finish", enabled and VehicleLivery.volt_factory_finish(value, id))
	finish.set_shader_parameter("graphics_enabled",decorated)
	if not decorated: return
	finish.set_shader_parameter("pattern_enabled",value.pattern != "plain")
	if is_panel: finish.set_shader_parameter("panel_art",true)
	if is_panel:
		var full_color: bool = premium.get("kind","")=="full_color"
		finish.set_shader_parameter("premium_full_color",full_color)
		var bus_paint: bool = premium.get("collection_style","")=="diablo_rojo"
		finish.set_shader_parameter("premium_bus_paint",bus_paint)
		if bus_paint:
			finish.set_shader_parameter("premium_bus_side",{"compact":Vector3(1.9,1.10,0.80),"kart":Vector3(1.5,0.50,0.38),"forklift":Vector3(2.35,1.65,1.15),"electric":Vector3(2.7,1.10,0.80),"hovercraft":Vector3(3.0,1.10,0.60),"super_rally":Vector3(2.5,1.10,0.80)}.get(id,Vector3(2.5,1.10,0.80)))
		if full_color:
			finish.set_shader_parameter("premium_illustration",LiveryCatalog.texture(value.pattern))
			finish.set_shader_parameter("premium_side_scale",{"compact":2.8,"kart":1.6,"forklift":2.6,"electric":3.0,"hovercraft":3.0,"super_rally":3.1}.get(id,3.0))
			finish.set_shader_parameter("premium_vehicle_kind",1 if id=="kart" else 2 if id=="hovercraft" else 3 if id=="forklift" else 0)
		else: finish.set_shader_parameter("premium_illustration",null)
	if value.pattern != "plain": finish.set_shader_parameter("livery_mask",LiveryCatalog.texture(value.pattern))
	var atlas: Texture2D = LiveryCatalog.texture("stickers")
	finish.set_shader_parameter("sticker_atlas",atlas)
	finish.set_shader_parameter("sticker_atlas_size",atlas.get_size())
	for slot: String in VehicleLivery.SLOTS: finish.set_shader_parameter("livery_"+slot,Color(str(value.colors[slot])))
	var projection: Dictionary = LiveryCatalog.projection(id)
	finish.set_shader_parameter("graphic_bounds",projection.bounds)
	finish.set_shader_parameter("panel_levels",projection.levels)
	finish.set_shader_parameter("rear_sticker",id == "forklift")
	for panel: String in VehicleLivery.SURFACES:
		var rectangle: Vector4 = projection[panel]
		var sticker: Dictionary = value.stickers[panel]
		finish.set_shader_parameter(panel+"_panel",rectangle)
		finish.set_shader_parameter(panel+"_emblem",LiveryCatalog.sticker_index(sticker.id) if panel == "hood" or LiveryCatalog.has_roof(id) else -1)
		finish.set_shader_parameter(panel+"_sticker",Vector4(sticker.x,sticker.y,minf(rectangle.z,rectangle.w)*float(sticker.size),deg_to_rad(sticker.rotation)))

func apply() -> void:
	if not is_instance_valid(car) or car.livery.is_empty(): return
	for binding: Dictionary in bindings:
		paint_finish(binding.finish,binding.source)
		uniforms(binding.finish,car.livery,car.vehicle_id)
		var active: Material = binding.node.get_active_material(binding.index)
		if active is ShaderMaterial and active.has_meta("weathering_finish"): continue
		_restore(binding)

func restore_originals() -> void:
	for binding: Dictionary in bindings:
		if not is_instance_valid(binding.node): continue
		if binding.override: binding.node.material_override = binding.original
		else: binding.node.set_surface_override_material(binding.index,binding.original)

func _restore(binding: Dictionary) -> void:
	var material: Material = binding.finish if VehicleLivery.decorated(car.livery,car.vehicle_id) else binding.original
	if binding.override: binding.node.material_override = material
	else: binding.node.set_surface_override_material(binding.index,material)

func restore_surface(node: MeshInstance3D, index: int) -> bool:
	for binding: Dictionary in bindings:
		if binding.node == node and binding.index == index:
			_restore(binding)
			return true
	return false
