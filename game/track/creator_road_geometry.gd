extends "res://track/prepared_race_world.gd"
## Shared road geometry. CPU jobs collect numeric surfaces; the live visual uploads them.

const GRASS_VERGE = preload("res://track/grass_road_verge.gd")
const ROAD_HEIGHT = preload("res://track/road_surface_height.gd")
const ASPHALT_EDGE = preload("res://track/asphalt_edge_profile.gd")

func _cpu_cancelled() -> bool:
	return build_current.is_valid() and not build_current.call()
## An immutable race uses the same ordered sections without retaining edit intermediates.
var retain_section_work: bool = true
var planning_roads: bool = false
var editor_road_update: Dictionary = {}

var _capture_road_arrays: bool = false
var road_sections: RefCounted
var _section_commit: bool = false

var _prepared_road_parts: Array = []

const EDITOR_ROADS = preload("res://editor/road_preparation.gd")

func emit_road_geometry(track: NativeTrack, texture: Texture2D = null, road_texture: Texture2D = null) -> void:
	var document: Dictionary = track.metadata.creator_document
	var pieces: Array = document.pieces
	var winter_bank := SurfaceTool.new()
	winter_bank.begin(Mesh.PRIMITIVE_TRIANGLES)
	var winter_sections: int = 0
	var winter_piles: Dictionary = {}
	var shoulders := SurfaceTool.new()
	var grass_verge: bool = theme_id == "pine" and ROAD_HEIGHT.is_asphalt(track)
	var shoulder_mesh: ShoulderMesh = GRASS_VERGE.new() if grass_verge else ShoulderMesh.new()
	if grass_verge and planning_roads:
		shoulder_mesh.details_enabled = false
		var native: RefCounted = preload("res://track/geometry_acceleration.gd").roads()
		shoulder_mesh.compact_edges = native != null and native.has_method("editor_verge_samples")
	var asphalt := SurfaceTool.new()
	var asphalt_fringe := SurfaceTool.new()
	var fringe_mesh := preload("res://track/road_fringe_mesh.gd").new()
	var markings := SurfaceTool.new()
	var ground_skirt := SurfaceTool.new()
	ground_skirt.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ground_count: int = 0
	for tool: SurfaceTool in [shoulders,asphalt,asphalt_fringe,markings]: tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var counts: Array[int] = [0,0,0]
	var fringe_count: int = 0
	var sand_banks := preload("res://track/desert_sand_banks.gd").new()
	var desert_road_union := preload("res://track/desert_road_union.gd").new()
	var raised: float = ROAD_HEIGHT.RISE if ROAD_HEIGHT.is_asphalt(track) else 0.0
	if raised > 0.0:
		asphalt.set_normal(Vector3.UP); asphalt.set_color(Color.WHITE); asphalt.set_uv(Vector2.ZERO)
	var union_road: bool = theme_id == "desert" or raised > 0.0
	var outlines: Array[Dictionary] = []
	var topology: Dictionary = RoadPieces.topology_for(track,pieces)
	var desert_phases: Dictionary = preload("res://track/desert_road_union.gd").phases(pieces,topology) if theme_id == "desert" else {}
	for index: int in range(pieces.size()):
		if _cpu_cancelled(): return
		if _menu_yield_due():
			await get_tree().process_frame
			if not is_inside_tree(): return
			_slice_started = Time.get_ticks_usec()
		if pieces[index].kind == "bridge": continue
		var exposed: Array[PackedVector2Array] = []
		if pieces[index].kind == "spline": exposed = RoadEdges.section_contours(pieces,index,0.0,topology)
		else:
			var shape: Dictionary = VisualRoadJoin._base_shape(pieces,index,0.0,topology)
			if shape.swept: exposed = shape.contours
			else: exposed.append(RoadPieces.section_outline(pieces,index,0.0,topology))
		for polygon: PackedVector2Array in exposed:
			var bounds := Rect2(polygon[0],Vector2.ZERO)
			for point: Vector2 in polygon: bounds = bounds.expand(point)
			var swept: bool = pieces[index].kind == "spline" or topology.get("visual_folded",{}).get(index,false)
			outlines.append({"index":index,"polygon":polygon,"bounds":bounds,"hole":swept and Geometry2D.is_polygon_clockwise(polygon)})
	if union_road: desert_road_union.configure(pieces,outlines,desert_phases)
	if road_sections != null:
		var local_sources: bool = editor_road_update.has("tiles") and not true in topology.get("visual_folded",{}).values()
		var sources: Dictionary = preload("res://editor/road_update.gd").source_pieces(outlines,editor_road_update.tiles) if local_sources else {}
		if local_sources: set_meta("editor_source_pieces",sources.size())
		shoulder_mesh.section_cache = road_sections if retain_section_work else null
		desert_road_union.clipping.section_cache = road_sections if retain_section_work else null
		fringe_mesh.clipping.section_cache = road_sections if retain_section_work else null
		var ctx: Dictionary = {"pieces":pieces,"topology":topology,"outlines":outlines,"phases":desert_phases,"raised":raised,"union_road":union_road,"grass_verge":grass_verge,"shoulder_mesh":shoulder_mesh,"road_union":desert_road_union,"fringe_mesh":fringe_mesh,"sand_banks":sand_banks,"winter_piles":winter_piles}
		var destination: Array[SurfaceTool] = [winter_bank,shoulders,asphalt,asphalt_fringe,markings,ground_skirt]
		for index: int in range(pieces.size()):
			if _cpu_cancelled(): return
			if pieces[index].kind == "bridge": continue
			if local_sources and not sources.has(index): continue
			var piece_data: Dictionary
			if retain_section_work:
				piece_data = await preload("res://editor/road_piece_work.gd").prepare(self,track,index,ctx)
			else:
				piece_data = await _prepare_road_piece(track,index,ctx)
			if piece_data.is_empty(): return
			for i: int in range(destination.size()): preload("res://editor/road_sections.gd").append_arrays(destination[i],piece_data.streams[i])
			for i: int in range(3): counts[i] += int(piece_data.counts[i])
			winter_sections += int(piece_data.winter_sections)
			fringe_count += int(piece_data.fringe_count)
			ground_count += int(piece_data.ground_count)
	else:
		for index: int in range(pieces.size()):
			if _cpu_cancelled(): return
			if _menu_yield_due():
				await get_tree().process_frame
				if not is_inside_tree(): return
				_slice_started = Time.get_ticks_usec()
			var piece: Dictionary = pieces[index]
			if piece.kind == "bridge": continue
			var points: PackedVector2Array = RoadPieces.samples(piece)
			# Exact repeated vertices share road UV queries only within this piece.
			var axis_cache: Dictionary = {}
			if theme_id == "desert":
				axis_cache.merge(desert_phases.get(index,{}))
				axis_cache["desert_piece_index"] = index
			if theme_id == "winter":
				axis_cache["winter_bank_uvs"] = {}
				var geometry: Dictionary = RoadPieces.section_geometry(pieces,index,topology)
				points = geometry.points
				axis_cache["winter_widths"] = geometry.widths
				var distances := PackedFloat32Array([0.0])
				for i: int in range(1,points.size()): distances.append(distances[-1]+points[i-1].distance_to(points[i]))
				axis_cache["winter_distances"] = distances
				axis_cache.winter_bank_uvs["bridge_fade_start"] = _winter_bridge_end(pieces,index,0,topology)
				axis_cache.winter_bank_uvs["bridge_fade_end"] = _winter_bridge_end(pieces,index,1,topology)
				axis_cache.winter_bank_uvs["bridge_fade_length"] = float(distances[-1])
			var road_join: Dictionary = {} if piece.kind == "spline" else preload("res://track/visual_road_join.gd").build(pieces,index,0.0,topology)
			var marking_join: Dictionary = {} if piece.kind == "spline" else preload("res://track/visual_road_join.gd").build(pieces,index,-0.20,topology)
			var swept: bool = piece.kind == "spline" or road_join.get("swept",false)
			var cuts: Array[Dictionary] = RoadEdges._join_cuts(pieces,index,topology) if piece.kind == "spline" else marking_join.cuts
			var road_contours: Array[PackedVector2Array] = []
			if piece.kind == "spline": road_contours = RoadEdges.section_contours(pieces,index,0.0,topology)
			else: road_contours = road_join.contours
			# A 0.36 m cover hides the maximum corner protrusion of a 0.5 m
			# raster cell (sqrt(2)*0.25). The white line stays inside authored width.
			var skirt_margin: float = 3.7 if theme_id == "desert" else 1.8
			var skirts: Array[PackedVector2Array] = SplineBorders.surface(SplineBorders.offset(road_contours,skirt_margin)) if swept else Geometry2D.offset_polygon(road_contours[0],skirt_margin,Geometry2D.JOIN_ROUND)
			for polygon: PackedVector2Array in skirts:
				ground_count += _road_polygon(ground_skirt,polygon,-0.04)
			var surfaces: Array[PackedVector2Array] = SplineBorders.surface(SplineBorders.offset(road_contours,0.16)) if swept else Geometry2D.offset_polygon(road_contours[0],0.16,Geometry2D.JOIN_ROUND)
			for polygon: PackedVector2Array in surfaces:
				if raised > 0.0: polygon = ROAD_HEIGHT.clip_bridge_mouths(polygon,pieces,index,topology)
				if polygon.size() < 3: continue
				if union_road: desert_road_union.add(polygon,points,axis_cache)
				else: counts[1] += _road_polygon(asphalt,polygon,0.012,points,axis_cache)
			if theme_id == "desert": axis_cache["desert_blend_sampler"] = desert_road_union
			var dirt: bool = RoadPieces.material(piece,document) == "gravel"
			var border_contours: Array[PackedVector2Array] = []
			if piece.kind == "spline": border_contours = RoadEdges.presentation_contours(pieces,index,-0.20,topology)
			else: border_contours = marking_join.contours
			var samples: PackedVector2Array = await _road_border_samples(border_contours,cuts,swept,pieces,index,outlines,topology)
			if grass_verge and shoulder_mesh.compact_edges: shoulder_mesh.edges.append_array(samples)
			for sample: int in range(0,samples.size(),4):
				if _cpu_cancelled(): return
				if _menu_yield_due() and not await _yield_build(): return
				var p: Vector2 = samples[sample]
				var q: Vector2 = samples[sample+1]
				var normal_p: Vector2 = samples[sample+2]
				var normal_q: Vector2 = samples[sample+3]
				if theme_id == "winter" and not dirt:
					_winter_bank_section(winter_bank,p,q,normal_p,normal_q,points,axis_cache.winter_bank_uvs)
					winter_sections += 1
					var bank_cache: Dictionary = axis_cache.winter_bank_uvs
					var along: float = (Vector2(bank_cache[p]).x+Vector2(bank_cache[q]).x)*0.5
					# Include the clump's position jitter/footprint in the clear
					# distance, so its foot cannot float above a tapering bank.
					if minf(_winter_bank_end_fade(along-1.5,bank_cache),_winter_bank_end_fade(along+1.5,bank_cache)) >= 0.999:
						_winter_deposit(winter_bank,(p+q)*0.5,(normal_p+normal_q)*0.5,winter_piles)
				if not grass_verge:
					_asphalt_fringe_quad(asphalt_fringe,
						p+normal_p*(-1.25 if theme_id == "desert" else 0.36),q+normal_q*(-1.25 if theme_id == "desert" else 0.36),
						p+normal_p*(0.70 if theme_id == "desert" else 0.56),q+normal_q*(0.70 if theme_id == "desert" else 0.56),points,axis_cache,fringe_mesh if raised > 0.0 else null)
					fringe_count += 1
				# Continuous sand transition around the road.
				# Only the outer contour varies; road/paint stay fixed.
				if grass_verge:
					if not shoulder_mesh.compact_edges: shoulder_mesh.add_roadside(p,q,normal_p,normal_q)
				else: shoulder_mesh.add_quad(p,q,p+normal_p*_shoulder_width(p),q+normal_q*_shoulder_width(q))
				counts[0] += 1
				if theme_id == "desert": sand_banks.add_section(shoulders,p,q,normal_p,normal_q,outlines,track)
				# Low broken desert deposits are decorative; contacts stay canonical.
				# Retain the authored road-edge marking and keep it smooth;
				# only the asphalt/sand colour transition receives subtle breakup.
				if dirt or theme_id in ["desert","winter"]: continue
				_quad(markings,VisualGeometry.world(p-normal_p*0.085)+Vector3.UP*(0.018+raised),VisualGeometry.world(q-normal_q*0.085)+Vector3.UP*(0.018+raised),
					VisualGeometry.world(q+normal_q*0.085)+Vector3.UP*(0.018+raised),VisualGeometry.world(p+normal_p*0.085)+Vector3.UP*(0.018+raised))
				counts[2] += 1
	if editor_road_update.has("tiles"):
		var updates = preload("res://editor/road_update.gd")
		if grass_verge and shoulder_mesh.compact_edges: shoulder_mesh.target_tiles = editor_road_update.tiles
		else: updates.subset(shoulder_mesh,editor_road_update.tiles)
		var selected: PackedInt32Array = updates.subset(desert_road_union.clipping,editor_road_update.tiles)
		desert_road_union.points_by_triangle.assign(updates.select(desert_road_union.points_by_triangle,selected))
		desert_road_union.phase_by_triangle.assign(updates.select(desert_road_union.phase_by_triangle,selected))
		selected = updates.subset(fringe_mesh.clipping,editor_road_update.tiles)
		fringe_mesh.points.assign(updates.select(fringe_mesh.points,selected))
		fringe_mesh.settings.assign(updates.select(fringe_mesh.settings,selected))
	# Shoulder clipping and road blending read separate, completed triangle lists.
	# Join before committing either surface so section and vertex order stay exact.
	var shoulder_thread: Thread
	var shoulder_native: RefCounted
	var collect_shoulder: Callable
	if _capture_road_arrays and not _menu_slices and not grass_verge and shoulder_mesh.triangles.size() >= 512:
		shoulder_native = preload("res://track/geometry_acceleration.gd").roads()
		if shoulder_native != null and shoulder_native.has_method("road_shoulder_arrays"):
			collect_shoulder = shoulder_native.road_shoulder_arrays.bind(shoulder_mesh.triangles,Geometry2D,shoulders.commit_to_arrays(),_cpu_cancelled)
			if OS.get_processor_count() >= 4:
				shoulder_thread = Thread.new()
				if shoulder_thread.start(collect_shoulder,Thread.PRIORITY_LOW) != OK: shoulder_thread = null
	if union_road: counts[1] = await desert_road_union.emit(self,asphalt,ROAD_HEIGHT.ROAD+raised)
	if raised > 0.0: _asphalt_edge_faces(asphalt,ground_support if ground_support != null else ROAD_HEIGHT.new(track))
	await fringe_mesh.emit(self,asphalt_fringe)
	if winter_sections > 0:
		_commit_winter_bank(winter_bank,texture,track.half_extent,road_texture)
		set_meta("winter_smooth_sections",winter_sections)
		set_meta("winter_deposits",winter_piles.size())
	var shoulder_arrays: Array = shoulder_thread.wait_to_finish() if shoulder_thread != null else []
	if _cpu_cancelled(): return
	if shoulder_thread == null and collect_shoulder.is_valid(): shoulder_arrays = collect_shoulder.call()
	if shoulder_arrays.is_empty(): await shoulder_mesh.emit(shoulders,_yield_build if _menu_slices else Callable(),_cpu_cancelled)
	if _menu_slices and not _build_is_current(): return
	set_meta("desert_clod_count",sand_banks.count)
	set_meta("desert_bank_sections",sand_banks.sections)
	await _build_kerbs(track)
	if _menu_slices and not _build_is_current(): return
	if counts[0]: await _commit_creator_road(shoulders,TrackTheme.DESERT_SHOULDER if theme_id == "desert" else colors[2].darkened(0.20),texture,road_texture,track.half_extent,true,false,false,false,false,false,[],"",shoulder_arrays)
	if counts[1]: await _commit_creator_road(asphalt,colors[2] if document.get("surface","asphalt") == "dirt" and not piece_road_materials else colors[0],texture,road_texture,track.half_extent,false,false,false,document.get("surface","asphalt") == "asphalt" or piece_road_materials)
	if fringe_count and theme_id != "winter" and (document.get("surface","asphalt") == "asphalt" or piece_road_materials): await _commit_creator_road(asphalt_fringe,colors[0],texture,road_texture,track.half_extent,false,false,false,true,true)
	if counts[2] and theme_id not in ["desert","winter"]: await _commit_creator_road(markings,Color("c8ccc2"),texture,road_texture,track.half_extent,false,false,false,false,false,true)
	if ground_count: await _commit_creator_road(ground_skirt,colors[1],texture,road_texture,track.half_extent,false,true)

