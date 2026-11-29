class_name TrackCompiler
extends RefCounted
## Pure bounded compiler; native surface cells drive both simulation and art.

const VERSION: String = "creator-compiler-27"
const CELL_SIZE: float = 0.5
static var bases: Dictionary = {}
const PREPARED = preload("res://editor/prepared_track_cache.gd")
const APPEND_RASTER = preload("res://editor/road_append_raster.gd")



static func compile(document: Dictionary, preview_cache: Dictionary = {}, cancelled: Callable = Callable()) -> NativeTrack:
	if _cancelled(cancelled): return null
	if not TrackDocument.validate(document).is_empty():
		return null
	# Desert road beds are compacted sand regardless of the saved road option.
	if document.theme == "desert":
		document = document.duplicate(true)
		document.surface = "asphalt" # Structural road cell; biome supplies material/traction.
		if not document.layout.is_empty(): document.layout.surface = "asphalt"
	if preview_cache.get("enabled",false):
		var retained: NativeTrack = PREPARED.restore(document,preview_cache)
		if retained != null: return retained
	var base: NativeTrack
	if document.base_track != "":
		if not bases.has(document.base_track):
			if bases.size() >= 2: bases.clear()
			bases[document.base_track] = NativeTrack.read("res://resources/tracks/"+document.base_track+".json")
		base = bases[document.base_track]
	var cell_size: float = base.cell_size if base != null else CELL_SIZE
	var samples: Dictionary = TrackDocument.route_data(document)
	var route: PackedVector2Array = samples.points
	var widths: PackedFloat32Array = samples.widths
	# Put the start/finish on the outgoing road beyond a sharp apex.
	if document.corners[0] == "sharp":
		var offset: int = mini(8, maxi(1, floori(Vector2(document.points[0][0],document.points[0][1]).distance_to(Vector2(document.points[1][0],document.points[1][1]))*0.5)))
		route = route.slice(offset) + route.slice(0,offset)
		widths = widths.slice(offset) + widths.slice(0,offset)
	if document.has("start_line"):
		var start_route: Dictionary = CreatorStartLine.route_from_start(route,widths,document.start_line)
		route = start_route.points
		widths = start_route.widths
	var road_samples: Dictionary = {"points":PackedVector2Array(),"widths":PackedFloat32Array()}
	if not document.layout.is_empty(): road_samples = TrackDocument.route_data(document.layout)
	var road_route: PackedVector2Array = road_samples.points
	var road_widths: PackedFloat32Array = road_samples.widths
	var section_key: Array = [document.pieces,document.surface,document.theme]
	var cache_sections: bool = preview_cache.get("enabled",false)
	var previous_key: Array = preview_cache.get("sections_key",[])
	var old_sections: Array = preview_cache.get("sections",[])
	var old_partners: Array = preview_cache.get("section_partners",[])
	var append_only: bool = previous_key.size() == 3 and old_sections.size() < document.pieces.size() and old_partners.size() == old_sections.size()*2 and previous_key.slice(1) == section_key.slice(1) and previous_key[0] == document.pieces.slice(0,old_sections.size())
	var changed_sections := PackedInt32Array()
	var sections: Array[Dictionary] = []
	var bridges: Array = []
	var topology: Dictionary = {}
	if previous_key == section_key:
		sections.assign(preview_cache.sections)
		bridges = preview_cache.bridges.duplicate(true)
	else:
		topology = RoadPieces.prepare_endpoints(document.pieces)
		topology.compiled_sections = {}
		for piece_index: int in range(document.pieces.size()):
			if _cancelled(cancelled): return null
			var piece: Dictionary = document.pieces[piece_index]
			var mouth: int = piece_index*2
			var reused: bool = append_only and piece_index < old_sections.size() and old_partners[mouth] == topology.partners[mouth] and old_partners[mouth+1] == topology.partners[mouth+1]
			var geometry: Dictionary
			if reused:
				geometry = old_sections[piece_index].geometry
				sections.append(old_sections[piece_index])
			else:
				geometry = RoadPieces.section_geometry(document.pieces,piece_index,topology)
				changed_sections.append(piece_index)
				var section: Dictionary = {"points":geometry.points,"widths":geometry.widths,"width":float(piece.width),"bridge":piece.kind == "bridge","surface":RoadPieces.material(piece,document)}
				if cache_sections:
					var bounds := Rect2(geometry.points[0],Vector2.ZERO)
					for point: Vector2 in geometry.points: bounds = bounds.expand(point)
					section.bounds = bounds.grow(_raster_radius(geometry.widths))
					section.geometry = geometry
				sections.append(section)
			topology.compiled_sections[piece_index] = geometry
			if piece.kind == "bridge":
				var span: Dictionary = piece.duplicate(true)
				if RoadPieces.has_materials(document): span.surface = RoadPieces.material(piece,document)
				else: span.erase("surface")
				bridges.append(span)
		if cache_sections:
			preview_cache.sections_key = section_key.duplicate(true)
			preview_cache.sections = sections; preview_cache.bridges = bridges.duplicate(true)
			preview_cache.section_partners = topology.partners
	var radius: float = widths[0] * 0.5
	var extent := Vector2.ZERO
	for point: Vector2 in route + road_route:
		extent.x = maxf(extent.x, absf(point.x))
		extent.y = maxf(extent.y, absf(point.y))
	for section: Dictionary in sections:
		for point: Vector2 in section.points: extent = extent.max(point.abs()+Vector2.ONE*float(section.width)*0.5)
	for object: Dictionary in document.get("objects",[]):
		var point := Vector2(object.position[0],object.position[1])
		extent = extent.max(point.abs()+CreatorObjects.size_of(object))
	for stroke: Dictionary in document.paint:
		for p: Array in stroke.points: extent = extent.max(Vector2(p[0],p[1]).abs()+Vector2.ONE*float(stroke.width)*0.5)
	extent = (extent + Vector2.ONE * (float(Array(widths).max())*0.5 + 12.0)).ceil()
	if base != null: extent = base.half_extent
	var grid := Vector2i(roundi(extent.x * 2.0 / cell_size), roundi(extent.y * 2.0 / cell_size))
	var cells := PackedInt32Array()
	var paint_exclusion := PackedByteArray()
	var terrain_objects: Array = []
	for object: Dictionary in document.objects:
		if object.kind in ["dirt","water"]: terrain_objects.append(object)
	var raster_key: Array = [document.base_track,base.content_hash if base != null else "",grid,extent,cell_size,document.layout,document.pieces,document.surface,document.paint,terrain_objects]
	var old_raster: Array = preview_cache.get("key",[])
	var local: Dictionary = {}
	if append_only and old_raster.size() == raster_key.size() and old_raster[6] == previous_key[0] and not RoadPieces.has_materials(document):
		var previous_grid: Vector2i = old_raster[2]
		if document.paint.is_empty() or preview_cache.paint_exclusion.size() == previous_grid.x*previous_grid.y:
			local = APPEND_RASTER.plan(raster_key,old_raster,old_sections,sections,changed_sections)
	if raster_key == old_raster:
		cells = preview_cache.cells.duplicate()
		paint_exclusion = preview_cache.get("paint_exclusion",PackedByteArray()).duplicate()
	elif not local.is_empty():
		var dirty: Rect2i = local.dirty
		var patch := PackedInt32Array()
		patch.resize(dirty.get_area())
		patch.fill(1)
		var patch_extent: Vector2 = extent-Vector2(dirty.position)*cell_size
		var patch_mask := PackedInt32Array()
		if not document.paint.is_empty(): patch_mask = patch.duplicate()
		_stamp_objects({"objects":terrain_objects},patch,dirty.size,patch_extent,cell_size,true)
		var road_kind: int = 2 if document.layout.get("surface",document.surface) == "dirt" else 0
		if dirty.has_area() and not road_route.is_empty():
			_raster_road(road_route,road_widths,road_kind,patch,dirty.size,patch_extent,cell_size,true,patch_mask,cancelled)
		for index: int in local.sections:
			if _cancelled(cancelled): return null
			var section: Dictionary = sections[index]
			_raster_road(section.points,section.widths,2 if section.surface == "gravel" else 0,patch,dirty.size,patch_extent,cell_size,false,patch_mask,cancelled)
		var patch_exclusion := PackedByteArray()
		if dirty.has_area() and not document.paint.is_empty():
			patch_exclusion = _paint(document.paint,patch,dirty.size,patch_extent,cell_size,patch_mask,cancelled)
		if _cancelled(cancelled): return null
		cells = APPEND_RASTER.apply(preview_cache.cells,old_raster[2],grid,local,patch,1)
		if document.paint.is_empty(): paint_exclusion.resize(cells.size())
		else: paint_exclusion = APPEND_RASTER.apply(preview_cache.paint_exclusion,old_raster[2],grid,local,patch_exclusion,0)
	else:
		# A raster hit already has complete cells, and a base track supplies its
		# own grid. Allocate a fresh filled grid only for an uncached blank map.
		if base != null: cells = base.cells.duplicate()
		else:
			cells.resize(grid.x * grid.y)
			cells.fill(1)
		var road_mask: PackedInt32Array = cells.duplicate()
		_stamp_objects(document,cells,grid,extent,cell_size,true)
		var road_kind: int = 2 if document.layout.get("surface",document.surface) == "dirt" else 0
		_raster_road(road_route,road_widths,road_kind,cells,grid,extent,cell_size,true,road_mask,cancelled)
		for section: Dictionary in sections:
			if section.bridge: continue
			var section_widths: PackedFloat32Array = section.widths
			_raster_road(section.points,section_widths,2 if section.surface == "gravel" else 0,cells,grid,extent,cell_size,false,road_mask,cancelled)
		if RoadPieces.has_materials(document): RoadPieces.stamp_materials(document,cells,grid,extent,cell_size,0.0,road_mask,cancelled)
		paint_exclusion = _paint(document.paint,cells,grid,extent,cell_size,road_mask,cancelled)
		if _cancelled(cancelled): return null
	if preview_cache.get("enabled",false) and raster_key != old_raster:
		preview_cache.key = raster_key.duplicate(true)
		preview_cache.cells = cells.duplicate()
		preview_cache.paint_exclusion = paint_exclusion.duplicate()
		if preview_cache.get("measure_append",false):
			preview_cache["append_metrics"] = {"rebuilt_sections":changed_sections.size(),"raster_sections":local.get("sections",sections).size(),"raster_cells":local.dirty.get_area() if not local.is_empty() else cells.size(),"grid_cells":cells.size(),"local":not local.is_empty()}
	var scenery_cells: PackedInt32Array = cells.duplicate()
	var puddle_substrate: Dictionary = {}
	_stamp_objects(document,cells,grid,extent,cell_size,false,puddle_substrate)
	var deck := PackedInt32Array()
	if base != null: deck = base.deck_cells.duplicate()
	else:
		deck.resize(cells.size())
		deck.fill(-1)
	CreatorBridges.stamp(bridges,cells,deck,grid,extent,cell_size)
	if _cancelled(cancelled): return null
	var scenery: Array = CreatorScenery.generate(document,scenery_cells,deck,grid,extent,cell_size)
	_stamp_objects({"objects":scenery},cells,grid,extent,cell_size,false)
	# A distant perimeter makes the finite authoring area explicit and keeps
	# accidental off-course driving recoverable with the ordinary restart.
	if base == null: _stamp_perimeter(cells,grid)
	var surfaces: Array = _surface_runs(cells,grid)
	var route_data: Array = []
	for point: Vector2 in route:
		route_data.append([point.x,point.y])
	var checkpoints: Array = []
	for fraction: float in [0.20,0.40,0.60,0.80]:
		var index: int = floori(route.size()*fraction)
		var center: Vector2 = route[index]
		var tangent: Vector2 = (route[(index+1)%route.size()]-center).normalized()
		var side := Vector2(tangent.y,-tangent.x)
		var half: Vector2 = side.abs() * widths[index]*0.5 + tangent.abs() * 1.5
		checkpoints.append([center.x-half.x,center.y-half.y,half.x*2.0,half.y*2.0])
	var forward: Vector2 = (route[1]-route[0]).normalized()
	var finish_center: Vector2 = route[0]
	var frame: Dictionary = RoadPieces.road_frame(document.pieces,finish_center,forward,topology)
	if not frame.is_empty():
		forward = frame.tangent
		finish_center = frame.point
		radius = float(frame.width)*0.5
	var heading: float = atan2(forward.x,forward.y)
	var data: Dictionary = {"schema":"surface-grid-v2", "identity":"creator_"+document.id, "name":document.name, "title":document.name, "version":VERSION,
		"scenery_objects":scenery, "theme":document.theme, "creator_document":document.duplicate(true), "cell_size":cell_size, "grid_size":[grid.x,grid.y],
		"origin":[-extent.x,extent.y], "car_width_m":1.584, "representative_width_m":document.width,
		"surfaces":surfaces, "deck":[], "bridges":[], "spawn":route_data[0], "spawn_heading":heading,
		"finish":{"center":[finish_center.x,finish_center.y],"half_width":radius,"heading":heading,"basis":"creator route origin"},
		"route":route_data,"route_widths":Array(widths),"checkpoints":checkpoints, "debug":{"blocks":[]},
		"provenance":{"source":"local creator","use":"original route with built-in track kit"}}
	if base != null:
		data.deck = base.metadata.deck.duplicate(true)
		data.bridges = base.metadata.bridges.duplicate(true)
		if not document.route_override and not document.has("start_line"):
			for key: String in ["route","checkpoints","spawn","spawn_heading","finish"]: data[key] = base.metadata[key]
	if not bridges.is_empty():
		data["creator_bridges"] = bridges
		data["legacy_deck"] = base.metadata.deck.duplicate(true) if base != null else []
		data.deck = CreatorBridges.rectangles(deck,grid)
	data.provenance["base_track"] = document.base_track
	data.provenance["base_hash"] = base.content_hash if base != null else ""
	if _cancelled(cancelled): return null
	var compiled: NativeTrack = NativeTrack.from_data(data,document_hash(document,str(data.provenance.base_hash)),cells,deck,paint_exclusion,cancelled)
	if _cancelled(cancelled): return null
	if compiled != null: compiled.puddle_substrate = puddle_substrate
	if compiled != null and not topology.is_empty():
		compiled.set_meta("compiler_road_topology",{"pieces":document.pieces.duplicate(true),"data":topology})
	if preview_cache.get("enabled",false):
		PREPARED.remember(document,compiled,preview_cache); PREPARED.trim_auxiliary(preview_cache)
	return compiled

