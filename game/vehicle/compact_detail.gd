class_name CompactDetail
extends RefCounted
## Original fictional hatch details, authored from the owner's visual direction.
## Shared opaque materials batch on the sprung body and four rolling pivots.
static var cached_tire: ArrayMesh
static var cached_simple_tire: ArrayMesh
static var rally_tire_normals: Dictionary = {}
static var rear_tiles: Dictionary = {}
const FRONT_CACHE_ENTRIES: int = 8
const FRONT_CACHE_BYTES: int = 2 * 1024 * 1024
static var front_tiles: Dictionary = {}
static var front_cache_bytes: int = 0
static var front_cache_generation: int = 0

static func trim_front_cache() -> void:
	front_tiles.clear()
	front_cache_bytes = 0
	front_cache_generation += 1

static func tire(parent: Node3D, material: Material, simple: bool = false) -> void:
	var cached: ArrayMesh = cached_simple_tire if simple else cached_tire
	if VisualGeometry.optimize_model_geometry and cached!=null:
		_attach_tire(parent,cached)
		return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Rounded shoulders, broad tread, recessed sidewall. Axis is local X.
	var profile: Array[Vector2] = [Vector2(-0.14,0.23),Vector2(-0.14,0.32),Vector2(-0.105,0.363),Vector2(-0.075,0.37),Vector2(0.075,0.37),Vector2(0.105,0.363),Vector2(0.14,0.32),Vector2(0.14,0.23)]
	var segments: int = 32 if simple else 64
	for row: int in range(profile.size()-1):
		for segment: int in range(segments):
			var a: float = TAU*segment/float(segments)
			var b: float = TAU*(segment+1)/float(segments)
			var p: Vector2 = profile[row]
			var q: Vector2 = profile[row+1]
			var points: Array[Vector3] = [Vector3(p.x,sin(a)*p.y,cos(a)*p.y),Vector3(q.x,sin(a)*q.y,cos(a)*q.y),Vector3(q.x,sin(b)*q.y,cos(b)*q.y),Vector3(p.x,sin(b)*p.y,cos(b)*p.y)]
			var tangent: Vector2 = (q-p).normalized()
			for index: int in [0,2,1,0,3,2]:
				var angle: float = a if index in [0,1] else b
				tool.set_normal(Vector3(-tangent.y,tangent.x*sin(angle),tangent.x*cos(angle)))
				tool.set_uv(Vector2(angle/TAU,float(row+(1 if index in [1,2] else 0))/(profile.size()-1)))
				tool.add_vertex(points[index])
	if VisualGeometry.optimize_model_geometry:tool.index()
	var resource: ArrayMesh=tool.commit()
	if VisualGeometry.optimize_model_geometry:
		if simple: cached_simple_tire=resource
		else: cached_tire=resource
	_attach_tire(parent,resource)

static func _attach_tire(parent: Node3D,resource: ArrayMesh) -> void:
	var car: Node = parent
	while car!=null and not car is CarVisual: car = car.get_parent()
	if car is CarVisual and car.vehicle_id=="compact":
		if not rally_tire_normals.has(resource):
			var arrays: Array = resource.surface_get_arrays(0)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var profile: Array[Vector2] = [Vector2(-0.14,0.23),Vector2(-0.14,0.32),Vector2(-0.105,0.363),Vector2(-0.075,0.37),Vector2(0.075,0.37),Vector2(0.105,0.363),Vector2(0.14,0.32),Vector2(0.14,0.23)]
			for index: int in range(points.size()):
				var radial := Vector2(points[index].y,points[index].z)
				var coordinate := Vector2(points[index].x,radial.length())
				var closest: int = 0
				for station: int in range(profile.size()):
					if coordinate.distance_squared_to(profile[station])<coordinate.distance_squared_to(profile[closest]): closest = station
				var tangent: Vector2 = (profile[mini(closest+1,profile.size()-1)]-profile[maxi(0,closest-1)]).normalized()
				var direction: Vector2 = radial.normalized()
				normals[index] = Vector3(-tangent.y,tangent.x*direction.x,tangent.x*direction.y).normalized()
			arrays[Mesh.ARRAY_NORMAL] = normals
			var smooth := ArrayMesh.new()
			smooth.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			rally_tire_normals[resource] = smooth
		resource = rally_tire_normals[resource]
	var mesh := MeshInstance3D.new()
	mesh.mesh = resource
	var tire_finish := ShaderMaterial.new()
	tire_finish.shader = preload("res://vehicle/compact_tire.gdshader")
	tire_finish.set_shader_parameter("rubber_profile", preload("res://vehicle/surface_profiles/road_tyre.res"))
	mesh.material_override = tire_finish
	parent.add_child(mesh)

