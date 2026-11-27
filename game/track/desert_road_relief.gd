extends RefCounted
## Immutable cosmetic elevation. Never supplied to canonical bridge flight.
const VERSION: String = "desert-road-relief-2"
const DEPTH: float = 0.30
const MAX_FIELD_BYTES: int = 8*1024*1024
const MAX_EDGE: float = 1.0
var track: NativeTrack
var field := PackedFloat32Array()
var bounds: Rect2
var _samples: Dictionary = {}
var _cancelled: Callable
var _reusable_meshes: Dictionary = {}

func _init(data: NativeTrack = null) -> void:
	track = data
	if data == null: return
	if data.metadata.get("theme","pine") != "desert": return
	if data.cells.size()*4 > MAX_FIELD_BYTES: return
	var native: RefCounted = preload("res://track/geometry_acceleration.gd").raster()
	if native != null and native.has_method("desert_field"):
		var result: Dictionary = native.desert_field(data.cells,data.deck_cells,Vector2i(data.grid_width,data.grid_height),data.cell_size,data.half_extent,DEPTH)
		if not result.is_empty():
			field = result.field; bounds = result.bounds
			return
	var width := data.grid_width
	var rows := data.grid_height
	var spacing := data.cell_size
	var diagonal := spacing * sqrt(2.0)
	var cells := data.cells
	var deck_cells := data.deck_cells
	field.resize(cells.size())
	# Road and deck cells seed a two-pass chamfer distance. Beyond two metres
	# the height is flat, so greater distances cannot affect any neighbour.
	for y in rows:
		var row_start := y * width
		for x in width:
			var index := row_start + x
			if cells[index] == 0 or deck_cells[index] >= 0:
				field[index] = 0.0
				continue
			var nearest := 2.0
			if x > 0:
				nearest = minf(nearest, field[index - 1] + spacing)
			if y > 0:
				var above := index - width
				nearest = minf(nearest, field[above] + spacing)
				if x > 0:
					nearest = minf(nearest, field[above - 1] + diagonal)
				if x + 1 < width:
					nearest = minf(nearest, field[above + 1] + diagonal)
			field[index] = nearest
	for y in range(rows - 1, -1, -1):
		var row_start := y * width
		for x in range(width - 1, -1, -1):
			var index := row_start + x
			var nearest := field[index]
			if nearest == 0.0:
				continue
			if x + 1 < width:
				nearest = minf(nearest, field[index + 1] + spacing)
			if y + 1 < rows:
				var below := index + width
				nearest = minf(nearest, field[below] + spacing)
				if x > 0:
					nearest = minf(nearest, field[below - 1] + diagonal)
				if x + 1 < width:
					nearest = minf(nearest, field[below + 1] + diagonal)
			field[index] = nearest
	var first := true
	var extent := data.half_extent
	for y in rows:
		var row_start := y * width
		for x in width:
			var index := row_start + x
			field[index] = -DEPTH * (1.0 - smoothstep(0.75, 2.0, field[index]))
			if field[index] == 0.0:
				continue
			var point := Vector2((x + 0.5) * spacing - extent.x, extent.y - (y + 0.5) * spacing)
			if first:
				bounds = Rect2(point, Vector2.ZERO)
				first = false
			else:
				bounds = bounds.expand(point)
	if not first:
		bounds = bounds.grow(spacing * 2.0)

## Independent preparation scratch space over the same immutable elevation grid.
func fork_field() -> RefCounted:
	var copy: RefCounted = get_script().new()
	copy.track = track
	copy.field = field
	copy.bounds = bounds
	return copy

func height(point: Vector2) -> float:
	if field.is_empty(): return 0.0
	var cell: Vector2 = Vector2((point.x+track.half_extent.x)/track.cell_size,(track.half_extent.y-point.y)/track.cell_size)-Vector2.ONE*0.5
	var x: int = floori(cell.x); var y: int = floori(cell.y)
	var fx: float = cell.x-x; var fy: float = cell.y-y
	return lerpf(lerpf(_cell(x,y),_cell(x+1,y),fx),lerpf(_cell(x,y+1),_cell(x+1,y+1),fx),fy)

func _cell(x: int, y: int) -> float:
	if x < 0 or y < 0 or x >= track.grid_width or y >= track.grid_height: return 0.0
	return field[y*track.grid_width+x]

func sample(point: Vector2) -> Vector3:
	if _samples.has(point): return _samples[point]
	var value: float = height(point)
	var step: float = track.cell_size*0.25
	var result := Vector3((height(point+Vector2(step,0))-height(point-Vector2(step,0)))/(step*2.0),value,(height(point+Vector2(0,-step))-height(point+Vector2(0,step)))/(step*2.0))
	if _samples.size() < 32768: _samples[point] = result
	return result

