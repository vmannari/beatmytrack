extends ShoulderMesh
## Cosmetic Grass verge; clipping and parallel solving remain in ShoulderMesh.
## Stones and blades use the same draw, masks, prepared arrays and cache budget.
const INNER_HEIGHT: float = 0.027
const OUTER_HEIGHT: float = -0.038
const ROAD_OFFSET: float = 0.365 # Marking centre to outside of rounded asphalt lip.
const MAX_DETAILS: int = 2048
const DETAIL_GRID: float = 0.34
var detail_count: int = 0
var details_enabled: bool = true
var _cells_emitted: Dictionary = {}
var _points := PackedVector2Array()
var _across := PackedFloat32Array()
var _heights := PackedFloat32Array()

# Reduced planning roads store four border vectors per edge until clipping.
var compact_edges: bool = false
var edges := PackedVector2Array()
var target_tiles: Dictionary = {}

func emit(tool: SurfaceTool, yield_step: Callable = Callable(), cancelled: Callable = Callable()) -> int:
	if compact_edges and not edges.is_empty():
		var native: RefCounted = preload("res://track/geometry_acceleration.gd").roads()
		if native != null and native.has_method("editor_verge_samples"):
			var collected: Dictionary = native.editor_verge_samples(edges,target_tiles,Geometry2D,cancelled)
			if collected.has("points"): return emit_collected(tool,collected.points,collected.uv,cancelled)
			if cancelled.is_valid() and cancelled.call(): return 0
		for i: int in range(0,edges.size(),4): add_roadside(edges[i],edges[i+1],edges[i+2],edges[i+3])
		if not target_tiles.is_empty(): preload("res://editor/road_update.gd").subset(self,target_tiles)
	return await super.emit(tool,yield_step,cancelled)

static func width(point: Vector2) -> float:
	return ROAD_OFFSET+0.475+0.085*sin(point.x*0.43+point.y*0.19)+0.04*sin(point.y*0.91-point.x*0.57)

func add_roadside(a: Vector2, b: Vector2, normal_a: Vector2, normal_b: Vector2) -> void:
	# Material coverage keeps the original broad, irregular footprint. The
	# raised cross-section ends earlier; its toe is independent of pigment UVs.
	var old_a: float = preload("res://track/road_surface_height.gd").width(a,"pine")
	var old_b: float = preload("res://track/road_surface_height.gd").width(b,"pine")
	var offsets_a: Array[float] = [0.0,ROAD_OFFSET,width(a),old_a]
	var offsets_b: Array[float] = [0.0,ROAD_OFFSET,width(b),old_b]
	var heights: Array[float] = [INNER_HEIGHT,INNER_HEIGHT,OUTER_HEIGHT,OUTER_HEIGHT]
	for band: int in range(3):
		var p: Vector2 = a+normal_a*offsets_a[band]
		var q: Vector2 = b+normal_b*offsets_b[band]
		var outer_p: Vector2 = a+normal_a*offsets_a[band+1]
		var outer_q: Vector2 = b+normal_b*offsets_b[band+1]
		_add_profile_triangle(PackedVector2Array([p,outer_q,q]),Vector3(offsets_a[band]/old_a,offsets_b[band+1]/old_b,offsets_b[band]/old_b),Vector3(heights[band],heights[band+1],heights[band]))
		_add_profile_triangle(PackedVector2Array([p,outer_p,outer_q]),Vector3(offsets_a[band]/old_a,offsets_a[band+1]/old_a,offsets_b[band+1]/old_b),Vector3(heights[band],heights[band+1],heights[band+1]))

func _add_profile_triangle(points: PackedVector2Array, coverage: Vector3, heights: Vector3) -> void:
	var previous: int = triangles.size()
	_add_triangle(points,coverage)
	if triangles.size() == previous: return
	var u: Vector2 = points[1]-points[0]
	var v: Vector2 = points[2]-points[0]
	var gradient := Vector2((heights.y-heights.x)*v.y-(heights.z-heights.x)*u.y,u.x*(heights.z-heights.x)-v.x*(heights.y-heights.x))/u.cross(v)
	triangles[-1]["height_gradient"] = gradient
	triangles[-1]["height_offset"] = heights.x-gradient.dot(points[0])

func _vertex_uv(source: Dictionary, point: Vector2) -> Vector2:
	var uv: Vector2 = super._vertex_uv(source,point)
	uv.x = clampf(source.height_gradient.dot(point)+source.height_offset,OUTER_HEIGHT,INNER_HEIGHT) if source.has("height_gradient") else lerpf(INNER_HEIGHT,OUTER_HEIGHT,uv.y)
	return uv

