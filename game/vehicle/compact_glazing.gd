extends RefCounted
## Laminated hatchback windows with fitted mouldings and a body-space cabin.
static var shared_glass: ShaderMaterial
static var sheets: Dictionary = {}
static var use_baked: bool = true

static func windshield_point(front: bool, u: float, v: float) -> Vector3:
	# Let the front pane meet the cowl with a broad, even trapezoid. The rear
	# hatch keeps its existing opening and curvature.
	var lower: float = 0.08 if front else 0.13
	var upper: float = 0.90 if front else 0.89
	var height: float = lerpf(lower,upper,v)
	var lower_width: float = CompactCoachwork.cabin_width(lower)*(0.92 if front else 0.83)
	var upper_width: float = CompactCoachwork.cabin_width(upper)*(0.90 if front else 0.86)
	var across: float=u*lerpf(lower_width,upper_width,v)/CompactCoachwork.cabin_width(height)
	var point: Vector3 = CompactCoachwork.cabin_front_point(across,height) if front else CompactCoachwork.cabin_rear_point(across,height)
	var normal := Vector3(0,0.79,-0.61).normalized() if front else Vector3(0,0.84,0.54).normalized()
	# Only cross-car curvature: every vertical generator remains a straight line.
	return point+normal*(0.004+(0.008 if front else 0.018)*(1.0-u*u))

static func sheet(car: CarVisual, front: bool, trim: Material) -> void:
	var normal := Vector3(0,0.79,-0.61).normalized() if front else Vector3(0,0.84,0.54).normalized()
	for glass: bool in [false,true]:
		var key: String=("front" if front else "rear")+("_glass" if glass else "_seal")
		var path: String=CompactCoachwork.ASSET_ROOT.path_join(key+".res")
		if car.simple_model:
			key += "_simple"
			path = RacingCarModels.COACH_ROOT.path_join(key+".res")
		if not sheets.has(key) and use_baked and ResourceLoader.exists(path):sheets[key]=load(path) as ArrayMesh
		if sheets.has(key):
			_attach_sheet(car,front,glass,sheets[key],trim)
			continue
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rows: int = 10 if car.simple_model else 20
		var columns: int = 18 if car.simple_model else 36
		for row: int in range(rows):
			for column: int in range(columns):
				var uv: Array[Vector2] = [Vector2(float(column)/columns,float(row)/rows),Vector2(float(column+1)/columns,float(row)/rows),Vector2(float(column+1)/columns,float(row+1)/rows),Vector2(float(column)/columns,float(row+1)/rows)]
				var points: Array[Vector3] = []
				for t: Vector2 in uv: points.append(_sheet_point(front,t.x,t.y,glass))
				var order: Array[int]=[0,1,2,0,2,3]
				if (points[1]-points[0]).cross(points[2]-points[0]).dot(normal)>0: order=[0,2,1,0,3,2]
				for index: int in order:
					var t: Vector2=uv[index]
					var du: Vector3 = _sheet_point(front,minf(1,t.x+0.001),t.y,glass)-_sheet_point(front,maxf(0,t.x-0.001),t.y,glass)
					var dv: Vector3 = _sheet_point(front,t.x,minf(1,t.y+0.001),glass)-_sheet_point(front,t.x,maxf(0,t.y-0.001),glass)
					var n: Vector3=du.cross(dv).normalized()
					if n.dot(normal)<0:n=-n
					tool.set_normal(n)
					tool.set_uv(t)
					tool.add_vertex(points[index])
		tool.index()
		sheets[key]=tool.commit()
		_attach_sheet(car,front,glass,sheets[key],trim)

static func _attach_sheet(car: CarVisual,front: bool,glass: bool,resource: ArrayMesh,trim: Material) -> void:
	var mesh := MeshInstance3D.new()
	mesh.name=("Front" if front else "Rear")+("GlassSheet" if glass else "GlazingSeal")
	mesh.mesh=resource
	mesh.material_override=laminated_glass() if glass else trim
	car.body.add_child(mesh)

