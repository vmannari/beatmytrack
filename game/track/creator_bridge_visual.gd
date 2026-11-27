class_name CreatorBridgeVisual
extends RefCounted
## Original ramp/deck/rail meshes; footprint matches the native upper layer.

const STEEL_BRIDGE = preload("res://track/steel_bridge_visual.gd")
const BIOME_BRIDGE = preload("res://track/biome_bridge_visual.gd")
const RAIL_TOP: Color = STEEL_BRIDGE.RAIL_TOP
const RAIL_SIDE: Color = STEEL_BRIDGE.RAIL_SIDE
const ASPHALT_EDGE = preload("res://track/asphalt_edge_profile.gd")
const ROAD_HEIGHT = preload("res://track/road_surface_height.gd")
const MOUTHS = preload("res://track/bridge_mouths.gd")

static func build(parent: Node3D, bridges: Array, theme: String = "pine", road_phases: Array[Dictionary] = [], raise_asphalt: bool = true, material_blend: Image = null, map_extent: Vector2 = Vector2.ZERO, bridge_mouths: Array[Dictionary] = []) -> void:
	if bridges.is_empty(): return
	ContactShading.build_bridges(parent,bridges)
	var tool := _structure_batch()
	var stone: SurfaceTool
	var deck := SurfaceTool.new()
	deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var road_lift: float = ROAD_HEIGHT.RISE if raise_asphalt and theme not in ["desert","winter"] else 0.0
	var lip := SurfaceTool.new()
	if road_lift > 0.0: lip.begin(Mesh.PRIMITIVE_TRIANGLES)
	deck.set_normal(Vector3.UP)
	deck.set_uv2(Vector2.RIGHT)
	for span_index: int in range(bridges.size()):
		var span: Dictionary = bridges[span_index]
		var mouths: Dictionary = bridge_mouths[span_index] if span_index < bridge_mouths.size() else {}
		var loose: bool = theme in ["pine","storm"] and span.get("surface","") == "gravel"
		if theme in ["pine","storm"]: deck.set_uv2(Vector2(1.0,1.0 if loose else 0.0))
		var rails: Dictionary = {}
		for side: float in [-1.0,1.0]: rails[side] = CreatorBridges.rail_runs(span,bridges,0,float(span.length),side)
		var count: int = ceili(float(span.length)/(0.4 if theme == "desert" else 0.5))
		var half: float = float(span.width)*0.5
		var phase: Dictionary = {}
		if theme in ["desert","winter"] and span_index < road_phases.size(): phase = road_phases[span_index]
		elif theme == "winter": phase = {"winter_approaches":{}}
		for i: int in range(count):
			var a: float = float(span.length)*i/count
			var b: float = float(span.length)*(i+1)/count
			var radius: float = ASPHALT_EDGE.RADIUS if road_lift > 0.0 else 0.0
			strip(deck,span,a,b,-half+radius,half-radius,0.025,Color.WHITE if theme == "desert" else Color("343638"),phase,road_lift,mouths)
			if road_lift > 0.0:
				var up_a: Vector3 = _deck_up(span,a)
				var up_b: Vector3 = _deck_up(span,b)
				for side: float in [-1.0,1.0]:
					var offset_a: float = ROAD_HEIGHT.bridge_offset(a,float(span.length),0.025,road_lift)
					var offset_b: float = ROAD_HEIGHT.bridge_offset(b,float(span.length),0.025,road_lift)
					var outward: Vector3 = VisualGeometry.world(Vector2(0.0,side).rotated(deg_to_rad(float(span.heading))))
					ASPHALT_EDGE.append(lip,vertex(span,a,side*(half-radius),offset_a,mouths),vertex(span,b,side*(half-radius),offset_b,mouths),
						outward,outward,0.0,0.0,Vector2(a,side*(half-radius)),Vector2(b,side*(half-radius)),Vector2(1.0,1.0 if loose else 0.0),false,Vector2(0.0,side),up_a,up_b)
			if not loose and theme not in ["desert","winter"]:
				for side: float in [-1.0,1.0]:
					for run: Vector2 in CreatorBridges.clip_runs(rails[side],a,b):
						_marking(tool,span,run.x,run.y,side,road_lift,material_blend,map_extent,mouths)
		var style: String = RoadPieces.CATALOG.bridge_style(span,theme)
		match style:
			"basic": STEEL_BRIDGE.append(tool,span,rails,count,mouths)
			"desert":
				if stone == null: stone = _structure_batch()
				BIOME_BRIDGE.append(stone,span,rails,style,count,mouths)
			_: BIOME_BRIDGE.append(tool,span,rails,style,count,mouths)
		# Small approach markings explain which ends can be driven onto.
		if not loose and theme not in ["desert","winter"]:
			for u: float in [2.0,float(span.length)-2.0]:
				for side: float in [-1.0,1.0]:
					var p: Vector2 = point(span,u,side*1.5,mouths)
					var paint: float = _paint_strength(p,material_blend,map_extent)
					if paint > 0.001: strip(tool,span,u,u+0.18,side*(1.5-paint*0.5),side*(1.5+paint*0.5),0.04,Color("d5d6bb"),{},road_lift,mouths)
	_attach_structure(parent,tool,false)
	if stone != null: _attach_structure(parent,stone,true)
	# Append the separately shaded lip without averaging its normals into the lane.
	if road_lift > 0.0:
		ASPHALT_EDGE.append_arrays(deck,lip.commit_to_arrays())
	var road := MeshInstance3D.new()
	road.add_to_group("race_bridge_rendering")
	road.name = "BridgeAsphalt"
	road.mesh = deck.commit()
	var asphalt := ShaderMaterial.new()
	asphalt.shader = preload("res://track/storm_bridge_road.gdshader") if theme in ["storm","winter"] else preload("res://track/bridge_road.gdshader")
	if theme == "desert": asphalt.shader = preload("res://track/desert_bridge_road.gdshader")
	asphalt.set_shader_parameter("surface_factors", preload("res://assets/textures/surface_factors_v1.png"))
	asphalt.set_shader_parameter("road_color",TrackTheme.palette(theme)[0])
	asphalt.set_shader_parameter("sand_color",TrackTheme.palette(theme)[2].darkened(0.20))
	asphalt.set_shader_parameter("piece_materials",theme in ["pine","storm"] and bridges.any(func(span: Dictionary) -> bool: return span.has("surface")))
	asphalt.set_shader_parameter("gravel_road_base",TrackTheme.DESERT[0])
	asphalt.set_shader_parameter("bridge_material_blend",material_blend != null)
	if material_blend != null:
		asphalt.set_shader_parameter("bridge_blend_mask",ImageTexture.create_from_image(material_blend))
		asphalt.set_shader_parameter("bridge_map_extent",map_extent)
	asphalt.set_shader_parameter("industrial_asphalt",theme == "night_city")
	if theme == "night_city": asphalt.set_shader_parameter("night_asphalt_wear",preload("res://track/track_visual_assets.gd").NIGHT_ASPHALT_WEAR)
	asphalt.set_shader_parameter("icy_road",theme == "winter")
	asphalt.set_shader_parameter("ice_albedo", preload("res://track/track_visual_assets.gd").WINTER_ICE)
	asphalt.set_shader_parameter("ice_finish", preload("res://track/track_visual_assets.gd").WINTER_ICE_FINISH)
	if theme == "winter":
		asphalt.set_shader_parameter("snow_albedo",preload("res://track/track_visual_assets.gd").WINTER_SNOW)
		asphalt.set_shader_parameter("winter_bridge_width_data",true)
	asphalt.set_shader_parameter("wet_road",theme == "storm")
	asphalt.set_shader_parameter("packed_sand",theme == "desert")
	asphalt.set_shader_parameter("raised_road_edge",road_lift > 0.0)
	asphalt.set_shader_parameter("desert_road_albedo",preload("res://track/track_visual_assets.gd").DESERT_ROAD_ALBEDO)
	asphalt.set_shader_parameter("desert_road_reference",preload("res://track/track_visual_assets.gd").desert_road_reference)
	if theme == "desert":
		asphalt.set_shader_parameter("desert_apron",preload("res://track/track_visual_assets.gd").DESERT_APRON)
		asphalt.set_shader_parameter("desert_bridge_width_data",true)
		asphalt.set_shader_parameter("sand_color",TrackTheme.DESERT_SHOULDER)
		SurfaceShaderVariants.specialize(asphalt)
	elif theme == "night_city" or road_lift > 0.0: SurfaceShaderVariants.specialize(asphalt)
	elif RenderingServer.get_current_rendering_method() == "gl_compatibility": SurfaceShaderVariants.specialize(asphalt,true,false)
	road.material_override = asphalt
	road.layers = 1 # The Night material handles light from below the raised deck.
	parent.add_child(road)

