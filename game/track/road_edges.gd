class_name RoadEdges
extends RefCounted
## Pure road-edge construction shared by contact geometry and rendering.

const MIN_BEND_SQUARED: float = 0.0001

static func section_contours(pieces: Array, index: int, margin: float = 0.0, topology: Dictionary = {}) -> Array[PackedVector2Array]:
	if topology.is_empty(): topology = RoadPieces.prepare_endpoints(pieces)
	if pieces[index].kind != "spline": return [_trim_join_outline(RoadPieces.section_outline(pieces,index,margin,topology),_join_cuts(pieces,index,topology))]
	if not topology.has("spline_contours"): topology["spline_contours"] = {}
	if not topology.spline_contours.has(index):
		topology.spline_contours[index] = SplineBorders.contours(RoadPieces.section_geometry(pieces,index,topology),_join_cuts(pieces,index,topology))
	return SplineBorders.offset(topology.spline_contours[index],margin)

static func presentation_contours(pieces: Array, index: int, margin: float = 0.0, topology: Dictionary = {}) -> Array[PackedVector2Array]:
	if topology.is_empty(): topology = RoadPieces.prepare_endpoints(pieces)
	var contours: Array[PackedVector2Array] = section_contours(pieces,index,margin,topology)
	if pieces[index].kind != "spline": return contours
	return SplineBorders.keep_join_planes(contours,_join_cuts(pieces,index,topology),margin)

static func _join_cuts(pieces: Array, index: int, topology: Dictionary = {}) -> Array[Dictionary]:
	if topology.is_empty(): topology = RoadPieces.prepare_endpoints(pieces)
	var cuts: Array[Dictionary] = []
	var outline: PackedVector2Array = RoadPieces.section_outline(pieces,index,0.0,topology)
	var count: int = outline.size()/2
	for endpoint: int in range(2):
		if RoadPieces._matches(topology,index,endpoint).size() != 1: continue
		var a: Vector2 = outline[0 if endpoint == 0 else count-1]
		var b: Vector2 = outline[-1 if endpoint == 0 else count]
		var normal: Vector2 = (b-a).normalized().orthogonal()
		var inward: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(float(RoadPieces._pose(pieces[index],endpoint).heading)))
		if normal.dot(inward) < 0.0: normal = -normal
		cuts.append({"point":(a+b)*0.5,"normal":normal,"endpoint":endpoint,"span":a.distance_to(b)})
	return cuts


static func _trim_join_outline(source: PackedVector2Array, cuts: Array[Dictionary]) -> PackedVector2Array:
	# Only trim the contiguous folded tip. An infinite half-plane clip would
	# also remove distant sections of a hairpin that return across that plane.
	var count: int = source.size()/2
	var left: PackedVector2Array = source.slice(0,count)
	var right: PackedVector2Array = source.slice(count)
	right.reverse()
	for cut: Dictionary in cuts:
		if int(cut.endpoint) == 1:
			left.reverse()
			right.reverse()
		left = _trim_side_tip(left,cut)
		right = _trim_side_tip(right,cut)
		if int(cut.endpoint) == 1:
			left.reverse()
			right.reverse()
	right.reverse()
	return _clean_outline(left+right)


static func _trim_side_tip(side: PackedVector2Array, cut: Dictionary) -> PackedVector2Array:
	var index: int = 1
	while index < side.size()-1 and (side[index]-Vector2(cut.point)).dot(cut.normal) < -0.00001: index += 1
	if index == 1: return side
	var a: Vector2 = side[index-1]
	var b: Vector2 = side[index]
	var da: float = (a-Vector2(cut.point)).dot(cut.normal)
	var db: float = (b-Vector2(cut.point)).dot(cut.normal)
	return PackedVector2Array([side[0],a.lerp(b,da/(da-db))])+side.slice(index)


static func _on_join_cut(a: Vector2, b: Vector2, cuts: Array[Dictionary]) -> bool:
	for cut: Dictionary in cuts:
		if a.distance_to(b) > float(cut.span)*0.5 and absf((a-Vector2(cut.point)).dot(cut.normal)) < 0.001 and absf((b-Vector2(cut.point)).dot(cut.normal)) < 0.001: return true
	return false


static func _on_join_plane(a: Vector2, b: Vector2, cuts: Array[Dictionary]) -> bool:
	for cut: Dictionary in cuts:
		if absf((a-Vector2(cut.point)).dot(cut.normal)) < 0.001 and absf((b-Vector2(cut.point)).dot(cut.normal)) < 0.001: return true
	return false

static func _on_join_cap(a: Vector2, b: Vector2, cuts: Array[Dictionary]) -> bool:
	for cut: Dictionary in cuts:
		var normal: Vector2 = cut.normal
		var middle: Vector2 = (a+b)*0.5-Vector2(cut.point)
		if absf((a-Vector2(cut.point)).dot(normal))<0.001 and absf((b-Vector2(cut.point)).dot(normal))<0.001 and absf(middle.dot(normal.orthogonal())) <= float(cut.span)*0.5+1.2: return true
	return false


static func _roadside_miter(polygon: PackedVector2Array, index: int, cuts: Array[Dictionary], presentation: bool = false) -> Vector2:
	var point: Vector2 = polygon[index]
	var before: Vector2 = polygon[(index+polygon.size()-1)%polygon.size()]
	var after: Vector2 = polygon[(index+1)%polygon.size()]
	var tangent := Vector2.ZERO
	if (_on_join_cap(before,point,cuts) if presentation else _on_join_cut(before,point,cuts)): tangent = after-point
	elif (_on_join_cap(point,after,cuts) if presentation else _on_join_cut(point,after,cuts)): tangent = point-before
	else: return _edge_miter(polygon,index)
	var normal: Vector2 = tangent.normalized().orthogonal()
	var area: float = 0.0
	for i: int in range(polygon.size()): area += polygon[i].cross(polygon[(i+1)%polygon.size()])
	return -normal if area < 0.0 else normal