static func _sheet_point(front: bool,u: float,v: float,glass: bool) -> Vector3:
	var edge: float = minf(v,1.0-v)
	var half_width: float=1.0
	var corner_height: float = 0.06 if front else 0.07
	var corner_width: float = 0.035 if front else 0.07
	if edge<corner_height: half_width=1.0-corner_width+corner_width*sqrt(maxf(0,1.0-pow((edge-corner_height)/corner_height,2)))
	var across: float=lerpf(-half_width,half_width,u)
	var height: float=v
	if glass:
		across*=0.951 if front else 0.935
		height=lerpf(0.04,0.96,v) if front else lerpf(0.055,0.945,v)
	var point: Vector3=windshield_point(front,across,height)
	if glass: point+=Vector3(0,0.79,-0.61).normalized()*0.002 if front else Vector3(0,0.84,0.54).normalized()*0.002
	return point

static func laminated_glass() -> ShaderMaterial:
	if shared_glass == null:
		shared_glass = ShaderMaterial.new()
		shared_glass.shader = preload("res://vehicle/electric_glass.gdshader")
		shared_glass.set_shader_parameter("pane_type", 1)
		shared_glass.set_shader_parameter("cabin_offset", Vector3(0,0.215,0.16))
		shared_glass.set_shader_parameter("glass_tint_srgb", Vector3(0.066,0.101,0.121))
	return shared_glass

# Work in longitudinal/vertical coordinates so the moulding has a constant physical
# width even at the acute corners of the hatch's tapered quarter lights.
static func _outline(corners: PackedVector2Array, radii: PackedFloat32Array, inset: float) -> PackedVector2Array:
	var edge := PackedVector2Array()
	for i: int in range(4):
		var from := (corners[(i+3)%4]-corners[i]).normalized()
		var to := (corners[(i+1)%4]-corners[i]).normalized()
		var bisector := (from+to).normalized()
		var angle := acos(clampf(from.dot(to),-1,1))*0.5
		var corner := corners[i]+bisector*inset/sin(angle)
		var run := maxf(0.005,radii[i]-inset)/tan(angle)
		var start := corner+from*run
		var end := corner+to*run
		for step: int in range(5):
			var t := step/4.0
			edge.append(start.lerp(corner,t).lerp(corner.lerp(end,t),t))
		# Intermediate stations carry the curved belt and rail all the way to the next corner.
		var j := (i+1)%4
		var next_from := -to
		var next_to := (corners[(i+2)%4]-corners[j]).normalized()
		var next_angle := acos(clampf(next_from.dot(next_to),-1,1))*0.5
		var next_corner := corners[j]+(next_from+next_to).normalized()*inset/sin(next_angle)
		var next_start := next_corner + next_from*maxf(0.005,radii[j]-inset)/tan(next_angle)
		var segments := maxi(1,ceili(corners[i].distance_to(corners[j])/0.18))
		for station: int in range(1,segments):
			edge.append(end.lerp(next_start,float(station)/segments))
	return edge

static func _width(p: Vector2) -> float:
	var v := (p.y-1.01)/0.47
	var belt := clampf((p.y-CompactCoachwork.SIDE_WINDOW_BOTTOM)/(CompactCoachwork.SIDE_WINDOW_TOP-CompactCoachwork.SIDE_WINDOW_BOTTOM),0,1)
	var crown := 1.0-pow(clampf((p.x-0.38)/1.60,-1,1),2)
	return CompactCoachwork.cabin_width(v)+0.005+0.009*crown+0.009*4.0*belt*(1.0-belt)

static func _side_vertex(tool: SurfaceTool, p: Vector2, side: float, depth: float) -> void:
	var dy := (_width(p+Vector2(0,0.0002))-_width(p-Vector2(0,0.0002)))/0.0004
	var dz := (_width(p+Vector2(0.0002,0))-_width(p-Vector2(0.0002,0)))/0.0004
	tool.set_normal(Vector3(side,-dy,-dz).normalized())
	tool.set_uv(Vector2((p.x+1.0)/3.0,(p.y-1.01)/0.47))
	tool.add_vertex(Vector3(side*(_width(p)+depth),p.y,p.x))