func _road_border_samples(border_contours: Array[PackedVector2Array], cuts: Array[Dictionary], swept: bool, pieces: Array, index: int, outlines: Array[Dictionary], topology: Dictionary) -> PackedVector2Array:
	var neighbours: Array[Dictionary] = RoadEdges.nearby_outlines(border_contours,index,outlines)
	var native: RefCounted = preload("res://track/geometry_acceleration.gd").roads()
	# Native road kernel v1 matches infinite cap planes. Returning hairpins
	# can put both mouths on one plane; keep their finite-cap correction here
	# until every installed native library includes it. Other edges stay native.
	if native != null and not _menu_slices and (swept or not _coincident_join_planes(cuts)):
		var joined: Array = []
		for endpoint: int in range(2):
			var matches: Array = RoadPieces._matches(topology,index,endpoint)
			if matches.size() == 1: joined.append({"index":int(matches[0][0]),"position":RoadPieces._pose(pieces[index],endpoint).position,"width":float(pieces[index].width)})
		var prepared: Dictionary = native.call("road_edges",border_contours,cuts,neighbours,joined,index,swept,theme_id == "winter",Geometry2D,_cpu_cancelled)
		if prepared.has("samples"): return prepared.samples
		if _cpu_cancelled(): return PackedVector2Array()
	var result := PackedVector2Array()
	for polygon: PackedVector2Array in border_contours:
		var hole: bool = swept and Geometry2D.is_polygon_clockwise(polygon)
		for edge: int in range(polygon.size()):
			if _menu_yield_due():
				await get_tree().process_frame
				if not is_inside_tree(): return result
				_slice_started = Time.get_ticks_usec()
			var a: Vector2 = polygon[edge]
			var b: Vector2 = polygon[(edge+1)%polygon.size()]
			if _on_join_cut(a,b,cuts) or (swept and RoadEdges._on_join_cap(a,b,cuts)): continue
			var normal_a: Vector2 = RoadEdges._roadside_miter(polygon,edge,cuts,true) if swept else _roadside_miter(polygon,edge,cuts)
			var normal_b: Vector2 = RoadEdges._roadside_miter(polygon,(edge+1)%polygon.size(),cuts,true) if swept else _roadside_miter(polygon,(edge+1)%polygon.size(),cuts)
			if hole: normal_a = -normal_a; normal_b = -normal_b
			# More cross-bank samples replace along-bank oversampling in Winter.
			var steps: int = maxi(1,ceili(a.distance_to(b)/(0.28 if theme_id == "winter" else 0.20)))
			for step: int in range(steps):
				if _cpu_cancelled(): return result
				if _menu_yield_due():
					await _yield_build()
					if not is_inside_tree(): return result
				var p: Vector2 = a.lerp(b,float(step)/steps)
				var q: Vector2 = a.lerp(b,float(step+1)/steps)
				var normal_p: Vector2 = normal_a.lerp(normal_b,float(step)/steps)
				var normal_q: Vector2 = normal_a.lerp(normal_b,float(step+1)/steps)
				var across: Vector2 = (q-p).normalized().orthogonal()*0.085
				var midpoint: Vector2 = (p+q)*0.5
				var outward: Vector2 = across*5.0
				if Geometry2D.is_point_in_polygon(midpoint+outward,polygon) != hole: outward = -outward
				# Probe beyond this road edge. Testing the stripe itself would
				# leave a gap where adjacent sections' rounded end caps overlap.
				if not RoadEdges._road_edge_exposed(midpoint+outward,index,neighbours,pieces,topology): continue
				result.append(p); result.append(q); result.append(normal_p); result.append(normal_q)
	return result


