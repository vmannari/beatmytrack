class_name CreatorPropVisual
extends RefCounted
## Original shared meshes for world placement and browser thumbnails.
const VERSION: String = preload("res://track/track_visual_identity.gd").PROP_VERSION
const GUARDRAIL = preload("res://track/guardrail_visual.gd")
const WINTER_FINISH = preload("res://track/winter_prop_finish.gd")
const SCENERY_LODS = preload("res://track/scenery_mesh_lods.gd")
const CACHE_LIMIT: int = 96
static var meshes: Dictionary = {}
static var pine_meshes: Dictionary = {}
const CACHE_BUDGET: int = 32 * 1024 * 1024
static var cache_bytes: int = 0
static var _ages: Dictionary = {}
static var _clock: int = 0

static func trim_cache() -> bool:
	assert(Thread.is_main_thread())
	meshes.clear(); pine_meshes.clear(); _ages.clear(); cache_bytes = 0
	return true


class PreparationKit extends Node:
	# Detached CPU helper, without NativeTrackVisual's rendering node/RID.
	var theme_id: String
	func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		for point: Vector3 in [a,c,b,a,d,c]: tool.add_vertex(point)

static func _key(kind: String, theme: String, length: float, color: String, optimize: bool = true) -> String:
	var paint: String = ContainerPaint.value({"color":color}) if kind == "container" else ""
	return "%s/%s/%s/%s/%s/%s" % [VERSION,kind,theme,str(length),paint,str(optimize)]

static func _build_model(tool: SurfaceTool, kit: Node, kind: String, length: float, color: String, optimize: bool = true, guardrail: Dictionary = {}) -> bool:
	var paint: String = ContainerPaint.value({"color":color}) if kind == "container" else ""
	if kind == "guardrail":
		GUARDRAIL.append(tool,length if length >= 0.0 else 6.0,guardrail,kit.theme_id == "winter")
		return true
	if PropNature.append(tool,kit,kind,Vector3.ZERO,1.0,0.0,optimize): return true
	if PropEquipment.append(tool,kit,kind,Vector3.ZERO,1.0,0.0,length,paint,optimize): return true
	if PropStructures.append(tool,kit,kind,Vector3.ZERO,1.0,0.0,optimize): return true
	if PropEgypt.append(tool,kind,Vector3.ZERO,1.0,0.0,optimize): return true
	if PropWinterCraft.append(tool,kind,Vector3.ZERO,1.0,0.0): return true
	return PropNight.append(tool,kit,kind,Vector3.ZERO,1.0,0.0)

static func warmed(kind: String, theme: String, length: float, color: String) -> bool:
	assert(Thread.is_main_thread())
	return pine_meshes.has(TrackTheme.foliage(theme).to_html()+"/true") if kind == "tree" else meshes.has(_key(kind,theme,length,color))

static func warm(cancelled: Callable, kind: String, theme: String, length: float = -1.0, color: String = "") -> Dictionary:
	if cancelled.is_valid() and cancelled.call(): return {}
	# The burning-car sculpt cuts a previously encoded wreck mesh. Keep that
	# optional warm-up on the normal installation path rather than reading a
	# mesh from a worker. Placement and rendering still use the exact model.
	if kind == "burning_car": return {}
	var kit := PreparationKit.new(); kit.theme_id = theme
	var tool: SurfaceTool = PropGeometry.model()
	tool.set_meta("prop_cpu_only",true)
	var found: bool = true
	if kind == "tree": _pine_model(tool,kit,Vector3.ZERO,1.0,0.0,TrackTheme.foliage(theme))
	else: found = _build_model(tool,kit,kind,length,color)
	kit.free()
	if not found or (cancelled.is_valid() and cancelled.call()): return {}
	return {"kind":kind,"theme":theme,"length":length,"color":color,"tool":tool}

