extends RefCounted
## Apply run-owned damage and fragment transforms to existing meshes.
const PROGRESSIVE: Array[String] = ["hay_bale","crate"]
const DEBRIS_NAMES: Array[String] = ["LooseHayFragments","WoodFragments","SnowChunks","IceShards","SnowPowder","FoamPieces"]

static func present(node: Node3D, row: Array, integrity: float) -> void:
	var kind: String = node.get_meta("breakable_kind")
	node.visible = integrity > 0
	node.scale = Vector3.ONE*BreakableProps.size_fraction(kind,integrity)
	node.rotation.y = float(node.get_meta("authored_yaw"))+float(row[4])
	node.rotation.z = clampf(float(row[2])*0.012,-0.12,0.12)
	node.rotation.x = clampf(float(row[3])*0.012,-0.12,0.12)
	var phase: int = 0 if kind not in PROGRESSIVE or integrity > 0.96 else 1 if integrity > 0.38 else 2
	for child: MeshInstance3D in node.get_children(): child.visible = child.name == "DamagePhase"+str(phase)

static func update_debris(parent: Node3D, state: VehicleState) -> void:
	if not parent.has_node(DEBRIS_NAMES[BreakableProps.WOOD]) and not parent.has_node(DEBRIS_NAMES[BreakableProps.FOAM]): return
	var groups: Dictionary={}
	for row: Array in state.prop_fragments:
		var kind: int=int(row[0])
		if not groups.has(kind): groups[kind]=[]
		groups[kind].append(row)
	for kind: int in range(DEBRIS_NAMES.size()):
		var node: MultiMeshInstance3D = parent.get_node_or_null(DEBRIS_NAMES[kind])
		if node == null: continue
		var pieces: Array = groups.get(kind,[])
		if node.multimesh.instance_count != pieces.size(): node.multimesh.instance_count = pieces.size()
		var cache: Dictionary = node.get_meta("debris_draw_state",{})
		if cache.get("resource") != node.multimesh.get_instance_id() or cache.get("count") != pieces.size():
			cache = {"resource":node.multimesh.get_instance_id(),"count":pieces.size(),"poses":{}}
			node.set_meta("debris_draw_state",cache)
		for i: int in range(pieces.size()):
			var row: Array = pieces[i]
			var size := Vector3(float(row[8]),1,float(row[9]))
			var height: float=0.023
			if kind == BreakableProps.FOAM and "ground_support" in parent and parent.ground_support != null:
				height += parent.ground_support.ground(Vector2(row[2],row[3]))
			if "world_built" in parent and parent.desert_relief != null: height += parent.desert_relief.height(Vector2(row[2],row[3]))
			var basis:=Basis(Vector3.UP,float(row[6]))
			if kind>=BreakableProps.SNOW:
				var age: float=maxf(0.0,float(row[10])-float(row[11]))
				var life: float=clampf(float(row[11])/float(row[10]),0.0,1.0)
				if kind==BreakableProps.POWDER:
					size=Vector3.ONE*float(row[8])*(2.5+age*4.5)
					height=0.16+age*0.70
					node.multimesh.set_instance_custom_data(i,Color(1,1,1,life))
				else:
					var fade: float=smoothstep(0.0,0.65,float(row[11]))
					size=Vector3(float(row[8]),float(row[8]),float(row[9]))*fade
					height+=maxf(0.0,(2.0+(i%3)*0.45)*age-4.9*age*age)
					basis=basis*Basis(Vector3.RIGHT,age*(i%2*2-1)*3.0*maxf(0.0,1.0-age*1.4))
			var pose := Transform3D(basis.scaled(size),Vector3(row[2],height,-float(row[3])))
			if cache.poses.get(i) == pose: continue
			cache.poses[i] = pose
			node.multimesh.set_instance_transform(i,pose)
