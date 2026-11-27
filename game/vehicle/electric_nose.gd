extends RefCounted
## Reshape adjoining front panels and the glasshouse in their shared body frame.
const BODY = preload("res://vehicle/electric_reference_body.gd")
const MESH = preload("res://vehicle/electric_reference_mesh.gd")
const CABIN = preload("res://vehicle/electric_reference_cabin.gd")
const COWL_ADVANCE := 0.040 / HandlingConfig.BODY_SCALE
const ROOF_LIFT := 0.045 / HandlingConfig.BODY_SCALE
const FRONT_GLASS_ADVANCE := 0.030 / HandlingConfig.BODY_SCALE
const SCREEN_FOOT_EXTENSION := 0.115 / HandlingConfig.BODY_SCALE
const NOSE_EXTENSION := 0.115 / HandlingConfig.BODY_SCALE
const DIFFERENCE_STEP := 0.0005
static var _meshes: Dictionary = {}
static var _bonnet_lines: Dictionary = {}

static func _cabin_offset(rest: Vector3) -> Vector3:
	if rest.z <= -1.87 or rest.z >= 1.70 or rest.y <= 0.31:
		return Vector3.ZERO
	var height := smoothstep(0.31, 0.812, rest.y)
	var bonnet := smoothstep(-1.87, -1.02, rest.z)
	# Pin the wheel-opening flange while shortening the bonnet behind it.
	var shoulder := lerpf(0.827, 0.812, smoothstep(-1.20, -1.03, rest.z))
	var above_arch := smoothstep(0.787, shoulder, rest.y)
	var flank := lerpf(above_arch, 1.0, smoothstep(-0.77, -0.36, rest.z))
	var advance := bonnet * lerpf(1.0, flank, smoothstep(0.72, 0.84, absf(rest.x)))
	advance *= height * (1.0 - smoothstep(-0.74, 0.61, rest.z))
	var lift := maxf(0.0, (rest.y - 0.875) / (1.1815 - 0.875))
	lift *= 1.0 - smoothstep(1.24, 1.70, rest.z)
	# Carry the foot, screen and cant rail forward together. Blend the foot
	# into the trailing bonnet and fade the movement below the window belt.
	var glass_advance := advance * smoothstep(0.735, 0.812, rest.y)
	# Ease the longitudinal crown on either side of the B-pillar. A height
	# correction keeps the pillar width and the side-glass divisions fitted.
	var from_crown := rest.z - 0.16
	var upper_frame := smoothstep(0.84, 1.065, rest.y)
	var roof_span := smoothstep(-0.96, -0.36, rest.z) * (1.0 - smoothstep(0.46, 0.89, rest.z))
	var flatten := 0.135 * from_crown * from_crown * upper_frame * roof_span
	# Move the cowl and its adjoining metal forward, tapering the extra
	# run to zero at the windshield header so the roof arc stays seated.
	var screen_rake := 1.0 - smoothstep(-0.98, -0.51, rest.z)
	var arch_clearance := 1.0 - smoothstep(0.80, 0.85, absf(rest.x))
	var screen_offset := (FRONT_GLASS_ADVANCE + SCREEN_FOOT_EXTENSION * screen_rake * arch_clearance) * glass_advance
	return Vector3(0.0, ROOF_LIFT * lift + flatten, -COWL_ADVANCE * advance - screen_offset)