static func publish_warm(packet: Dictionary) -> bool:
	assert(Thread.is_main_thread())
	if packet.is_empty(): return false
	var kind: String = packet.kind; var theme: String = packet.theme
	if warmed(kind,theme,float(packet.length),str(packet.color)): return true
	var model: ArrayMesh = PropGeometry.finish(packet.tool,kind not in PropEgypt.KINDS and kind not in PropWinterCraft.KINDS and kind not in PropNight.KINDS)
	if theme == "winter" and kind in WINTER_FINISH.KINDS: model = WINTER_FINISH.apply(model,kind,float(packet.length))
	SCENERY_LODS.prepare_source(model,kind)
	if kind == "tree": _admit(pine_meshes,TrackTheme.foliage(theme).to_html()+"/true",model,32)
	else: _admit(meshes,_key(kind,theme,float(packet.length),str(packet.color)),model,CACHE_LIMIT)
	return true

static func _touch(mesh: Mesh) -> void:
	_clock += 1; _ages[mesh.get_instance_id()] = _clock

static func _bytes(mesh: Mesh) -> int:
	return preload("res://editor/cache_bytes.gd").mesh(mesh)+mesh.get_meta("prop_hidden_triangles",PackedInt32Array()).size()*4+mesh.get_meta("tree_far_dropped",PackedInt32Array()).size()*4

static func _admit(cache: Dictionary, key: String, mesh: Mesh, limit: int) -> void:
	assert(Thread.is_main_thread())
	var size: int = _bytes(mesh)
	if size > CACHE_BUDGET: return
	cache_bytes = size
	for stored: Mesh in meshes.values()+pine_meshes.values(): cache_bytes += _bytes(stored)
	while cache.size() >= limit or cache_bytes > CACHE_BUDGET:
		var victim_cache: Dictionary = cache; var victim: String = ""; var age: int = 9223372036854775807
		for collection: Dictionary in ([cache] if cache.size() >= limit else [meshes,pine_meshes]):
			for candidate: String in collection:
				var candidate_age: int = int(_ages.get(collection[candidate].get_instance_id(),0))
				if candidate_age < age: age = candidate_age; victim = candidate; victim_cache = collection
		if victim.is_empty(): break
		var expired: Mesh = victim_cache[victim]; cache_bytes -= _bytes(expired); _ages.erase(expired.get_instance_id()); victim_cache.erase(victim)
	cache[key] = mesh; _touch(mesh)


static func append(tool: SurfaceTool, kit: Node, kind: String, center: Vector3, scale: float, turn: float, section_length: float = -1.0, color: String = "", optimize: bool = true, guardrail: Dictionary = {}) -> bool:
	assert(Thread.is_main_thread())
	var length: float = section_length/scale if section_length >= 0 else -1.0
	var key: String = _key(kind,kit.theme_id,length,color,optimize)
	if kind == "guardrail" and not guardrail.is_empty(): key += "/"+JSON.stringify(guardrail,"",true)
	var model: Mesh = meshes.get(key)
	if model == null:
		var local: SurfaceTool = PropGeometry.model(0.045 if optimize else -1.0)
		if not _build_model(local,kit,kind,length,color,optimize,guardrail): return false
		# Egyptian relief already has authored facet normals. Rebuilding them
		# after append smooths across tiny stone bevels and shades the flat faces
		# like deep triangular dents under the low Desert sun.
		model = PropGeometry.finish(local,kind not in PropEgypt.KINDS and kind not in PropWinterCraft.KINDS and kind not in PropNight.KINDS)
		if kit.theme_id == "winter" and kind in WINTER_FINISH.KINDS: model = WINTER_FINISH.apply(model,kind,length)
		SCENERY_LODS.prepare_source(model,kind)
		_admit(meshes,key,model,CACHE_LIMIT)
	_touch(model)
	PropGeometry.append_mesh(tool,model,Transform3D(Basis(Vector3.UP,turn).scaled(Vector3.ONE*scale),center))
	if kind in PropWinterCraft.KINDS or kind in PropEgypt.KINDS or kind in PropNight.KINDS or tool.get_meta("scenery_lods_enabled",false):
		# Keep a building's overlapping trim in its original triangle order inside
		# one spatial draw. These are triangle-corner ends, before hidden pruning.
		var ends: PackedInt32Array = tool.get_meta("spatial_object_ends",PackedInt32Array())
		var centres: PackedVector3Array = tool.get_meta("spatial_object_centres",PackedVector3Array())
		ends.append(int(tool.get_meta("prop_triangle_count"))*3); centres.append(center)
		tool.set_meta("spatial_object_ends",ends); tool.set_meta("spatial_object_centres",centres)
	return true

