extends RefCounted
## Native, offline tooling. The glazing charts are measured in the coupe's body frame.
## Side charts use (longitudinal, vertical), screen charts use (lateral, longitudinal).
const SIDE := [
	Vector2(-.566,.973), Vector2(-.170,1.218), Vector2(-.080,1.250),
	Vector2(.014,1.265), Vector2(.165,1.278), Vector2(.426,1.280),
	Vector2(.550,1.276), Vector2(.606,1.265), Vector2(.668,1.243),
	Vector2(.738,1.201), Vector2(.861,1.105), Vector2(.870,1.093),
	Vector2(.852,1.081), Vector2(.778,1.056), Vector2(.511,.988)]
const FRONT_HALF := [
	Vector2(0,-.965), Vector2(.240,-.948), Vector2(.446,-.909),
	Vector2(.617,-.849), Vector2(.741,-.783), Vector2(.793,-.724),
	Vector2(.797,-.693), Vector2(.772,-.625), Vector2(.730,-.497),
	Vector2(.705,-.424), Vector2(.662,-.307), Vector2(.644,-.271),
	Vector2(.622,-.245), Vector2(.606,-.234), Vector2(.581,-.226),
	Vector2(.540,-.225), Vector2(.420,-.247), Vector2(.260,-.269),
	Vector2(.144,-.280), Vector2(0,-.285)]
const REAR_HALF := [
	Vector2(0,1.481), Vector2(.196,1.476), Vector2(.371,1.454),
	Vector2(.557,1.426), Vector2(.677,1.410), Vector2(.685,1.396),
	Vector2(.621,1.261), Vector2(.577,1.121), Vector2(.559,1.087),
	Vector2(.532,1.077), Vector2(.486,1.078), Vector2(.265,1.078),
	Vector2(0,1.076)]

static func _mirror(half_outline: Array) -> PackedVector2Array:
	var outline := PackedVector2Array(half_outline)
	for i: int in range(half_outline.size()-2,0,-1):
		outline.append(half_outline[i] * Vector2(-1,1))
	return outline

static func _rounded(outline: PackedVector2Array) -> PackedVector2Array:
	# Trim each corner locally. Long straight edges keep their width at the return.
	var result := PackedVector2Array()
	for i: int in outline.size():
		var corner := outline[i]
		var previous := outline[(i+outline.size()-1)%outline.size()]
		var next := outline[(i+1)%outline.size()]
		if absf(previous.direction_to(corner).angle_to(corner.direction_to(next))) < .24:
			result.append(corner)
			continue
		var radius := minf(.034, .28*minf(corner.distance_to(previous),corner.distance_to(next)))
		var a := corner + corner.direction_to(previous)*radius
		var b := corner + corner.direction_to(next)*radius
		result.append(a)
		result.append((a+2.0*corner+b)*.25)
		result.append(b)
	var sampled := PackedVector2Array()
	for i: int in result.size():
		var a := result[i]
		var b := result[(i+1)%result.size()]
		var steps := ceili(a.distance_to(b)/.108)
		for j: int in steps: sampled.append(a.lerp(b,float(j)/steps))
	return sampled

static func _surface(chart: String, p: Vector2, side: float) -> Vector3:
	if chart == "side":
		var h := p.y-1.12
		var x := .7469-.458*h-.009*p.x-.025*h*h-.024*h*p.x-.007*p.x*p.x
		return Vector3(side*x,p.y,p.x)
	var x2 := p.x*p.x
	if chart == "front":
		return Vector3(p.x,SuperRallyModel.windscreen_height(p.x,p.y),p.y)
	var z := p.y-1.263
	return Vector3(p.x,1.212-.532*z-.106*x2+.195*z*z,p.y)

static func _normal(chart: String, p: Vector2, side: float) -> Vector3:
	var a := _surface(chart,p+Vector2(.001,0),side)-_surface(chart,p-Vector2(.001,0),side)
	var b := _surface(chart,p+Vector2(0,.001),side)-_surface(chart,p-Vector2(0,.001),side)
	var normal := a.cross(b).normalized()
	var outward := Vector3(side,0,0) if chart=="side" else Vector3.UP
	return -normal if normal.dot(outward)<0 else normal