static func document_hash(document: Dictionary, base_hash: String) -> String:
	return (VERSION+"\n"+base_hash+"\n"+JSON.stringify(JSON.parse_string(JSON.stringify(document)),"",true)).sha256_text()

static func _surface_runs(cells: PackedInt32Array, grid: Vector2i) -> Array:
	var native: RefCounted = preload("res://track/geometry_acceleration.gd").raster()
	if native != null and native.has_method("surface_runs"):
		var runs: Array = native.surface_runs(cells,grid)
		if not runs.is_empty(): return runs
	var surfaces: Array = []
	for y: int in range(grid.y):
		var start: int = 0
		for x: int in range(1,grid.x+1):
			if x == grid.x or cells[y*grid.x+x] != cells[y*grid.x+start]:
				surfaces.append([start,y,x-start,1,cells[y*grid.x+start]])
				start = x
	return surfaces

static func _raster_radius(widths: PackedFloat32Array) -> float:
	var maximum: float = 0.0
	for width: float in widths: maximum = maxf(maximum,width)
	return maximum*0.5+1.0


static func _stamp_perimeter(cells: PackedInt32Array, grid: Vector2i) -> void:
	# Only the two border cells on each side are changed. Avoid walking the
	# entire grid on every preview compile, including cached raster hits.
	var top: int = mini(2,grid.y)
	var bottom: int = maxi(top,grid.y-2)
	for y: int in range(top):
		for x: int in range(grid.x): cells[y*grid.x+x] = 4
	for y: int in range(bottom,grid.y):
		for x: int in range(grid.x): cells[y*grid.x+x] = 4
	var left: int = mini(2,grid.x)
	var right: int = maxi(left,grid.x-2)
	for y: int in range(top,bottom):
		for x: int in range(left): cells[y*grid.x+x] = 4
		for x: int in range(right,grid.x): cells[y*grid.x+x] = 4