static func _structure_batch() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_uv(Vector2.ZERO)
	return tool

static func _attach_structure(parent: Node3D, tool: SurfaceTool, sandstone: bool) -> void:
	tool.generate_normals()
	var data: Array = tool.commit_to_arrays()
	if data[Mesh.ARRAY_VERTEX] == null: return
	var geometry := ArrayMesh.new()
	geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	var mesh := MeshInstance3D.new()
	mesh.name = "DesertBridgeSandstone" if sandstone else "BridgeSteelAndFascia"
	mesh.add_to_group("race_bridge_rendering")
	mesh.mesh = geometry
	mesh.layers = 2
	if sandstone:
		var stone := ShaderMaterial.new()
		stone.shader = preload("res://track/desert_bridge.gdshader")
		mesh.material_override = stone
	else:
		var material := ShaderMaterial.new()
		material.shader = preload("res://track/bridge_structure.gdshader")
		mesh.material_override = material
	parent.add_child(mesh)

static func _marking(tool: SurfaceTool, span: Dictionary, a: float, b: float, side: float, road_lift: float, blend: Image, extent: Vector2, mouths: Dictionary) -> void:
	var center: float = (float(span.width)*0.5-0.285)*side
	if blend == null:
		strip(tool,span,a,b,center-0.085,center+0.085,0.033,Color("d9d8cc"),{},road_lift,mouths)
		return
	var widths: Array[float] = []
	for along: float in [a,b]:
		widths.append(0.085*_paint_strength(point(span,along,center,mouths),blend,extent))
	if maxf(widths[0],widths[1]) < 0.001: return
	var height_a: float = road_lift+lerpf(0.018,0.033,smoothstep(0.0,1.0,minf(a,float(span.length)-a))) if road_lift > 0.0 else 0.033
	var height_b: float = road_lift+lerpf(0.018,0.033,smoothstep(0.0,1.0,minf(b,float(span.length)-b))) if road_lift > 0.0 else 0.033
	quad(tool,vertex(span,a,center-widths[0],height_a,mouths),vertex(span,b,center-widths[1],height_b,mouths),vertex(span,b,center+widths[1],height_b,mouths),vertex(span,a,center+widths[0],height_a,mouths),Color("d9d8cc"))