func _prepare_road_piece(track: NativeTrack, index: int, ctx: Dictionary) -> Dictionary:
	var document: Dictionary = track.metadata.creator_document
	var pieces: Array = ctx.pieces
	var topology: Dictionary = ctx.topology
	var outlines: Array[Dictionary] = ctx.outlines
	var desert_phases: Dictionary = ctx.phases
	var raised: float = ctx.raised
	var union_road: bool = ctx.union_road
	var grass_verge: bool = ctx.grass_verge
	var shoulder_mesh: ShoulderMesh = ctx.shoulder_mesh
	var desert_road_union: RefCounted = ctx.road_union
	var fringe_mesh: RefCounted = ctx.fringe_mesh
	var sand_banks: RefCounted = ctx.sand_banks
	var winter_piles: Dictionary = ctx.winter_piles
	var winter_sections: int = 0
	var fringe_count: int = 0
	var ground_count: int = 0
	var counts: Array[int] = [0,0,0]
	var tools: Array[SurfaceTool] = []
	for i: int in range(6):
		var tool := SurfaceTool.new(); tool.begin(Mesh.PRIMITIVE_TRIANGLES); tools.append(tool)
	var winter_bank: SurfaceTool = tools[0]
	var shoulders: SurfaceTool = tools[1]
	var asphalt: SurfaceTool = tools[2]
	var asphalt_fringe: SurfaceTool = tools[3]
	var markings: SurfaceTool = tools[4]
	var ground_skirt: SurfaceTool = tools[5]
	if raised > 0.0: asphalt.set_normal(Vector3.UP); asphalt.set_color(Color.WHITE); asphalt.set_uv(Vector2.ZERO)
	var piece: Dictionary = pieces[index]
	var points: PackedVector2Array = RoadPieces.samples(piece)
	# Exact repeated vertices share road UV queries only within this piece.
	var axis_cache: Dictionary = {}
	if theme_id == "desert":
		axis_cache.merge(desert_phases.get(index,{}))
		axis_cache["desert_piece_index"] = index
	if theme_id == "winter":
		axis_cache["winter_bank_uvs"] = {}
		var geometry: Dictionary = RoadPieces.section_geometry(pieces,index,topology)
		points = geometry.points
		axis_cache["winter_widths"] = geometry.widths
		var distances := PackedFloat32Array([0.0])
		for i: int in range(1,points.size()): distances.append(distances[-1]+points[i-1].distance_to(points[i]))
		axis_cache["winter_distances"] = distances
		axis_cache.winter_bank_uvs["bridge_fade_start"] = _winter_bridge_end(pieces,index,0,topology)
		axis_cache.winter_bank_uvs["bridge_fade_end"] = _winter_bridge_end(pieces,index,1,topology)
		axis_cache.winter_bank_uvs["bridge_fade_length"] = float(distances[-1])
	var road_join: Dictionary = {} if piece.kind == "spline" else preload("res://track/visual_road_join.gd").build(pieces,index,0.0,topology)
	var marking_join: Dictionary = {} if piece.kind == "spline" else preload("res://track/visual_road_join.gd").build(pieces,index,-0.20,topology)
	var swept: bool = piece.kind == "spline" or road_join.get("swept",false)
	var cuts: Array[Dictionary] = RoadEdges._join_cuts(pieces,index,topology) if piece.kind == "spline" else marking_join.cuts
	var road_contours: Array[PackedVector2Array] = []
	if piece.kind == "spline": road_contours = RoadEdges.section_contours(pieces,index,0.0,topology)
	else: road_contours = road_join.contours
	# A 0.36 m cover hides the maximum corner protrusion of a 0.5 m
	# raster cell (sqrt(2)*0.25). The white line stays inside authored width.
	var skirt_margin: float = 3.7 if theme_id == "desert" else 1.8
	var skirts: Array[PackedVector2Array] = SplineBorders.surface(SplineBorders.offset(road_contours,skirt_margin)) if swept else Geometry2D.offset_polygon(road_contours[0],skirt_margin,Geometry2D.JOIN_ROUND)
	for polygon: PackedVector2Array in skirts:
		ground_count += _road_polygon(ground_skirt,polygon,-0.04)
	var surfaces: Array[PackedVector2Array] = SplineBorders.surface(SplineBorders.offset(road_contours,0.16)) if swept else Geometry2D.offset_polygon(road_contours[0],0.16,Geometry2D.JOIN_ROUND)
	for polygon: PackedVector2Array in surfaces:
		if raised > 0.0: polygon = ROAD_HEIGHT.clip_bridge_mouths(polygon,pieces,index,topology)
		if polygon.size() < 3: continue
		if union_road: desert_road_union.add(polygon,points,axis_cache)
		else: counts[1] += _road_polygon(asphalt,polygon,0.012,points,axis_cache)
	if theme_id == "desert": axis_cache["desert_blend_sampler"] = desert_road_union
	var dirt: bool = RoadPieces.material(piece,document) == "gravel"
	var border_contours: Array[PackedVector2Array] = []
	if piece.kind == "spline": border_contours = RoadEdges.presentation_contours(pieces,index,-0.20,topology)
	else: border_contours = marking_join.contours
	var samples: PackedVector2Array = await _road_border_samples(border_contours,cuts,swept,pieces,index,outlines,topology)
	if grass_verge and shoulder_mesh.compact_edges: shoulder_mesh.edges.append_array(samples)
	for sample: int in range(0,samples.size(),4):
		if _cpu_cancelled(): return {}
		if _menu_yield_due() and not await _yield_build(): return {}
		var p: Vector2 = samples[sample]
		var q: Vector2 = samples[sample+1]
		var normal_p: Vector2 = samples[sample+2]
		var normal_q: Vector2 = samples[sample+3]
		if theme_id == "winter" and not dirt:
			_winter_bank_section(winter_bank,p,q,normal_p,normal_q,points,axis_cache.winter_bank_uvs)
			winter_sections += 1
			var bank_cache: Dictionary = axis_cache.winter_bank_uvs
			var along: float = (Vector2(bank_cache[p]).x+Vector2(bank_cache[q]).x)*0.5
			# Include the clump's position jitter/footprint in the clear
			# distance, so its foot cannot float above a tapering bank.
			if minf(_winter_bank_end_fade(along-1.5,bank_cache),_winter_bank_end_fade(along+1.5,bank_cache)) >= 0.999:
				_winter_deposit(winter_bank,(p+q)*0.5,(normal_p+normal_q)*0.5,winter_piles)
		if not grass_verge:
			_asphalt_fringe_quad(asphalt_fringe,
				p+normal_p*(-1.25 if theme_id == "desert" else 0.36),q+normal_q*(-1.25 if theme_id == "desert" else 0.36),
				p+normal_p*(0.70 if theme_id == "desert" else 0.56),q+normal_q*(0.70 if theme_id == "desert" else 0.56),points,axis_cache,fringe_mesh if raised > 0.0 else null)
			fringe_count += 1
		# Continuous sand transition around the road.
		# Only the outer contour varies; road/paint stay fixed.
		if grass_verge:
			if not shoulder_mesh.compact_edges: shoulder_mesh.add_roadside(p,q,normal_p,normal_q)
		else: shoulder_mesh.add_quad(p,q,p+normal_p*_shoulder_width(p),q+normal_q*_shoulder_width(q))
		counts[0] += 1
		if theme_id == "desert": sand_banks.add_section(shoulders,p,q,normal_p,normal_q,outlines,track)
		# Low broken desert deposits are decorative; contacts stay canonical.
		# Retain the authored road-edge marking and keep it smooth;
		# only the asphalt/sand colour transition receives subtle breakup.
		if dirt or theme_id in ["desert","winter"]: continue
		_quad(markings,VisualGeometry.world(p-normal_p*0.085)+Vector3.UP*(0.018+raised),VisualGeometry.world(q-normal_q*0.085)+Vector3.UP*(0.018+raised),
			VisualGeometry.world(q+normal_q*0.085)+Vector3.UP*(0.018+raised),VisualGeometry.world(p+normal_p*0.085)+Vector3.UP*(0.018+raised))
		counts[2] += 1

	var streams: Array = []
	for tool: SurfaceTool in tools: streams.append(tool.commit_to_arrays())
	return {"streams":streams,"counts":counts,"winter_sections":winter_sections,"fringe_count":fringe_count,"ground_count":ground_count}