static func _ring(tool: SurfaceTool, a: PackedVector2Array, b: PackedVector2Array, side: float, depths: Vector2) -> void:
	for i: int in range(a.size()):
		var j := (i+1)%a.size()
		var vertices := [a[i],a[j],b[j],b[i]]
		for triangle: Array in [[0,1,2],[0,2,3]]:
			if vertices[triangle[1]] == vertices[triangle[2]]: continue
			if side<0.0: triangle.reverse()
			for k: int in triangle:
				_side_vertex(tool,vertices[k],side,depths.x if k<2 else depths.y)

static func _attach(car: CarVisual, tool: SurfaceTool, material: Material, label: String) -> void:
	tool.index()
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = tool.commit()
	node.material_override = material
	car.body.add_child(node)

static func side_window(car: CarVisual, side: float, front: bool, trim: Material, satin: Material) -> void:
	var corners := PackedVector2Array()
	for point: Vector3 in CompactCoachwork.side_window_corners(side,front):
		corners.append(Vector2(point.z,point.y))
	var label := ("DoorWindow" if front else "QuarterWindow")+("Left" if side<0 else "Right")
	var radii := PackedFloat32Array([0.037,0.026,0.030,0.061]) if front else PackedFloat32Array([0.026,0.048,0.063,0.030])
	var outside := _outline(corners,radii,0.0)
	var bead := _outline(corners,radii,0.004)
	var lip := _outline(corners,radii,0.012)
	var center := (corners[0]+corners[1]+corners[2]+corners[3])*0.25
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ring(tool,outside,bead,side,Vector2(0.002,0.004))
	_attach(car,tool,satin,label+"Moulding")
	tool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ring(tool,bead,lip,side,Vector2(0.004,0.001))
	_attach(car,tool,trim,label+"Seal")
	tool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outer := lip
	for row: int in range(1,5):
		var inner := PackedVector2Array()
		for point: Vector2 in lip:
			inner.append(center if row==4 else point.lerp(center,row/4.0))
		_ring(tool,outer,inner,side,Vector2.ONE*0.001)
		outer = inner
	_attach(car,tool,laminated_glass(),label+"Glass")

static func pillar(car: CarVisual, side: float, trim: Material) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var split := CompactCoachwork.DOOR_REAR
	for span: Vector2 in [Vector2(CompactCoachwork.B_PILLAR_FRONT-0.006,split),Vector2(split,CompactCoachwork.B_PILLAR_REAR+0.006)]:
		for row: int in range(6):
			var y0 := lerpf(CompactCoachwork.SIDE_WINDOW_BOTTOM,CompactCoachwork.SIDE_WINDOW_TOP,row/6.0)
			var y1 := lerpf(CompactCoachwork.SIDE_WINDOW_BOTTOM,CompactCoachwork.SIDE_WINDOW_TOP,(row+1)/6.0)
			var p := [Vector2(span.x,y0),Vector2(span.y,y0),Vector2(span.y,y1),Vector2(span.x,y1)]
			for k: int in ([0,1,2,0,2,3] if side>0 else [0,2,1,0,3,2]):
				var point: Vector2 = p[k]
				var rim := minf(point.y-CompactCoachwork.SIDE_WINDOW_BOTTOM,CompactCoachwork.SIDE_WINDOW_TOP-point.y)
				if not is_equal_approx(point.x,split):
					point.x += signf(point.x-split)*0.020*(1.0-smoothstep(0,0.050,rim))
				_side_vertex(tool,point,side,-0.004 if span.y==split else -0.002)
	_attach(car,tool,trim,"PillarFacingLeft" if side<0 else "PillarFacingRight")

static func wiper(car: CarVisual, side: float, trim: Material) -> void:
	# Both pivots sit on the scuttle. Blades park in parallel on the crowned pane.
	var base_u := -0.47 if side<0 else 0.50
	var root := windshield_point(true,base_u,0.006)
	var hub := windshield_point(true,base_u-0.18,0.145)
	car._seam(car.body,root,hub+Vector3(0,0.006,-0.004),0.012,trim)
	for i: int in range(4):
		var a := windshield_point(true,base_u-0.49+0.15*i,0.167-0.013*i)
		var b := windshield_point(true,base_u-0.49+0.15*(i+1),0.167-0.013*(i+1))
		car._seam(car.body,a+Vector3(0,0.005,-0.005),b+Vector3(0,0.005,-0.005),0.014,trim)
