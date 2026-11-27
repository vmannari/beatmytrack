extends RefCounted
## Construct the visible deck and rail meshes from the prepared elevation.
const ROAD_HEIGHT = preload("res://track/road_surface_height.gd")

static func build(parent: Node3D, bridge: BridgePresentation) -> void:
	var track: NativeTrack = bridge.track
	var roles: PackedInt32Array = bridge.roles
	var road_surface: RefCounted = bridge.road_surface
	var theme: String = str(track.metadata.get("theme","pine"))
	var bridge_phases: Array[Dictionary] = []
	var pieces: Array = track.metadata.get("creator_document",{}).get("pieces",[]) if not track.creator_bridges.is_empty() else []
	var topology: Dictionary = RoadPieces.topology_for(track,pieces) if not pieces.is_empty() else {}
	if theme == "desert" and not pieces.is_empty():
		var phases: Dictionary = preload("res://track/desert_road_union.gd").phases(pieces,topology)
		for i: int in range(pieces.size()):
			if pieces[i].kind == "bridge": bridge_phases.append(phases.get(i,{}))
	elif theme == "winter":
		for i: int in range(pieces.size()):
			if pieces[i].kind == "bridge":
				bridge_phases.append({"winter_approaches":preload("res://track/winter_bridge_uv.gd").approaches(pieces,i,topology)})
	var mouths: Array[Dictionary] = preload("res://track/bridge_mouths.gd").for_bridges(pieces,topology)
	CreatorBridgeVisual.build(parent,track.creator_bridges,theme,bridge_phases,ROAD_HEIGHT.is_asphalt(track),CreatorPreviewMasks.bridge_materials(track),track.half_extent,mouths)
	# Empty native decks are common in the editor. The packed-array scan is
	# bounded native work; avoid visiting every empty grid cell twice below.
	if not roles.has(0) and not roles.has(4): return
	var palette: Array[Color] = TrackTheme.palette(str(track.metadata.get("theme", "pine")))
	var fascia := SurfaceTool.new()
	fascia.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fascia_count: int = 0
	for kind: int in [0,4]:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		if kind == 0 and road_surface.lift > 0.0:
			surface.set_normal(Vector3.UP); surface.set_uv2(Vector2.RIGHT)
		var lip := SurfaceTool.new()
		lip.begin(Mesh.PRIMITIVE_TRIANGLES)
		var lip_count: int = 0
		var count: int = 0
		for y: int in range(track.grid_height):
			for x: int in range(track.grid_width):
				if roles[y * track.grid_width + x] != kind:
					continue
				var vertices: Array[Vector3] = []
				for corner: Vector2 in [Vector2(x,y),Vector2(x+1,y),Vector2(x+1,y+1),Vector2(x,y+1)]:
					var p: Vector2 = bridge.point(corner)
					vertices.append(VisualGeometry.world(p) + Vector3.UP * (bridge.profile_height(p) + (0.85 if kind == 4 else ROAD_HEIGHT.ROAD+road_surface.lift)))
				surface.set_color(CreatorBridgeVisual.RAIL_TOP if kind == 4 else Color.WHITE)
				for i: int in [0,1,2,0,2,3]:
					var p := Vector2(vertices[i].x,-vertices[i].z)
					surface.set_uv(Vector2(p.dot(track.bridge_axis),p.dot(track.bridge_axis.orthogonal())))
					surface.add_vertex(vertices[i])
				# Close exposed deck edges with a shaded, substantial fascia.
				for i: int in range(4):
					var neighbor: Vector2i = Vector2i(x,y) + [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT][i]
					if bridge.inside(neighbor) and roles[neighbor.y * track.grid_width + neighbor.x] >= 0: continue
					var drop: float = 0.85 if kind == 4 else ROAD_HEIGHT.ROAD+road_surface.lift
					var a: Vector3 = vertices[i] - Vector3.UP * drop
					var b: Vector3 = vertices[(i+1)%4] - Vector3.UP * drop
					if kind == 0 and road_surface.lift > 0.0:
						var delta: Vector3 = vertices[(i+1)%4]-vertices[i]
						var outward := Vector3(delta.z,0.0,-delta.x).normalized()
						var p := Vector2(vertices[i].x,-vertices[i].z)
						var q := Vector2(vertices[(i+1)%4].x,-vertices[(i+1)%4].z)
						preload("res://track/asphalt_edge_profile.gd").append(lip,vertices[i],vertices[(i+1)%4],outward,outward,a.y,b.y,
							Vector2(p.dot(track.bridge_axis),p.dot(track.bridge_axis.orthogonal())),Vector2(q.dot(track.bridge_axis),q.dot(track.bridge_axis.orthogonal())))
						lip_count += 1
					CreatorBridgeVisual.quad(fascia,a,b,b-Vector3.UP*0.34,a-Vector3.UP*0.34,Color("817e70"))
					CreatorBridgeVisual.quad(fascia,a-Vector3.UP*0.34,b-Vector3.UP*0.34,b-Vector3.UP*0.42,a-Vector3.UP*0.42,Color("403f38"))
					fascia_count += 1
				if kind == 4:
					for i: int in range(4):
						var neighbor: Vector2i = Vector2i(x,y) + [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT][i]
						if bridge.inside(neighbor) and roles[neighbor.y * track.grid_width + neighbor.x] == kind:
							continue
						var a: Vector3 = vertices[i]
						var b: Vector3 = vertices[(i+1)%4]
						# Plain raised parapet: one quiet side face, no stacked bands
						# or contrasting concrete posts on the raster rail cells.
						CreatorBridgeVisual.quad(surface,a,b,b-Vector3.UP*0.85,a-Vector3.UP*0.85,CreatorBridgeVisual.RAIL_SIDE)
				count += 1
		if count:
			surface.generate_normals()
			if lip_count > 0: preload("res://track/asphalt_edge_profile.gd").append_arrays(surface,lip.commit_to_arrays())
			var mesh := MeshInstance3D.new()
			mesh.add_to_group("race_bridge_rendering")
			mesh.mesh = surface.commit()
			if kind == 0:
				var asphalt := ShaderMaterial.new()
				asphalt.shader = preload("res://track/storm_bridge_road.gdshader") if theme in ["storm","winter"] else preload("res://track/bridge_road.gdshader")
				if theme == "desert": asphalt.shader = preload("res://track/desert_bridge_road.gdshader")
				asphalt.set_shader_parameter("surface_factors", preload("res://assets/textures/surface_factors_v1.png"))
				asphalt.set_shader_parameter("road_color", palette[0])
				asphalt.set_shader_parameter("industrial_asphalt",theme == "night_city")
				if theme == "night_city": asphalt.set_shader_parameter("night_asphalt_wear",preload("res://track/track_visual_assets.gd").NIGHT_ASPHALT_WEAR)
				asphalt.set_shader_parameter("icy_road",track.metadata.get("theme","pine") == "winter")
				asphalt.set_shader_parameter("ice_albedo", preload("res://track/track_visual_assets.gd").WINTER_ICE)
				asphalt.set_shader_parameter("ice_finish", preload("res://track/track_visual_assets.gd").WINTER_ICE_FINISH)
				if track.metadata.get("theme","pine") == "winter": asphalt.set_shader_parameter("snow_albedo",preload("res://track/track_visual_assets.gd").WINTER_SNOW)
				asphalt.set_shader_parameter("wet_road",track.metadata.get("theme","pine") == "storm")
				asphalt.set_shader_parameter("packed_sand",track.metadata.get("theme","pine") == "desert")
				asphalt.set_shader_parameter("raised_road_edge",road_surface.lift > 0.0)
				asphalt.set_shader_parameter("desert_road_albedo",preload("res://track/track_visual_assets.gd").DESERT_ROAD_ALBEDO)
				asphalt.set_shader_parameter("desert_road_reference",preload("res://track/track_visual_assets.gd").desert_road_reference)
				if theme in ["desert","night_city"] or road_surface.lift > 0.0: SurfaceShaderVariants.specialize(asphalt)
				elif RenderingServer.get_current_rendering_method() == "gl_compatibility": SurfaceShaderVariants.specialize(asphalt,true,false)
				mesh.material_override = asphalt
			else:
				mesh.material_override = _structure_material()
			mesh.layers = 1 if kind == 0 else 2
			parent.add_child(mesh)
	if fascia_count > 0:
		fascia.generate_normals()
		var edge := MeshInstance3D.new()
		edge.add_to_group("race_bridge_rendering")
		edge.name = "NativeBridgeFascia"
		edge.mesh = fascia.commit()
		edge.material_override = _structure_material()
		edge.layers = 2 # Separately culled from headlights while the car is below.
		parent.add_child(edge)


static func _structure_material() -> StandardMaterial3D:
	var material := VisualGeometry.material(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material