static func _face(tool: SurfaceTool, kit: Node, center: Vector3, scale: float, turn: float, points: Array, color: Color) -> void:
	var vertices: Array[Vector3] = []
	for point: Vector3 in points: vertices.append(center+(point*scale).rotated(Vector3.UP,turn))
	tool.set_color(color)
	if vertices.size() == 4: kit._quad(tool,vertices[0],vertices[1],vertices[2],vertices[3])
	else:
		for index: int in [0,2,1]: tool.add_vertex(vertices[index])

static func _stone(tool: SurfaceTool, kit: Node, center: Vector3, size: Vector3, turn: float, color: Color, detail: int = 10) -> void:
	# One tilted bedding plane divides the weathered foot from the broken top.
	# Keep the silhouette irregular without adding floating fissure polygons.
	var rings: Array = []
	var flat: bool = detail < 10 or size.y < size.x*0.55
	for row: int in range(3):
		var ring: Array[Vector3] = []
		for i: int in range(detail):
			var angle: float = TAU*i/detail
			var radial: float = 0.93+0.07*cos(i*2.4)+0.022*sin(i*1.7)
			var reach: float = radial*[1.0,0.92,0.73 if flat else 0.62][row]
			var lay: float = cos(angle)*0.15+sin(angle)*0.07+0.04*sin(i*2.4)
			var y: float = 0.0 if row == 0 else [0.0,0.36,0.79][row]+lay
			ring.append(Vector3(cos(angle)*reach-row*0.046,y,sin(angle)*reach+row*0.024)*size)
		rings.append(ring)
	for i: int in range(detail):
		var next: int = (i+1)%detail
		var side_tint: float = 0.03*sin(i*1.89)
		_leaf_face(tool,kit,center,1,turn,[rings[0][i],rings[0][next],rings[1][next],rings[1][i]],color.darkened(0.22+side_tint))
		_leaf_face(tool,kit,center,1,turn,[rings[1][i],rings[1][next],rings[2][next],rings[2][i]],color.darkened(0.08+side_tint))
		_leaf_face(tool,kit,center,1,turn,[rings[2][i],rings[2][next],Vector3(-0.16,1.0,0.11)*size],color.lightened(0.07+side_tint))

