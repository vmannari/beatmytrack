extends RefCounted
## CPU preview work shared by cold navigation and subsequent draft revisions.
const COMPILED_BUDGET: int = 16 * 1024 * 1024

# A cold navigation submits both jobs on the main thread. The road builder
# receives the track as soon as compilation finishes. UI installation can
# then use the same track while that builder continues independently.
class EntryRoads extends RefCounted:
	var available := Semaphore.new()
	var cover_ready := Semaphore.new()
	var cover_builder: Script
	var track: NativeTrack

	func publish(compiled: NativeTrack) -> void:
		track = compiled
		available.post()

	func build(cancelled: Callable, prepare_roads: Callable) -> Dictionary:
		available.wait()
		var compiled: NativeTrack = track
		track = null
		if compiled == null or cancelled.call(): return {}
		return prepare_roads.call(cancelled,compiled)

static func start_entry(state: RefCounted, document: Dictionary, owner_name: String, owner: Node) -> void:
	if state.preview_thread != null or document.is_empty(): return
	var source: Dictionary = document.duplicate(true)
	source["creator"] = owner_name
	for cached: Dictionary in state.compiled_cache:
		if cached.document == source: return
	# Prime the CPU construction graph on the main thread before loading the
	# editor controls. The worker owns its immutable document and numeric arrays.
	state.preview_document = source
	state.preview_cancel = preload("res://editor/work_job.gd").new()
	state.preview_thread = Thread.new()
	var channel := EntryRoads.new()
	var job: RefCounted
	if not source.get("pieces",[]).is_empty():
		var roads: Script = load("res://editor/road_preparation.gd")
		roads.prepare_worker(null,true)
		job = preload("res://editor/work_job.gd").start_owned(channel.build.bind(roads.editor_worker()),owner)
	var detailed_desert: bool = source.get("theme") == "desert" and state.view.get("detailed_scenery",false)
	var error: Error = state.preview_thread.start(_entry.bind(state,source,state.preview_cancel.cancelled,channel,job,detailed_desert))
	if error != OK:
		channel.publish(null)
		state.preview_thread = null
		state.preview_document = {}
	elif detailed_desert:
		# Initialize the renderer graph on its owner thread alongside compilation.
		channel.cover_builder = load("res://track/native_track_visual.gd")
		channel.cover_ready.post()

static func _entry(state: RefCounted, source: Dictionary, cancelled: Callable, channel: EntryRoads, job: RefCounted, detailed_desert: bool) -> NativeTrack:
	var track: NativeTrack = compile(state,source,cancelled)
	if job != null and job.start_error == OK:
		if track != null and not cancelled.call(): track.editor_entry_road_job = job
		channel.publish(track)
	if track != null and detailed_desert and not cancelled.call():
		channel.cover_ready.wait()
		var cover: Dictionary = channel.cover_builder.prepare_entry_cover(track,cancelled)
		track.editor_cover_packet = cover
	return track

static func compile(editor_state: RefCounted, source: Dictionary, cancelled: Callable = Callable()) -> NativeTrack:
	# Only the single preview worker (or its joined foreground replacement)
	# accesses this bounded cache. Undo can reuse collision and route data too.
	for index: int in range(editor_state.compiled_cache.size()):
		var entry: Dictionary = editor_state.compiled_cache[index]
		if entry.document == source:
			editor_state.compiled_cache.remove_at(index); editor_state.compiled_cache.append(entry); return entry.track
	var result: NativeTrack = uncached(editor_state,source,cancelled)
	if result != null:
		var size: int = int(result.get_meta("compiled_snapshot_bytes",0))
		if size == 0: size = var_to_bytes(preload("res://editor/prepared_track_cache.gd").fields(result)).size()
		size += var_to_bytes(source).size()+var_to_bytes(result.editor_winter_cover).size()
		if size <= COMPILED_BUDGET:
			var total: int = size
			for entry: Dictionary in editor_state.compiled_cache: total += int(entry.bytes)
			while not editor_state.compiled_cache.is_empty() and (editor_state.compiled_cache.size() >= 3 or total > COMPILED_BUDGET): total -= int(editor_state.compiled_cache.pop_front().bytes)
			editor_state.compiled_cache.append({"document":source.duplicate(true),"track":result,"bytes":size})
	return result

static func uncached(editor_state: RefCounted, source: Dictionary, cancelled: Callable = Callable()) -> NativeTrack:
	if TrackDocument.validate(source).is_empty(): return with_masks(editor_state,source,cancelled)
	if not TrackDocument.validate(source,false).is_empty(): return null
	# A draft may have an unfinished lap. Render its actual map using a safe
	# preview-only route; never change the saved route or permit racing it.
	var preview_document: Dictionary = source.duplicate(true)
	var fallback: Dictionary = TrackDocument.create_default()
	for key: String in ["points","widths","corners"]: preview_document[key] = fallback[key]
	preview_document.route_override = true
	return with_masks(editor_state,preview_document,cancelled)

static func with_masks(editor_state: RefCounted, source: Dictionary, cancelled: Callable = Callable()) -> NativeTrack:
	var track: NativeTrack
	if not editor_state.compiled_cache.is_empty():
		track = preload("res://editor/object_append_preview.gd").compile(source,editor_state.compiled_cache.back().track,cancelled)
	if track == null: track = TrackCompiler.compile(source,editor_state.raster_cache,cancelled)
	if track != null:
		CreatorPreviewMasks.prepare(track,source.paint,editor_state.raster_cache)
		track.editor_ground_key = preload("res://editor/preview_ground.gd").key_for(track)
		if source.theme == "winter": track.editor_winter_cover = WinterScenery.prepare_cover(track,editor_state.raster_cache,cancelled)
		if cancelled.is_valid() and cancelled.call(): return null
		# Planning roads are prepared separately, with a distinct cache identity
		# from final racing geometry. Never join road work in a draft-save handler.
	return track
