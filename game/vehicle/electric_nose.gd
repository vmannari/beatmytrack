extends RefCounted
## Exterior front panels share a deformation in the original body frame.
const BODY = preload("res://vehicle/electric_reference_body.gd")
const MESH = preload("res://vehicle/electric_reference_mesh.gd")
const DIFFERENCE_STEP := 0.0005
static var _meshes: Dictionary = {}
static var _bonnet_lines: Dictionary = {}

static func point(rest: Vector3) -> Vector3:
	if rest.z >= -1.08:
		return rest
	var x: float = absf(rest.x)
	var nose: float = 1.0 - smoothstep(-2.23, -1.84, rest.z)
	var upper: float = smoothstep(0.33, 0.63, rest.y)
	# The outboard lip of the arch and the windscreen joint anchor the hood.
	var span: float = smoothstep(-2.23, -1.94, rest.z) * (1.0 - smoothstep(-1.37, -1.08, rest.z))
	var shoulder: float = lerpf(0.46, 0.64, smoothstep(-2.24, -1.08, rest.z))
	var flute: float = exp(-pow((x - shoulder + 0.12) / 0.14, 2))
	var crest: float = exp(-pow((x - shoulder) / 0.105, 2))
	var skin: float = span * upper * (1.0 - smoothstep(0.70, 0.80, x))
	var delta_y: float = skin * (0.019 * crest - 0.027 * flute - 0.012)
	delta_y -= 0.067 * nose * upper
	var lip: float = 1.0 - smoothstep(0.26, 0.36, rest.y)
	var intake: float = smoothstep(0.27, 0.36, rest.y) * (1.0 - smoothstep(0.42, 0.57, rest.y))
	var delta_z: float = nose * (0.035 * intake - 0.053 * lip - 0.025 * upper * (1.0 - smoothstep(0.1, 0.75, x)))
	return rest + Vector3(0, delta_y, delta_z)

static func apply(parent: Node3D) -> void:
	var seams: Array[MeshInstance3D] = []
	for part: MeshInstance3D in parent.find_children("*", "MeshInstance3D", true, false):
		if part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		if not part.mesh is ArrayMesh or part.transform != Transform3D.IDENTITY or part.mesh.get_aabb().position.z >= -1.08:
			continue
		var label := String(part.name)
		if label == "SportBonnetShutLine" or label.begins_with("VoltHoodShutLineV5_"):
			seams.append(part)
		elif label != "ReferenceFrontLightbar":
			_shape_part(part)
	for seam: MeshInstance3D in seams:
		_seat_bonnet_line(seam)
	if parent.name == "ElectricFastback":
		fit_lightbar(parent.get_node("ReferenceFrontLightbar"))
		_fit_visor(parent)
		_build_splitter(parent)

static func _shape_part(part: MeshInstance3D) -> void:
	var source := part.mesh as ArrayMesh
	if not _meshes.has(source):
		if _meshes.size() >= 256:
			_meshes.erase(_meshes.keys()[0])
		_meshes[source] = _reshape(source)
	if _meshes[source] != source:
		preload("res://vehicle/car_budget_reduction.gd").swap(part, _meshes[source])

static func _fit_visor(parent: Node3D) -> void:
	# Build the smoked centre section up to the lower edge of the running light.
	var skin: MeshInstance3D = parent.get_node("ReferenceFrontUpper")
	var tree := skin.mesh.generate_triangle_mesh()
	var strip: Callable = func(u: float, v: float) -> Vector3:
		var a: float = lerpf(0.19, 0.81, u)
		var light := point(BODY.front_lightbar_point(a, 0.25))
		var width: float = 0.058 * smoothstep(0.0, 0.21, u) * (1.0 - smoothstep(0.79, 1.0, u))
		var origin := Vector3(light.x, light.y - width * (1.0 - v), -3.0)
		var hit: Dictionary = tree.intersect_ray(origin, Vector3.BACK)
		return Vector3(origin.x, origin.y, hit.get("position", light).z - 0.0045)
	var housing: MeshInstance3D = parent.get_node("ReferenceFrontLampHousing")
	MESH.patch(parent, "VoltNoseCentreVisor", 44, 3, strip, housing.material_override, Vector3.FORWARD)

static func fit_lightbar(part: MeshInstance3D) -> void:
	# Keep the guide in front of the rolled housing across the flat middle.
	# A tapered offset merges it with the existing wrap at each corner.
	var material: Material = part.material_override
	var sample: Callable = func(u: float, v: float) -> Vector3:
		var lens := point(BODY.front_lightbar_point(u, v))
		lens.z -= 0.013 * (1.0 - smoothstep(0.74, 0.99, absf(BODY.front_across(u))))
		return lens
	var frame := Node3D.new()
	MESH.patch(frame, "VoltContinuousGuide", 64, 1, sample, material, Vector3.FORWARD)
	part.mesh = (frame.get_child(0) as MeshInstance3D).mesh
	frame.free()


