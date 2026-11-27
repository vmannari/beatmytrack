extends RefCounted
## Half-width and vertical stations in the original front-cap chart.
## Each adjacent panel, duct return and grille blade uses the same perimeter.
const BODY = preload("res://vehicle/electric_reference_body.gd")
const MESH = preload("res://vehicle/electric_reference_mesh.gd")
const WIDTH = [
	[0.0, 0.62, 0.79, 0.94, 1.0],
	[0.0, 0.69, 0.81, 0.945, 1.0],
	[0.0, 0.595, 0.785, 0.861, 1.0],
	[0.0, 0.55, 0.752, 0.774, 1.0]]
const HEIGHT = [
	[0.0, 0.0, 0.0, 0.0, 0.0],
	[0.031, 0.043, 0.035, 0.036, 0.08],
	[0.184, 0.153, 0.228, 0.23, 0.25],
	[0.35, 0.34, 0.39, 0.415, 0.39]]
const SECTIONS = [5, 3, 2, 6]
const ROWS = [1, 2, 2]
static var blade_material: StandardMaterial3D
static var rocker_material: StandardMaterial3D

static func _station(table: Array, row: int, col: int, u: float, v: float) -> float:
	var low := lerpf(table[row][col], table[row][col + 1], u)
	var high := lerpf(table[row + 1][col], table[row + 1][col + 1], u)
	return lerpf(low, high, v)

static func _across(row: int, col: int, u: float, v: float) -> float:
	# Angle spacing resolves the rounded outer end with fewer samples.
	var left := lerpf(WIDTH[row][col], WIDTH[row+1][col], v)
	var right := lerpf(WIDTH[row][col+1], WIDTH[row+1][col+1], v)
	return sin(lerpf(asin(left),asin(right),u))

static func _skin(side: float, row: int, col: int, u: float, v: float, shape: Callable) -> Vector3:
	var across := _across(row,col,u,v)
	var height := _station(HEIGHT, row, col, u, v)
	return _surface(side, across, height, shape)

static func _surface(side: float, across: float, height: float, shape: Callable) -> Vector3:
	var u := BODY.front_uv_from_width(0.5 + side * across * 0.5)
	var result: Vector3 = shape.call(BODY.cap_point(false, u, height))
	# A smooth concave sweep behind the shoulder and a convex lip below it.
	# Both disappear into the side return and the existing lamp surround.
	var end := (1.0 - smoothstep(0.85, 1.0, across)) * (1.0 - smoothstep(0.28, 0.48, height))
	var cheek := exp(-pow((across - 0.73) / 0.135, 2.0))
	var opening := smoothstep(0.0, 0.16, height)
	var tucked_chin := (1.0 - smoothstep(0.36, 0.84, across)) * (1.0 - smoothstep(0.0, 0.25, height))
	result.z += end * (0.024 * opening - 0.016 * cheek * (1.0 - 0.62 * opening) + 0.039 * tucked_chin)
	return result

static func _normal(side: float, row: int, col: int, u: float, v: float, shape: Callable) -> Vector3:
	var a := _across(row,col,u,v)
	var h := _station(HEIGHT,row,col,u,v)
	var du := _surface(side,minf(1,a+0.001),h,shape) - _surface(side,maxf(0,a-0.001),h,shape)
	var dv := _surface(side,a,h+0.001,shape) - _surface(side,a,h-0.001,shape)
	var normal := -side * du.cross(dv).normalized()
	var join := maxf(smoothstep(0.84,1.0,a),smoothstep(0.36,0.48,h))
	var axis := BODY.front_uv_from_width(0.5+side*a*0.5)
	var rest := BODY.cap_point(false,axis,h)
	var upper := BODY.front_normal(axis,h)
	var tangent := upper.cross(Vector3.UP).normalized()
	var bitangent := upper.cross(tangent)
	var dt: Vector3 = shape.call(rest + tangent * 0.001) - shape.call(rest - tangent * 0.001)
	var db: Vector3 = shape.call(rest + bitangent * 0.001) - shape.call(rest - bitangent * 0.001)
	upper = dt.cross(db).normalized()
	return normal.slerp(upper,join).normalized()