func _join_cuts(pieces: Array, index: int) -> Array[Dictionary]:
	return RoadEdges._join_cuts(pieces,index)


func _trim_join_outline(source: PackedVector2Array, cuts: Array[Dictionary]) -> PackedVector2Array:
	return RoadEdges._trim_join_outline(source,cuts)


func _trim_side_tip(side: PackedVector2Array, cut: Dictionary) -> PackedVector2Array:
	return RoadEdges._trim_side_tip(side,cut)


func _on_join_cut(a: Vector2, b: Vector2, cuts: Array[Dictionary]) -> bool:
	return RoadEdges._on_join_cut(a,b,cuts)


func _on_join_plane(a: Vector2, b: Vector2, cuts: Array[Dictionary]) -> bool:
	return RoadEdges._on_join_plane(a,b,cuts)


func _roadside_miter(polygon: PackedVector2Array, index: int, cuts: Array[Dictionary]) -> Vector2:
	var point: Vector2 = polygon[index]
	var before: Vector2 = polygon[(index+polygon.size()-1)%polygon.size()]
	var after: Vector2 = polygon[(index+1)%polygon.size()]
	if not _on_join_cut(before,point,cuts) and not _on_join_cut(point,after,cuts):
		return RoadEdges._edge_miter(polygon,index)
	for cut: Dictionary in cuts:
		var delta: Vector2 = point-Vector2(cut.point)
		if absf(delta.dot(cut.normal)) < 0.001 and absf(delta.dot(Vector2(cut.normal).orthogonal())) <= float(cut.span)*0.5+0.001:
			var normal: Vector2 = Vector2(cut.normal).orthogonal()
			if normal.dot(delta) < 0: normal = -normal
			return normal
	return RoadEdges._roadside_miter(polygon,index,cuts)


static func _coincident_join_planes(cuts: Array[Dictionary]) -> bool:
	for i: int in range(cuts.size()):
		for j: int in range(i+1,cuts.size()):
			if absf(Vector2(cuts[i].normal).dot(cuts[j].normal)) > 0.99999 and absf((Vector2(cuts[i].point)-Vector2(cuts[j].point)).dot(cuts[i].normal)) < 0.001:
				return true
	return false


func _clean_outline(source: PackedVector2Array) -> PackedVector2Array:
	return RoadEdges._clean_outline(source)


func _edge_miter(polygon: PackedVector2Array, index: int) -> Vector2:
	return RoadEdges._edge_miter(polygon,index)


func _shoulder_width(point: Vector2) -> float:
	# Preserve the original material-transition footprint independently of rise.
	return ROAD_HEIGHT.width(point,theme_id)


func _asphalt_fringe_quad(tool: SurfaceTool, inner_a: Vector2, inner_b: Vector2, outer_a: Vector2, outer_b: Vector2, points: PackedVector2Array, axis_cache: Dictionary = {}, collector: RefCounted = null) -> void:
	var vertices: Array[Vector2] = [inner_a,outer_b,inner_b,inner_a,outer_a,outer_b]
	var across: Array[float] = [0.0,1.0,0.0,0.0,1.0,1.0]
	if collector != null:
		collector.add(vertices,across,points,axis_cache)
		return
	if theme_id == "desert" and not axis_cache.has("desert_fringe_uvs"): axis_cache["desert_fringe_uvs"] = {}
	for i: int in range(6):
		tool.set_uv(Vector2(0.0,across[i]))
		if theme_id == "desert":
			if not axis_cache.desert_fringe_uvs.has(vertices[i]): axis_cache.desert_fringe_uvs[vertices[i]] = _sand_coordinates(vertices[i],points)
			tool.set_uv2(preload("res://track/desert_road_union.gd").coordinates(axis_cache.desert_fringe_uvs[vertices[i]],axis_cache))
			tool.set_color(axis_cache.desert_blend_sampler.blend(vertices[i],int(axis_cache.desert_piece_index)))
		else: tool.set_uv2(_cached_asphalt_axis(vertices[i],points,axis_cache))
		tool.add_vertex(VisualGeometry.world(vertices[i])+Vector3.UP*0.013)