static func _stamp_objects(document: Dictionary, cells: PackedInt32Array, grid: Vector2i, extent: Vector2, cell_size: float, terrain: bool, puddle_substrate: Dictionary = {}) -> void:
	for object: Dictionary in document.get("objects",[]):
		if object.kind in ["tyre_stack","tyre_wall","oil","jump","speed_bump","gravel_trap"] or object.kind in CreatorCatalog.DECORATIVE or object.kind in CreatorCatalog.SOFT: continue # Runtime obstacles and drive-over props leave the underlying road intact.
		if (object.kind in ["dirt","water"]) != terrain: continue
		var center := Vector2(object.position[0],object.position[1])
		var reach: float = CreatorObjects.size_of(object).length()*0.5
		for y: int in range(maxi(0,floori((extent.y-center.y-reach)/cell_size)),mini(grid.y,ceili((extent.y-center.y+reach)/cell_size))):
			for x: int in range(maxi(0,floori((center.x-reach+extent.x)/cell_size)),mini(grid.x,ceili((center.x+reach+extent.x)/cell_size))):
				var point := Vector2((x+0.5)*cell_size-extent.x,extent.y-(y+0.5)*cell_size)
				if CreatorObjects.solid_contains(object,point):
					var index := y*grid.x+x
					if object.kind == "puddle" and cells[index] != 6:
						puddle_substrate[index] = cells[index]
					cells[index] = CreatorObjects.surface(object.kind)


