extends RefCounted
## Swept steel rail and cast concrete deck profiles within the existing rail band.

const BRIDGE_MOUTHS = preload("res://track/bridge_mouths.gd")
const RAIL_TOP: Color = Color("858681")
const RAIL_SIDE: Color = Color("60635f")
const CONCRETE_CAP: Color = Color("afb1a5")
const CONCRETE_FASCIA: Color = Color("817e70")
const STEEL_PROFILE: Array[Vector2] = [
	Vector2(0.15,0.52),Vector2(0.13,0.56),Vector2(0.19,0.63),Vector2(0.13,0.735),
	Vector2(0.16,0.81),Vector2(0.20,0.84),Vector2(0.32,0.84),Vector2(0.32,0.79),
	Vector2(0.21,0.78),Vector2(0.18,0.735),Vector2(0.24,0.63),Vector2(0.18,0.55),Vector2(0.20,0.52)]
const STEEL_COLORS: Array[Color] = [
	RAIL_SIDE,Color("90958e"),Color("646d70"),Color("a1aaa6"),Color("bbc1b8"),
	RAIL_TOP,RAIL_SIDE,Color("596361"),Color("7f8884"),Color("65706c"),Color("737e7b"),RAIL_SIDE,Color("535d5a")]
const CONCRETE_PROFILE: Array[Vector2] = [
	Vector2(0,0.025), Vector2(0,0.10), Vector2(0.035,0.135), Vector2(0.695,0.135),
	Vector2(CreatorBridges.RAIL,0.08), Vector2(CreatorBridges.RAIL,-0.34), Vector2(0.71,-0.42),
]
const CONCRETE_COLORS: Array[Color] = [
	Color("797c73"), Color("a1a397"), CONCRETE_CAP, Color("a1a397"), CONCRETE_FASCIA, Color("57564e"),
]
const POST_PROFILE: Array[Vector2] = [
	Vector2(0.17,0.157), Vector2(0.17,0.662), Vector2(0.31,0.662), Vector2(0.31,0.157),
]
const POST_FOOT_PROFILE: Array[Vector2] = [
	Vector2(0.125,0.12), Vector2(0.125,0.162), Vector2(0.355,0.162), Vector2(0.355,0.12),
]
const POST_COLORS: Array[Color] = [RAIL_SIDE, RAIL_TOP, RAIL_SIDE, RAIL_SIDE]
const WEB: Array[Vector2] = [
	Vector2(0.38,-0.40),Vector2(0.38,-0.80),Vector2(0.28,-0.80),Vector2(0.28,-0.89),
	Vector2(0.67,-0.89),Vector2(0.67,-0.80),Vector2(0.51,-0.80),Vector2(0.51,-0.40)]
const WEB_PAINT: Array[Color] = [
	Color("586167"),Color("778382"),Color("6f797e"),Color("41494b"),
	Color("515b5f"),Color("8b9592"),Color("606b70"),Color("535b5e")]
const REFLECTOR: Array[Vector2] = [Vector2(0.125,0.68),Vector2(0.125,0.785),Vector2(0.155,0.785),Vector2(0.155,0.68)]
const REFLECTOR_COLORS: Array[Color] = [Color("d49e51"),Color("ead8a5"),Color("a87b46"),Color("9b7245")]

