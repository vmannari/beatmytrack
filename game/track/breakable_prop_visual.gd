class_name BreakablePropVisual
extends RefCounted
## Prepared damage meshes and debris batches; never changes canonical state.
const State = preload("res://track/breakable_prop_state.gd")
const PROGRESSIVE: Array[String] = State.PROGRESSIVE
const DEBRIS_NAMES: Array[String] = State.DEBRIS_NAMES
static var debris_meshes: Dictionary = {}
static var damage_meshes: Dictionary = {}
static var straw_material: StandardMaterial3D
static var shared_material: StandardMaterial3D

static func build(node: Node3D, kit: Node, kind: String, scale: float) -> void:
	node.set_meta("breakable_kind",kind)
	node.set_meta("authored_yaw",node.rotation.y)
	for phase: int in range(3 if kind in PROGRESSIVE else 1):
		var key: String = CreatorPropVisual.VERSION+"/"+kind+"/"+str(phase)
		if not damage_meshes.has(key):
			var tool := SurfaceTool.new(); tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			if phase == 0: CreatorPropVisual.append(tool,kit,kind,Vector3.ZERO,1,0)
			elif kind == "hay_bale": PropEquipment.hay(tool,phase)
			else: _damaged_crate(tool,phase)
			if kind not in PropWinterCraft.BREAKABLE: tool.generate_normals()
			tool.index()
			if damage_meshes.size() >= 12: damage_meshes.erase(damage_meshes.keys()[0])
			damage_meshes[key] = PropGeometry.commit(tool)
		var mesh := MeshInstance3D.new()
		mesh.name = "DamagePhase"+str(phase); mesh.mesh = damage_meshes[key]
		mesh.material_override = PropWinterCraft.material(kind=="ice_lantern") if kind in PropWinterCraft.BREAKABLE else material()
		if kind == "hay_bale": mesh.material_override = _straw()
		mesh.scale = Vector3.ONE*scale
		mesh.visible = phase == 0
		node.add_child(mesh)

static func material() -> StandardMaterial3D:
	if shared_material == null:
		shared_material = VisualGeometry.material(Color.WHITE)
		shared_material.vertex_color_use_as_albedo = true; shared_material.vertex_color_is_srgb = true
		shared_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return shared_material

static func _straw() -> StandardMaterial3D:
	if straw_material == null:
		straw_material = material().duplicate()
		straw_material.albedo_texture = preload("res://assets/textures/pressed_straw.png")
		straw_material.uv1_triplanar = true
		straw_material.uv1_scale = Vector3.ONE * 1.45
	return straw_material

static func present(node: Node3D, row: Array, integrity: float) -> void:
	State.present(node,row,integrity)

static func _damaged_crate(tool: SurfaceTool, phase: int) -> void:
	var wood := PropEquipment.WOOD
	# Open interior, missing/split boards and broken diagonal braces.
	for i: int in range(5): PropGeometry.box(tool,Vector3(-0.43+i*0.215,0.055,0),Vector3(0.195,0.07,1.06),wood.darkened(0.16),0.008)
	for side: float in [-1.0,1.0]:
		for i: int in range(5):
			if i == 1 or (phase == 2 and i == 3): continue
			var height: float = 0.92 if i%2 == 0 else 0.56
			PropGeometry.box(tool,Vector3(-0.43+i*0.215,height*0.5+0.06,side*0.525),Vector3(0.196,height,0.04),wood.lightened((i%3)*0.03),0.008)
			PropGeometry.box(tool,Vector3(side*0.525,height*0.5+0.06,-0.43+i*0.215),Vector3(0.04,height,0.196),wood,0.008)
		PropGeometry.box(tool,Vector3(0,0.14,side*0.56),Vector3(1.10,0.13,0.07),wood.lightened(0.10),0.012)
		PropGeometry.beam(tool,Vector3(-0.42,0.27,side*0.56),Vector3(-0.05,0.47,side*0.56),0.12,0.06,wood.lightened(0.08))
		PropGeometry.beam(tool,Vector3(0.18,0.62,side*0.56),Vector3(0.41,0.81,side*0.56),0.12,0.06,wood.lightened(0.08))
	for i: int in [0,2,4]:
		if phase == 2 and i == 2: continue
		PropGeometry.box(tool,Vector3(-0.43+i*0.215,0.93-i*0.025,0.17),Vector3(0.196,0.055,0.71),wood.lightened(0.05),0.009)