static func _paint_strength(p: Vector2, blend: Image, extent: Vector2) -> float:
	if blend == null: return 1.0
	var x: int = clampi(floori((p.x+extent.x)/(extent.x*2.0)*blend.get_width()),0,blend.get_width()-1)
	var y: int = clampi(floori((extent.y-p.y)/(extent.y*2.0)*blend.get_height()),0,blend.get_height()-1)
	return 1.0-smoothstep(0.0,0.5,blend.get_pixel(x,y).b)

static func point(span: Dictionary, along: float, across: float, mouths: Dictionary = {}) -> Vector2:
	along += MOUTHS.shift(mouths,along,across,float(span.length),float(span.width)*0.5)
	return Vector2(span.position[0],span.position[1])+Vector2(along,across).rotated(deg_to_rad(float(span.heading)))

static func vertex(span: Dictionary, along: float, across: float, offset: float, mouths: Dictionary = {}) -> Vector3:
	var p: Vector2 = Vector2(span.position[0],span.position[1])+Vector2(along,across).rotated(deg_to_rad(float(span.heading)))
	return VisualGeometry.world(point(span,along,across,mouths))+Vector3.UP*(CreatorBridges.height(span,p)+offset)

static func _deck_up(span: Dictionary, along: float) -> Vector3:
	var length: float = span.length
	var distance: float = minf(along,length-along)
	var ramp: float = clampf(distance/CreatorBridges.RAMP,0.0,1.0)
	var toe: float = clampf(distance,0.0,1.0)
	# Differentiate the ramp and the finish lift so the mouth and crest both
	# meet their adjoining flat planes with an exactly vertical normal.
	var slope: float = CreatorBridges.HEIGHT*6.0*ramp*(1.0-ramp)/CreatorBridges.RAMP
	slope += (0.025-ROAD_HEIGHT.ROAD)*6.0*toe*(1.0-toe)
	var direction: Vector3 = VisualGeometry.world(Vector2.RIGHT.rotated(deg_to_rad(float(span.heading))))
	return Vector3.UP-direction*(slope if along < length*0.5 else -slope)