func apply(root: Node3D, sliced: bool = false) -> void:
	if field.is_empty(): return
	await _apply_node(root,root.global_transform.affine_inverse(),sliced)
	_samples.clear()
	_reusable_meshes.clear()

func reuse_from(root: Node3D, previous: RefCounted) -> void:
	# Borrow only resources already owned/accounted by the retained scene.
	# A new road footprint or grid rejects every old deformation.
	if previous == null or field != previous.field or track.half_extent != previous.track.half_extent or track.cell_size != previous.track.cell_size: return
	for node: Node in root.find_children("*","MeshInstance3D",true,false):
		if node.mesh != null and node.mesh.has_meta("editor_relief_source"):
			_reusable_meshes[node.mesh.get_meta("editor_relief_source")] = node.mesh

func _apply_node(node: Node, inverse: Transform3D, sliced: bool) -> void:
	if sliced and not _current_node(node): return
	var installer: Node = node
	while installer != null and not "world_built" in installer: installer = installer.get_parent()
	var race_install: bool = sliced and installer != null and installer.preserve_relief_surfaces
	if node is Node3D and node.has_meta("prop_origin"):
		# Movable props remain rigid; their presenter owns subsequent support.
		if not node.has_meta("desert_road_relief"):
			var p: Vector3 = inverse*node.global_position
			node.position += node.get_parent_node_3d().global_basis.inverse()*Vector3.UP*height(Vector2(p.x,-p.z))
			node.set_meta("desert_road_relief",true)
		return
	if node is MultiMeshInstance3D and node.multimesh != null:
		var original: MultiMesh = node.multimesh
		if not original.has_meta("desert_road_relief"):
			# Construct formats/count before the buffer. Resource.duplicate can
			# assign these in the wrong order, and headless has no backing buffer.
			var batch := MultiMesh.new()
			batch.transform_format = original.transform_format
			batch.use_colors = original.use_colors; batch.use_custom_data = original.use_custom_data
			batch.mesh = original.mesh; batch.instance_count = original.instance_count
			batch.visible_instance_count = original.visible_instance_count
			var buffer: PackedFloat32Array = original.buffer
			if not buffer.is_empty(): batch.buffer = buffer
			var to_world: Transform3D = inverse*node.global_transform
			for i: int in range(batch.instance_count):
				var pose: Transform3D = batch.get_instance_transform(i)
				var p: Vector3 = to_world*pose.origin
				pose.origin += to_world.basis.inverse()*Vector3.UP*height(Vector2(p.x,-p.z))
				batch.set_instance_transform(i,pose)
			# Preserve automatic bounds for moving instances. Only authored
			# custom bounds need the extra downward extent.
			if original.custom_aabb != AABB():
				var aabb: AABB = original.custom_aabb
				aabb.position.y -= DEPTH; aabb.size.y += DEPTH
				batch.custom_aabb = aabb
			batch.set_meta("desert_road_relief",VERSION); node.multimesh = batch
	elif node is MeshInstance3D and node.mesh != null:
		if node.is_in_group("contact_lighting") or node.is_in_group("race_bridge_rendering") and node.name.contains("Shadow"):
			if not node.has_meta("desert_road_relief"):
				var p: Vector3 = inverse*node.global_position
				node.position += node.get_parent_node_3d().global_basis.inverse()*Vector3.UP*height(Vector2(p.x,-p.z)); node.set_meta("desert_road_relief",true)
		elif not node.mesh.has_meta("desert_road_relief"):
			var to_world: Transform3D = inverse*node.global_transform
			var material: ShaderMaterial = node.material_override as ShaderMaterial
			var refine: bool = material != null and not node.is_in_group("race_bridge_rendering")
			# Transform small rigid meshes in the current slice. A separate worker
			# for each tiny mesh costs two frames during a cold editor build.
			var small_mesh: bool = sliced and not refine
			var vertex_count: int = 0
			if small_mesh:
				for surface: int in range(node.mesh.get_surface_count()): vertex_count += node.mesh.surface_get_array_len(surface)
				small_mesh = vertex_count <= 384
			# Refine terrain/skirts across their interior so an unchanged large
			# source triangle cannot remain as a flat lid over the recessed road.
			if sliced and not small_mesh:
				# Snapshot streams on main; subdivision and normal sampling use
				# plain arrays on a private worker. Publish GPU resources on main.
				var streams: Array = []
				var materials: Array = []
				for surface: int in range(node.mesh.get_surface_count()):
					streams.append(node.mesh.surface_get_arrays(surface))
					materials.append(node.mesh.surface_get_material(surface))
				var hash := HashingContext.new(); hash.start(HashingContext.HASH_SHA256)
				hash.update(var_to_bytes([streams,to_world,refine]))
				var key: String = hash.finish().hex_encode()
				if _reusable_meshes.has(key):
					node.mesh = _reusable_meshes[key]
					_refresh_spatial_ranges(node)
					for child: Node in node.get_children():
						if not is_instance_valid(node) or not _current_node(node): return
						if is_instance_valid(child): await _apply_node(child,inverse,sliced)
					return
				var worker = get_script().new()
				worker.track = track; worker.field = field; worker.bounds = bounds
				# Race installation retains the original surface/index streams and
				# draw count. CPU deformation still runs off-thread. A large original
				# surface remains one indivisible upload; editor uploads stay split.
				var split_surfaces: bool = installer == null or not installer.preserve_relief_surfaces
				var job = preload("res://editor/work_job.gd").start(worker.prepare_uploads.bind(streams,to_world,refine,split_surfaces),node.get_tree())
				while not job.done:
					await node.get_tree().process_frame
					if not is_instance_valid(node) or not node.is_inside_tree(): job.cancel(); return
					if not _current_node(node): job.cancel()
				if job.aborted: return
				if not job.result is Array or job.result.is_empty(): return
				var prepared: Array = job.result
				var mesh := ArrayMesh.new()
				for upload: Dictionary in prepared:
					if not is_instance_valid(node) or not _current_node(node): return
					if installer != null and not await installer._budget_install(upload.arrays[Mesh.ARRAY_VERTEX].size()): return
					# The scene may have been retired while the upload budget yielded.
					if not is_instance_valid(node) or not _current_node(node): return
					mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,upload.arrays)
					mesh.surface_set_material(mesh.get_surface_count()-1,materials[int(upload.surface)])
				mesh.set_meta("desert_road_relief",VERSION)
				mesh.set_meta("editor_relief_source",key); node.mesh = mesh
			else: node.mesh = deform(node.mesh,to_world,refine)
		_refresh_spatial_ranges(node)
		if sliced and node.is_inside_tree():
			# Prepared roads already carry their relief. Charge these short visits
			# to the editor's frame budget along with mesh installs and scenery.
			if race_install or (installer != null and installer.editor_preview): await installer._yield_build()
			else: await node.get_tree().process_frame
	# Child coroutines can also yield while this parent or its siblings retire.
	if sliced and (not is_instance_valid(node) or not _current_node(node)): return
	for child: Node in node.get_children():
		if sliced and (not is_instance_valid(node) or not _current_node(node)): return
		if is_instance_valid(child): await _apply_node(child,inverse,sliced)