func _asphalt_edge_faces(tool: SurfaceTool, support: RefCounted) -> void:
	var queries: RefCounted = preload("res://track/geometry_acceleration.gd").queries()
	if queries != null and support.get_script() == ROAD_HEIGHT:
		var selected: Array[PackedVector2Array] = []
		var miters: Array[PackedVector2Array] = []
		for polygon: PackedVector2Array in support.floors:
			if editor_road_update.has("tiles"):
				var bounds := Rect2(polygon[0],Vector2.ZERO)
				for point: Vector2 in polygon: bounds = bounds.expand(point)
				if not preload("res://editor/road_update.gd").intersects(bounds,editor_road_update.tiles): continue
			selected.append(polygon); miters.append(RoadEdges.edge_miters(polygon))
		var bridges: Array = support.track.creator_bridges
		var bridge_probe: Callable = func(point: Vector2) -> bool: return CreatorBridges.at_any(bridges,point)
		var prepared: Dictionary = queries.road_edge_segments(selected,miters,support.floors,support.floor_bins,ROAD_HEIGHT.ROAD+support.lift,Geometry2D,bridge_probe if not bridges.is_empty() else Callable())
		if not prepared.is_empty():
			var native: RefCounted = preload("res://track/geometry_acceleration.gd").roads()
			if native != null and native.has_method("road_asphalt_sides") and native.road_asphalt_sides(tool,prepared.ends,prepared.outwards,0.013): return
			for i: int in range(0,prepared.ends.size(),2):
				ASPHALT_EDGE.append(tool,prepared.ends[i],prepared.ends[i+1],prepared.outwards[i],prepared.outwards[i+1],0.013,0.013)
			return
	var native: RefCounted = preload("res://track/geometry_acceleration.gd").roads()
	if native != null and not native.has_method("road_asphalt_sides"): native = null
	var ends := PackedVector3Array()
	var outwards := PackedVector3Array()
	# Close the raised asphalt with side faces only on the exposed union edge.
	for polygon: PackedVector2Array in support.floors:
		if editor_road_update.has("tiles"):
			var bounds := Rect2(polygon[0],Vector2.ZERO)
			for point: Vector2 in polygon: bounds = bounds.expand(point)
			if not preload("res://editor/road_update.gd").intersects(bounds,editor_road_update.tiles): continue
		var miters: PackedVector2Array = RoadEdges.edge_miters(polygon)
		for i: int in range(polygon.size()):
			var a: Vector2 = polygon[i]
			var b: Vector2 = polygon[(i+1)%polygon.size()]
			var miter_a: Vector2 = miters[i]
			var miter_b: Vector2 = miters[(i+1)%polygon.size()]
			var outward: Vector2 = (b-a).normalized().orthogonal()
			if Geometry2D.is_point_in_polygon((a+b)*0.5+outward*0.003,polygon): outward = -outward
			var steps: int = maxi(1,ceili(a.distance_to(b)/0.20))
			for step: int in range(steps):
				var p: Vector2 = a.lerp(b,float(step)/steps)
				var q: Vector2 = a.lerp(b,float(step+1)/steps)
				var probe: Vector2 = (p+q)*0.5+outward*0.003
				if support.on_floor(probe) or CreatorBridges.at_any(support.track.creator_bridges,probe): continue
				var top: float = ROAD_HEIGHT.ROAD+support.lift
				var a3: Vector3 = VisualGeometry.world(p)+Vector3.UP*top
				var b3: Vector3 = VisualGeometry.world(q)+Vector3.UP*top
				var outward_a: Vector3 = VisualGeometry.world(miter_a.lerp(miter_b,float(step)/steps))
				var outward_b: Vector3 = VisualGeometry.world(miter_a.lerp(miter_b,float(step+1)/steps))
				if native == null: ASPHALT_EDGE.append(tool,a3,b3,outward_a,outward_b,0.013,0.013)
				else:
					ends.append(a3); ends.append(b3)
					outwards.append(outward_a); outwards.append(outward_b)
	if native != null and not native.road_asphalt_sides(tool,ends,outwards,0.013):
		# Unsupported input is rejected before native emission begins.
		for i: int in range(0,ends.size(),2):
			ASPHALT_EDGE.append(tool,ends[i],ends[i+1],outwards[i],outwards[i+1],0.013,0.013)


func _inner_bend_distance(point: Vector2, points: PackedVector2Array) -> float:
	return RoadEdges._inner_bend_distance(point,points)


func _cached_asphalt_axis(point: Vector2, points: PackedVector2Array, cache: Dictionary) -> Vector2:
	if not cache.has(point): cache[point] = _asphalt_axis(point,points)
	return cache[point]


func _asphalt_axis(point: Vector2, points: PackedVector2Array) -> Vector2:
	# Double-angle encoding treats forward/backward as the same grain axis.
	# Interpolation remains continuous where headings wrap or pieces reverse.
	var nearest: float = INF
	var axis := Vector2.ZERO
	for i: int in range(points.size()-1):
		var a: Vector2 = points[i]
		var b: Vector2 = points[i+1]
		var distance: float = point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,a,b))
		if distance < nearest and a.distance_squared_to(b) > 0.000001:
			nearest = distance
			var direction: Vector2 = (b-a).normalized()
			# VisualGeometry maps simulation Y to negative world Z.
			axis = Vector2(direction.x*direction.x-direction.y*direction.y,-2.0*direction.x*direction.y)
	return axis


func _sand_coordinates(point: Vector2, points: PackedVector2Array) -> Vector2:
	var best: float = INF
	var result := Vector2.ZERO
	var distance_along: float = 0.0
	for i: int in range(points.size()-1):
		var delta: Vector2 = points[i+1]-points[i]
		var length: float = delta.length()
		if length < 0.00001: continue
		var direction: Vector2 = delta/length
		var projected: float = clampf((point-points[i]).dot(direction),0.0,length)
		var nearest: Vector2 = points[i]+direction*projected
		var distance: float = point.distance_squared_to(nearest)
		if distance < best:
			best = distance
			result = Vector2(distance_along+projected,(point-nearest).dot(direction.orthogonal()))
		distance_along += length
	return result


func _road_polygon(tool: SurfaceTool, polygon: PackedVector2Array, height: float, points: PackedVector2Array = PackedVector2Array(), axis_cache: Dictionary = {}) -> int:
	if road_sections == null or not retain_section_work: return _emit_road_polygon(tool,polygon,height,points,axis_cache)
	var dependencies: Array = []
	for name: String in ["desert_phase","desert_sign","desert_scale","winter_widths"]: dependencies.append(axis_cache.get(name))
	if theme_id == "desert" and axis_cache.has("desert_blend_sampler"):
		var sampler: RefCounted = axis_cache.desert_blend_sampler
		var index: int = int(axis_cache.desert_piece_index)
		for other: int in [index]+sampler.candidates.get(index,[]): dependencies.append([sampler.piece_points.get(other),sampler.piece_outlines.get(other),sampler.settings.get(other)])
	var key: String = "polygon/"+preload("res://editor/road_sections.gd").digest([theme_id,polygon,height,points,dependencies])
	var cached: Variant = road_sections.read(key)
	if cached is Dictionary:
		preload("res://editor/road_sections.gd").append_arrays(tool,cached.arrays); return int(cached.count)
	var local := SurfaceTool.new(); local.begin(Mesh.PRIMITIVE_TRIANGLES)
	if not points.is_empty() and ground_support != null and ground_support.lift > 0.0: local.set_normal(Vector3.UP); local.set_color(Color.WHITE); local.set_uv(Vector2.ZERO)
	var count: int = _emit_road_polygon(local,polygon,height,points,axis_cache)
	if _cpu_cancelled(): return 0
	var arrays: Array = local.commit_to_arrays()
	road_sections.write(key,{"arrays":arrays,"count":count})
	preload("res://editor/road_sections.gd").append_arrays(tool,arrays)
	return count

func _emit_road_polygon(tool: SurfaceTool, polygon: PackedVector2Array, height: float, points: PackedVector2Array = PackedVector2Array(), axis_cache: Dictionary = {}) -> int:
	var native: RefCounted = preload("res://track/geometry_acceleration.gd").roads()
	if native != null and not _menu_slices:
		var blend: Dictionary = preload("res://track/geometry_acceleration.gd").blend_data(axis_cache.desert_blend_sampler) if axis_cache.has("desert_blend_sampler") else {}
		var result: Dictionary = native.call("road_polygon",polygon,points,axis_cache,blend,theme_id,height,Geometry2D,tool,_cpu_cancelled)
		if result.has("count"): return int(result.count)
		if _cpu_cancelled(): return 0
	var indices: PackedInt32Array = Geometry2D.triangulate_polygon(polygon)
	var sand_cache: Dictionary = {}
	if theme_id in ["desert","winter"] and not points.is_empty():
		for i: int in range(0,indices.size(),3):
			_sand_triangle(tool,polygon[indices[i]],polygon[indices[i+1]],polygon[indices[i+2]],height,points,0,axis_cache,sand_cache)
	else:
		for index: int in indices:
			tool.set_uv2(_cached_asphalt_axis(polygon[index],points,axis_cache))
			tool.add_vertex(VisualGeometry.world(polygon[index])+Vector3.UP*height)
	return indices.size()/3


