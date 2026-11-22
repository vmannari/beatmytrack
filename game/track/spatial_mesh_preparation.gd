extends RefCounted
## CPU-only numeric spatial partition. Input arrays remain immutable.
static func run(cancelled: Callable, arrays: Array, indices: PackedInt32Array, vertices: PackedVector3Array, count: int, object_ends: PackedInt32Array, object_centres: PackedVector3Array, tile_size: float, max_chunks: int, lod_packets: Array = [], packed_source: Dictionary = {}) -> Array[Dictionary]:
	var size: float = tile_size
	var groups: Dictionary = {}
	while true:
		groups.clear()
		for start: int in range(0,count,3):
			if start % 768 == 0 and cancelled.call(): return []
			var a: int = indices[start] if not indices.is_empty() else start
			var b: int = indices[start+1] if not indices.is_empty() else start+1
			var c: int = indices[start+2] if not indices.is_empty() else start+2
			var center: Vector3 = (vertices[a]+vertices[b]+vertices[c])/3.0
			if not object_ends.is_empty():
				var object: int = object_ends.bsearch(start+1)
				assert(object<object_centres.size(),"Static prop assembly ranges must cover every triangle.")
				center = object_centres[object]
			var key := Vector2i(floori(center.x/size),floori(center.z/size))
			if not groups.has(key): groups[key] = PackedInt32Array()
			groups[key].append_array(PackedInt32Array([a,b,c]))
		if groups.size() <= max_chunks: break
		size *= 2.0
	if groups.size() <= 1: return []
	var lod_groups: Dictionary = {}
	for packet: Dictionary in lod_packets:
		var parts: Dictionary = {}
		var data: PackedByteArray = packet.data
		var stride: int = packet.stride
		var ends: PackedInt32Array = packet.object_ends
		for start: int in range(0,data.size()/stride,3):
			if start % 768 == 0 and cancelled.call(): return []
			var triangle := PackedInt32Array()
			for corner: int in range(3): triangle.append(data.decode_u16((start+corner)*stride) if stride == 2 else data.decode_u32((start+corner)*stride))
			var center: Vector3 = (vertices[triangle[0]]+vertices[triangle[1]]+vertices[triangle[2]])/3.0
			if not ends.is_empty(): center = object_centres[ends.bsearch(start+1)]
			var key := Vector2i(floori(center.x/size),floori(center.z/size))
			if not groups.has(key):
				# A collapsed face can move its centroid across a tile edge. Keep it
				# in an existing full-detail chunk; its actual AABB includes every vertex.
				var distance: float = INF
				var target: Vector2i = key
				for candidate: Vector2i in groups:
					var next: float = Vector2(candidate).distance_squared_to(Vector2(target))
					if next < distance: distance = next; key = candidate
			if not parts.has(key): parts[key] = PackedInt32Array()
			parts[key].append_array(triangle)
		lod_groups[float(packet.error)] = parts
	var result: Array[Dictionary] = []
	for key: Vector2i in groups:
		if cancelled.call(): return []
		var chosen: PackedInt32Array = groups[key]
		var map: Dictionary = {}
		var used := PackedInt32Array()
		for corner: int in range(chosen.size()):
			if corner % 512 == 0 and cancelled.call(): return []
			var original: int = chosen[corner]
			if not map.has(original):
				map[original] = used.size()
				used.append(original)
			chosen[corner] = map[original]
		var lods: Dictionary = {}
		for error: float in lod_groups:
			var local: PackedInt32Array = lod_groups[error].get(key,PackedInt32Array())
			# No reduced triangles assigned here means this full-detail chunk is
			# retained. An empty LOD is not a supported renderer representation.
			if local.is_empty(): continue
			for corner: int in range(local.size()):
				if corner % 512 == 0 and cancelled.call(): return []
				var original: int = local[corner]
				if not map.has(original): map[original] = used.size(); used.append(original)
				local[corner] = map[original]
			lods[error] = local
		if not packed_source.is_empty():
			var surface: Dictionary = _chunk_surface(packed_source,vertices,used,chosen,cancelled)
			if surface.is_empty(): return []
			var chunk: Dictionary = {"key":key,"size":size,"surface":surface}
			if not lods.is_empty():
				chunk.lod_bytes = preload("res://track/scenery_mesh_lods.gd").set_packet_lods(surface,lods,2 if used.size() <= 65536 else 4)
			result.append(chunk)
			continue
		var part: Array = []
		part.resize(Mesh.ARRAY_MAX)
		for attribute: int in range(Mesh.ARRAY_INDEX):
			if arrays[attribute] == null: continue
			var data: Variant = arrays[attribute].slice(0,0)
			var stride: int = 4 if attribute in [Mesh.ARRAY_TANGENT,Mesh.ARRAY_BONES,Mesh.ARRAY_WEIGHTS] else 1
			data.resize(used.size()*stride)
			for index: int in range(used.size()):
				if index % 256 == 0 and cancelled.call(): return []
				for component: int in range(stride):
					data[index*stride+component] = arrays[attribute][used[index]*stride+component]
			part[attribute] = data
		part[Mesh.ARRAY_INDEX] = chosen
		var entry: Dictionary = {"key":key,"size":size,"arrays":part,"used":used}
		if not lods.is_empty(): entry.lods = lods
		result.append(entry)
	return result

static func _chunk_surface(source: Dictionary, vertices: PackedVector3Array, used: PackedInt32Array, indices: PackedInt32Array, cancelled: Callable) -> Dictionary:
	var positions := PackedByteArray()
	var normals := PackedByteArray()
	var attributes := PackedByteArray()
	var minimum: Vector3 = vertices[used[0]]
	var maximum: Vector3 = minimum
	var position_stride: int = source.position_stride
	var normal_stride: int = source.normal_stride
	var attribute_stride: int = source.attribute_stride
	var normal_start: int = vertices.size()*position_stride
	var raw: PackedByteArray = source.vertex_data
	var attr: PackedByteArray = source.get("attribute_data",PackedByteArray())
	var cursor: int = 0
	while cursor < used.size():
		if cancelled.call(): return {}
		var end: int = cursor+1
		while end < used.size() and used[end] == used[end-1]+1: end += 1
		for i: int in range(cursor,end):
			if i % 512 == 0 and cancelled.call(): return {}
			var point: Vector3 = vertices[used[i]]
			minimum = minimum.min(point)
			maximum = maximum.max(point)
		var first: int = used[cursor]
		var last: int = used[end-1]+1
		positions.append_array(raw.slice(first*position_stride,last*position_stride))
		if normal_stride: normals.append_array(raw.slice(normal_start+first*normal_stride,normal_start+last*normal_stride))
		if attribute_stride: attributes.append_array(attr.slice(first*attribute_stride,last*attribute_stride))
		cursor = end
	var bounds := AABB(minimum,(maximum-minimum).max(Vector3.ONE*0.00001))
	positions.append_array(normals)
	var index_data: PackedByteArray
	if used.size() <= 65536:
		index_data.resize(indices.size()*2)
		for i: int in range(indices.size()): index_data.encode_u16(i*2,indices[i])
	else:
		index_data = indices.to_byte_array()
	var surface: Dictionary = {"primitive":Mesh.PRIMITIVE_TRIANGLES,"format":int(source.format)|Mesh.ARRAY_FORMAT_INDEX,
		"vertex_count":used.size(),"vertex_data":positions,"aabb":bounds,"index_count":indices.size(),"index_data":index_data}
	if attribute_stride: surface.attribute_data = attributes
	return surface