static func _cliff(tool: SurfaceTool, kit: Node, center: Vector3, size: Vector3, turn: float, color: Color) -> void:
	# The ground course follows the solid footprint. Tilt and break the higher
	# strata across the whole face so the ledges read as one outcrop.
	var front: Array = []
	var back: Array = []
	var columns: Array[float] = [-0.50,-0.37,-0.24,-0.05,0.13,0.35,0.50]
	var crown: Array[float] = [0.74,0.91,0.88,0.96,1.0,0.85,0.68]
	var layers: Array[float] = [0.0,0.22,0.42,0.55,0.79,1.0]
	var reach: Array[float] = [0.50,0.47,0.39,0.41,0.29,0.32]
	for row: int in range(layers.size()):
		var near_ring: Array[Vector3] = []
		var far_ring: Array[Vector3] = []
		for i: int in range(columns.size()):
			var x: float = columns[i]
			var depth: float = reach[row]
			if row > 0:
				x *= 1.0-0.14*layers[row]
				depth = minf(0.5,depth+0.047*cos(i*2.1)+0.035*sin(i*1.9+row))
				if i > 0 and i < columns.size()-1:
					x += 0.031*sin(i*2.9+row*0.9)
			var y: float = layers[row]*crown[i]
			if row > 0 and row < layers.size()-1:
				y += 0.050*sin(i*1.68+row*0.51)+0.018*sin(i*3.7-row*1.1)
			near_ring.append(Vector3(x,y,-depth)*size)
			far_ring.append(Vector3(x,y-(0.022 if row > 0 else 0.0),depth)*size)
		front.append(near_ring)
		back.append(far_ring)
	var pigments: Array[Color] = [color.darkened(0.21),color.darkened(0.12),color.darkened(0.16),color.darkened(0.07),color.lightened(0.02)]
	for row: int in range(layers.size()-1):
		for i: int in range(columns.size()-1):
			var shade: Color = pigments[row].darkened(0.045*(1.0+cos(i*2.2)))
			_leaf_face(tool,kit,center,1,turn,[front[row][i],front[row][i+1],front[row+1][i+1],front[row+1][i]],shade)
			_leaf_face(tool,kit,center,1,turn,[back[row][i+1],back[row][i],back[row+1][i],back[row+1][i+1]],shade.darkened(0.05))
		var last: int = columns.size()-1
		_leaf_face(tool,kit,center,1,turn,[back[row][0],front[row][0],front[row+1][0],back[row+1][0]],pigments[row].darkened(0.14))
		_leaf_face(tool,kit,center,1,turn,[front[row][last],back[row][last],back[row+1][last],front[row+1][last]],pigments[row].darkened(0.14))
	var top: int = layers.size()-1
	for i: int in range(columns.size()-1):
		_leaf_face(tool,kit,center,1,turn,[front[top][i],front[top][i+1],back[top][i+1],back[top][i]],color.lightened(0.11+0.035*sin(i*1.8)))

static func _crown(tool: SurfaceTool, kit: Node, center: Vector3, size: Vector3, turn: float, color: Color) -> void:
	# A low, asymmetric leaf mass. The serrations belong to the silhouette
	# and the ridgeline, so it reads clearly even when the crown is small.
	var rim: Array[Vector3] = []
	var upper: Array[Vector3] = []
	const SIDES: int = 12
	for i: int in range(SIDES):
		var angle: float = TAU*i/SIDES
		var radius: float = (1.0 if i%3 != 1 else 0.78)*(0.90+0.10*cos(i*2.5))
		var reach := Vector3(cos(angle),0,sin(angle))*radius
		rim.append((reach+Vector3.UP*(0.20+0.12*sin(i*1.7)))*size)
		upper.append((reach*0.56+Vector3(0.11,0.68+0.12*cos(i*1.7),0.03))*size)
	var apex := Vector3(0.22,0.92,0.04)*size
	for i: int in range(SIDES):
		var next: int = (i+1)%SIDES
		var tint: float = 0.05*cos(i*2.1)
		_leaf_face(tool,kit,center,1,turn,[rim[i],rim[next],upper[next],upper[i]],color.lightened(0.10+tint))
		_leaf_face(tool,kit,center,1,turn,[upper[i],upper[next],apex],color.lightened(0.20+tint))
		_leaf_face(tool,kit,center,1,turn,[rim[next],rim[i],Vector3(0,0.0,0)*size],color.darkened(0.27))