static func build(car: CarVisual, blue: Material, cream: Material, trim: Material, alloy: Material, cooperate: Callable = Callable()) -> void:
	var rubber := VisualGeometry.material(Color("303234"))
	var bright := CompactFinish.alloy(Color("b5b8ae"))
	var amber := VisualGeometry.material(Color("d58b32"))
	var mirror_glass := ShaderMaterial.new()
	mirror_glass.shader = preload("res://vehicle/electric_glass.gdshader")
	mirror_glass.set_shader_parameter("mirror_surface",true)
	mirror_glass.set_shader_parameter("show_frit",false)
	mirror_glass.set_shader_parameter("glass_tint_srgb",Vector3(0.29,0.35,0.37))
	await _front(car, blue, cream, trim, alloy,cooperate)
	if cooperate.is_valid() and not await cooperate.call(): return
	# The arch rolls out from the actual body skin to a narrow dark opening lip.
	for side: float in [-1.0,1.0]:
		for axle: float in [-1.28,1.28]:
			CompactCoachwork.build_arch(car,side,axle,blue,trim)
			if cooperate.is_valid() and not await cooperate.call(): return
		await _door(car,side,trim,cooperate)
		_door_pull(car,side,trim,bright)
		# Sit above the stock arch and the widest fitted fender shoulder.
		var marker_z: float=-0.940
		var marker_y: float=0.870
		VisualGeometry.box(car.body,Vector3(0.020,0.032,0.066),Vector3(side*(CompactCoachwork.body_width(marker_y,marker_z)+0.015),marker_y,marker_z),amber)
		CompactCoachwork.build_mirror(car,side,trim,mirror_glass)
		# Slim drip rails, black windscreen gasket, separate wiper blades.
		car._seam(car.body,Vector3(side*0.63,1.483,-0.34),Vector3(side*0.63,1.483,1.12),0.010,cream)
		preload("res://vehicle/compact_glazing.gd").wiper(car,side,trim)
		if cooperate.is_valid() and not await cooperate.call(): return
	for vent: int in range(18):
		var u: float=lerpf(-0.4,0.4,vent/17.0)
		var center: Vector3=CompactCoachwork.hood_point(u,0.965)
		var slope: Vector3=CompactCoachwork.hood_point(u,0.975)-CompactCoachwork.hood_point(u,0.955)
		var slot: MeshInstance3D=VisualGeometry.box(car.body,Vector3(0.014,0.002,0.025),center+Vector3.UP*0.001,trim)
		slot.rotation.x=-atan2(slope.y,slope.z)
	_wrap_bumper(car,trim,true)
	if cooperate.is_valid() and not await cooperate.call(): return
	await CompactRearDesign.build(car,blue,trim,bright,cooperate)
	if cooperate.is_valid() and not await cooperate.call(): return
	await CompactFrontLamps.build(car,cooperate)
	if cooperate.is_valid() and not await cooperate.call(): return
	for side: float in [-1.0,1.0]:
		var bumper_u: float=CompactCoachwork.front_bumper_parameter(side*0.61)
		var mount: Vector3=CompactCoachwork._bumper_point(false,bumper_u,0)
		var tangent: Vector2=(CompactCoachwork._bumper_path(false,bumper_u+0.0002)-CompactCoachwork._bumper_path(false,bumper_u-0.0002)).normalized()
		var outward:=Vector3(-tangent.y,0,tangent.x)
		var indicator: MeshInstance3D=VisualGeometry.box(car.body,Vector3(0.19,0.065,0.020),mount+outward*0.004+Vector3.UP*0.005,amber)
		indicator.name="FrontBumperIndicatorLeft" if side<0 else "FrontBumperIndicatorRight"
		indicator.rotation.y=atan2(-outward.x,-outward.z)
	# Recessed dark centres, alloy rim lips and explicit lug centres on every wheel.
	if CompactKits.choice(car,"rims") != "stock": return
	for rotor: Node3D in car.rolling_wheels:
		var side: float = signf((rotor.get_parent() as Node3D).position.x)
		rim_detail(car.wheel_kit_frame(rotor),side,alloy,trim,bright)
		if cooperate.is_valid() and not await cooperate.call(): return

