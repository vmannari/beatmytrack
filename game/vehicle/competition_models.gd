extends RefCounted
## The retained Hovercraft hull and its articulated stock fan assembly.
const ROOT := "res://assets/vehicles/competition_v1"
const HULL := ROOT + "/hovercraft"
static var finishes: Dictionary = {}

static func directory(_car: CarVisual) -> String:
	return HULL.path_join("race")

static func palette() -> Dictionary:
	if not finishes.is_empty():
		return finishes
	var glass := ShaderMaterial.new()
	glass.shader = preload("res://vehicle/hovercraft_canopy.gdshader")
	glass.set_shader_parameter("glass_tint_srgb", Vector3(.19, .25, .28))
	glass.set_shader_parameter("competition_glazing", true)
	glass.set_shader_parameter("mirror_surface", false)
	glass.set_shader_parameter("cabin_atlas", load(HULL + "/cockpit.res"))
	glass.set_shader_parameter("cabin_center", Vector3(0, .89, -.20))
	glass.set_shader_parameter("cabin_extent", Vector3(.37, .34, .59))
	glass.set_shader_parameter("show_cabin", true)
	var marking := CompactFinish.polymer(Color.WHITE)
	marking.albedo_texture = load(ROOT + "/markings.res")
	marking.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var grille := CompactFinish.rubber(Color("182126"))
	grille.set_meta("compact_grille_finish", true)
	var iron := CompactFinish.alloy(Color("6f7676"))
	iron.roughness = .53
	var lamp := CompactFinish.glass(Color("e3efe9"))
	lamp.emission_enabled = true
	lamp.emission = Color("afc6cc")
	lamp.emission_energy_multiplier = .17
	finishes = {
		"glass": glass, "marking": marking, "grille": grille, "iron": iron, "lamp": lamp,
		"graphite": CompactFinish.polymer(Color("323b40")), "liner": CompactFinish.rubber(Color("262c30")),
		"rubber": CompactFinish.rubber(Color("303436")), "wheelmetal": CompactFinish.alloy(Color("666e71"))
	}
	return finishes

static func attach(car: CarVisual, parent: Node3D, group: String) -> void:
	var path := directory(car).path_join(group+".scn")
	if not ResourceLoader.exists(path): return
	var packed: PackedScene = load(path)
	var holder := packed.instantiate()
	for part: MeshInstance3D in holder.get_children():
		var role := str(part.name)
		part.owner = null
		holder.remove_child(part)
		part.name = group+"_"+role
		if role == "brake": part.material_override = car.brake_material
		elif role == "underside": part.material_override = car.underside_material
		elif car.paint_materials.has(role): part.material_override = car.paint_materials[role]
		elif role == "alloy": part.material_override = car.paint_materials.detail
		else: part.material_override = palette()[role]
		parent.add_child(part)
	holder.free()

static func build(car: CarVisual) -> void:
	car.body = Node3D.new()
	car.body.name = "CompetitionChassis"
	car.add_child(car.body)
	var colors: Dictionary = VehicleLivery.defaults(car.vehicle_id).colors
	car.paint_materials = {"body":CompactFinish.paint(Color(colors.body)), "accent":CompactFinish.paint(Color(colors.accent)), "detail":CompactFinish.alloy(Color(colors.detail))}
	car.brake_material = CompactFinish.glass(Color("802d2b"))
	attach(car,car.body,"Chassis")
	for s: int in [-1,1]:
		var rudder := Node3D.new()
		rudder.name = "Rudder"+("Left" if s<0 else "Right")
		rudder.position = Vector3(s*.52,1.03,1.52)
		car.body.add_child(rudder)
		attach(car,rudder,str(rudder.name))
	for category: String in VehicleCustomisation.CATEGORIES:
		kit(car,category)

static func kit(car: CarVisual, category: String) -> bool:
	var option := str(car.customisation[category])
	var group := category+"_"+option
	if option!="stock" and not ResourceLoader.exists(directory(car).path_join(group+".scn")): return false
	if category!="rims":
		var frame := car.new_kit_frame(category,car.body)
		attach(car,frame,group)
	else:
		var old := car.body.get_node_or_null("FanRotor")
		if old:
			car.body.remove_child(old)
			old.queue_free()
		attach(car,car.new_kit_frame(category,car.body),"rims_stock")
		var rotor := Node3D.new()
		rotor.name = "FanRotor"
		car.body.add_child(rotor)
		for s: int in [-1,1]:
			var blade := Node3D.new()
			var side := "Left" if s<0 else "Right"
			blade.name = "FanRotor"+side
			blade.position = Vector3(s*.52,1.03,1.25)
			rotor.add_child(blade)
			attach(car,blade,"Fan"+side)
	return true

static func night_lenses(car: CarVisual, parent: Node3D, light: Material) -> void:
	var mesh: Mesh = load(directory(car)+"/NightOptics.res")
	if mesh:
		var part := MeshInstance3D.new()
		part.name = "HeadlampOptics"
		part.mesh = mesh
		part.position = Vector3(0,.001,-.003)
		part.material_override = light
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(part)