static func append(tool: SurfaceTool, span: Dictionary, rails: Dictionary, count: int, mouths: Dictionary = {}) -> void:
	var length: float = float(span.length)
	var half: float = float(span.width)*0.5
	var origin := Vector2(span.position[0],span.position[1])
	var direction: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(float(span.heading)))
	var across: Vector3 = VisualGeometry.world(-direction.orthogonal())
	var slab_half: Vector3 = across*(half+0.71)
	var fit := Callable()
	if not mouths.is_empty():
		var forward: Vector3 = VisualGeometry.world(direction)
		var start: Vector3 = VisualGeometry.world(origin)
		fit = func(point: Vector3) -> Vector3:
			var local: Vector3 = point-start
			return point+forward*BRIDGE_MOUTHS.shift(mouths,local.dot(forward),local.dot(across),length,half)
	# The ramps share the deck's stations. The planar middle only needs one
	# segment, subdivided at rail openings for elevated road intersections.
	var crest: int = ceili(CreatorBridges.RAMP*count/length)
	var descent: int = floori((length-CreatorBridges.RAMP)*count/length)
	var index: int = 0
	while index < count:
		var next: int = descent if index == crest and descent > crest else index+1
		var a: float = length*index/count
		var b: float = length*next/count
		for side: float in [-1.0,1.0]:
			for run: Vector2 in rails[side]:
				var low: float = maxf(a,run.x)
				var high: float = minf(b,run.y)
				if high <= low: continue
				var start: Vector3 = _center(span,origin+direction*low)+across*(half*side)
				var finish: Vector3 = _center(span,origin+direction*high)+across*(half*side)
				var cap_end: bool = high == run.y or next == count
				_sweep(tool,start,finish,across,side,CONCRETE_PROFILE,CONCRETE_COLORS,1,low == run.x,cap_end,fit)
				_sweep(tool,start,finish,across,side,STEEL_PROFILE,STEEL_COLORS,7,low == run.x,cap_end,fit)
				if index == crest and next == descent:
					_sweep(tool,start,finish,across,side,WEB,WEB_PAINT,75,true,true,fit)
		var underside_a: Vector3 = _center(span,origin+direction*a)-Vector3.UP*0.42
		var underside_b: Vector3 = _center(span,origin+direction*b)-Vector3.UP*0.42
		tool.set_smooth_group(13)
		tool.set_color(Color("38464e"))
		_quad(tool,_fit(underside_a+slab_half,fit),_fit(underside_b+slab_half,fit),
			_fit(underside_b-slab_half,fit),_fit(underside_a-slab_half,fit))
		index = next
	# Short cast abutments ground the deck inside the blocked part of
	# each approach. Their vertical faces stop before the ground lane opens.
	for end_u: float in [0.0,length]:
		var sign_u: float = 1.0 if end_u == 0.0 else -1.0
		var visible: float = minf(4.45,length*0.25)
		for i: int in range(5):
			var a: float = end_u+sign_u*lerpf(2.04,visible,i/5.0)
			var b: float = end_u+sign_u*lerpf(2.04,visible,(i+1)/5.0)
			var deck_a: Vector3 = _center(span,origin+direction*a)-Vector3.UP*0.42
			var deck_b: Vector3 = _center(span,origin+direction*b)-Vector3.UP*0.42
			var outer: Vector3 = across*(half+0.50)
			for side: float in [-1.0,1.0]:
				var top_a: Vector3 = _fit(deck_a+outer*side,fit)
				var top_b: Vector3 = _fit(deck_b+outer*side,fit)
				var low_a := Vector3(top_a.x,-0.025,top_a.z)
				var low_b := Vector3(top_b.x,-0.025,top_b.z)
				PropGeometry.face(tool,[low_a,low_b,top_b,top_a],Color("83867b"),across*side)
			if i == 4:
				var left: Vector3 = _fit(deck_b-outer,fit)
				var right: Vector3 = _fit(deck_b+outer,fit)
				PropGeometry.face(tool,[left,right,Vector3(right.x,-0.025,right.z),Vector3(left.x,-0.025,left.z)],Color("70796f"),VisualGeometry.world(direction)*sign_u)
	var posts: int = maxi(1,ceili(length/8.0))
	for i: int in range(posts+1):
		var a: float = clampf(length*i/posts-0.12,0.0,length-0.24)
		var b: float = a+0.24
		for side: float in [-1.0,1.0]:
			if CreatorBridges.clip_runs(rails[side],a,b) != [Vector2(a,b)]: continue
			var offset: Vector3 = across*(half*side)
			var foot_a: Vector3 = _center(span,origin+direction*a)+offset
			var foot_b: Vector3 = _center(span,origin+direction*b)+offset
			_sweep(tool,foot_a,foot_b,across,side,POST_FOOT_PROFILE,POST_COLORS,14,true,true,fit)
			var post_a: Vector3 = _center(span,origin+direction*(a+0.025))+offset
			var post_b: Vector3 = _center(span,origin+direction*(b-0.025))+offset
			_sweep(tool,post_a,post_b,across,side,POST_PROFILE,POST_COLORS,18,true,true,fit)
			_sweep(tool,foot_a,foot_b,across,side,REFLECTOR,REFLECTOR_COLORS,85,true,true,fit)
	tool.set_smooth_group(0)

static func _center(span: Dictionary, point: Vector2) -> Vector3:
	return VisualGeometry.world(point)+Vector3.UP*CreatorBridges.height(span,point)

static func _fit(point: Vector3, fit: Callable) -> Vector3:
	return fit.call(point) if fit.is_valid() else point

static func _sweep(tool: SurfaceTool, start: Vector3, finish: Vector3, across: Vector3, side: float, profile: Array[Vector2], colors: Array[Color], group: int, start_cap: bool, finish_cap: bool, fit: Callable) -> void:
	var row_a := PackedVector3Array()
	var row_b := PackedVector3Array()
	for offset: Vector2 in profile:
		var delta: Vector3 = across*(offset.x*side)+Vector3.UP*offset.y
		row_a.append(_fit(start+delta,fit))
		row_b.append(_fit(finish+delta,fit))
	for i: int in range(colors.size()):
		var next: int = (i+1)%profile.size()
		tool.set_smooth_group(group+i)
		tool.set_color(colors[i])
		if side > 0.0:
			_quad(tool,row_a[i],row_b[i],row_b[next],row_a[next])
		else:
			_quad(tool,row_a[next],row_b[next],row_b[i],row_a[i])
	tool.set_smooth_group(-1)
	tool.set_color(colors[0])
	if start_cap: _cap(tool,row_a,side > 0.0)
	if finish_cap: _cap(tool,row_b,side < 0.0)

static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for point: Vector3 in [a,c,b,a,d,c]: tool.add_vertex(point)

static func _cap(tool: SurfaceTool, row: PackedVector3Array, reverse: bool) -> void:
	for i: int in range(1,row.size()-1):
		tool.add_vertex(row[0])
		tool.add_vertex(row[i+1] if reverse else row[i])
		tool.add_vertex(row[i] if reverse else row[i+1])
