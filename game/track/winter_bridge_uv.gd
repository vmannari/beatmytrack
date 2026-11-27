extends RefCounted
## Continue the neighbouring ice artwork over each end of a Winter deck.

const ICE_PERIOD: float = 9.0
const FADE_DISTANCE: float = 4.0

static func approaches(pieces: Array, index: int, topology: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for end: int in [0,1]:
		var matches: Array = RoadPieces._matches(topology,index,end)
		if matches.size() != 1: continue
		var other: int = int(matches[0][0])
		if pieces[other].kind == "bridge": continue
		var section: Dictionary = RoadPieces.section_geometry(pieces,other,topology)
		var points: PackedVector2Array = section.points
		if points.size() < 2: continue
		var port: int = int(matches[0][1])
		var tip: int = 0 if port == 0 else points.size()-1
		var tangent: Vector2 = (points[1]-points[0]) if port == 0 else (points[-1]-points[-2])
		if tangent.is_zero_approx(): continue
		var length: float = 0.0
		if port == 1:
			for i: int in range(1,points.size()): length += points[i-1].distance_to(points[i])
		result[end] = {"origin":points[tip],"axis":tangent.normalized(),"station":length,"half_width":float(section.widths[tip])*0.5}
	return result

static func attributes(span: Dictionary, local: Vector2, point: Vector2, joined: Dictionary) -> Vector4:
	var half_width: float = float(span.width)*0.5
	var length: float = float(span.length)
	var end: int = 0 if local.x < length*0.5 else 1
	var station: float = length*end
	var weight: float = 1.0-smoothstep(0.0,minf(FADE_DISTANCE,length*0.5),absf(local.x-station))
	var uv := Vector2(local.x,-local.y)
	if weight <= 0.0 or not joined.has(end): return Vector4(uv.x,uv.y,half_width,uv.y)
	var approach: Dictionary = joined[end]
	var axis: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(float(span.heading)))
	var approach_axis: Vector2 = approach.axis
	var origin := Vector2(span.position[0],span.position[1])
	var tip: Vector2 = origin+axis*station
	var offset: Vector2 = point-tip.lerp(approach.origin,weight)
	var turned: Vector2 = axis.rotated(axis.angle_to(approach_axis)*weight)
	var phase: float = wrapf(float(approach.station)-station,-ICE_PERIOD*0.5,ICE_PERIOD*0.5)
	# Rotate through reversals instead of collapsing the texture across the lane.
	# The frost uses the lane coordinate independently of that rotation.
	var artwork := Vector2(station+phase*weight+offset.dot(turned),offset.dot(turned.orthogonal()))
	var approach_across: float = (point-Vector2(approach.origin)).dot(approach_axis.orthogonal())
	if axis.dot(approach_axis) < 0.0: approach_across = -approach_across
	return Vector4(artwork.x,artwork.y,lerpf(half_width,float(approach.half_width),weight),lerpf(uv.y,approach_across,weight))