static func _clean_outline(source: PackedVector2Array) -> PackedVector2Array:
	# Offset operations can retain microscopic segments along rotated straights.
	# Their unstable tangent produces long triangular spikes when extruded.
	var result := PackedVector2Array()
	for point: Vector2 in source:
		if result.is_empty() or result[-1].distance_to(point) > 0.01: result.append(point)
	if result.size() > 3 and result[0].distance_to(result[-1]) < 0.01: result.remove_at(result.size()-1)
	return result


static func _winding_area(polygon: PackedVector2Array) -> float:
	var area: float = 0.0
	for i: int in range(polygon.size()): area += polygon[i].cross(polygon[(i+1)%polygon.size()])
	return area

static func edge_miters(polygon: PackedVector2Array) -> PackedVector2Array:
	# The polygon is immutable during this build. Keep the original ordered
	# double sum, and each Vector2 calculation, while doing the sum once.
	var area: float = _winding_area(polygon)
	var miters := PackedVector2Array()
	for i: int in range(polygon.size()): miters.append(_edge_miter(polygon,i,area))
	return miters

static func _edge_miter(polygon: PackedVector2Array, index: int, area: float = NAN) -> Vector2:
	var point: Vector2 = polygon[index]
	var before: Vector2 = (point-polygon[(index+polygon.size()-1)%polygon.size()]).normalized().orthogonal()
	var after: Vector2 = (polygon[(index+1)%polygon.size()]-point).normalized().orthogonal()
	var normal: Vector2 = (before+after).normalized()
	# A tiny containment probe at a nearly-collinear boundary is unstable.
	# Use the whole polygon's winding so consecutive normals cannot flip.
	if is_nan(area): area = _winding_area(polygon)
	if area < 0.0: normal = -normal
	return normal / maxf(absf(normal.dot(after)),0.5)


static func _inward_turn(points: PackedVector2Array, index: int) -> Vector2:
	return (points[index+1]-points[index]).normalized()-(points[index]-points[index-1]).normalized()

static func has_kerb_bend(points: PackedVector2Array) -> bool:
	# No probe can select an inside kerb unless an interior sample turns.
	for i: int in range(1,points.size()-1):
		if _inward_turn(points,i).length_squared() >= MIN_BEND_SQUARED: return true
	return false

static func _inner_bend_distance(point: Vector2, points: PackedVector2Array) -> float:
	# Curbs only on the inside of locally curved sections, never straight ends.
	var nearest: int = 0
	var best: float = INF
	var distance: float = 0.0
	var nearest_distance: float = 0.0
	for i: int in range(points.size()):
		if i > 0: distance += points[i-1].distance_to(points[i])
		var squared: float = point.distance_squared_to(points[i])
		if squared < best:
			best = squared
			nearest = i
			nearest_distance = distance
	if nearest == 0 or nearest == points.size()-1: return -1.0
	var inward: Vector2 = _inward_turn(points,nearest)
	if inward.length_squared() < MIN_BEND_SQUARED or (point-points[nearest]).dot(inward) <= 0.0: return -1.0
	return nearest_distance

static func nearby_outlines(contours: Array[PackedVector2Array], index: int, outlines: Array[Dictionary]) -> Array[Dictionary]:
	# Every exposure probe lies within 0.425 m of the sampled contours.
	# Keep intersecting holes and solids in their original document order.
	var result: Array[Dictionary] = []
	var bounds := Rect2()
	var started: bool = false
	for polygon: PackedVector2Array in contours:
		if polygon.is_empty(): continue
		if not started:
			bounds = Rect2(polygon[0],Vector2.ZERO)
			started = true
		for point: Vector2 in polygon: bounds = bounds.expand(point)
	bounds = bounds.grow(0.5)
	for outline: Dictionary in outlines:
		if outline.index != index and bounds.intersects(outline.bounds,true): result.append(outline)
	return result

static func kerb_exposed(p: Vector2, q: Vector2, midpoint: Vector2, polygon: PackedVector2Array, hole: bool, index: int, neighbours: Array[Dictionary], pieces: Array, topology: Dictionary) -> bool:
	if neighbours.is_empty(): return true
	var outward: Vector2 = (q-p).normalized().orthogonal()*0.425
	if Geometry2D.is_point_in_polygon(midpoint+outward,polygon) != hole: outward = -outward
	return _road_edge_exposed(midpoint+outward,index,neighbours,pieces,topology)


static func _road_edge_exposed(point: Vector2, index: int, outlines: Array[Dictionary], pieces: Array = [], topology: Dictionary = {}) -> bool:
	if not pieces.is_empty() and topology.is_empty(): topology = RoadPieces.prepare_endpoints(pieces)
	var coverage: Dictionary = {}
	for outline: Dictionary in outlines:
		if int(outline.index) == index or not Rect2(outline.bounds).has_point(point): continue
		var joined_neighbor: bool = false
		if not pieces.is_empty():
			for endpoint: int in range(2):
				var matches: Array = RoadPieces._matches(topology,index,endpoint)
				if matches.size() == 1 and int(matches[0][0]) == int(outline.index):
					var pose: Dictionary = RoadPieces._pose(pieces[index],endpoint)
					if point.distance_to(pose.position) < float(pieces[index].width): joined_neighbor = true
		if not joined_neighbor and Geometry2D.is_point_in_polygon(point,outline.polygon):
			coverage[outline.index] = int(coverage.get(outline.index,0))+(-1 if outline.get("hole",false) else 1)
	for filled: int in coverage.values():
		if filled > 0: return false
	return true