static func _door_pull(car: CarVisual, side: float, trim: Material, bright: Material) -> void:
	var center := CompactCoachwork.DOOR_REAR-0.15
	# A rounded recessed cup sits behind a raised, tapered alloy latch.
	for latch: bool in [false,true]:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rings: Array[PackedVector3Array] = []
		var normals: Array[PackedVector3Array] = []
		for row: int in range(3):
			var ring := PackedVector3Array()
			var normal_ring := PackedVector3Array()
			for i: int in range(24):
				var angle := TAU*i/24.0
				var u := cos(angle)
				var v := sin(angle)
				var radius: float = [1.0,0.84,0.58][row]
				var z := center + (0.079 if latch else 0.097)*signf(u)*pow(absf(u),0.62)*radius
				var y := (0.844 if latch else 0.835)+(0.011 if latch else 0.031)*signf(v)*pow(absf(v),0.78)*radius
				var depth := [0.008,0.021,0.023] if latch else [0.002,0.006,0.004]
				ring.append(Vector3(side*(CompactCoachwork.body_width(y,z)+depth[row]),y,z))
				normal_ring.append(Vector3(side,v*(1.0-row/2.0)*0.8,u*(1.0-row/2.0)*0.3).normalized())
			rings.append(ring)
			normals.append(normal_ring)
		for i: int in range(24):
			var j := (i+1)%24
			for row: int in range(2):
				for k: int in ([0,1,2,0,2,3] if side>0 else [0,2,1,0,3,2]):
					var ring_index := row if k<2 else row+1
					var index := i if k==0 or k==3 else j
					tool.set_normal(normals[ring_index][index])
					tool.add_vertex(rings[ring_index][index])
			if i>0 and j!=0:
				for index: int in ([0,i,j] if side>0 else [0,j,i]):
					tool.set_normal(Vector3(side,0,0))
					tool.add_vertex(rings[2][index])
		tool.index()
		var part := MeshInstance3D.new()
		part.name = ("DoorLatch" if latch else "DoorCup")+("Left" if side<0 else "Right")
		part.mesh = tool.commit()
		part.material_override = bright if latch else trim
		car.body.add_child(part)


static func rim_detail(parent: Node3D,side: float,alloy: Material,trim: Material,bright: Material) -> void:
	var lip := Node3D.new()
	parent.add_child(lip)
	lip.position.x = side*0.143
	lip.rotation.z = -side*PI*0.5
	VisualGeometry.ring(lip,Vector3.ZERO,0.235,0.023,bright)
	_rim_bowl(parent,side,alloy)
	var cap := VisualGeometry.cylinder(parent,0.062,0.18,Vector3.ZERO,trim,true)
	cap.rotation.z = PI*0.5
	for lug: int in range(4):
		var a: float = lug*TAU/4.0
		var bolt := VisualGeometry.cylinder(parent,0.014,0.195,Vector3(0,sin(a)*0.047,cos(a)*0.047),bright,true)
		bolt.rotation.z = PI*0.5