static func _paint(strokes: Array, cells: PackedInt32Array, grid: Vector2i, extent: Vector2, cell_size: float, road_mask: PackedInt32Array, cancelled: Callable = Callable()) -> PackedByteArray:
	var exclusion := PackedByteArray()
	exclusion.resize(cells.size())
	if strokes.is_empty(): return exclusion
	var native: RefCounted = preload("res://track/geometry_acceleration.gd").raster()
	if native != null:
		var prepared: Array = []
		for authored: Dictionary in strokes:
			var stroke: Dictionary = authored.duplicate(true)
			stroke.points = SurfacePaint.contour(authored.points,str(authored.get("mode","free")))
			prepared.append(stroke)
		var result: Dictionary = native.call("raster_paint",prepared,{"cells":cells,"mask":road_mask,"grid":grid,"extent":extent,"cell_size":cell_size,"exclusion":exclusion},Geometry2D,cancelled)
		if _cancelled(cancelled): return PackedByteArray()
		if result.has("cells"):
			cells.resize(0); cells.append_array(result.cells)
			road_mask.resize(0); road_mask.append_array(result.mask)
			# Older native libraries still paint exactly; derive their missing mask
			# in the cancellable kerb fallback rather than publishing a partial one.
			return result.get("exclusion",PackedByteArray())
	var previous: Dictionary = {}
	for authored: Dictionary in strokes:
		if _cancelled(cancelled): return PackedByteArray()
		if authored == previous: continue
		previous = authored
		var stroke: Dictionary = SurfacePaint.prepared(authored)
		if stroke.get("mode","") == "area":
			var polygon: PackedVector2Array = SurfacePaint.contour(authored.points,"area")
			var bounds: Rect2i = SurfacePaint.cell_bounds(polygon,extent,cell_size,grid)
			for y: int in range(bounds.position.y,bounds.end.y):
				if _cancelled(cancelled): return PackedByteArray()
				for x: int in range(bounds.position.x,bounds.end.x):
					var at: int = y*grid.x+x
					if cells[at] == int(stroke.surface) and road_mask[at] == (0 if int(stroke.surface) == 0 else 1) and (stroke.get("protect_road",false) or exclusion[at] != 0): continue
					var point := Vector2((x+0.5)*cell_size-extent.x,extent.y-(y+0.5)*cell_size)
					if Geometry2D.is_point_in_polygon(point,polygon):
						if not stroke.get("protect_road",false): exclusion[at] = 1
						if not (stroke.get("protect_road",false) and road_mask[at] in [0,2]):
							cells[at] = int(stroke.surface)
							road_mask[at] = 0 if int(stroke.surface) == 0 else 1
			continue
		var radius: float = float(stroke.width)*0.5
		var visited: Dictionary = {}
		for i: int in range(stroke.points.size()):
			if i % 32 == 0 and _cancelled(cancelled): return PackedByteArray()
			var p: Array = stroke.points[i]
			var q: Array = stroke.points[maxi(0,i-1)]
			var a := Vector2(p[0],p[1])
			var b := Vector2(q[0],q[1])
			var key: Array = [a,b]
			if visited.has(key): continue
			visited[key] = true
			var lo: Vector2 = a.min(b)-Vector2.ONE*radius
			var hi: Vector2 = a.max(b)+Vector2.ONE*radius
			for y: int in range(maxi(0,floori((extent.y-hi.y)/cell_size)),mini(grid.y,ceili((extent.y-lo.y)/cell_size))):
				if _cancelled(cancelled): return PackedByteArray()
				for x: int in range(maxi(0,floori((lo.x+extent.x)/cell_size)),mini(grid.x,ceili((hi.x+extent.x)/cell_size))):
					var at: int = y*grid.x+x
					if cells[at] == int(stroke.surface) and road_mask[at] == (0 if int(stroke.surface) == 0 else 1) and (stroke.get("protect_road",false) or exclusion[at] != 0): continue
					var point := Vector2((x+0.5)*cell_size-extent.x,extent.y-(y+0.5)*cell_size)
					var delta: Vector2 = point-Geometry2D.get_closest_point_to_segment(point,a,b)
					var hit: bool = delta.length_squared() <= radius*radius if stroke.shape == "round" else maxf(absf(delta.x),absf(delta.y)) <= radius
					if hit:
						if not stroke.get("protect_road",false): exclusion[at] = 1
						if not (stroke.get("protect_road",false) and road_mask[at] in [0,2]):
							cells[at] = int(stroke.surface)
							road_mask[at] = 0 if int(stroke.surface) == 0 else 1
	return exclusion