static func point(rest: Vector3) -> Vector3:
	var adjusted := rest + _cabin_offset(rest)
	var x := absf(rest.x)
	# The hollow above the sill rises toward the rear wheel. Keep the door
	# opening, glass foot and both wheel arches on their established stations.
	var flank := smoothstep(0.69, 0.84, x) * (1.0 - smoothstep(0.71, 1.12, absf(rest.z)))
	if flank > 0.0:
		var sweep := 0.415 + 0.102 * smoothstep(-0.92, 0.92, rest.z)
		var waist := exp(-pow((rest.y - sweep) / 0.121, 2))
		var ledge := exp(-pow((rest.y - sweep + 0.123) / 0.072, 2))
		var belt := exp(-pow((rest.y - 0.735) / 0.075, 2))
		adjusted.x += signf(rest.x) * flank * (0.018 * belt + 0.015 * ledge - 0.054 * waist)
	if rest.z >= -1.08:
		return adjusted
	var nose: float = 1.0 - smoothstep(-2.23, -1.84, rest.z)
	var upper: float = smoothstep(0.33, 0.63, rest.y)
	# The outboard lip of the arch and the windscreen joint anchor the hood.
	var span: float = smoothstep(-2.245, -2.04, rest.z) * (1.0 - smoothstep(-1.38, -1.08, rest.z))
	var shoulder: float = lerpf(0.53, 0.745, smoothstep(-2.24, -1.08, rest.z))
	var flute: float = exp(-pow((x - shoulder + 0.155) / 0.195, 2))
	var crest: float = exp(-pow((x - shoulder) / 0.138, 2))
	var skin: float = span * upper * (1.0 - smoothstep(0.78, 0.875, x))
	var delta_y: float = skin * (0.049 * crest - 0.027 * flute - 0.011)
	# A broad transverse crown gives the centre a moving reflection as the
	# camera or sun moves; the flutes turn into the outer fender crowns.
	delta_y += 0.039 * span * upper * (1.0 - smoothstep(0.0, 0.62, x))
	# Carry the hood crown towards the lamps, fading into the front fenders.
	var hood_front := 1.0 - smoothstep(-2.24, -1.36, rest.z)
	delta_y += 0.036 * hood_front * upper
	var lip: float = 1.0 - smoothstep(0.26, 0.36, rest.y)
	var intake: float = smoothstep(0.27, 0.36, rest.y) * (1.0 - smoothstep(0.42, 0.57, rest.y))
	var delta_z: float = nose * (0.019 * intake - 0.031 * lip - 0.025 * upper * (1.0 - smoothstep(0.1, 0.75, x)))
	# Add the overhang ahead of the tire opening so its leading rim stays round.
	var arch_front := -BODY.AXLE - 0.43
	delta_z -= NOSE_EXTENSION * (1.0 - smoothstep(-2.19, arch_front, rest.z))
	# A common arc carries the running light, bonnet rim and dam around
	# the corners. Ease its taper out ahead of the tire opening.
	var plan := 1.0 - smoothstep(-2.21, arch_front, rest.z)
	var corner := maxf(0.0, (x - 0.55) / 0.30)
	delta_z += 0.080 * corner * corner * plan
	delta_y -= 0.026 * plan * upper
	return adjusted + Vector3(-0.072 * rest.x * plan, delta_y, delta_z)

static func apply(parent: Node3D) -> void:
	var seams: Array[MeshInstance3D] = []
	for part: MeshInstance3D in parent.find_children("*", "MeshInstance3D", true, false):
		if part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		if not part.mesh is ArrayMesh or part.transform != Transform3D.IDENTITY:
			continue
		var bounds := part.mesh.get_aabb()
		if bounds.position.z >= 1.70 or (bounds.position.z >= -1.08 and bounds.end.y <= 0.31):
			continue
		var label := String(part.name)
		if label.begins_with("RefMirror"):
			# Translate the complete mirror rigidly with its mounting point.
			part.position += _cabin_offset(CABIN.side_point(1.0, 0.19, 0.16))
			continue
		if label == "SportBonnetShutLine" or label.begins_with("VoltHoodShutLineV5_"):
			seams.append(part)
		elif label != "ReferenceFrontLightbar":
			_shape_part(part)
	for seam: MeshInstance3D in seams:
		_seat_bonnet_line(seam)
	if parent.name == "ElectricFastback":
		CABIN.finish_quarter_glass(parent)
		fit_lightbar(parent.get_node("ReferenceFrontLightbar"))
		_fit_visor(parent)
		preload("res://vehicle/electric_front_fascia.gd").build(parent,point)

static func _shape_part(part: MeshInstance3D) -> void:
	var source := part.mesh as ArrayMesh
	if not _meshes.has(source):
		if _meshes.size() >= 256:
			_meshes.erase(_meshes.keys()[0])
		_meshes[source] = _reshape(source, str(part.name))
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
		return Vector3(origin.x, origin.y, hit.get("position", light).z - 0.0070)
	var housing: MeshInstance3D = parent.get_node("ReferenceFrontLampHousing")
	MESH.patch(parent, "VoltNoseCentreVisor", 32, 2, strip, housing.material_override, Vector3.FORWARD)
	_badge(parent,parent.get_node("VoltNoseCentreVisor").mesh.generate_triangle_mesh(),point(BODY.front_lightbar_point(0.5,0.0)))