static func _door(car: CarVisual,side: float,trim: Material,cooperate: Callable = Callable()) -> void:
	var path: Array[Vector2]=CompactCoachwork.door_outline()
	var outline: Array[Vector2]=[path[0]]
	# Open U around the metal door; the window frame continues above it.
	for index: int in [3,2]:
		var corner: Vector2=path[index]
		var previous: Vector2=path[0] if index==3 else path[3]
		var next: Vector2=path[2] if index==3 else path[1]
		var a: Vector2=corner.move_toward(previous,0.035)
		var b: Vector2=corner.move_toward(next,0.035)
		for step: int in range(9):
			var t: float=step/8.0
			outline.append(a.lerp(corner,t).lerp(corner.lerp(b,t),t))
	outline.append(path[1])
	var seams:=Node3D.new()
	seams.name="DoorSeamsLeft" if side<0 else "DoorSeamsRight"
	car.body.add_child(seams)
	for index: int in range(outline.size()-1):
		var a: Vector2=outline[index]
		var b: Vector2=outline[index+1]
		var steps: int=maxi(1,int(ceil(a.distance_to(b)/0.025)))
		for step: int in range(steps):
			if cooperate.is_valid() and not await cooperate.call(): return
			var p: Vector2=a.lerp(b,step/float(steps))
			var q: Vector2=a.lerp(b,(step+1)/float(steps))
			car._seam(seams,Vector3(side*(CompactCoachwork.body_width(p.y,p.x)+0.004),p.y,p.x),Vector3(side*(CompactCoachwork.body_width(q.y,q.x)+0.004),q.y,q.x),0.006,trim)
	# Trace the painted door frame outside the glass, all the way to the rail.
	for front: bool in [true,false]:
		for segment: int in range(24):
			if cooperate.is_valid() and not await cooperate.call(): return
			var a: Vector3=_door_frame_point(side,front,lerpf(1.01,1.445,segment/24.0))
			var b: Vector3=_door_frame_point(side,front,lerpf(1.01,1.445,(segment+1)/24.0))
			car._seam(seams,a,b,0.004,trim)
	car._seam(seams,_door_frame_point(side,true,1.445),_door_frame_point(side,false,1.445),0.004,trim)

static func _door_frame_point(side: float,front: bool,y: float) -> Vector3:
	var height: float=(y-1.01)/0.47
	var point: Vector3=CompactCoachwork.cabin_side_point(side,0,height)
	return Vector3(point.x+side*0.004,y,point.z+0.03 if front else CompactCoachwork.DOOR_REAR)

static func _front(car: CarVisual, blue: Material, cream: Material, trim: Material, alloy: Material, cooperate: Callable = Callable()) -> void:
	# Curved nose with a separate moulded rubber bumper wrapping both corners.
	CompactCoachwork.build_nose(car,blue)
	if cooperate.is_valid() and not await cooperate.call(): return
	await _nose_band(car,0.783,0.660,0.932,-0.009,trim,cooperate)
	for side: float in [-1,1]:
		if cooperate.is_valid() and not await cooperate.call(): return
		await _nose_tile(car,minf(side*0.79,side*0.828),maxf(side*0.79,side*0.828),0.688,0.908,-0.012,6,16,VisualGeometry.material(Color("b77929")),cooperate)
	if cooperate.is_valid() and not await CompactGrille.prepare(cooperate): return
	CompactGrille.build(car)
	if cooperate.is_valid() and not await cooperate.call(): return
	_wrap_bumper(car,trim)
	if cooperate.is_valid() and not await cooperate.call(): return
	CompactCoachwork.build_hood(car,blue,cream)


static func _rear_skin(x: float, y: float) -> float:
	return CompactCoachwork.rear_skin(x,y)


static func _rear_patch(car: CarVisual, side: float, inner: float, outer: float, bottom: float, top: float, relief: float, material: Material,label: String="") -> void:
	# Rounded tiles follow the actual tail surface with shallow embedded backs.
	var key: String=var_to_bytes(PackedFloat64Array([side,inner,outer,bottom,top,relief])).hex_encode()
	if car.simple_model: key += "_simple"
	var tool: SurfaceTool
	if VisualGeometry.optimize_model_geometry:
		if rear_tiles.has(key):
			_attach_rear_tile(car,rear_tiles[key],material,label)
			return
		tool=SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: int=1 if top-bottom<0.004 else maxi(8,int(ceil((top-bottom)/0.015)))
	if car.simple_model: rows = maxi(1,rows/2)
	var columns: int = 4 if car.simple_model else 8
	for row: int in range(rows):
		var y0: float=lerpf(bottom,top,row/float(rows))
		var y1: float=lerpf(bottom,top,(row+1)/float(rows))
		var bounds0: Vector2=_rear_lamp_bounds(inner,outer,bottom,top,y0)
		var bounds1: Vector2=_rear_lamp_bounds(inner,outer,bottom,top,y1)
		for column: int in range(columns):
			var x0: float=lerpf(bounds0.x,bounds0.y,float(column)/columns)
			var x1: float=lerpf(bounds0.x,bounds0.y,float(column+1)/columns)
			var x2: float=lerpf(bounds1.x,bounds1.y,float(column+1)/columns)
			var x3: float=lerpf(bounds1.x,bounds1.y,float(column)/columns)
			var a:=Vector3(side*x0,y0,_rear_skin(x0,y0)+relief)
			var b:=Vector3(side*x1,y0,_rear_skin(x1,y0)+relief)
			var c:=Vector3(side*x2,y1,_rear_skin(x2,y1)+relief)
			var d:=Vector3(side*x3,y1,_rear_skin(x3,y1)+relief)
			var center: Vector3=(a+b+c+d)*0.25
			var normal:=Vector3(-(_rear_skin(center.x+0.0001,center.y)-_rear_skin(center.x-0.0001,center.y))/0.0002,-(_rear_skin(center.x,center.y+0.0001)-_rear_skin(center.x,center.y-0.0001))/0.0002,1).normalized()
			_rear_quad(tool,car,[a,b,c,d],normal,material)
			var inset:=Vector3(0,0,-relief-0.012)
			if column==0:_rear_quad(tool,car,[a,d,d+inset,a+inset],Vector3(-side,0,0),material)
			if column==columns-1:_rear_quad(tool,car,[b,c,c+inset,b+inset],Vector3(side,0,0),material)
			if row==0:_rear_quad(tool,car,[a,b,b+inset,a+inset],Vector3.DOWN,material)
			if row==rows-1:_rear_quad(tool,car,[d,c,c+inset,d+inset],Vector3.UP,material)
	if tool!=null:
		rear_tiles[key]=tool.commit()
		_attach_rear_tile(car,rear_tiles[key],material,label)

