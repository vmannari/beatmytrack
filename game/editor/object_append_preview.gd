extends RefCounted
## Reuse an immutable custom road when appended props only add solid cells.
## Paint, bridges, generated scenery and a growing grid keep their full paths.
const PREPARED = preload("res://editor/prepared_track_cache.gd")

static func compile(document: Dictionary, before: NativeTrack, cancelled: Callable) -> NativeTrack:
	if before == null or document.base_track != "" or document.pieces.is_empty(): return null
	if document.theme == "winter" or not before.creator_bridges.is_empty(): return null
	if document.theme == "pine" and document.get("automatic_scenery",true): return null
	var previous: Dictionary = before.metadata.get("creator_document",{})
	if previous.size() != document.size(): return null
	for key: String in document:
		if key != "objects" and (not previous.has(key) or document[key] != previous[key]): return null
	var old: Array = previous.objects
	var all_objects: Array = document.objects
	if old.size() >= all_objects.size() or old != all_objects.slice(0,old.size()): return null
	var added: Array = all_objects.slice(old.size())
	var margin: float = float(Array(before.route_widths).max())*0.5+12.0
	for object: Dictionary in added:
		if CreatorObjects.surface(object.kind) not in [4,7] and object.kind not in CreatorCatalog.DECORATIVE and object.kind not in CreatorCatalog.SOFT: return null
		var position := Vector2(object.position[0],object.position[1])
		var required: Vector2 = (position.abs()+CreatorObjects.size_of(object)+Vector2.ONE*margin).ceil()
		if required.x > before.half_extent.x or required.y > before.half_extent.y: return null
	if cancelled.is_valid() and cancelled.call(): return null
	var result: NativeTrack = PREPARED.copy_track(before)
	var grid := Vector2i(result.grid_width,result.grid_height)
	TrackCompiler._stamp_objects({"objects":added},result.cells,grid,result.half_extent,result.cell_size,false)
	result.rectangles = TrackCompiler._surface_runs(result.cells,grid)
	result.metadata.surfaces = result.rectangles
	result.metadata.creator_document = document.duplicate(true)
	result.hazard_objects = result.metadata.creator_document.objects
	result.speed_bump_objects = []
	for object: Dictionary in result.hazard_objects:
		if object.kind == "speed_bump": result.speed_bump_objects.append(object)
	result.tyre_origins = LooseTyres.positions(document)
	result.kerbs.block_solids(result.cells,cancelled)
	result._race_gates.clear()
	result.content_hash = TrackCompiler.document_hash(document,str(result.metadata.provenance.base_hash))
	result.compiled_content_hash = result.content_hash
	return null if cancelled.is_valid() and cancelled.call() else result