func _sand_triangle(tool: SurfaceTool, a: Vector2, b: Vector2, c: Vector2, height: float, points: PackedVector2Array, depth: int, axis_cache: Dictionary, sand_cache: Dictionary) -> void:
	var ab: float = a.distance_squared_to(b)
	var bc: float = b.distance_squared_to(c)
	var ca: float = c.distance_squared_to(a)
	if maxf(ab,maxf(bc,ca)) > 4.0 and depth < 12:
		if bc >= ab and bc >= ca:
			_sand_triangle(tool,b,c,a,height,points,depth+1,axis_cache,sand_cache)
		elif ca > ab:
			_sand_triangle(tool,c,a,b,height,points,depth+1,axis_cache,sand_cache)
		else:
			var middle: Vector2 = (a+b)*0.5
			_sand_triangle(tool,a,middle,c,height,points,depth+1,axis_cache,sand_cache)
			_sand_triangle(tool,middle,b,c,height,points,depth+1,axis_cache,sand_cache)
		return
	for point: Vector2 in [a,b,c]:
		if not sand_cache.has(point): sand_cache[point] = _sand_coordinates(point,points)
		tool.set_uv(preload("res://track/desert_road_union.gd").coordinates(sand_cache[point],axis_cache) if theme_id == "desert" else sand_cache[point])
		tool.set_uv2(_cached_asphalt_axis(point,points,axis_cache))
		if theme_id == "desert" and axis_cache.has("desert_blend_sampler"): tool.set_color(axis_cache.desert_blend_sampler.blend(point,int(axis_cache.desert_piece_index)))
		if theme_id == "winter": tool.set_color(Color(_winter_half_width(Vector2(sand_cache[point]).x,axis_cache)/32.0+0.5/255.0,0,0,1))
		tool.add_vertex(VisualGeometry.world(point)+Vector3.UP*height)

func _winter_half_width(along: float, cache: Dictionary) -> float:
	if not cache.has("winter_widths"): return 5.0
	var widths: PackedFloat32Array = cache.winter_widths
	var distances: PackedFloat32Array = cache.winter_distances
	var low: int = 0
	var high: int = distances.size()-1
	while high-low > 1:
		var middle: int = (low+high)/2
		if distances[middle] <= along: low = middle
		else: high = middle
	var fraction: float = clampf((along-distances[low])/maxf(distances[high]-distances[low],0.0001),0,1)
	return lerpf(widths[low],widths[high],fraction)*0.5



func _road_edge_exposed(point: Vector2, index: int, outlines: Array[Dictionary], pieces: Array = []) -> bool:
	return RoadEdges._road_edge_exposed(point,index,outlines,pieces)

func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v: Vector3 in [a,c,b,a,d,c]: tool.add_vertex(v)

static var _winter_drift_noise: FastNoiseLite = _make_winter_drift_noise()
static var _winter_pack_noise: FastNoiseLite = _make_winter_pack_noise()

static func _make_winter_pack_noise() -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = 9371
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 1.85
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	noise.cellular_jitter = 1.0
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	return noise

static func _make_winter_drift_noise() -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = 4127
	noise.frequency = 1.0
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	return noise

func _winter_bank_offset(anchor: Vector2, t: float) -> float:
	return _winter_shape_offset(_winter_bank_shape(anchor),t)

func _winter_bank_shape(anchor: Vector2) -> PackedFloat64Array:
	var drift: float = _winter_drift_noise.get_noise_2dv(anchor*0.43)
	var chips: float = _winter_drift_noise.get_noise_2dv(anchor*0.95+Vector2(71,13))
	var crown: float = 0.78+drift*0.25+chips*0.12
	# Vary the actual snow toe, not just a colour gradient on a circular ribbon.
	var toe: float = -0.50+drift*0.24+chips*0.16
	return PackedFloat64Array([toe,crown,4.4+drift*0.8,_winter_drift_noise.get_noise_2dv(anchor*0.23)])

func _winter_shape_offset(shape: PackedFloat64Array, t: float) -> float:
	return lerpf(shape[0],shape[1],t/0.42) if t <= 0.42 else lerpf(shape[1],shape[2],(t-0.42)/0.58)

func _winter_bank_section(tool: SurfaceTool, a: Vector2, b: Vector2, na: Vector2, nb: Vector2, points: PackedVector2Array, uv_cache: Dictionary = {}) -> void:
	var native: RefCounted = preload("res://track/geometry_acceleration.gd").winter()
	if native != null and native.call("winter_section",tool,PackedVector2Array([a,b,na,nb]),points,uv_cache,_winter_drift_noise,_winter_pack_noise): return
	# Compact ploughed crown and a broad downhill apron which sinks into terrain.
	var rows: Array[Dictionary] = [_winter_bank_row(a,na,points,uv_cache),_winter_bank_row(b,nb,points,uv_cache)]
	for band: int in range(11):
		for face: Array in [[Vector2i(0,band),Vector2i(1,band+1),Vector2i(1,band)],[Vector2i(0,band),Vector2i(0,band+1),Vector2i(1,band+1)]]:
			# Spline outer/hole contours and joined primitives can traverse the
			# bank in opposite directions. Back faces flip the supplied smooth
			# normals in the double-sided shader, exposing a dark underside.
			var p: Vector3 = rows[face[0].x].vertices[face[0].y]
			var q: Vector3 = rows[face[1].x].vertices[face[1].y]
			var r: Vector3 = rows[face[2].x].vertices[face[2].y]
			if (r-p).cross(q-p).y < 0.0: face = [face[0],face[2],face[1]]
			for corner: Vector2i in face:
				var row: Dictionary = rows[corner.x]
				tool.set_normal(row.normals[corner.y])
				tool.set_uv(Vector2(row.fractions[corner.y],0.0))
				tool.set_uv2(row.uvs[corner.y])
				tool.set_color(row.color)
				tool.add_vertex(row.vertices[corner.y])


func _winter_bridge_end(pieces: Array, index: int, endpoint: int, topology: Dictionary) -> bool:
	var bridge: bool = false
	for match: Array in RoadPieces._matches(topology,index,endpoint):
		# Ground continues at a junction/underpass: keep its normal banks.
		if pieces[int(match[0])].kind != "bridge": return false
		bridge = true
	return bridge

func _winter_bank_end_fade(along: float, cache: Dictionary) -> float:
	if not cache.get("bridge_fade_start",false) and not cache.get("bridge_fade_end",false): return 1.0
	var length: float = float(cache.bridge_fade_length)
	var reach: float = minf(4.0,maxf(0.01,length*0.45))
	var fade: float = 1.0
	if cache.get("bridge_fade_start",false): fade *= smoothstep(0.0,reach,along)
	if cache.get("bridge_fade_end",false): fade *= smoothstep(0.0,reach,length-along)
	return fade