static func _rear_lamp_bounds(inner: float,outer: float,bottom: float,top: float,y: float) -> Vector2:
	var radius: float=minf(0.012,(top-bottom)*0.22)
	var edge: float=minf(y-bottom,top-y)
	var inset: float=radius-sqrt(maxf(0,radius*radius-pow(maxf(0,radius-edge),2)))
	return Vector2(inner+inset,outer-inset)/0.88*CompactCoachwork.width_at_height(y)

static func _rear_quad(tool: SurfaceTool,car: CarVisual,points: Array[Vector3],normal: Vector3,material: Material) -> void:
	if tool==null:car._panel(points,normal,material)
	else:_tile_quad(tool,points,normal.normalized())

static func _attach_rear_tile(car: CarVisual,resource: ArrayMesh,material: Material,label: String="") -> void:
	var tile:=MeshInstance3D.new()
	if not label.is_empty():tile.name=label
	tile.mesh=resource
	tile.material_override=material
	car.body.add_child(tile)


static func _nose_z(x: float) -> float:
	return -2.119+0.130*pow(x/0.8,2.0)


static func _wrap_bumper(car: CarVisual, rubber: Material, rear: bool = false) -> void:
	CompactCoachwork.build_bumper(car,rear,rubber)


static func _nose_band(car: CarVisual, half_width: float, bottom: float, top: float, offset: float, material: Material, cooperate: Callable = Callable()) -> void:
	await _nose_tile(car,-half_width,half_width,bottom,top,offset,40 if half_width>0.7 else 16,12 if half_width>0.7 else 1,material,cooperate)

