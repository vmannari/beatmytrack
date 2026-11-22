extends SceneTree
## Exercise the native stock models through the same prepared path as a game car.
const TRIANGLE_LIMITS := {
	"compact": 13100, "super_rally": 23097, "electric": 19037,
	"kart": 16322, "forklift": 17445, "hovercraft": 19406
}
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		printerr("COMPETITION_FAIL ", message)

func run() -> void:
	for id: String in VehicleCatalog.IDS:
		for racing: bool in [true, false]:
			var label := "%s racing=%s " % [id, racing]
			var car := CarVisual.new()
			car.vehicle_id = id
			car.simple_model = racing
			var appearance := VehicleLivery.defaults(id)
			appearance.colors.body = "475f81"
			car.livery = appearance
			var hits: int = preload("res://vehicle/modular_car_base.gd").hits
			root.add_child(car)
			while not car.model_ready: await process_frame
			check(preload("res://vehicle/modular_car_base.gd").hits == hits + 1, label + "prepared base")
			check((car.body.name == "CompetitionChassis") == (id == "hovercraft"), label + "selected stock body")
			check(car.paint_materials.body.albedo_color.is_equal_approx(Color("475f81")), label + "saved paint")
			car.set_night_headlights(true)
			var lens := car.headlights.get_node_or_null("HeadlampOptics") as MeshInstance3D
			if id == "hovercraft":
				check(lens != null and lens.mesh.get_faces().size() > 0, label + "retained night emitter")
			else:
				check(not car.headlights.find_children("*", "MeshInstance3D", true, false).is_empty(), label + "original night emitters")
			check(car.road_headlight.is_visible_in_tree(), label + "road beam")
			car.set_night_headlights(false)
			check(not car.road_headlight.is_visible_in_tree(), label + "daylight")
			var state := VehicleState.new()
			state.steering = 0.75
			state.velocity = Vector2(0, 5)
			var input := DriveFrame.new()
			input.brake = 255
			car.present(Vector2.ZERO, 0, state, input)
			state.tick += 1
			car.present(Vector2(0, 0.1), 0, state, input)
			check(car.brake_material.emission_energy_multiplier > 1.0, label + "brake emission")
			if id == "hovercraft":
				var left := car.body.get_node("FanRotor/FanRotorLeft") as Node3D
				var right := car.body.get_node("FanRotor/FanRotorRight") as Node3D
				check(left.rotation.z > 0 and is_equal_approx(left.rotation.z, -right.rotation.z), label + "counter-rotating fans")
				for name: String in ["RudderLeft", "RudderRight"]:
					check((car.body.get_node(name) as Node3D).rotation.y < 0, label + name)
			else:
				check(car.rolling_wheels.size() == 4, label + "wheel count")
				for wheel: Node3D in car.rolling_wheels:
					check(not is_zero_approx(wheel.rotation.x), label + "wheel travel")
				var steering: Array[Node3D] = car.rear_wheels if id == "forklift" else car.front_wheels
				check(steering.size() == 2, label + "steering axle")
				for wheel: Node3D in steering:
					check(wheel.rotation.y > 0 if id == "forklift" else wheel.rotation.y < 0, label + "steering direction")
			var levels := 0
			var triangles := 0
			var tyres := 0
			var cabin_found := false
			check(car.brake_material.emission_texture == preload("res://vehicle/surface_profiles/tail_prism.res"), label + "brake optic")
			for part: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
				if part.mesh != null:
					if part.is_visible_in_tree() and part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
						triangles += part.mesh.get_faces().size() / 3
					for index: int in part.mesh.get_surface_count():
						var material := part.get_active_material(index) as ShaderMaterial
						if material and material.shader in [preload("res://vehicle/compact_tire.gdshader"), preload("res://vehicle/kart_slick.gdshader")]:
							var expected := preload("res://vehicle/surface_profiles/kart_slick.res") if id == "kart" else preload("res://vehicle/surface_profiles/road_tyre.res")
							check(material.get_shader_parameter("rubber_profile") == expected, label + "tyre profile")
							tyres += 1
						if material and material.shader == preload("res://vehicle/hovercraft_canopy.gdshader") and material.get_shader_parameter("show_cabin"):
							cabin_found = material.get_shader_parameter("cabin_atlas") is Texture2D
				if part.mesh is ArrayMesh:
					for surface: Dictionary in part.mesh.get("_surfaces"):
						levels += int(surface.get("lods", []).size() / 2)
			print("COMPETITION_DISTANCE ", label, levels)
			check(car.simple_model and triangles > 0 and triangles <= TRIANGLE_LIMITS[id], label + "stock triangle budget")
			check(tyres == (0 if id == "hovercraft" else 4), label + "rolling tyre surfaces")
			check(levels > 0, label + "prepared distance levels")
			check(cabin_found == (id == "hovercraft"), label + "enclosed cockpit artwork")
			car.free()
	print("COMPETITION_MODELS ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)