func _emit_vertex(tool: SurfaceTool, point: Vector2, uv: Vector2) -> void:
	_points.append(point); _across.append(uv.y); _heights.append(uv.x)
	if _points.size() < 3: return
	_emit_triangle(tool)

func emit_collected(tool: SurfaceTool, points: PackedVector2Array, uvs: PackedVector2Array, cancelled: Callable) -> int:
	# The native collector returns complete triangles. Batch dispatch while
	# retaining the same triangle and detail order as per-vertex emission.
	# A cancelled earlier emission can leave a partial triangle. Preserve the
	# ordinary vertex-by-vertex sequence when resuming from that state.
	if not _points.is_empty():
		for i: int in range(points.size()):
			if i % 128 == 0 and cancelled.is_valid() and cancelled.call(): return 0
			_emit_vertex(tool,points[i],uvs[i])
		return points.size()/3
	if not details_enabled:
		var native: RefCounted = preload("res://track/geometry_acceleration.gd").roads()
		if native != null and native.has_method("editor_verge"):
			var count: int = native.editor_verge(tool,points,uvs,cancelled)
			if count == points.size(): return count/3
			if count >= 0:
				for corner: int in range(count-count%3,count): _emit_vertex(tool,points[corner],uvs[corner])
				return 0
		var next_check: int = 0 if cancelled.is_valid() else points.size()
		for i: int in range(0,points.size(),3):
			if next_check < i+3:
				if cancelled.call():
					# Preserve any corners submitted before the cancellation point.
					for corner: int in range(i,next_check): _emit_vertex(tool,points[corner],uvs[corner])
					return 0
				next_check += 128
			_emit_face(tool,points[i],points[i+1],points[i+2],uvs[i],uvs[i+1],uvs[i+2])
		return points.size()/3
	for first: int in range(0,points.size(),3):
		for i: int in range(first,first+3):
			if i % 128 == 0 and cancelled.is_valid() and cancelled.call(): return 0
			_points.append(points[i]); _across.append(uvs[i].y); _heights.append(uvs[i].x)
		_emit_triangle(tool)
	return points.size()/3

func _emit_triangle(tool: SurfaceTool) -> void:
	var normal: Vector3 = _emit_face(tool,_points[0],_points[1],_points[2],Vector2(_heights[0],_across[0]),Vector2(_heights[1],_across[1]),Vector2(_heights[2],_across[2]))
	if normal != Vector3.ZERO and details_enabled and detail_count < MAX_DETAILS: _details(tool,normal)
	_points.clear(); _across.clear(); _heights.clear()

func _emit_face(tool: SurfaceTool, p: Vector2, q: Vector2, r: Vector2, uv_p: Vector2, uv_q: Vector2, uv_r: Vector2) -> Vector3:
	var u: Vector2 = q-p
	var v: Vector2 = r-p
	# Boolean subtraction leaves repeated vertices or sub-10-micrometre
	# ribbons at shared borders. Omit these cosmetic slivers before applying
	# height; the unchanged asphalt solver retains its original triangles.
	var twice_area: float = absf(float(u.x)*float(v.y)-float(u.y)*float(v.x))
	var longest: float = maxf(u.length(),maxf(v.length(),(r-q).length()))
	if twice_area <= longest*0.00001: return Vector3.ZERO
	var a: Vector3 = VisualGeometry.world(p)+Vector3.UP*uv_p.x
	var b: Vector3 = VisualGeometry.world(q)+Vector3.UP*uv_q.x
	var c: Vector3 = VisualGeometry.world(r)+Vector3.UP*uv_r.x
	var normal: Vector3 = (c-a).cross(b-a).normalized()
	if normal.y < 0.0: normal = -normal
	tool.set_normal(normal); tool.set_color(Color.WHITE)
	tool.set_uv(Vector2(0,uv_p.y)); tool.add_vertex(a)
	tool.set_uv(Vector2(0,uv_q.y)); tool.add_vertex(b)
	tool.set_uv(Vector2(0,uv_r.y)); tool.add_vertex(c)
	return normal