static func build(parent: Node3D, shape: Callable) -> void:
	var paint: Material = parent.get_node("ReferenceFrontUpper").get_active_material(0)
	var trim: Material = parent.get_node("ReferenceFrontSplitter").get_active_material(0)
	for part: Node in parent.get_children():
		var name := String(part.name)
		if name.begins_with("SportBumper") or name.begins_with("SportCurtain") or name.begins_with("SportCooling") or name.begins_with("ReferenceFrontSplitter") or name == "SportLowerBumper":
			part.hide()
	if blade_material == null:
		blade_material = CompactFinish.alloy(Color("36414a"))
		blade_material.roughness = 0.37
		rocker_material = CompactFinish.rubber(Color("191e24"))
		rocker_material.roughness = 0.44
		rocker_material.metallic = 0.22
	for side: float in [-1.0, 1.0]:
		for row: int in range(3):
			for col: int in range(4):
				var sample: Callable = func(u: float, v: float) -> Vector3:
					return _skin(side, row, col, u, v, shape)
				var key := "VoltFascia%d_%d_%d" % [int(side), row, col]
				var mouth := row == 1 and col == 0
				var curtain := col == 2 and row in [1, 2]
				if mouth or curtain:
					_duct(parent, key, sample, side, row, mouth, trim, SECTIONS[col])
				else:
					var smooth: Callable = func(u: float, v: float) -> Vector3:
						return _normal(side,row,col,u,v,shape)
					MESH.patch(parent, key, SECTIONS[col], ROWS[row], sample, paint, Vector3.FORWARD,false,Callable(),smooth)
		for col: int in range(4):
			var label := "VoltChin%d_%d" % [int(side), col]
			var edge: Callable = func(u: float, v: float) -> Vector3:
				var p := _skin(side, 0, col, u, 0.0, shape)
				var wing := sin(PI * clampf((absf(p.x) - 0.47) / 0.39, 0, 1))
				return p + Vector3(side * 0.008 * wing, -0.011, -(0.008 + 0.014 * wing)) * v
			MESH.patch(parent, label, SECTIONS[col], 1, edge, trim, Vector3.FORWARD)
			var underside: Callable = func(u: float, v: float) -> Vector3:
				return (edge.call(u,1.0) as Vector3).lerp(_skin(side,0,col,u,0.0,shape) + Vector3.BACK * 0.04,v)
			MESH.patch(parent,label+"Under",SECTIONS[col],1,underside,trim,Vector3.DOWN)
		for level: float in [0.31, 0.63]:
			var slat: Callable = func(u: float, v: float) -> Vector3:
				return _skin(side,1,0,u,level + 0.075*v,shape) + Vector3.BACK * (0.033 + 0.009*v)
			MESH.patch(parent,"VoltDuctBlade%d_%d" % [int(side),int(level*100)],SECTIONS[0],1,slat,blade_material,Vector3.FORWARD)

	_join_upper(parent,shape,paint)
	_build_rockers(parent,rocker_material,paint)

static func _build_rockers(parent: Node3D, graphite: Material, paint: Material) -> void:
	var car: Node = parent.get_parent()
	while car != null and not car is CarVisual:
		car = car.get_parent()
	var edge_material: Material = car.paint_materials.get("accent", paint) if car is CarVisual else paint
	for side: float in [-1.0, 1.0]:
		var suffix := str(side).replace(".", "_")
		parent.get_node("ReferenceSill" + suffix).hide()
		var side_panel := parent.get_node("ReferenceSide" + suffix) as MeshInstance3D
		var side_mesh := side_panel.mesh.generate_triangle_mesh()
		var slices: Array[PackedVector3Array] = []
		const STATIONS := 14
		for i in range(STATIONS + 1):
			var u := i / float(STATIONS)
			var z := lerpf(-0.966, 0.966, u)
			var end := smoothstep(0.0,0.13,u) * (1.0 - smoothstep(0.83,1.0,u))
			var breadth := end * lerpf(0.032, 0.061, smoothstep(0.16,0.76,u))
			var rise := 0.293 + end * lerpf(0.016,0.057,smoothstep(0.29,0.75,u))
			var inner := _side_hit(side_mesh,side,z,rise)
			var outer := _side_hit(side_mesh,side,z,0.283)
			outer.x = side * (maxf(absf(inner.x),absf(outer.x)) + breadth)
			var bottom := _side_hit(side_mesh,side,z,BODY.wheel_bottom(z) + 0.001)
			slices.append(PackedVector3Array([inner, outer, outer + Vector3(0,-0.006*end,0), bottom - Vector3(side*0.005,0.001,0)]))
		for band in range(3):
			var surface: Callable = func(u: float, v: float) -> Vector3:
				var row: PackedVector3Array = slices[roundi(u*STATIONS)]
				return row[band].lerp(row[band+1],v)
			var normal := Vector3(side, 0.65 if band == 0 else (-1.0 if band == 2 else 0.0), 0).normalized()
			var smooth_normal: Callable = func(u: float,v: float) -> Vector3:
				var station := roundi(u * STATIONS)
				var tangent: Vector3 = surface.call(mini(station+1,STATIONS)/float(STATIONS),v) - surface.call(maxi(station-1,0)/float(STATIONS),v)
				var section := slices[station][band+1] - slices[station][band]
				var n := tangent.cross(section).normalized()
				return normal if n.is_zero_approx() else (n if n.dot(normal) >= 0.0 else -n)
			MESH.patch(parent,"VoltRocker%d_%d" % [int(side),band],STATIONS,1,surface,edge_material if band==1 else graphite,normal,false,Callable(),smooth_normal)

