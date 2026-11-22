extends SceneTree
## Native paint joins and pressed edges under the Garage's specular lighting.

const STATIONS := {
	"body_paint": [
		[Vector3(0.767420, 0.644902, -2.087930), false],
		[Vector3(0.707963, 0.777653, -2.092820), false],
		[Vector3(0.815096, 0.963316, -0.579521), true],
	],
	"hood_paint": [
		[Vector3(0.460997, 0.902434, -1.572652), false],
		[Vector3(0.262589, 0.898737, -1.895491), false],
		[Vector3(0.755003, 0.980002, -0.803000), true],
	],
	"body_dark": [
		[Vector3(0.408063, 0.750736, -2.100433), false],
		[Vector3(0.504992, 0.621670, -2.098142), true],
	],
}

func _initialize() -> void:
	var bank := SuperRallyModel.ROOT
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--bank="):
			bank = arg.trim_prefix("--bank=")
	var failures := 0
	var checks := 0
	for role: String in STATIONS:
		var mesh: ArrayMesh = load(bank.path_join("simple_%s.res" % role))
		var arrays := mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for station: Array in STATIONS[role]:
			for side: float in [-1.0, 1.0]:
				var position: Vector3 = station[0] * Vector3(side, 1, 1)
				var members := PackedVector3Array()
				var jump := 0.0
				for i: int in points.size():
					if points[i].distance_squared_to(position) > 1e-10:
						continue
					for other: Vector3 in members:
						jump = maxf(jump, rad_to_deg(other.angle_to(normals[i])))
					members.append(normals[i])
				checks += 1
				var angular_match := jump > 70.0 if station[1] else jump < 0.01
				if members.size() < 2 or not angular_match:
					failures += 1
					printerr("Shading at ", role, " ", position, " has ", members.size(), " corners and ", jump, " degrees")
	print("SUPER_RALLY_NORMALS ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)