static func _center(loop: PackedVector2Array) -> Vector2:
	var center := Vector2.ZERO
	for p: Vector2 in loop: center += p
	return center/loop.size()

static func _inset(loop: PackedVector2Array, amount: float) -> PackedVector2Array:
	var center := _center(loop)
	var result := PackedVector2Array()
	for i: int in loop.size():
		var previous := loop[(i+loop.size()-1)%loop.size()]
		var next := loop[(i+1)%loop.size()]
		var tangent := (previous.direction_to(loop[i])+loop[i].direction_to(next)).normalized()
		var inward := loop[i].direction_to(center)
		# Each moulding station stays on the same radius through every layer.
		# Correct for oblique sides to keep the reveal even around the quarterlight.
		result.append(loop[i]+inward*amount/maxf(.20,absf(inward.dot(tangent.orthogonal()))))
	return result

static func _row(tool: SurfaceTool, chart: String, loop: PackedVector2Array, side: float, lift: float, uv: float) -> PackedInt32Array:
	var row := PackedInt32Array()
	var offset: int = tool.get_meta("vertex_count",0)
	for p: Vector2 in loop:
		var n := _normal(chart,p,side)
		tool.set_normal(n)
		tool.set_uv(Vector2(uv,.5))
		row.append(offset+row.size())
		tool.add_vertex(_surface(chart,p,side)+n*lift)
	tool.set_meta("vertex_count",offset+row.size())
	return row

static func _strip(tool: SurfaceTool, chart: String, side: float, outer: PackedVector2Array, inner: PackedVector2Array, lift_a: float, lift_b: float, uv_a: float=.5, uv_b: float=.5) -> void:
	var a := _row(tool,chart,outer,side,lift_a,uv_a)
	var b := _row(tool,chart,inner,side,lift_b,uv_b)
	var reversed := Geometry2D.is_polygon_clockwise(outer) != (chart=="side" and side<0)
	for i: int in a.size():
		var j := (i+1)%a.size()
		var corners := [a[i],a[j],b[i],a[j],b[j],b[i]]
		if reversed: corners.reverse()
		for index: int in corners: tool.add_index(index)

static func _fill(tool: SurfaceTool, chart: String, side: float, loop: PackedVector2Array, lift: float, frit: bool) -> void:
	var center := _center(loop)
	var edge := loop
	var start_uv := 0.0 if frit else .5
	# Inner rings carry the same chart; reflections follow its analytic normal through the centre.
	var fractions: Array = [.95,.53] if frit else []
	for fraction: float in fractions:
		var next := PackedVector2Array()
		for p: Vector2 in loop: next.append(center.lerp(p,fraction))
		_strip(tool,chart,side,edge,next,lift,lift,start_uv,.5)
		edge = next
		start_uv = .5
	var ring := _row(tool,chart,edge,side,lift,.5)
	var middle := _row(tool,chart,PackedVector2Array([center]),side,lift,.5)[0]
	var reversed := Geometry2D.is_polygon_clockwise(loop) != (chart=="side" and side<0)
	for i: int in ring.size():
		var j := (i+1)%ring.size()
		tool.add_index(ring[j] if reversed else ring[i])
		tool.add_index(ring[i] if reversed else ring[j])
		tool.add_index(middle)

static func _side_windows(tools: Dictionary, side: float) -> void:
	var outer := _rounded(PackedVector2Array(SIDE))
	var lip := _inset(outer,.005)
	var seal := _inset(outer,.011)
	var aperture := _inset(outer,.018)
	_strip(tools.gasket,"side",side,_inset(outer,-.009),outer,-.012,-.002)
	_strip(tools.gasket,"side",side,outer,lip,-.002,.003)
	_strip(tools.brightwork,"side",side,lip,seal,.003,.004)
	_strip(tools.gasket,"side",side,seal,aperture,.004,.001)
	# Clip the common aperture at the door shut line. The gently raked post
	# and the glass share both edges, including their intersections with the seals.
	var ends := [-2.0,.482,.523,2.0]
	for section: int in 3:
		var mask := PackedVector2Array()
		for p: Vector2 in [Vector2(ends[section],.8),Vector2(ends[section+1],.8),Vector2(ends[section+1],1.5),Vector2(ends[section],1.5)]:
			mask.append(Vector2(p.x-.17*(p.y-.99),p.y))
		var clipped := Geometry2D.intersect_polygons(aperture,mask)
		assert(clipped.size()==1)
		var boundary: PackedVector2Array = clipped[0]
		if section==1:
			_fill(tools.gasket,"side",side,boundary,.001,false)
		else:
			_fill(tools.glass,"side",side,boundary,.001,true)