func _refresh_spatial_ranges(node: MeshInstance3D) -> void:
	if not node.has_meta("spatial_object_ends"): return
	var ends: PackedInt32Array = node.get_meta("spatial_object_ends")
	var count: int = 0
	for surface: int in range(node.mesh.get_surface_count()):
		var corners: int = node.mesh.surface_get_array_index_len(surface)
		count += corners if corners > 0 else node.mesh.surface_get_array_len(surface)
	if not ends.is_empty() and ends[-1] == count: return
	# Subdivision inserts triangles into the ordered prop stream. Its old object
	# boundaries no longer describe that stream. Keep the complete assembly in
	# one draw, preserving every face and its ordering instead of using stale IDs.
	node.set_meta("spatial_object_ends", PackedInt32Array([count]))
	node.set_meta("spatial_object_centres", PackedVector3Array([node.mesh.get_aabb().get_center()]))

func _current_node(node: Node) -> bool:
	if not is_instance_valid(node) or not node.is_inside_tree(): return false
	var ancestor: Node = node
	while ancestor != null:
		if "world_built" in ancestor and ancestor.build_current.is_valid() and not ancestor._build_is_current(): return false
		ancestor = ancestor.get_parent()
	return true

func deform(source: Mesh, transform: Transform3D, refine: bool) -> ArrayMesh:
	var streams: Array = []
	for surface: int in range(source.get_surface_count()):
		streams.append(source.surface_get_arrays(surface))
	var prepared: Array = prepare_arrays(Callable(),streams,transform,refine)
	var mesh := ArrayMesh.new()
	for surface: int in range(prepared.size()):
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,prepared[surface])
		mesh.surface_set_material(surface,source.surface_get_material(surface))
	mesh.set_meta("desert_road_relief",VERSION)
	return mesh