func _winter_bank_row(anchor: Vector2, outward: Vector2, points: PackedVector2Array, cache: Dictionary) -> Dictionary:
	var native: RefCounted = preload("res://track/geometry_acceleration.gd").winter()
	if native != null:
		var result: Dictionary = native.call("winter_row",anchor,outward,points,cache,_winter_drift_noise,_winter_pack_noise)
		if not result.is_empty(): return result
	# Samples concentrate on the compacted face, rather than its buried apron.
	# Exact inputs/attributes are cached only inside this authored road piece.
	var key := Vector4(anchor.x,anchor.y,outward.x,outward.y)
	if cache.has(key): return cache[key]
	if not cache.has(anchor): cache[anchor] = _sand_coordinates(anchor,points)
	var end_fade: float = _winter_bank_end_fade(Vector2(cache[anchor]).x,cache)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var fractions := PackedFloat32Array([0.0,0.08,0.16,0.24,0.32,0.40,0.48,0.56,0.64,0.75,0.87,1.0])
	var tangent: Vector2 = outward.normalized().orthogonal()
	# The same three anchor profiles serve every sample and normal in this
	# row. Retain 64-bit values so this reuse preserves exact mesh buffers.
	var shape: PackedFloat64Array = _winter_bank_shape(anchor)
	var left_anchor: Vector2 = anchor-tangent*0.16
	var right_anchor: Vector2 = anchor+tangent*0.16
	var left_shape: PackedFloat64Array = _winter_bank_shape(left_anchor)
	var right_shape: PackedFloat64Array = _winter_bank_shape(right_anchor)
	var left_fade: float = end_fade
	var right_fade: float = end_fade
	if end_fade < 1.0:
		if not cache.has(left_anchor): cache[left_anchor] = _sand_coordinates(left_anchor,points)
		if not cache.has(right_anchor): cache[right_anchor] = _sand_coordinates(right_anchor,points)
		left_fade = _winter_bank_end_fade(Vector2(cache[left_anchor]).x,cache)
		right_fade = _winter_bank_end_fade(Vector2(cache[right_anchor]).x,cache)
	for t: float in fractions:
		var offset: float = _winter_shape_offset(shape,t)
		var point: Vector2 = anchor+outward*offset
		var height: float = _winter_shape_height(anchor,t,outward,shape)
		# Match normals to the mesh sample footprint. Infinitesimal noise
		# derivatives exaggerate grooves the geometry cannot actually resolve.
		var slope: float = (_winter_shape_height(anchor,t+0.06,outward,shape)-_winter_shape_height(anchor,t-0.06,outward,shape))/(_winter_shape_offset(shape,t+0.06)-_winter_shape_offset(shape,t-0.06))
		var left_height: float = _winter_shape_height(left_anchor,t,outward,left_shape)
		var right_height: float = _winter_shape_height(right_anchor,t,outward,right_shape)
		if end_fade < 1.0:
			height = lerpf(-0.065,height,end_fade)
			slope *= end_fade
			left_height = lerpf(-0.065,left_height,left_fade)
			right_height = lerpf(-0.065,right_height,right_fade)
		var along: float = (right_height-left_height)/0.32
		var gradient: Vector2 = outward.normalized()*slope+tangent*along
		normals.append(Vector3(-gradient.x,1.0,gradient.y).normalized())
		if not cache.has(point): cache[point] = _sand_coordinates(point,points)
		uvs.append(cache[point])
		vertices.append(VisualGeometry.world(point)+Vector3.UP*height)
	var row: Dictionary = {"vertices":vertices,"normals":normals,"uvs":uvs,"fractions":fractions,"color":Color(absf(Vector2(cache[anchor]).y)/32.0+0.5/255.0,0,0,1)}
	cache[key] = row
	return row

func _winter_pile_height(anchor: Vector2, t: float, outward: Vector2 = Vector2.RIGHT) -> float:
	return _winter_shape_height(anchor,t,outward,_winter_bank_shape(anchor))

func _winter_shape_height(anchor: Vector2, t: float, outward: Vector2, shape: PackedFloat64Array) -> float:
	# Independent variation across AND along the bank prevents comb-like ridges.
	# This field is baked into the mesh once; the material does not run noise.
	var broad: float = shape[3]
	var point: Vector2 = anchor+outward*_winter_shape_offset(shape,t)
	# Uneven packed cells form interlocking fragments rather than smooth
	# periodic noise humps; low-frequency drift still supplies the bulk.
	var packed: float = clampf((_winter_pack_noise.get_noise_2dv(point)+1.0)*1.5,0.0,1.0)
	# A steep plough face supports a broken, broad upper shelf. A symmetric
	# hill profile produces the rejected row of inflated rounded cushions.
	var peak: float = 0.24+broad*0.06
	var profile: float = smoothstep(0.0,peak,t)*(1.0-smoothstep(peak+0.15,0.95,t))
	var crest: float = 0.74+broad*0.18+packed*0.22
	var base: float = lerpf(0.018,-0.065,smoothstep(0.65,1.0,t))
	return base+crest*profile


func _winter_deposit(tool: SurfaceTool, anchor: Vector2, outward: Vector2, occupied: Dictionary) -> void:
	var center: Vector2 = anchor+outward*0.95
	var key := Vector2i(floori(center.x/2.7),floori(center.y/2.7))
	if occupied.has(key) or occupied.size() >= 80: return
	var seed_value: int = absi(key.x*73856093 ^ key.y*19349663)
	if seed_value%5 == 0: return
	occupied[key] = true
	# Unequal buried fragments occupy irregular patches of the bank face.
	# No evenly spaced triplets and no identical rounded caps.
	for lobe: int in range(2+seed_value%2):
		_winter_deposit_lobe(tool,anchor,outward,seed_value+lobe*23,lobe)


func _winter_deposit_lobe(tool: SurfaceTool, anchor: Vector2, outward: Vector2, seed_value: int, lobe: int) -> void:
	var t: float = 0.12+float(seed_value%41)/41.0*0.48
	var shifted: Vector2 = anchor+outward.normalized().orthogonal()*(float((seed_value/41)%37)/37.0-0.5)*1.8
	var center: Vector2 = shifted+outward*_winter_bank_offset(shifted,t)
	var radius: float = 0.19+float(seed_value%29)/29.0*0.30
	var height: float = 0.16+float((seed_value/29)%31)/31.0*0.20
	var origin: Vector3 = VisualGeometry.world(center)+Vector3.UP*_winter_pile_height(shifted,t,outward)
	var lower := PackedVector3Array()
	var upper := PackedVector3Array()
	var sides: int = 5+seed_value%3
	var turn: float = float(seed_value%101)*0.0622
	var stretch: float = 0.60+float((seed_value/31)%19)/19.0*0.85
	var bank_span: float = (_winter_bank_offset(shifted,t+0.01)-_winter_bank_offset(shifted,t-0.01))/0.02
	var tangent: Vector2 = outward.normalized().orthogonal()
	for i: int in range(sides):
		var angle: float = TAU*float(i)/sides+turn
		var irregular: float = 0.70+float(absi(seed_value ^ (i*92821))%97)/97.0*0.55
		var radial := Vector3(cos(angle)*radius*irregular,0,sin(angle)*radius*irregular*stretch)
		# Each fragment grows out of its actual slope: its foot is never a
		# horizontal floating ring or a repeated dark notch in the bank.
		var delta2 := Vector2(radial.x,-radial.z)
		var sample_anchor: Vector2 = shifted+tangent*delta2.dot(tangent)
		var sample_t: float = clampf(t+delta2.dot(outward.normalized())/bank_span,0.0,1.0)
		var foot: float = _winter_pile_height(sample_anchor,sample_t,outward)
		lower.append(VisualGeometry.world(center)+radial+Vector3.UP*(foot-0.04))
		var bevel: float = 0.60+float(absi(seed_value ^ (i*19391))%83)/83.0*0.27
		upper.append(origin+radial*bevel+Vector3(radius*0.13,height*(0.73+bevel*0.14)+(foot-origin.y)*bevel,-radius*0.1))
	var top: Vector3 = origin+Vector3(radius*0.19,height*0.93,-radius*0.14)
	for i: int in range(sides):
		var j: int = (i+1)%sides
		for face: Array in [[lower[i],lower[j],upper[j]],[lower[i],upper[j],upper[i]],[upper[i],upper[j],top]]:
			var normal: Vector3 = (Vector3(face[2])-Vector3(face[0])).cross(Vector3(face[1])-Vector3(face[0])).normalized()
			for point: Vector3 in face:
				var delta: Vector3 = point-origin
				var soft: Vector3 = Vector3(delta.x/(radius*radius),maxf(0.35,delta.y/height)/height,delta.z/(radius*radius*stretch*stretch)).normalized()
				tool.set_normal(soft.lerp(normal,0.12).normalized())
				tool.set_uv(Vector2(0.65,0.0))
				tool.set_uv2(Vector2.ZERO)
				tool.add_vertex(point)