func _details(tool: SurfaceTool, normal: Vector3) -> void:
	var bounds := Rect2(_points[0],Vector2.ZERO).expand(_points[1]).expand(_points[2])
	var u: Vector2 = _points[1]-_points[0]
	var v: Vector2 = _points[2]-_points[0]
	var determinant: float = u.cross(v)
	if absf(determinant) < 0.0000001: return
	var gradient := Vector2((_across[1]-_across[0])*v.y-(_across[2]-_across[0])*u.y,u.x*(_across[2]-_across[0])-v.x*(_across[1]-_across[0]))/determinant
	for y: int in range(floori(bounds.position.y/DETAIL_GRID),floori(bounds.end.y/DETAIL_GRID)+1):
		for x: int in range(floori(bounds.position.x/DETAIL_GRID),floori(bounds.end.x/DETAIL_GRID)+1):
			if detail_count >= MAX_DETAILS: return
			var cell := Vector2i(x,y)
			if _cells_emitted.has(cell): continue
			var seed_value: int = ((x*73856093) ^ (y*19349663)) & 0x7fffffff
			var point := Vector2(x+0.15+float(seed_value%701)/1000.0,y+0.15+float((seed_value/701)%701)/1000.0)*DETAIL_GRID
			var t: float = gradient.dot(point-_points[0])+_across[0]
			if t < 0.10 or t > 0.97: continue
			var radius: float = 0.009+float((seed_value/491401)%19)*0.001
			var clear: bool = true
			for offset: Vector2 in [Vector2.ZERO,Vector2(radius,0),Vector2(-radius,0),Vector2(0,radius),Vector2(0,-radius)]:
				if not Geometry2D.is_point_in_polygon(point+offset,_points): clear = false; break
			if not clear: continue
			_cells_emitted[cell] = true
			var origin: Vector3 = VisualGeometry.world(_points[0])+Vector3.UP*_heights[0]
			var center: Vector3 = VisualGeometry.world(point)
			center.y = origin.y-(normal.x*(center.x-origin.x)+normal.z*(center.z-origin.z))/maxf(normal.y,0.01)-0.001
			if t > 0.58 and seed_value%3 != 0: _grass(tool,center,t,seed_value,normal)
			else: _stone(tool,center,t,seed_value,radius,normal)
			detail_count += 1

func _stone(tool: SurfaceTool, center: Vector3, t: float, seed_value: int, radius: float, slope: Vector3) -> void:
	var shade: float = float(seed_value%17)/16.0
	var tint: Color = Color("69665b").lerp(Color("c9bd99"),shade)
	var angle: float = float(seed_value%628)*0.01
	var peak: Vector3 = center+Vector3.UP*radius*0.70
	for side: int in range(5):
		var a: Vector3 = center+Vector3(cos(angle+TAU*side/5.0)*radius,0,sin(angle+TAU*side/5.0)*radius*0.72)
		var b: Vector3 = center+Vector3(cos(angle+TAU*(side+1)/5.0)*radius,0,sin(angle+TAU*(side+1)/5.0)*radius*0.72)
		# Seat every rim on the same sloping plane as its foot.
		a.y -= Vector2(slope.x,slope.z).dot(Vector2(a.x-center.x,a.z-center.z))/maxf(slope.y,0.01)
		b.y -= Vector2(slope.x,slope.z).dot(Vector2(b.x-center.x,b.z-center.z))/maxf(slope.y,0.01)
		_triangle(tool,[a,peak,b],Vector2(-1,t),tint)

func _grass(tool: SurfaceTool, center: Vector3, t: float, seed_value: int, slope: Vector3) -> void:
	for blade: int in range(3):
		var angle: float = float(seed_value%628)*0.01+blade*2.399
		var axis := Vector3(cos(angle),0,sin(angle))
		var side := Vector3(-axis.z,0,axis.x)*0.007
		var base: Vector3 = center+axis*0.008
		base.y -= Vector2(slope.x,slope.z).dot(Vector2(base.x-center.x,base.z-center.z))/maxf(slope.y,0.01)
		var tip: Vector3 = base+axis*0.025+Vector3.UP*(0.045+float((seed_value+blade)%5)*0.008)
		_triangle(tool,[base-side,tip,base+side],Vector2(-2,t),Color("69733d").lerp(Color("9a9956"),float(blade)/3.0))

func _triangle(tool: SurfaceTool, vertices: Array[Vector3], uv: Vector2, tint: Color) -> void:
	var normal: Vector3 = (vertices[2]-vertices[0]).cross(vertices[1]-vertices[0]).normalized()
	if normal.y < 0.0: normal = -normal
	for point: Vector3 in vertices:
		tool.set_uv(uv); tool.set_color(tint.srgb_to_linear()); tool.set_normal(normal); tool.add_vertex(point)