static func pine(tool: SurfaceTool, kit: Node, center: Vector3, scale: float, turn: float, color: Color, optimize: bool = true) -> void:
	assert(Thread.is_main_thread())
	var key: String = color.to_html()+"/"+str(optimize)
	var model: Mesh = pine_meshes.get(key)
	if model == null:
		var local: SurfaceTool = PropGeometry.model(0.045 if optimize else -1.0)
		_pine_model(local,kit,Vector3.ZERO,1,0,color)
		model = PropGeometry.finish(local)
		SCENERY_LODS.prepare_source(model,"tree")
		_admit(pine_meshes,key,model,32)
	_touch(model)
	var offset: int=int(tool.get_meta("prop_triangle_count",0))
	var basis := Basis(Vector3.UP,turn).scaled(Vector3.ONE * scale)
	if color == TrackTheme.foliage("pine"):
		# The foot is fixed. Variation in height, crown width and lean makes the
		# asymmetric sprays read differently at each existing collision site.
		var stature := sin(center.x * 1.73 + center.z * 2.31)
		basis.x *= 0.91 - 0.07 * stature
		basis.z *= 0.93 - 0.05 * stature
		basis.y *= 1.0 + 0.22 * stature
		basis.y += basis.x * (0.09 * sin(center.x * 0.62 - center.z * 1.23))
	PropGeometry.append_mesh(tool,model,Transform3D(basis,center))
	var dropped: PackedInt32Array=tool.get_meta("tree_far_dropped",PackedInt32Array())
	for triangle: int in model.get_meta("tree_far_dropped",PackedInt32Array()):dropped.append(offset+triangle)
	tool.set_meta("tree_far_dropped",dropped)
	if tool.get_meta("scenery_lods_enabled",false):
		var ends: PackedInt32Array=tool.get_meta("spatial_object_ends",PackedInt32Array())
		var centres: PackedVector3Array=tool.get_meta("spatial_object_centres",PackedVector3Array())
		ends.append(int(tool.get_meta("prop_triangle_count"))*3);centres.append(center)
		tool.set_meta("spatial_object_ends",ends);tool.set_meta("spatial_object_centres",centres)

static func _pine_model(tool: SurfaceTool, kit: Node, center: Vector3, scale: float, turn: float, color: Color) -> void:
	if color == TrackTheme.foliage("pine"):
		_woodland_pine(tool)
		return
	_lathe(tool,kit,center,scale,turn,[Vector2(0.16,0),Vector2(0.10,2.7),Vector2(0,3.2)],[Color("65513c"),Color("8e7951")],true)
	var branches := SurfaceTool.new(); branches.begin(Mesh.PRIMITIVE_TRIANGLES)
	var far_dropped:=PackedInt32Array()
	var needle_dropped:=PackedInt32Array()
	for i: int in range(7):
		var a: float = i*2.4
		PropGeometry.tube(branches,Vector3(0,0.035,0),Vector3(cos(a)*0.24,0.008,sin(a)*0.24),0.055,0.014,Color("63523e"),6)
	# Swept, tapered boughs: dark lower blades and connected upper ridges.
	for tier: int in range(5):
		var radius: float = 1.02-tier*0.17
		var height: float = 0.66+tier*0.49
		for branch: int in range(7):
			var angle: float = turn+branch*TAU/7.0+tier*0.63
			var reach: float = radius*(0.91+0.09*sin(branch*2.7+tier))
			var points: Array[Vector3] = [Vector3(-0.15,height+0.47,0),Vector3(reach*0.63,height+0.12,-reach*0.36),Vector3(reach,height-0.10,-reach*0.13),Vector3(reach*0.83,height-0.02,reach*0.08),Vector3(reach*0.95,height-0.15,reach*0.24),Vector3(reach*0.45,height+0.04,reach*0.40)]
			var ridge := Vector3(reach*0.38,height+0.37,0)
			var first: int=branches.commit_to_arrays()[Mesh.ARRAY_VERTEX].size()/3
			PropGeometry.tube(branches,Vector3(0,height+0.10,0),Vector3(reach*0.77,height-0.045,0).rotated(Vector3.UP,angle-turn),0.025,0.007,Color("746044"),6)
			if tier>=3:
				for triangle: int in range(first,branches.commit_to_arrays()[Mesh.ARRAY_VERTEX].size()/3):far_dropped.append(triangle)
			for i: int in range(points.size()):
				var j: int = (i+1)%points.size()
				var shade: Color = color.lightened(0.23) if i<3 else color.darkened(0.12)
				_leaf_face(tool,kit,center,scale,angle,[points[i],points[j],ridge],shade)
				_leaf_face(tool,kit,center,scale,angle,[points[j],points[i],Vector3(0,height-0.02,0)],color.darkened(0.40))
			# Split needle tips, rather than a single unbroken triangular blade.
			for spray: int in range(3):
				var first_spray: int=tool.commit_to_arrays()[Mesh.ARRAY_VERTEX].size()/3
				var p := Vector3(reach*(0.47+spray*0.17),height+0.14-spray*0.075,reach*(-0.19+spray*0.16))
				_leaf_face(tool,kit,center,scale,angle,[p+Vector3(-0.17,0.06,-0.05),p+Vector3(0.16,-0.06,-0.09),p+Vector3(0.13,-0.08,0.09),p+Vector3(-0.13,0.07,0.06)],color.lightened(0.17+(spray%2)*0.06))
				if spray==0:
					for triangle: int in range(first_spray,tool.commit_to_arrays()[Mesh.ARRAY_VERTEX].size()/3):needle_dropped.append(triangle)
	# Small pointed leader rather than a round cap.
	_lathe(tool,kit,center,scale,turn,[Vector2(0.22,2.65),Vector2(0.0,3.3)],[color.lightened(0.20)],true)
	var first_branch: int=tool.commit_to_arrays()[Mesh.ARRAY_VERTEX].size()/3
	var removed: PackedInt32Array=needle_dropped
	for triangle: int in far_dropped:removed.append(first_branch+triangle)
	tool.set_meta("tree_far_dropped",removed)
	PropGeometry.append_transformed(tool,branches,center,scale,turn)