static func _nose_tile(car: CarVisual, left: float, right: float, bottom: float, top: float, offset: float, columns: int, rows: int, material: Material, cooperate: Callable = Callable()) -> void:
	# The thin solid applique follows the shell in both directions. Its back is
	# embedded in the steel; an old rectangular back wall cut across the corner.
	var inset:=Vector3(0,0,0.024)
	if car.simple_model:
		columns = maxi(2,columns/2)
		rows = maxi(1,rows/2)
	var key: String = var_to_bytes([PackedFloat64Array([left,right,bottom,top,offset]),columns,rows]).hex_encode()
	if front_tiles.has(key):
		var tile:=MeshInstance3D.new()
		tile.mesh=front_tiles[key].mesh
		tile.material_override=material
		car.body.add_child(tile)
		return
	# Keep sampled heights at double precision until the original Vector3
	# construction. Rounding an intermediate height changes fitted normals.
	var heights:=PackedFloat64Array()
	var cache_generation: int=front_cache_generation
	heights.resize((rows+1)*(columns+1))
	for row: int in range(rows+1):
		var y: float=lerpf(bottom,top,row/float(rows))
		for column: int in range(columns+1):
			var x: float=lerpf(left,right,column/float(columns))
			heights[row*(columns+1)+column]=CompactCoachwork.front_skin(x,y)
			if column%8==7 and cooperate.is_valid() and not await cooperate.call(): return
		if cooperate.is_valid() and not await cooperate.call(): return
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row: int in range(rows):
		var y0: float=lerpf(bottom,top,row/float(rows))
		var y1: float=lerpf(bottom,top,(row+1)/float(rows))
		for column: int in range(columns):
			var x0: float=lerpf(left,right,column/float(columns))
			var x1: float=lerpf(left,right,(column+1)/float(columns))
			var a:=Vector3(x0,y0,heights[row*(columns+1)+column]+offset)
			var b:=Vector3(x1,y0,heights[row*(columns+1)+column+1]+offset)
			var c:=Vector3(x1,y1,heights[(row+1)*(columns+1)+column+1]+offset)
			var d:=Vector3(x0,y1,heights[(row+1)*(columns+1)+column]+offset)
			var normal:=Vector3((b.z-a.z)/(x1-x0),(d.z-a.z)/(y1-y0),-1).normalized()
			if left<-0.7 and right>0.7 and CompactGrille.overlaps([a,b,c,d]):
				CompactGrille.cut_quad(tool,[a,b,c,d],[normal,normal,normal,normal],[Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN],false)
			else: _tile_quad(tool,[a,b,c,d],normal)
			if row==0:_tile_quad(tool,[a,b,b+inset,a+inset],Vector3.DOWN)
			if row==rows-1:_tile_quad(tool,[d,c,c+inset,d+inset],Vector3.UP)
			if column==0:_tile_quad(tool,[a,d,d+inset,a+inset],Vector3.LEFT)
			if column==columns-1:_tile_quad(tool,[b,c,c+inset,b+inset],Vector3.RIGHT)
			if column%8==7 and cooperate.is_valid() and not await cooperate.call(): return
		if cooperate.is_valid() and not await cooperate.call(): return
	var resource: ArrayMesh=tool.commit()
	var cost: int=1024+resource.surface_get_array_len(0)*96+resource.surface_get_array_index_len(0)*4
	if cost<=FRONT_CACHE_BYTES and cache_generation==front_cache_generation:
		while not front_tiles.is_empty() and (front_tiles.size()>=FRONT_CACHE_ENTRIES or front_cache_bytes+cost>FRONT_CACHE_BYTES):
			var oldest: Variant=front_tiles.keys()[0]
			front_cache_bytes-=int(front_tiles[oldest].bytes)
			front_tiles.erase(oldest)
		front_tiles[key]={"mesh":resource,"bytes":cost}
		front_cache_bytes+=cost
	var tile:=MeshInstance3D.new()
	tile.mesh=resource
	tile.material_override=material
	car.body.add_child(tile)

static func _tile_quad(tool: SurfaceTool,points: Array[Vector3],normal: Vector3) -> void:
	var order: Array[int]=[0,1,2,0,2,3]
	if (points[1]-points[0]).cross(points[2]-points[0]).dot(normal)>0:order=[0,2,1,0,3,2]
	for index: int in order:
		tool.set_normal(normal)
		tool.add_vertex(points[index])


static func _rim_bowl(rotor: Node3D, side: float, metal: Material) -> void:
	# Sloping inner barrel from the bright lip to a recessed spoke bed.
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for segment: int in range(32):
		var a: float = TAU*segment/32.0
		var b: float = TAU*(segment+1)/32.0
		var points: Array[Vector3] = [Vector3(side*0.146,sin(a)*0.232,cos(a)*0.232),Vector3(side*0.146,sin(b)*0.232,cos(b)*0.232),Vector3(side*0.074,sin(b)*0.195,cos(b)*0.195),Vector3(side*0.074,sin(a)*0.195,cos(a)*0.195)]
		var normal := Vector3(side*0.46,-sin((a+b)*0.5)*0.89,-cos((a+b)*0.5)*0.89)
		var indices: Array[int] = [0,1,2,0,2,3]
		if (points[1]-points[0]).cross(points[2]-points[0]).dot(normal) > 0: indices = [0,2,1,0,3,2]
		for index: int in indices:
			tool.set_normal(normal.normalized())
			tool.add_vertex(points[index])
	var part := MeshInstance3D.new()
	part.mesh = tool.commit()
	part.material_override = metal
	rotor.add_child(part)