static func _side_hit(mesh: TriangleMesh, side: float, z: float, y: float) -> Vector3:
	var origin := Vector3(side * 1.25,y,z)
	var hit := mesh.intersect_ray(origin,Vector3.LEFT * side)
	return hit.get("position",BODY.side_point(side,z,y)) + Vector3(side*0.003,0,0)

static func _join_upper(parent: Node3D, shape: Callable, paint: Material) -> void:
	# Retain the actual boundary vertices and normals of the reduced upper
	# panel. Its sampling differs from the lower bumper near the corners.
	var upper_panel: MeshInstance3D = parent.get_node("ReferenceFrontUpper")
	var arrays := upper_panel.mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var edges: Dictionary = {}
	for corner: int in range(0,indices.size(),3):
		for j: int in range(3):
			var a := indices[corner+j]
			var b := indices[corner+(j+1)%3]
			var key := Vector2i(mini(a,b),maxi(a,b))
			edges[key] = int(edges.get(key,0))+1
	var stations: Dictionary = {}
	for edge: Vector2i in edges:
		if edges[edge] != 1: continue
		# Simplification slightly moves UVs away from zero on the open edge.
		if maxf(arrays[Mesh.ARRAY_TEX_UV][edge.x].y,arrays[Mesh.ARRAY_TEX_UV][edge.y].y) > 0.075: continue
		for at: int in [edge.x,edge.y]:
			stations[positions[at].x] = [positions[at], arrays[Mesh.ARRAY_NORMAL][at]]
	var keys := stations.keys()
	keys.sort()
	var upper: Array = []
	for key: float in keys:
		upper.append(stations[key])
	var lower: Array = []
	for side: float in [-1.0,1.0]:
		var half: Array = []
		for col: int in range(4):
			for i: int in range(SECTIONS[col]+1):
				if i == 0 and (col > 0 or side > 0): continue
				var u := float(i)/float(SECTIONS[col])
				half.append([_skin(side,2,col,u,1.0,shape),_normal(side,2,col,u,1.0,shape)])
		if side < 0: half.reverse()
		lower.append_array(half)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo := 0
	var hi := 0
	while lo < lower.size()-1 or hi < upper.size()-1:
		var a: Array = lower[lo]
		var b: Array = upper[hi]
		var c: Array
		if hi == upper.size()-1 or (lo < lower.size()-1 and lower[lo+1][0].x < upper[hi+1][0].x):
			lo += 1
			c = lower[lo]
		else:
			hi += 1
			c = upper[hi]
		var cross: Vector3 = (b[0]-a[0]).cross(c[0]-a[0])
		for item: Array in [a,c,b] if cross.dot(a[1]+b[1]+c[1]) > 0 else [a,b,c]:
			tool.set_normal(item[1])
			tool.set_uv(Vector2(item[0].x*0.5+0.5,item[0].y))
			tool.add_vertex(item[0])
	tool.index()
	tool.generate_tangents()
	var brow := MeshInstance3D.new()
	brow.name = "VoltFasciaUpperJoin"
	brow.mesh = tool.commit()
	brow.material_override = paint
	parent.add_child(brow)

static func _duct(parent: Node3D, key: String, sample: Callable, side: float, row: int, mouth: bool, trim: Material, columns: int) -> void:
	var depth := Vector3.BACK * (0.065 if mouth else 0.048)
	var back: Callable = func(u: float, v: float) -> Vector3:
		return sample.call(u,v) + depth
	MESH.patch(parent,key+"Back",columns,ROWS[row],back,trim,Vector3.FORWARD)
	for edge: int in range(4):
		if (mouth and edge == 0) or (not mouth and ((row == 1 and edge == 3) or (row == 2 and edge == 2))):
			continue
		var wall: Callable = func(t: float, v: float) -> Vector3:
			var u_chart := float(edge) if edge < 2 else t
			var v_chart := t if edge < 2 else float(edge - 2)
			return sample.call(u_chart,v_chart) + depth * v
		var hint: Vector3 = [Vector3.RIGHT*side,Vector3.LEFT*side,Vector3.UP,Vector3.DOWN][edge]
		MESH.patch(parent,key+"Wall"+str(edge),ROWS[row] if edge < 2 else columns,1,wall,trim,hint)
