extends RefCounted
## Conservative editor-only dirty tiles. Race geometry never uses this path.
const TILE: float = 32.0
const VISUAL_REACH: float = 6.0

static func plan(before: NativeTrack, after: NativeTrack) -> Dictionary:
	if before == null or before.cell_size != after.cell_size: return {}
	var old: Dictionary = before.metadata.get("creator_document",{})
	var next: Dictionary = after.metadata.get("creator_document",{})
	# Sand wear phases, relief and bounded snow deposits can depend on a whole
	# connected component or earlier pieces. Keep their exact full preparation.
	if next.get("theme","pine") in ["desert","winter"] or old.is_empty() or next.is_empty(): return {}
	if RoadPieces.has_materials(old) != RoadPieces.has_materials(next): return {}
	if next.get("theme","pine") == "pine" and (not reduced_verge(before) or not reduced_verge(after)): return {}
	for key: String in ["theme","surface","base_track","layout","paint","objects","hidden_scenery"]:
		if old.get(key) != next.get(key): return {}
	var maximum_width: float = 0.0
	for piece: Dictionary in old.pieces+next.pieces:
		if piece.kind in ["bridge","spline"]: return {}
		maximum_width = maxf(maximum_width,maxf(RoadPieces.endpoint_width(piece,0),RoadPieces.endpoint_width(piece,1)))
	if old.pieces.size() < next.pieces.size() and old.pieces == next.pieces.slice(0,old.pieces.size()):
		var appended: Dictionary = _append_tiles(before,after,old.pieces,next.pieces)
		if not appended.is_empty(): return appended
	var tiles: Dictionary = {}
	var changed_bounds: Array[Rect2] = []
	var prefix: int = 0
	while prefix < mini(old.pieces.size(),next.pieces.size()) and old.pieces[prefix] == next.pieces[prefix]: prefix += 1
	var suffix: int = 0
	while suffix < mini(old.pieces.size(),next.pieces.size())-prefix and old.pieces[-1-suffix] == next.pieces[-1-suffix]: suffix += 1
	for pieces: Array in [old.pieces,next.pieces]:
		for index: int in range(prefix,pieces.size()-suffix):
			var piece: Dictionary = pieces[index]
			# Joined normals are capped at four half-widths. Include the widest
			# joined endpoint (also taper exits), plus all cosmetic border reach.
			var bounds: Rect2 = piece_bounds(piece).grow(2.0*maximum_width+16.0)
			changed_bounds.append(bounds); add_bounds(tiles,bounds)
	# A changed join can retriangulate a complete neighbouring curve and move
	# its kerb UV origin. Dirty that whole piece, not just its nearby endpoint.
	for piece: Dictionary in old.pieces+next.pieces:
		var bounds: Rect2 = piece_bounds(piece).grow(2.0*maximum_width+8.0)
		for changed: Rect2 in changed_bounds:
			if changed.intersects(bounds): add_bounds(tiles,bounds); break
	return {"tiles":tiles,"tile_size":TILE}

static func _append_tiles(before: NativeTrack, after: NativeTrack, old: Array, next: Array) -> Dictionary:
	var previous: Dictionary = RoadPieces.topology_for(before,old)
	var current: Dictionary = RoadPieces.topology_for(after,next)
	var changed: PackedInt32Array = PackedInt32Array()
	for index: int in range(next.size()):
		var mouth: int = index*2
		if index >= old.size() or previous.partners[mouth] != current.partners[mouth] or previous.partners[mouth+1] != current.partners[mouth+1]:
			changed.append(index)
	var old_bounds: Array[Rect2] = _outline_bounds(old,previous)
	var new_bounds: Array[Rect2] = _outline_bounds(next,current)
	if old_bounds.size() != old.size() or new_bounds.size() != next.size(): return {}
	var footprints: Array[Rect2] = []
	var tiles: Dictionary = {}
	for index: int in changed:
		footprints.append(new_bounds[index])
		if index < old_bounds.size(): footprints.append(old_bounds[index])
	for footprint: Rect2 in footprints: add_bounds(tiles,footprint)
	# Nearby contours can acquire or lose an exposed edge. Include their whole
	# piece because normalized kerb coordinates follow each exposed run.
	for area: Rect2 in old_bounds+new_bounds:
		for footprint: Rect2 in footprints:
			if not area.intersects(footprint,true): continue
			add_bounds(tiles,area)
			break
	return {"tiles":tiles,"tile_size":TILE}