static func _badge(parent: Node3D, backing: TriangleMesh, light: Vector3) -> void:
	var outline := PackedVector2Array([Vector2(0.004,0.020),Vector2(0.016,0.020),Vector2(0.004,0.004),
		Vector2(0.014,0.004),Vector2(-0.011,-0.019),Vector2(-0.006,-0.003),Vector2(-0.015,-0.003)])
	var corners := PackedVector3Array()
	for p in outline:
		var origin := Vector3(p.x,light.y-0.029+p.y,-3)
		var hit := backing.intersect_ray(origin,Vector3.BACK)
		if hit.is_empty(): return
		corners.append(hit.position + Vector3.FORWARD*0.0013)
	var indices := Geometry2D.triangulate_polygon(outline)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(0,indices.size(),3):
		var a := corners[indices[i]]
		var b := corners[indices[i+1]]
		var c := corners[indices[i+2]]
		for vertex: Vector3 in [a,b,c] if (b-a).cross(c-a).z > 0 else [a,c,b]:
			surface.set_normal(Vector3.FORWARD)
			surface.add_vertex(vertex)
	var badge := MeshInstance3D.new()
	badge.name = "VoltFrontEmblem"
	badge.mesh = surface.commit()
	badge.material_override = CompactFinish.alloy(Color("d8e0e5"))
	badge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(badge)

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


static func _bonnet_perimeter(t: float) -> Vector3:
	# Draw one half from the centre of the nose to the cowl, then mirror it.
	# The cubic tangents carry the long shoulder into the rounded leading edge.
	var half := 2.0 * minf(t, 1.0 - t)
	var panel: Vector2
	if half < 0.34:
		panel = Vector2(0, -2.187).bezier_interpolate(Vector2(0.29, -2.187), Vector2(0.507, -2.150), Vector2(0.548, -2.015), half / 0.34)
	elif half < 0.72:
		panel = Vector2(0.548, -2.015).bezier_interpolate(Vector2(0.581, -1.906), Vector2(0.668, -1.34), Vector2(0.697, -1.112), (half - 0.34) / 0.38)
	elif half < 0.81:
		panel = Vector2(0.697, -1.112).bezier_interpolate(Vector2(0.704, -1.057), Vector2(0.687, -1.054), Vector2(0.63, -1.053), (half - 0.72) / 0.09)
	else:
		panel = Vector2(0.63, -1.053).bezier_interpolate(Vector2(0.45, -1.050), Vector2(0.22, -1.038), Vector2(0, -1.038), (half - 0.81) / 0.19)
	return Vector3(panel.x if t <= 0.5 else -panel.x, BODY.shoulder(panel.y) + 0.025, panel.y)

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
			var p := _bonnet_perimeter(t) if label == "SportBonnetShutLine" else BODY.bonnet_shut_line_point(t)
			return point(p)
		var stock := label == "SportBonnetShutLine"
		MESH.fitted_line(frame,temporary,skin,sample,104 if stock else 128,0.0019 if stock else 0.0022,CompactFinish.rubber(Color("10191d")),Vector3.UP,true)
		var fitted: MeshInstance3D = frame.get_node(temporary)
		_bonnet_lines[key] = [skin.mesh, fitted.mesh]
		MESH.meshes.erase(temporary + "_fitted_v2_simple")
		fitted.free()
	preload("res://vehicle/car_budget_reduction.gd").swap(line, _bonnet_lines[key][1])


static func _hood_normal(p: Vector3, v: float) -> Vector3:
	# Fair the highlight over the complete pressed panel. The reduced
	# bonnet has long diagonals that cross the narrow fender flutes.
	var shoulder := lerpf(0.47,0.72,v)
	var flank := (absf(p.x) - shoulder) / 0.205
	var slope := 0.21*p.x + signf(p.x)*0.46*flank*exp(-flank*flank)*sin(PI*v)
	return Vector3(slope,1.0,-lerpf(0.265,0.014,v)).normalized()

static func _reshape(source: ArrayMesh, label: String) -> ArrayMesh:
	var finished := ArrayMesh.new()
	var changed: bool = false
	var hood := label == "ReferenceHood"
	var source_packets: Array = source.get("_surfaces")
	for surface: int in range(source.get_surface_count()):
		var arrays: Array = source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if hood else PackedVector2Array()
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
			if hood:
				var edge := minf(minf(uv[index].x,1.0-uv[index].x),minf(uv[index].y,1.0-uv[index].y))
				normal = normal.slerp(_hood_normal(shaped,uv[index].y), 0.75*smoothstep(0.0,0.085,edge))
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