static func strip(tool: SurfaceTool, span: Dictionary, a: float, b: float, left: float, right: float, offset: float, color: Color, road_phase: Dictionary = {}, road_lift: float = 0.0, mouths: Dictionary = {}) -> void:
	# Metres along/across this span, so winter wear follows any bridge heading.
	tool.set_color(color)
	var deck_surface: bool = is_equal_approx(offset,0.025)
	var normal_a: Vector3 = _deck_up(span,a).normalized() if deck_surface else Vector3.UP
	var normal_b: Vector3 = _deck_up(span,b).normalized() if deck_surface else Vector3.UP
	for uv: Vector2 in [Vector2(a,left),Vector2(b,right),Vector2(b,left),Vector2(a,left),Vector2(a,right),Vector2(b,right)]:
		if deck_surface: tool.set_normal(normal_a if uv.x == a else normal_b)
		if road_phase.has("winter_approaches"):
			var attributes: Vector4 = preload("res://track/winter_bridge_uv.gd").attributes(span,uv,point(span,uv.x,uv.y,mouths),road_phase.winter_approaches)
			tool.set_uv(Vector2(attributes.x,attributes.y))
			tool.set_uv2(Vector2(attributes.z,attributes.w))
		elif not road_phase.is_empty():
			# Continue settled shoulder grains onto the mouth, then let them
			# recede along the first four metres of the stone-confined ramp.
			tool.set_uv2(Vector2(float(span.width)*0.5,smoothstep(0.0,4.0,minf(uv.x,float(span.length)-uv.x))))
			# The ground measures across with the opposite transverse basis.
			tool.set_uv(preload("res://track/desert_road_union.gd").coordinates(Vector2(uv.x,-uv.y),road_phase))
		elif deck_surface: tool.set_uv(uv)
		var height_offset: float = ROAD_HEIGHT.bridge_offset(uv.x,float(span.length),offset,road_lift) if deck_surface else offset
		if road_lift > 0.0 and not deck_surface:
			height_offset = road_lift+lerpf(0.018,offset,smoothstep(0.0,1.0,minf(uv.x,float(span.length)-uv.x)))
		tool.add_vertex(vertex(span,uv.x,uv.y,height_offset,mouths))

static func quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	tool.set_color(color)
	for v: Vector3 in [a,c,b,a,d,c]: tool.add_vertex(v)