static func ensure_debris(parent: Node3D, winter: bool = false, foam: bool = false) -> void:
	var kinds: Array[int] = [BreakableProps.HAY,BreakableProps.WOOD]
	if foam: kinds.assign([BreakableProps.FOAM])
	elif winter: kinds.append_array([BreakableProps.SNOW,BreakableProps.ICE,BreakableProps.POWDER])
	for kind: int in kinds:
		var name: String = DEBRIS_NAMES[kind]
		if parent.has_node(name): continue
		var node := MultiMeshInstance3D.new(); node.name = name
		node.multimesh = MultiMesh.new(); node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		node.multimesh.use_custom_data = kind==BreakableProps.POWDER
		node.multimesh.mesh = _debris_mesh(kind)
		if kind==BreakableProps.POWDER:
			var powder:=ShaderMaterial.new(); powder.shader=preload("res://track/winter_break_powder.gdshader")
			node.material_override=powder
		else: node.material_override = PropWinterCraft.material(kind==BreakableProps.ICE) if kind in [BreakableProps.SNOW,BreakableProps.ICE] else material()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)

static func _debris_mesh(kind: int) -> ArrayMesh:
	if debris_meshes.has(kind): return debris_meshes[kind]
	var tool := SurfaceTool.new(); tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	if kind==BreakableProps.POWDER:
		var quad:=QuadMesh.new(); quad.size=Vector2.ONE
		tool.create_from(quad,0)
	elif kind==BreakableProps.SNOW:
		PropWinterCraft.ball(tool,Vector3(0,0.25,0),Vector3(0.53,0.36,0.47),PropWinterCraft.SNOW,12,6)
	elif kind==BreakableProps.ICE:
		var points: Array[Vector3]=[Vector3(-0.55,0.02,-0.35),Vector3(0.55,0.02,-0.20),Vector3(0.22,0.05,0.41),Vector3(-0.21,0.03,0.30),Vector3(-0.13,0.79,-0.02)]
		for i: int in range(4): PropGeometry.face(tool,[points[i],points[(i+1)%4],points[4]],PropWinterCraft.ICE,Vector3(points[i].x,0.2,points[i].z))
		PropGeometry.face(tool,[points[3],points[2],points[1],points[0]],PropWinterCraft.ICE,Vector3.DOWN)
	elif kind == BreakableProps.WOOD:
		PropGeometry.box(tool,Vector3(0,0.03,0),Vector3(1,0.06,1),PropEquipment.WOOD,0.012)
		for side: float in [-1.0,1.0]:
			PropGeometry.face(tool,[Vector3(side*0.50,0.004,-0.46),Vector3(side*0.56,0.031,0.15),Vector3(side*0.50,0.058,0.46)],PropEquipment.WOOD.lightened(0.18))
	elif kind == BreakableProps.FOAM:
		var top: Array[Vector3] = [Vector3(-0.48,0.24,-0.29),Vector3(-0.39,0.52,0.38),Vector3(0.10,0.49,0.46),Vector3(0.49,0.47,0.14),Vector3(0.31,0.26,-0.38)]
		var split := Vector3(-0.09,0.34,0.02)
		var foot: Array[Vector3] = []
		for point: Vector3 in top: foot.append(Vector3(point.x*0.82,0.02,point.z*0.82))
		for index: int in range(top.size()):
			var next: int = (index+1)%top.size()
			var outward := Vector3(top[index].x+top[next].x,0.0,top[index].z+top[next].z)
			PropGeometry.face(tool,[foot[index],foot[next],top[next],top[index]],PropEquipment.FOAM_CORAL,outward)
			PropGeometry.face(tool,[top[index],top[next],split],PropEquipment.FOAM_CORE.darkened(0.06*(index%3)),Vector3.UP)
		PropGeometry.face(tool,foot,PropEquipment.FOAM_CORAL.darkened(0.22),Vector3.DOWN)
	else:
		for i: int in range(40):
			var a: float = i*2.4
			var p := Vector3(cos(a)*0.35,0.01,sin(a)*0.35)
			var reach := Vector3(cos(a+0.8)*0.32,0.012+(i%3)*0.012,sin(a+0.8)*0.32)
			var side := Vector3(-sin(a)*0.026,0,cos(a)*0.026)
			PropGeometry.face(tool,[p-side,p+reach,p+side],Color("a68c55").lightened((i%3)*0.055))
	tool.generate_normals(); tool.index(); debris_meshes[kind] = tool.commit()
	return debris_meshes[kind]

static func update_debris(parent: Node3D, state: VehicleState) -> void:
	State.update_debris(parent,state)