static func _build_splitter(parent: Node3D) -> void:
	var original: MeshInstance3D = parent.get_node("ReferenceFrontSplitter")
	var trim: Material = original.material_override
	original.hide()
	parent.get_node("ReferenceFrontSplitterEdge").hide()
	# Closed blade section. The projection grows beneath each corner duct,
	# then tapers into the bumper return.
	var section: Callable = func(u: float, row: int) -> Vector3:
		var a: float = lerpf(0.012, 0.988, u)
		var across: float = absf(BODY.front_across(a))
		var base := point(BODY.cap_point(false, a, 0.022))
		var fade: float = smoothstep(0.0, 0.045, u) * smoothstep(0.0, 0.045, 1.0-u)
		var depth: float = (0.032 + 0.041 * smoothstep(0.52, 0.88, across)) * fade
		var outboard := Vector3(signf(base.x) * smoothstep(0.68, 1.0, across), 0, -1).normalized()
		match row:
			0: return base - outboard * 0.012
			1: return base + outboard * depth + Vector3.DOWN * (0.008 * fade)
			2: return base + outboard * depth + Vector3.DOWN * (0.022 * fade)
		return base - outboard * 0.012 + Vector3.DOWN * (0.022 * fade)
	for row: int in range(3):
		var sample: Callable = func(u: float, v: float) -> Vector3:
			return (section.call(u, row) as Vector3).lerp(section.call(u, row + 1), v)
		var normal: Vector3 = [Vector3.UP, Vector3.FORWARD, Vector3.DOWN][row]
		MESH.patch(parent, "VoltNoseSplitter" + str(row), 30, 1, sample, trim, normal)


static func _seat_bonnet_line(line: MeshInstance3D) -> void:
	var label: String = str(line.name)
	var skin_label: String = "ReferenceHood" if label == "SportBonnetShutLine" else label.replace("ShutLine","Skin")
	var frame: Node3D = line.get_parent()
	var skin: MeshInstance3D = frame.get_node(skin_label)
	var key: int = skin.mesh.get_instance_id()
	if not _bonnet_lines.has(key):
		if _bonnet_lines.size() >= 32:
			_bonnet_lines.erase(_bonnet_lines.keys()[0])
		# Preserve the bonnet opening chart and reproject it onto the actual
		# reduced triangles, where the new rake can move across a triangle edge.
		var temporary: String = "VoltNoseShutLine" + str(key)
		var sample: Callable = func(t: float) -> Vector3:
			return point(BODY.bonnet_shut_line_point(t))
		MESH.fitted_line(frame,temporary,skin,sample,128,0.0022,CompactFinish.rubber(Color("10191d")),Vector3.UP,true)
		var fitted: MeshInstance3D = frame.get_node(temporary)
		_bonnet_lines[key] = [skin.mesh, fitted.mesh]
		MESH.meshes.erase(temporary + "_fitted_v2_simple")
		fitted.free()
	preload("res://vehicle/car_budget_reduction.gd").swap(line, _bonnet_lines[key][1])


static func _reshape(source: ArrayMesh) -> ArrayMesh:
	var finished := ArrayMesh.new()
	var changed: bool = false
	var source_packets: Array = source.get("_surfaces")
	for surface: int in range(source.get_surface_count()):
		var arrays: Array = source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
		for index: int in range(vertices.size()):
			var rest: Vector3 = vertices[index]
			var shaped: Vector3 = point(rest)
			var moved: bool = rest != shaped
			if moved:
				changed = true
				vertices[index] = shaped
			if not moved or normals.is_empty():
				continue
			var gradient := Basis(_derivative(rest, Vector3.RIGHT), _derivative(rest, Vector3.UP), _derivative(rest, Vector3.BACK))
			var normal: Vector3 = normals[index]
			normal = (gradient.inverse().transposed() * normal).normalized()
			normals[index] = normal
			if not tangents.is_empty():
				var t: int = index * 4
				var tangent: Vector3 = gradient * Vector3(tangents[t], tangents[t + 1], tangents[t + 2])
				tangent = (tangent - normal * tangent.dot(normal)).normalized()
				tangents[t] = tangent.x
				tangents[t + 1] = tangent.y
				tangents[t + 2] = tangent.z
		arrays[Mesh.ARRAY_VERTEX] = vertices
		if not normals.is_empty():
			arrays[Mesh.ARRAY_NORMAL] = normals
		if not tangents.is_empty():
			arrays[Mesh.ARRAY_TANGENT] = tangents
		var packed_lods: Array = source_packets[surface].get("lods", [])
		var lods: Dictionary = {}
		for index: int in range(0, packed_lods.size(), 2):
			lods[packed_lods[index]] = packed_lods[index + 1]
		var flags: int = source.surface_get_format(surface) & ~((1 << Mesh.ARRAY_MAX) - 1)
		flags &= ~Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
		finished.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays, [], lods, flags)
		finished.surface_set_material(surface, source.surface_get_material(surface))
		finished.surface_set_name(surface, source.surface_get_name(surface))
	if not changed:
		return source
	for metadata: StringName in source.get_meta_list():
		finished.set_meta(metadata, source.get_meta(metadata))
	return finished


static func _derivative(rest: Vector3, axis: Vector3) -> Vector3:
	var delta: Vector3 = axis * DIFFERENCE_STEP
	return (point(rest + delta) - point(rest - delta)) / (2.0 * DIFFERENCE_STEP)