static func windows() -> Dictionary:
	var tools := {}
	for role: String in ["glass","gasket","brightwork"]:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tools[role] = tool
	for side: float in [-1.0,1.0]: _side_windows(tools,side)
	for chart: String in ["front","rear"]:
		var outer := _rounded(_mirror(FRONT_HALF if chart=="front" else REAR_HALF))
		var lip := _inset(outer,.006)
		var aperture := _inset(outer,.014)
		_strip(tools.gasket,chart,1.0,_inset(outer,-.014),outer,-.014,-.003)
		_strip(tools.gasket,chart,1.0,outer,lip,-.003,.0035)
		_strip(tools.gasket,chart,1.0,lip,aperture,.0035,0)
		_fill(tools.glass,chart,1.0,aperture,0,true)
	var meshes := {}
	for role: String in tools:
		var mesh: ArrayMesh = tools[role].commit()
		mesh.set_meta("car_surface_guide_locked",true)
		meshes[role] = mesh
	return meshes

static func _flank_offset(p: Vector3) -> float:
	# The shoulder fades into both wheel arches; the lower crease rises toward
	# the rear axle. Pin the glass foot, door handle, sill flange and arch lips.
	var span := smoothstep(-1.02,-.55,p.z)*(1.0-smoothstep(.61,1.03,p.z))
	var skin := smoothstep(.76,.845,absf(p.x))*smoothstep(.34,.43,p.y)*(1.0-smoothstep(.82,.905,p.y))
	var sweep := smoothstep(-.78,.80,p.z)
	var waist := (p.y-.545-.075*sweep)/.113
	var ridge := (p.y-.426-.061*sweep)/.053
	var shoulder := (p.y-.78-.023*sweep)/.078
	return signf(p.x)*span*skin*(.012*exp(-ridge*ridge)-.033*exp(-waist*waist)+.013*exp(-shoulder*shoulder))

static func seat_lamp_carrier(source: ArrayMesh) -> ArrayMesh:
	# The grille's flat black backing projects beyond the rolled corner at
	# its outer stations. Pull those stations inside the painted pocket.
	var arrays := source.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i: int in points.size():
		var p := points[i]
		if absf(p.x)>.78 and p.z>-2.07 and p.z< -2.05 and p.y>.58 and p.y<.80:
			points[i].x = signf(p.x)*(.75+.12*(absf(p.x)-.78))
	arrays[Mesh.ARRAY_VERTEX]=points
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	for key: StringName in source.get_meta_list(): result.set_meta(key,source.get_meta(key))
	return result

static func fair_flanks(source: ArrayMesh, contour: bool) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangent: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT]!=null else PackedFloat32Array()
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i: int in points.size():
		var p := points[i]
		var delta := _flank_offset(p)
		if is_zero_approx(delta): continue
		var gradient := Vector3.ZERO
		for axis: int in 3:
			var step := Vector3.ZERO
			step[axis] = .0002
			gradient[axis]=(_flank_offset(p+step)-_flank_offset(p-step))/.0004
		var frame := Basis(Vector3.RIGHT*(1.0+gradient.x),Vector3(gradient.y,1,0),Vector3(gradient.z,0,1))
		points[i].x += delta
		normals[i] = (frame.inverse().transposed()*normals[i]).normalized()
		if not tangent.is_empty():
			var t := frame*Vector3(tangent[i*4],tangent[i*4+1],tangent[i*4+2])
			if contour: uv[i].y *= t.length()
			t=t.normalized()
			for axis: int in 3: tangent[i*4+axis]=t[axis]
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=uv
	if not tangent.is_empty(): arrays[Mesh.ARRAY_TANGENT]=tangent
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	for key: StringName in source.get_meta_list(): result.set_meta(key,source.get_meta(key))
	return result
