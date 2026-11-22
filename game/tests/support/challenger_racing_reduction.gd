extends RefCounted
## Offline-only endpoint collapses from the measured racing master.
const RECIPE := "res://../art_sources/challenger_hellcat_v1/racing_reduction.json"

static func reduce_mesh(source: ArrayMesh, entry: Dictionary) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var faces: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	assert(points.size()==int(entry.vertex_count) and faces.size()==3*int(entry.source_triangles))
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(faces.to_byte_array())
	assert(digest.finish().hex_encode()==entry.index_sha256,"Reduction recipe must match source topology")
	var remap := PackedInt32Array()
	for i in points.size(): remap.append(int(entry.remap.get(str(i),i)))
	var positions: Dictionary = entry.get("positions", {})
	for key: String in positions:
		var xyz: Array = positions[key]
		points[int(key)] = Vector3(xyz[0], xyz[1], xyz[2])
	var result := PackedInt32Array()
	for i in range(0,faces.size(),3):
		var a := remap[faces[i]]
		var b := remap[faces[i+1]]
		var c := remap[faces[i+2]]
		if points[a]==points[b] or points[b]==points[c] or points[a]==points[c]: continue
		result.append(a)
		result.append(b)
		result.append(c)
	var packets: Array = source.get("_surfaces").duplicate(true)
	if not entry.get("normals", {}).is_empty():
		smooth_normals(packets[0], arrays, entry.normals)
	if not positions.is_empty():
		arrays[Mesh.ARRAY_VERTEX] = points
		var encoded := ArrayMesh.new()
		encoded.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var packet: Dictionary = packets[0]
		var replacement: Dictionary = encoded.get("_surfaces")[0]
		assert(replacement.format == packet.format)
		var stride := RenderingServer.mesh_surface_get_format_vertex_stride(packet.format, points.size())
		var original: PackedByteArray = packet.vertex_data
		packet.vertex_data = (replacement.vertex_data as PackedByteArray).slice(0, stride*points.size()) + original.slice(stride*points.size())
		packet.aabb = replacement.aabb
	var bytes := PackedByteArray()
	assert(points.size()<65536)
	bytes.resize(2*result.size())
	for i in result.size(): bytes.encode_u16(2*i,result[i])
	packets[0].index_data=bytes
	packets[0].index_count=result.size()
	var mesh := ArrayMesh.new()
	mesh.set("_surfaces",packets)
	var compact: ArrayMesh = preload("res://tests/support/car_static_reduction_bake.gd").new().compact(mesh)
	for property: StringName in source.get_meta_list():
		compact.set_meta(property,source.get_meta(property))
	return compact

static func smooth_normals(packet: Dictionary, arrays: Array, overrides: Dictionary) -> void:
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	for key: String in overrides:
		var i := int(key)
		var xyz: Array = overrides[key]
		var normal := Vector3(xyz[0], xyz[1], xyz[2]).normalized()
		normals[i] = normal
		if not tangents.is_empty():
			var tangent := Vector3(tangents[4*i], tangents[4*i+1], tangents[4*i+2])
			tangent = tangent.slide(normal).normalized()
			assert(tangent.is_normalized())
			for axis: int in 3:
				tangents[4*i+axis] = tangent[axis]
	arrays[Mesh.ARRAY_NORMAL] = normals
	if not tangents.is_empty():
		arrays[Mesh.ARRAY_TANGENT] = tangents
	# Let Godot encode the frames. Copy only the edited normal/tangent records
	# so paint coordinates, untouched normals and all other streams stay exact.
	var encoded := ArrayMesh.new()
	encoded.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var other: Dictionary = encoded.get("_surfaces")[0]
	assert(other.format == packet.format)
	var start := normals.size() * RenderingServer.mesh_surface_get_format_vertex_stride(packet.format, normals.size())
	var stride := RenderingServer.mesh_surface_get_format_normal_tangent_stride(packet.format, normals.size())
	var input: PackedByteArray = other.vertex_data
	var output: PackedByteArray = packet.vertex_data
	for key: String in overrides:
		var offset := start + int(key) * stride
		for j: int in stride:
			output[offset+j] = input[offset+j]
	packet.vertex_data = output