static func _raster_road(road_route: PackedVector2Array, road_widths: PackedFloat32Array, road_kind: int, cells: PackedInt32Array, grid: Vector2i, extent: Vector2, cell_size: float, closed: bool, road_mask: PackedInt32Array = PackedInt32Array(), cancelled: Callable = Callable()) -> void:
	var native: RefCounted = preload("res://track/geometry_acceleration.gd").raster()
	if native != null:
		var result: Dictionary = native.call("raster_road",{"route":road_route,"widths":road_widths,"kind":road_kind,"cells":cells,"mask":road_mask,"grid":grid,"extent":extent,"cell_size":cell_size,"closed":closed},Geometry2D,cancelled)
		if _cancelled(cancelled): return
		if result.has("cells"):
			cells.resize(0); cells.append_array(result.cells)
			road_mask.resize(0); road_mask.append_array(result.mask)
			return
	var has_mask: bool = not road_mask.is_empty()
	var segment_count: int = road_route.size() if closed else maxi(0,road_route.size()-1)
	for i: int in range(segment_count):
		if i % 16 == 0 and _cancelled(cancelled): return
		var a: Vector2 = road_route[i]
		var b: Vector2 = road_route[(i+1) % road_route.size()]
		var radius_a: float = road_widths[i]*0.5
		var radius_b: float = road_widths[(i+1)%road_widths.size()]*0.5
		var margin: float = maxf(radius_a,radius_b) + 1.0
		var x0: int = maxi(0, floori((minf(a.x,b.x)-margin+extent.x)/cell_size))
		var x1: int = mini(grid.x-1, ceili((maxf(a.x,b.x)+margin+extent.x)/cell_size))
		var y0: int = maxi(0, floori((extent.y-maxf(a.y,b.y)-margin)/cell_size))
		var y1: int = mini(grid.y-1, ceili((extent.y-minf(a.y,b.y)+margin)/cell_size))
		for y: int in range(y0,y1+1):
			for x: int in range(x0,x1+1):
				var at: int = y*grid.x+x
				# Overlapping samples cannot change an already-painted road cell.
				# Keep other kinds (including kerbs) in the exact coverage test.
				if cells[at] == road_kind and (not has_mask or road_mask[at] == road_kind): continue
				var p := Vector2((x+0.5)*cell_size-extent.x,extent.y-(y+0.5)*cell_size)
				var closest: Vector2 = Geometry2D.get_closest_point_to_segment(p,a,b)
				var distance: float = p.distance_squared_to(closest)
				var local_radius: float = lerpf(radius_a,radius_b,clampf((closest-a).dot(b-a)/maxf(0.0001,a.distance_squared_to(b)),0,1))
				if distance <= local_radius*local_radius:
					cells[at] = road_kind
					if has_mask: road_mask[at] = road_kind
				elif distance <= (local_radius+1.0)*(local_radius+1.0):
					if cells[at] in [1,2,3] and cells[at] != road_kind: cells[at] = 5
					# Terrain objects affect cells but not the road-protection mask.
					if has_mask and road_mask[at] in [1,2,3] and road_mask[at] != road_kind: road_mask[at] = 5

static func _cancelled(callback: Callable) -> bool:
	return callback.is_valid() and callback.call()
