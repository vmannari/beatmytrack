extends RefCounted
## Builds one side of a span in local metres. Depth is measured outwards
## from the lane edge, so the same profile seats on either side of a ramp.

const MOUTHS = preload("res://track/bridge_mouths.gd")

var tool: SurfaceTool
var origin: Vector3
var forward: Vector3
var across: Vector3
var span_length: float
var half_width: float
var side: float
var mouths: Dictionary
var sandstone: bool

func _init(surface: SurfaceTool, span: Dictionary, edge: float, cuts: Dictionary, stone: bool) -> void:
	tool = surface
	origin = VisualGeometry.world(Vector2(span.position[0],span.position[1]))
	var direction: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(float(span.heading)))
	forward = VisualGeometry.world(direction)
	across = VisualGeometry.world(-direction.orthogonal())
	span_length = span.length
	half_width = float(span.width)*0.5
	side = edge
	mouths = cuts
	sandstone = stone

func point(p: Vector2, depth: float) -> Vector3:
	var transverse: float = (half_width+depth)*side
	var shift: float = MOUTHS.shift(mouths,p.x,transverse,span_length,half_width)
	var height: float = CreatorBridges.HEIGHT*minf(smoothstep(0.0,CreatorBridges.RAMP,p.x),
		1.0-smoothstep(span_length-CreatorBridges.RAMP,span_length,p.x))
	var offset: float = p.y
	if sandstone and is_equal_approx(offset,-0.52):
		offset = DesertBridgeVisual.soffit_offset(span_length,p.x,height)
	elif not sandstone and offset < 0.0:
		# The car can pass under the rising deck as soon as the ground opens.
		# Feather the deeper section in past that point.
		offset *= lerpf(0.75,1.0,smoothstep(CreatorBridges.UNDERPASS_CLEARANCE,CreatorBridges.HEIGHT,height))
	return origin+forward*(p.x+shift)+across*transverse+Vector3.UP*(height+offset)

func stations(run: Vector2, steps: int) -> PackedVector2Array:
	var result := PackedVector2Array([Vector2(run.x,0)])
	for i: int in range(1,steps):
		var u: float = span_length*i/steps
		if u <= run.x: continue
		if u >= run.y: break
		if minf(u,span_length-u) < CreatorBridges.RAMP or (sandstone and i%4 == 0):
			result.append(Vector2(u,0))
	for crest: float in [CreatorBridges.RAMP,span_length-CreatorBridges.RAMP]:
		if crest > run.x and crest < run.y:
			var insert_at: int = 1
			while insert_at < result.size() and result[insert_at].x < crest:
				insert_at += 1
			if insert_at == result.size() or not is_equal_approx(result[insert_at].x,crest):
				result.insert(insert_at,Vector2(crest,0))
	result.append(Vector2(run.y,0))
	return result

func sweep(path: PackedVector2Array, profile: Array[Vector2], colors: Array[Color], smooth: bool = false) -> void:
	var rows: Array[PackedVector3Array] = []
	for station: Vector2 in path:
		var row := PackedVector3Array()
		for v: Vector2 in profile:
			row.append(point(station+Vector2(0,v.y),v.x))
		rows.append(row)
	var outline := PackedVector2Array(profile)
	var winding: float = -1.0 if Geometry2D.is_polygon_clockwise(outline) else 1.0
	for edge: int in range(profile.size()):
		var next: int = (edge+1)%profile.size()
		var delta: Vector2 = profile[next]-profile[edge]
		var normal: Vector3 = (across*(side*delta.y)-Vector3.UP*delta.x)*winding
		var pigment: Color = colors[edge%colors.size()]
		for i: int in range(rows.size()-1):
			var a: Vector3 = rows[i][edge]
			var b: Vector3 = rows[i+1][edge]
			var c: Vector3 = rows[i+1][next]
			var d: Vector3 = rows[i][next]
			var uv := PackedVector2Array()
			if sandstone:
				for vertex: Vector3 in [a,b,c,d]:
					uv.append(Vector2(vertex.dot(forward),vertex.y if absf(delta.y) > 0.03 else vertex.dot(across)))
			else:
				var transverse_uv: float = profile[edge].distance_to(profile[next])
				uv = PackedVector2Array([Vector2(path[i].x,0),Vector2(path[i+1].x,0),
					Vector2(path[i+1].x,transverse_uv),Vector2(path[i].x,transverse_uv)])
			face([a,b,c,d],normal,pigment,uv,edge+101 if smooth else -1)
	var triangles: PackedInt32Array = Geometry2D.triangulate_polygon(outline)
	for i: int in range(0,triangles.size(),3):
		for end: int in [0,rows.size()-1]:
			var row: PackedVector3Array = rows[end]
			face([row[triangles[i]],row[triangles[i+1]],row[triangles[i+2]]],-forward if end == 0 else forward,colors[0])