# The three staggered whorls are shallow, lobed needle masses. Open gaps between
# them reveal the warm trunk at race distance. Each placed tree reuses one mesh.
static func _woodland_pine(tool: SurfaceTool) -> void:
	var trunk := Color("78583f")
	PropGeometry.tube(tool,Vector3.ZERO,Vector3(0.045,1.83,-0.035),0.14,0.085,trunk,9)
	PropGeometry.tube(tool,Vector3(0.045,1.83,-0.035),Vector3(-0.08,3.14,0.04),0.085,0.026,trunk.lightened(0.07),8)
	var stems: Array[Vector3] = []
	for tier: int in range(3):
		var count: int = 7 - tier
		for limb: int in range(count):
			var angle := TAU * limb / count + tier * 1.61 + 0.12 * sin(limb * 2.6)
			var reach := (0.56 - tier * 0.14) * (0.75 + 0.25 * cos(limb * 2.3 + tier))
			var axis := Vector3(cos(angle),0.0,sin(angle))
			var level := 1.06 + tier * 0.64 + 0.15 * sin(limb * 2.42 + tier)
			var origin := Vector3(0.0,level,0.0) + axis * reach
			stems.append(origin)
			var shade := Color("304c3d").lerp(Color("5b6844"),0.15 + tier * 0.22 + 0.09 * cos(limb * 2.1))
			var radius := (0.61 - tier * 0.096) * (0.90 + 0.10 * cos(limb * 1.67 + tier))
			_pine_bough(tool,origin,axis,radius,0.40 - tier * 0.025,shade)
	_pine_bough(tool,Vector3(-0.08,2.83,0.04),Vector3.FORWARD,0.23,0.49,Color("536545"))
	# Twig cylinders are hidden by the foliage in the far view. Keep each
	# pad complete at both distances so its silhouette survives LOD changes.
	var twig_start: int = 0
	for index: int in range(stems.size()):
		var origin: Vector3 = stems[index]
		if index == 7: twig_start = tool.commit_to_arrays()[Mesh.ARRAY_VERTEX].size() / 3
		var foot := Vector3(0.02,origin.y - 0.26,-0.02)
		PropGeometry.tube(tool,foot,origin,0.036,0.014,trunk,5)
	var triangle_count: int = tool.commit_to_arrays()[Mesh.ARRAY_VERTEX].size() / 3
	tool.set_meta("tree_far_dropped",PackedInt32Array(range(twig_start,triangle_count)))


