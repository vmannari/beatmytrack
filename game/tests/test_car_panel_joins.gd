extends SceneTree
## Stock paint and glazing partitions must meet at the stored mesh vertices.
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)

func edge(part: MeshInstance3D, right: bool) -> Array[Dictionary]:
	var arrays: Array = part.mesh.surface_get_arrays(0)
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var boundary: float = -INF if right else INF
	for coord: Vector2 in uv:
		boundary = maxf(boundary, coord.x) if right else minf(boundary, coord.x)
	var result: Array[Dictionary] = []
	for index: int in range(uv.size()):
		if absf(uv[index].x - boundary) < 0.00001:
			result.append({"position": arrays[Mesh.ARRAY_VERTEX][index], "normal": arrays[Mesh.ARRAY_NORMAL][index], "uv": uv[index]})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.uv.y < b.uv.y)
	return result

func verify_join(left: MeshInstance3D, right: MeshInstance3D, shared_uv: bool, label: String) -> void:
	var a: Array[Dictionary] = edge(left, true)
	var b: Array[Dictionary] = edge(right, false)
	check(a.size() == b.size() and a.size() >= 10, label + " paired boundary stations")
	if a.size() != b.size():
		return
	var gap: float = 0.0
	var normal_error: float = 0.0
	var uv_error: float = 0.0
	for index: int in range(a.size()):
		gap = maxf(gap, a[index].position.distance_to(b[index].position))
		normal_error = maxf(normal_error, rad_to_deg(a[index].normal.angle_to(b[index].normal)))
		uv_error = maxf(uv_error, a[index].uv.distance_to(b[index].uv))
	check(gap < 0.00001, label + " conforming boundary")
	check(normal_error < 1.0, label + " continuous normals")
	if shared_uv:
		check(uv_error < 0.00001, label + " shared livery UVs")
	print("PANEL_JOIN ", label, " stations=", a.size(), " gap_mm=", gap * 1000.0, " normal_deg=", normal_error, " uv=", uv_error)

func verify_panels(car: CarVisual, names: Array[String], budget: int, shared_uv: bool) -> void:
	var label: String = car.vehicle_id + (" simple" if car.simple_model else " full")
	var total: int = 0
	var previous: MeshInstance3D = null
	for name: String in names:
		var panel: MeshInstance3D = car.find_child(name, true, false)
		check(panel != null and panel.mesh != null, label + " has " + name)
		if panel == null or panel.mesh == null:
			return
		total += panel.mesh.get_faces().size() / 3
		if previous != null:
			verify_join(previous, panel, shared_uv, label + " " + name)
		previous = panel
	check(total <= budget, label + " within previous panel budget")

func run() -> void:
	preload("res://vehicle/modular_car_base.gd").enabled = false
	preload("res://vehicle/prepared_car_cache.gd").enabled = false
	for id: String in ["compact", "hovercraft"]:
		for simple: bool in [false, true]:
			var car := CarVisual.new()
			car.vehicle_id = id
			car.simple_model = simple
			car.batch_parts = false
			root.add_child(car)
			while not car.model_ready:
				await process_frame
			if id == "compact":
				verify_panels(car, ["CrownedHoodLeft", "HoodAccentPanel", "CrownedHoodRight"], 266 if simple else 6912, true)
			else:
				verify_panels(car, ["SportCanopySillLeft", "SportCanopyGasketLeft", "SportCanopy1", "SportCanopyGasketRight", "SportCanopySillRight"], 1824 if simple else 7488, false)
			car.free()
			await process_frame
	print("PANEL_JOINS ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)