func prepare_arrays(cancelled: Callable, streams: Array, transform: Transform3D, refine: bool) -> Array:
	_cancelled = cancelled
	if not field.is_empty():
		var accelerated: Array = preload("res://track/geometry_acceleration.gd").relief(streams,self,transform,refine,cancelled)
		if not accelerated.is_empty():
			_samples.clear()
			return accelerated
		if cancelled.is_valid() and cancelled.call(): return []
	var result: Array = []
	var inverse: Transform3D = transform.affine_inverse()
	for arrays: Array in streams:
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var tool := SurfaceTool.new(); tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var count: int = indices.size() if not indices.is_empty() else vertices.size()
		for first: int in range(0,count,3):
			if _cancelled.is_valid() and _cancelled.call(): return []
			var triangle: Array = []
			for j: int in range(3):
				var i: int = indices[first+j] if not indices.is_empty() else first+j
				triangle.append([transform*vertices[i],transform.basis.inverse().transposed()*arrays[Mesh.ARRAY_NORMAL][i] if arrays[Mesh.ARRAY_NORMAL] != null else Vector3.UP,arrays[Mesh.ARRAY_TEX_UV][i] if arrays[Mesh.ARRAY_TEX_UV] != null else Vector2.ZERO,arrays[Mesh.ARRAY_TEX_UV2][i] if arrays[Mesh.ARRAY_TEX_UV2] != null else Vector2.ZERO,arrays[Mesh.ARRAY_COLOR][i] if arrays[Mesh.ARRAY_COLOR] != null else Color.WHITE])
			_triangle(tool,triangle,inverse,refine,0)
		tool.index(); result.append(tool.commit_to_arrays())
	_samples.clear()
	return result

func prepare_uploads(cancelled: Callable, streams: Array, transform: Transform3D, refine: bool, split_surfaces: bool = true) -> Array:
	var prepared: Array = prepare_arrays(cancelled,streams,transform,refine)
	var result: Array = []
	for surface: int in range(prepared.size()):
		if cancelled.call(): return []
		var uploads: Array = preload("res://editor/road_sections.gd").split(prepared[surface]) if split_surfaces else [prepared[surface]]
		for arrays: Array in uploads: result.append({"arrays":arrays,"surface":surface})
	return result

func _triangle(tool: SurfaceTool, triangle: Array, inverse: Transform3D, refine: bool, depth: int) -> void:
	if _cancelled.is_valid() and _cancelled.call(): return
	var a: Vector3 = triangle[0][0]; var b: Vector3 = triangle[1][0]; var c: Vector3 = triangle[2][0]
	var lengths: Array[float] = [Vector2(a.x-b.x,a.z-b.z).length_squared(),Vector2(b.x-c.x,b.z-c.z).length_squared(),Vector2(c.x-a.x,c.z-a.z).length_squared()]
	var longest: int = 0
	if lengths[1] > lengths[longest]: longest = 1
	if lengths[2] > lengths[longest]: longest = 2
	if refine and depth < 28 and lengths[longest] > MAX_EDGE*MAX_EDGE:
		var rectangle := Rect2(Vector2(a.x,-a.z),Vector2.ZERO).expand(Vector2(b.x,-b.z)).expand(Vector2(c.x,-c.z))
		if rectangle.intersects(bounds,true):
			var values: Array[float] = []
			for p: Vector3 in [a,b,c,(a+b)*0.5,(b+c)*0.5,(c+a)*0.5,(a+b+c)/3.0]: values.append(height(Vector2(p.x,-p.z)))
			var uniform: bool = values.min() == values.max()
			if not uniform or lengths[longest] > 16.0:
				var next: int = (longest+1)%3; var other: int = (longest+2)%3
				var mid: Array = []
				for attr: int in range(5): mid.append(triangle[longest][attr].lerp(triangle[next][attr],0.5))
				_triangle(tool,[triangle[longest],mid,triangle[other]],inverse,refine,depth+1)
				_triangle(tool,[mid,triangle[next],triangle[other]],inverse,refine,depth+1)
				return
	for row: Array in triangle:
		var p: Vector3 = row[0]; var n: Vector3 = row[1]; var relief: Vector3 = sample(Vector2(p.x,-p.z))
		p.y += relief.y
		n = Vector3(n.x-relief.x*n.y,n.y,n.z-relief.z*n.y).normalized()
		tool.set_normal((inverse.basis.inverse().transposed()*n).normalized()); tool.set_uv(row[2]); tool.set_uv2(row[3]); tool.set_color(row[4]); tool.add_vertex(inverse*p)