static func _outline_bounds(pieces: Array, topology: Dictionary) -> Array[Rect2]:
	var bounds: Array[Rect2] = []
	for index: int in range(pieces.size()):
		if VisualRoadJoin._base_shape(pieces,index,0.0,topology).swept: return []
		var polygon: PackedVector2Array = RoadPieces.section_outline(pieces,index,0.0,topology)
		var area := Rect2(polygon[0],Vector2.ZERO)
		for point: Vector2 in polygon: area = area.expand(point)
		bounds.append(area.grow(VISUAL_REACH))
	return bounds

static func piece_bounds(piece: Dictionary) -> Rect2:
	var points: PackedVector2Array = RoadPieces.samples(piece)
	var bounds := Rect2(points[0],Vector2.ZERO)
	for point: Vector2 in points: bounds = bounds.expand(point)
	return bounds

static func reduced_verge(track: NativeTrack) -> bool:
	var pieces: Array = track.metadata.get("creator_document",{}).get("pieces",[])
	if pieces.size() >= 32: return true
	var length: float = 0.0
	for piece: Dictionary in pieces:
		var points: PackedVector2Array = RoadPieces.samples(piece)
		for i: int in range(1,points.size()): length += points[i-1].distance_to(points[i])
	return length > 240.0

static func add_bounds(tiles: Dictionary, bounds: Rect2) -> void:
	for y: int in range(floori(-bounds.end.y/TILE),floori(-bounds.position.y/TILE)+1):
		for x: int in range(floori(bounds.position.x/TILE),floori(bounds.end.x/TILE)+1): tiles[Vector2i(x,y)] = true

static func intersects(bounds: Rect2, tiles: Dictionary) -> bool:
	for y: int in range(floori(-bounds.end.y/TILE),floori(-bounds.position.y/TILE)+1):
		for x: int in range(floori(bounds.position.x/TILE),floori(bounds.end.x/TILE)+1):
			if tiles.has(Vector2i(x,y)): return true
	return false

static func source_pieces(outlines: Array[Dictionary], tiles: Dictionary) -> Dictionary:
	# Non-folded outlines bound the joined contour. The inset reaches 0.8 m,
	# corner rounding and fairing reach up to 1.26 m, and the shoulder miter
	# reaches at most 3.3 m. The 1.8 m skirt uses the round join.
	var bounds = preload("res://editor/spatial_bounds.gd").new()
	for outline: Dictionary in outlines:
		bounds.add(outline.bounds.grow(VISUAL_REACH))
	var included: Dictionary = {}
	for index: int in range(outlines.size()):
		var source: Rect2 = bounds.bounds[index]
		if not intersects(source,tiles): continue
		included[outlines[index].index] = true
		# A triangle that contributes to a tile can extend well beyond it.
		# Keep every possible cutter of that piece, in the original order.
		for candidate: int in bounds.query(source):
			if source.intersects(bounds.bounds[candidate],true):
				included[outlines[candidate].index] = true
	return included

static func subset(clipping: RefCounted, tiles: Dictionary) -> PackedInt32Array:
	# Keep the target triangles and every triangle that can clip one. A
	# non-target only needs one overlapping target to qualify as a cutter.
	var original: Array[Dictionary] = clipping.triangles
	var targets := PackedByteArray()
	targets.resize(original.size())
	var target_bins: Dictionary = {}
	for index: int in range(original.size()):
		var source: Dictionary = original[index]
		if not intersects(source.bounds,tiles): continue
		targets[index] = 1
		for cell: Vector2i in clipping._cells(source.bounds):
			if not target_bins.has(cell): target_bins[cell] = []
			target_bins[cell].append(source.bounds)
	var indices := PackedInt32Array()
	for index: int in range(original.size()):
		if targets[index] or _clips_target(original[index].bounds,clipping,target_bins):
			indices.append(index)
	if indices.size() == original.size(): return indices
	var empty: Array[Dictionary] = []
	clipping.triangles = empty; clipping.bins = {}
	for index: int in indices: clipping.append_triangle(original[index])
	return indices

static func _clips_target(bounds: Rect2, clipping: RefCounted, bins: Dictionary) -> bool:
	for cell: Vector2i in clipping._cells(bounds):
		for target: Rect2 in bins.get(cell,[]):
			if target.intersects(bounds): return true
	return false

static func select(values: Array, indices: PackedInt32Array) -> Array:
	var result: Array = []
	for index: int in indices: result.append(values[index])
	return result

static func tile_of(arrays: Array) -> Vector2i:
	# RoadSections.split puts each whole triangle in its centroid tile.
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var center := Vector3.ZERO
	for i: int in range(3): center += vertices[indices[i] if not indices.is_empty() else i]
	center /= 3.0
	return Vector2i(floori(center.x/(TILE)),floori(center.z/(TILE)))