static func _pine_bough(tool: SurfaceTool, center: Vector3, axis: Vector3, radius: float, height: float, shade: Color) -> void:
	var side := Vector3(-axis.z,0.0,axis.x)
	var rim: Array[Vector3] = []
	var shoulders: Array[Vector3] = []
	# Swept sprays split at the outer tips. Their ridges sit high towards
	# the trunk and drop into two shallow notches on the hanging fringe.
	const PROFILE := [Vector2(-0.98,0.05),Vector2(-0.52,-0.51),Vector2(0.17,-0.64),
		Vector2(0.75,-0.59),Vector2(0.56,-0.34),Vector2(1.0,-0.09),
		Vector2(0.69,0.04),Vector2(0.87,0.36),Vector2(0.16,0.60),Vector2(-0.55,0.50)]
	for offset: Vector2 in PROFILE:
		var radial := (axis * offset.x + side * offset.y) * radius
		var droop := height * (0.04 - 0.42 * offset.x - 0.14 * absf(offset.y))
		rim.append(center + radial + Vector3.UP * droop)
		shoulders.append(center + radial * 0.50 - axis * radius * 0.16 + Vector3.UP * (droop + height * 0.45))
	var apex := center - axis * radius * 0.65 + Vector3.UP * height
	var base := center - Vector3.UP * height * 0.32
	for index: int in range(rim.size()):
		var next := (index + 1) % rim.size()
		var outward := (rim[index] + rim[next]) * 0.5 - center
		PropGeometry.face(tool,[base,rim[index],rim[next]],shade.darkened(0.15),Vector3.DOWN)
		PropGeometry.face(tool,[rim[index],shoulders[index],shoulders[next],rim[next]],shade,outward)
		PropGeometry.face(tool,[shoulders[index],apex,shoulders[next]],shade.lightened(0.055),Vector3.UP)


static func _lathe(tool: SurfaceTool, kit: Node, center: Vector3, scale: float, turn: float, profile: Array, colors: Array, reverse: bool = false, radial: int = 20) -> void:
	for row: int in range(profile.size()-1):
		for i: int in range(radial):
			var a: float=TAU*i/radial+turn
			var b: float=TAU*(i+1)/radial+turn
			var lo: Vector2=profile[row]
			var hi: Vector2=profile[row+1]
			tool.set_color(colors[row])
			var points: Array[Vector3] = [Vector3(cos(a)*lo.x,lo.y,sin(a)*lo.x),Vector3(cos(b)*lo.x,lo.y,sin(b)*lo.x),Vector3(cos(b)*hi.x,hi.y,sin(b)*hi.x),Vector3(cos(a)*hi.x,hi.y,sin(a)*hi.x)]
			if reverse: points.reverse()
			kit._quad(tool,center+points[0]*scale,center+points[1]*scale,center+points[2]*scale,center+points[3]*scale)

static func _roof(tool: SurfaceTool, kit: Node, center: Vector3, scale: float, turn: float, width: float, depth: float, color: Color) -> void:
	var count: int=ceili(width/0.4)
	for side: float in [-1.0,1.0]:
		for i: int in range(count):
			var x0: float=lerpf(-width*0.5-0.15,width*0.5+0.15,float(i)/count)
			var x1: float=lerpf(-width*0.5-0.15,width*0.5+0.15,float(i+1)/count)
			var points: Array[Vector3]=[Vector3(x0,3.02,side*(depth*0.5+0.15)),Vector3(x1,3.02,side*(depth*0.5+0.15)),Vector3(x1,4.0,0),Vector3(x0,4.0,0)]
			if side<0: points.reverse()
			for j: int in range(4): points[j]=center+(points[j]*scale).rotated(Vector3.UP,turn)
			tool.set_color(color.lightened((i%3)*0.025).darkened(0.08 if side<0 else 0))
			kit._quad(tool,points[0],points[1],points[2],points[3])

static func _leaf_face(tool: SurfaceTool, kit: Node, center: Vector3, scale: float, turn: float, points: Array, color: Color) -> void:
	# Godot's clockwise front faces must point outwards for the ink hull.
	points.reverse()
	_face(tool,kit,center,scale,turn,points,color)
