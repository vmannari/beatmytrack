extends SceneTree
## Bridge structure choices are portable between biomes and belong to individual spans.

var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)

func run() -> void:
	var bridge: Dictionary = RoadPieces.create("bridge",Vector2(-30,0),0,14)
	bridge.length = 60.0
	check(not bridge.has("bridge_style") and RoadPieces.validate(bridge).is_empty(),"legacy representation is valid")
	for value: Variant in [3,"missing",null]:
		var invalid: Dictionary = bridge.duplicate()
		invalid.bridge_style = value
		check(not RoadPieces.validate(invalid).is_empty(),"reject invalid style "+str(value))
	var straight: Dictionary = RoadPieces.create("straight",Vector2.ZERO)
	straight.bridge_style = "pine"
	check(not RoadPieces.validate(straight).is_empty(),"styles only belong to bridges")
	for theme: String in TrackTheme.IDS:
		var reference := Node3D.new()
		CreatorBridgeVisual.build(reference,[bridge],theme)
		var surface: PackedByteArray = mesh_bytes(reference,"BridgeAsphalt")
		var base_name: String = structure_name(theme)
		var original: PackedByteArray = mesh_bytes(reference,base_name)
		var shapes: Dictionary = {}
		for style: String in RoadPieces.CATALOG.BRIDGE_STYLES:
			var piece: Dictionary = bridge.duplicate()
			piece.bridge_style = style
			var restored: Dictionary = JSON.parse_string(JSON.stringify(piece))
			check(RoadPieces.validate(restored).is_empty() and restored.bridge_style == style,"round trip "+style)
			var result := Node3D.new()
			CreatorBridgeVisual.build(result,[restored],theme)
			check(mesh_bytes(result,"BridgeAsphalt") == surface,theme+" road surface "+style)
			if style == theme:
				check(result.get_child_count() == reference.get_child_count() and mesh_bytes(result,base_name) == original,theme+" implicit and explicit biome style match")
			var mesh: Mesh = result.get_node(structure_name(style)).mesh
			var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var top := PackedVector3Array()
			for vertex: Vector3 in vertices:
				if vertex.y > CreatorBridges.HEIGHT+1.05: top.append(vertex)
			check(top.is_empty() == (style == "basic"),theme+" raised structure "+style)
			var envelope: bool = true
			for vertex: Vector3 in top:
				var local: Vector2 = CreatorBridges.local_point(bridge,Vector2(vertex.x,-vertex.z))
				envelope = envelope and absf(local.y) >= 6.999 and absf(local.y) <= 7.751
			check(envelope,theme+" raised members stay outside the lane "+style)
			if style == theme: check(clear_soffit(vertices),style+" underside clears a tall car at the open ramp")
			var fingerprint: PackedByteArray = top.to_byte_array()
			check(not shapes.has(fingerprint),theme+" distinct silhouette "+style)
			shapes[fingerprint] = true
			result.free()
		reference.free()
	for style: String in TrackTheme.IDS:
		var crossing: Dictionary = RoadPieces.create("bridge",-Vector2.RIGHT.rotated(deg_to_rad(68.0))*30.0,68.0,14)
		crossing.length = 60.0
		crossing.bridge_style = "basic"
		var selected: Dictionary = bridge.duplicate()
		selected.bridge_style = style
		var mixed := Node3D.new()
		CreatorBridgeVisual.build(mixed,[selected,crossing],"winter")
		var mesh: Mesh = mixed.get_node(structure_name(style)).mesh
		var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var count: int = 0
		var clear: bool = true
		for vertex: Vector3 in vertices:
			if vertex.y <= CreatorBridges.HEIGHT+1.05: continue
			count += 1
			var point := Vector2(vertex.x,-vertex.z)
			var local: Vector2 = CreatorBridges.local_point(selected,point)
			clear = clear and absf(local.y) >= 6.999 and absf(local.y) <= 7.751 and absf(CreatorBridges.local_point(crossing,point).y) >= 6.999
		check(count > 0 and clear,style+" occupies its own exterior at an oblique junction")
		mixed.free()
		selected.length = 24.0
		selected.width = 5.0
		var short := Node3D.new()
		CreatorBridgeVisual.build(short,[selected],style)
		var short_mesh: Mesh = short.get_node(structure_name(style)).mesh
		check(short_mesh.get_aabb().end.y > CreatorBridges.HEIGHT+1.05,style+" retains its profile on a minimum-length span")
		short.free()
	print("BRIDGE_STYLES ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)

func mesh_bytes(parent: Node3D, node_name: String) -> PackedByteArray:
	return var_to_bytes(parent.get_node(node_name).mesh.surface_get_arrays(0))

func structure_name(style: String) -> String:
	return "DesertBridgeSandstone" if style == "desert" else "BridgeSteelAndFascia"

func clear_soffit(vertices: PackedVector3Array) -> bool:
	# 4.75 m from either end is immediately inside the canonical opening.
	for x: float in [-25.25,25.25]:
		for lateral: float in [-3.7,0.17,3.3]:
			var ground := Vector3(x,0.0,lateral)
			var roof := Vector3(x,1.76,lateral)
			for i: int in range(0,vertices.size(),3):
				if Geometry3D.segment_intersects_triangle(ground,roof,vertices[i],vertices[i+1],vertices[i+2]) != null:
					return false
	return true
