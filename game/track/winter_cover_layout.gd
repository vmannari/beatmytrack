extends RefCounted
## Numeric snow cover and roadside marker placement.
const TILE: float = 32.0

static func append_pose(groups: Dictionary, kind: String, point: Vector2, scale: float, rotation: float, length: float = -1.0) -> void:
	var tile := Vector2i((point/TILE).floor())
	var key: String = "%s|%d|%d|%s" % [kind,tile.x,tile.y,str(length)]
	if not groups.has(key): groups[key] = [] as Array[Transform3D]
	groups[key].append(Transform3D(Basis(Vector3.UP,rotation).scaled(Vector3.ONE*scale),Vector3(point.x,0.0,-point.y)+Vector3.UP*0.015))

static func cover_data(track: NativeTrack, cancelled: Callable = Callable(), prepared_markers: Variant = null) -> Dictionary:
	# CPU placements only; editor compilation prepares these off the input thread.
	var groups: Dictionary = {}
	var sites: Array[Vector2i] = preload("res://track/scenery_placement.gd").sites(track,maxi(1,ceili(5.5/track.cell_size)))
	var count: int = 0
	for cell: Vector2i in sites:
		if count >= 180: break
		if cancelled.is_valid() and cancelled.call(): return {}
		if not preload("res://track/scenery_placement.gd").clear(track,cell,1.8): continue
		var seed: int = (cell.x*73856093 ^ cell.y*19349663)&0x7fffffff
		var point := Vector2((cell.x+0.5)*track.cell_size-track.half_extent.x,track.half_extent.y-(cell.y+0.5)*track.cell_size)
		var kind: String = "rock" if seed%4 == 0 else "twig" if seed%4 == 1 else "bush"
		var scale: float = (0.30 if kind == "rock" else 0.40) + float(seed%9)*0.015
		append_pose(groups,kind,point,scale,float(seed%360)*PI/180.0)
		count += 1
	var markers: Array[Dictionary] = marker_sites(track,cancelled) if prepared_markers == null else prepared_markers
	for marker: Dictionary in markers: append_pose(groups,"marker",marker.position,1.0,0.0)
	return {"groups":groups,"count":count,"markers":markers.size()}

static func marker_sites(track: NativeTrack, cancelled: Callable = Callable()) -> Array[Dictionary]:
	var native: RefCounted = preload("res://track/geometry_acceleration.gd").winter()
	if native != null:
		var result: Dictionary = native.call("winter_markers",track.snow_banks.triangles,track.route,track.creator_bridges,cancelled)
		if cancelled.is_valid() and cancelled.call(): return []
		if result.has("markers"):
			var markers: Array[Dictionary] = []
			markers.assign(result.markers)
			return markers
	# True metre spacing replaces square buckets, which crowded short inside arcs.
	var occupied: Dictionary = {}
	var candidates: Array[Dictionary] = []
	for triangle: Dictionary in track.snow_banks.triangles:
		if cancelled.is_valid() and cancelled.call(): return []
		var points: PackedVector2Array = triangle.points
		var heights: PackedFloat32Array = triangle.heights
		for i: int in range(3):
			if heights[i] < 0.30: continue
			var point: Vector2 = points[i]
			var index: int = track.nearest_route(point)
			var center: Vector2 = track.route[index]
			var before: Vector2 = track.route[posmod(index-3,track.route.size())]
			var after: Vector2 = track.route[(index+3)%track.route.size()]
			var side: int = 1 if (after-before).normalized().orthogonal().dot(point-center) >= 0.0 else -1
			var inside: bool = (before+after-center*2.0).dot(point-center) > 0.01
			var key: String = "%d:%d:%d" % [floori(point.x/6.0),floori(point.y/6.0),side]
			if occupied.has(key): continue
			if CreatorBridges.at_any(track.creator_bridges,point): continue
			occupied[key] = true
			candidates.append({"position":point,"side":side,"inside":inside,"route":index,"spacing":28.0 if inside else 18.0})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.inside != b.inside: return not a.inside
		if a.route != b.route: return a.route < b.route
		if a.position.x != b.position.x: return a.position.x < b.position.x
		return a.position.y < b.position.y)
	var result: Array[Dictionary] = []
	for candidate: Dictionary in candidates:
		if result.size() >= 40: break
		var clear: bool = true
		for existing: Dictionary in result:
			var minimum: float = maxf(candidate.spacing,existing.spacing) if candidate.side == existing.side else 7.5
			if candidate.position.distance_to(existing.position) < minimum: clear = false; break
		if clear: result.append(candidate)
	return result