func _commit_creator_road(tool: SurfaceTool, color: Color, mask: Texture2D, road_mask: Texture2D, extent: Vector2, gravel: bool = false, grass: bool = false, kerb: bool = false, asphalt_surface: bool = false, edge_fringe: bool = false, road_marking: bool = false, prepared_arrays: Array = [], prepared_relief: String = "", section_arrays: Array = []) -> void:
	if _capture_road_arrays and road_sections != null and not _section_commit:
		var raw: Array = tool.commit_to_arrays() if section_arrays.is_empty() else section_arrays
		for section: Array in preload("res://editor/road_sections.gd").split(raw):
			if _cpu_cancelled(): return
			if editor_road_update.has("tiles") and not editor_road_update.tiles.has(preload("res://editor/road_update.gd").tile_of(section)): continue
			var key: String = "normalize/"+preload("res://editor/road_sections.gd").digest([theme_id,section,color,gravel,grass,kerb,asphalt_surface,edge_fringe,road_marking]) if retain_section_work else ""
			var cached: Variant = road_sections.read(key) if retain_section_work else null
			if cached is Array:
				for source: Dictionary in cached:
					var part: Dictionary = source.duplicate()
					part.arguments = source.arguments.duplicate(); part.arguments[1] = extent
					_prepared_road_parts.append(part)
				continue
			var first: int = _prepared_road_parts.size()
			# Normalization consumes unindexed triangle corners. Indexed inputs
			# still need expansion to retain the original corner order.
			var local: SurfaceTool
			var corners: Array = section
			if section[Mesh.ARRAY_INDEX] != null:
				local = SurfaceTool.new()
				local.begin(Mesh.PRIMITIVE_TRIANGLES)
				preload("res://editor/road_sections.gd").append_arrays(local,section)
				corners = local.commit_to_arrays()
			_section_commit = true
			await _commit_creator_road(null,color,mask,road_mask,extent,gravel,grass,kerb,asphalt_surface,edge_fringe,road_marking,[],"",corners)
			_section_commit = false
			if _cpu_cancelled(): return
			if retain_section_work: road_sections.write(key,_prepared_road_parts.slice(first).duplicate(true))
		return

	var solid: bool = asphalt_surface and not edge_fringe and ground_support != null and ground_support.lift > 0.0
	var grass_shoulder: bool = gravel and theme_id == "pine" and ground_support != null and ground_support.lift > 0.0
	# Polygon triangulation and edge strips can have opposite winding. All
	# these surfaces are horizontal: normalize clockwise top faces and use
	# explicit up normals instead of inferring lighting from polygon order.
	if prepared_arrays.is_empty():
		var arrays: Array
		if _capture_road_arrays:
			arrays = EDITOR_ROADS.unpack_intermediate(tool.commit_to_arrays() if section_arrays.is_empty() else section_arrays,(theme_id == "desert" and gravel) or solid or grass_shoulder)
		else:
			var source: ArrayMesh = tool.commit()
			arrays = source.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var uv := PackedVector2Array()
		if arrays[Mesh.ARRAY_TEX_UV] != null: uv = arrays[Mesh.ARRAY_TEX_UV]
		var uv2 := PackedVector2Array()
		if arrays[Mesh.ARRAY_TEX_UV2] != null: uv2 = arrays[Mesh.ARRAY_TEX_UV2]
		var vertex_colors := PackedColorArray()
		if arrays[Mesh.ARRAY_COLOR] != null: vertex_colors = arrays[Mesh.ARRAY_COLOR]
		var native: RefCounted = preload("res://track/geometry_acceleration.gd").roads()
		if native != null and not _menu_slices:
			prepared_arrays = native.call("road_finish",arrays,{"solid":solid,"grass":grass_shoulder,"desert_gravel":theme_id == "desert" and gravel,"asphalt":asphalt_surface,"fringe":edge_fringe},_cpu_cancelled)
			if _cpu_cancelled(): return
		if prepared_arrays.is_empty():
			var flat := SurfaceTool.new()
			flat.begin(Mesh.PRIMITIVE_TRIANGLES)
			for triangle: int in range(0,vertices.size(),3):
				if _menu_yield_due():
					if not await _yield_build(): return
				var order: Array[int] = [triangle,triangle+1,triangle+2]
				var face: Vector3 = (vertices[triangle+2]-vertices[triangle]).cross(vertices[triangle+1]-vertices[triangle]).normalized()
				if (vertices[order[1]]-vertices[order[0]]).cross(vertices[order[2]]-vertices[order[0]]).y > 0.0:
					order = [triangle,triangle+2,triangle+1]
				for index: int in order:
					flat.set_normal(normals[index] if grass_shoulder and not normals.is_empty() else (normals[index] if not normals.is_empty() else face) if solid and absf(face.y) < 0.99999 else face if asphalt_surface and not edge_fringe and absf(face.y) < 0.5 else normals[index] if theme_id == "desert" and gravel and not normals.is_empty() and not uv.is_empty() and uv[index].x < -0.5 else Vector3.UP)
					if not uv.is_empty(): flat.set_uv(uv[index])
					if not uv2.is_empty(): flat.set_uv2(uv2[index])
					if not vertex_colors.is_empty(): flat.set_color(vertex_colors[index])
					flat.add_vertex(vertices[index])
			if theme_id == "desert" and gravel: flat.index()
			prepared_arrays = flat.commit_to_arrays()
	await _submit_road(prepared_arrays,color,mask,road_mask,extent,gravel,grass,kerb,asphalt_surface,edge_fringe,road_marking,prepared_relief)

func _submit_road(prepared_arrays: Array, color: Color, mask: Texture2D, road_mask: Texture2D, extent: Vector2, gravel: bool, grass: bool, kerb: bool, asphalt_surface: bool, edge_fringe: bool, road_marking: bool, prepared_relief: String) -> void:
	var part: Dictionary = {"role":"road","arrays":prepared_arrays,"arguments":[color,extent,gravel,grass,kerb,asphalt_surface,edge_fringe,road_marking]}
	if _section_commit: part["tile"] = preload("res://editor/road_update.gd").tile_of(prepared_arrays)
	_prepared_road_parts.append(part)

func _build_kerbs(track: NativeTrack, prepared_arrays: Array = []) -> void:
	if theme_id == "winter": return # Ploughed snow covers the retained canonical kerbs.
	if track.kerbs.triangles.is_empty(): return
	if theme_id == "desert" and not track.metadata.get("creator_document",{}).get("pieces",[]).is_empty(): return
	if prepared_arrays.is_empty():
		var document: Dictionary = track.metadata.get("creator_document",{})
		var triangles: Array[Dictionary] = track.kerbs.triangles
		var pieces: Array = document.get("pieces",[])
		var fair: bool = pieces.size() > 1
		if pieces.size() == 1 and pieces[0].kind not in ["spline","bridge"]:
			fair = VisualRoadJoin._base_shape(pieces,0,0.0,RoadPieces.prepare_endpoints(pieces)).swept
		# Ordinary solitary pieces retain their canonical kerb; folded ones need
		# the same exposed cosmetic border as their road surface.
		if fair and document.get("base_track","") == "" and document.get("surface","asphalt") != "dirt":
			triangles = await preload("res://track/visual_road_join.gd").kerb_triangles(document,_yield_build if _menu_slices else Callable(),road_sections if retain_section_work else null,editor_road_update)
			if _menu_slices and not _build_is_current(): return
		if triangles.is_empty(): return
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for triangle: Dictionary in triangles:
			if _menu_yield_due():
				if not await _yield_build(): return
			var vertices := PackedVector3Array()
			for i: int in range(3):
				var point: Vector3 = VisualGeometry.world(triangle.points[i])
				var height: float = triangle.heights[i]
				if theme_id == "desert":
					# Keep the canonical footprint; irregular low sand crowns are cosmetic.
					var rough: float = sin(point.x*8.1+point.z*3.7)*sin(point.z*9.3-point.x*2.1)
					height *= 1.25+rough*0.55
				vertices.append(point+Vector3.UP*(0.018+height+(ROAD_HEIGHT.RISE if ROAD_HEIGHT.is_asphalt(track) else 0.0)))
			var normal: Vector3 = (vertices[2]-vertices[0]).cross(vertices[1]-vertices[0]).normalized()
			var order: Array = [0,1,2] if normal.y >= 0.0 else [0,2,1]
			if normal.y < 0.0: normal = -normal
			for i: int in order:
				tool.set_normal(normal)
				tool.set_uv(triangle.uv[i])
				tool.add_vertex(vertices[i])
		prepared_arrays = tool.commit_to_arrays()
	await _submit_kerbs(track,prepared_arrays)

func _submit_kerbs(track: NativeTrack, prepared_arrays: Array) -> void:
	_prepared_road_parts.append({"role":"kerb","arrays":prepared_arrays})

func _commit_winter_bank(tool: SurfaceTool, mask: Texture2D, extent: Vector2, road_mask: Texture2D, prepared_arrays: Array = []) -> void:
	if prepared_arrays.is_empty():
		tool.index()
		prepared_arrays = tool.commit_to_arrays()
	await _submit_winter_bank(prepared_arrays,mask,extent,road_mask)

func _submit_winter_bank(prepared_arrays: Array, mask: Texture2D, extent: Vector2, road_mask: Texture2D) -> void:
	_prepared_road_parts.append({"role":"winter","arrays":prepared_arrays})