func block(a: float, b: float, low: float, high: float, inside: float, outside: float, color: Color) -> void:
	sweep(PackedVector2Array([Vector2(a,0),Vector2(b,0)]),[
		Vector2(inside,low),Vector2(outside,low),Vector2(outside,high),Vector2(inside,high)],[color])

func member(a: Vector2, b: Vector2, width: float, depth: float, thickness: float, color: Color, width_at_end: float = -1.0) -> void:
	var normal: Vector2 = (b-a).normalized().orthogonal()
	var front: float = depth-thickness*0.5
	var back: float = depth+thickness*0.5
	var cut: float = minf(width,thickness)*0.20
	var profile: Array[Vector2] = [
		Vector2(-width*0.5+cut,front),Vector2(width*0.5-cut,front),
		Vector2(width*0.5,front+cut),Vector2(width*0.5,back-cut),
		Vector2(width*0.5-cut,back),Vector2(-width*0.5+cut,back),
		Vector2(-width*0.5,back-cut),Vector2(-width*0.5,front+cut)]
	var start := PackedVector3Array()
	var finish := PackedVector3Array()
	var taper: float = width_at_end/width if width_at_end > 0.0 else 1.0
	for v: Vector2 in profile:
		start.append(point(a+normal*v.x,v.y))
		finish.append(point(b+normal*v.x*taper,v.y))
	var length: float = a.distance_to(b)
	var seam: float = 0.0
	for i: int in range(profile.size()):
		var j: int = (i+1)%profile.size()
		var outward: Vector3 = (start[i]+start[j])*0.5-point(a,depth)
		var next_seam: float = seam+profile[i].distance_to(profile[j])
		var uv := PackedVector2Array([Vector2(0,seam),Vector2(0,next_seam),Vector2(length,next_seam),Vector2(length,seam)])
		face([start[i],start[j],finish[j],finish[i]],outward,color,uv)
		seam = next_seam
	cap(start,point(a,depth)-point(b,depth),color.darkened(0.09))
	cap(finish,point(b,depth)-point(a,depth),color.lightened(0.04))

func prism(polygon: PackedVector2Array, inner: float, outer: float, color: Color) -> void:
	var front := PackedVector3Array()
	var back := PackedVector3Array()
	for p: Vector2 in polygon:
		front.append(point(p,inner))
		back.append(point(p,outer))
	var outward: Vector3 = across*side
	face(front,-outward,color,polygon)
	face(back,outward,color,polygon)
	for i: int in range(polygon.size()):
		var j: int = (i+1)%polygon.size()
		var delta: Vector2 = polygon[j]-polygon[i]
		var edge_normal: Vector3 = forward*delta.y-Vector3.UP*delta.x
		face([front[i],front[j],back[j],back[i]],edge_normal,color)

func rivet(center: Vector2, depth: float, radius: float, color: Color, toward_road: bool = true) -> void:
	var start: Vector3 = point(center,depth)
	var direction: Vector3 = across*(-side if toward_road else side)
	PropGeometry.tube(tool,start,start+direction*0.025,radius,radius*0.81,color,6)

func cap(row: PackedVector3Array, normal: Vector3, pigment: Color) -> void:
	face(row,normal,pigment)

func face(points: Variant, normal: Vector3, color: Color, uv := PackedVector2Array(), group: int = -1) -> void:
	tool.set_smooth_group(group)
	tool.set_color(color)
	var flip: bool = (points[1]-points[0]).cross(points[2]-points[0]).dot(normal) < 0.0
	for i: int in range(1,points.size()-1):
		for j: int in ([0,i,i+1] if flip else [0,i+1,i]):
			tool.set_uv(uv[j] if not uv.is_empty() else Vector2(points[j].dot(forward),points[j].y))
			tool.add_vertex(points[j])
