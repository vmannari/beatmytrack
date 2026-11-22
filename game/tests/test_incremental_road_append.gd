extends SceneTree

const PREPARED = preload("res://editor/prepared_track_cache.gd")
const ROAD_PREPARATION = preload("res://editor/road_preparation.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ",description)

func straight(at: Vector2, direction: float, length: float, width: float = 8.0) -> Dictionary:
	var piece: Dictionary = RoadPieces.create("straight",at,direction,width)
	piece.length = length
	return piece

func dense(count: int) -> Dictionary:
	var doc: Dictionary = TrackDocument.create_blank()
	doc.id = "append_density"
	doc["automatic_scenery"] = false
	# Give the fixtures identical grid extents at all three section counts.
	doc.pieces.append(straight(Vector2(100,102),180.0,12.0))
	for lane: int in range(8):
		for slot: int in range(10):
			if doc.pieces.size() >= count: return doc
			doc.pieces.append(straight(Vector2(-85+17*slot,-85+22*lane),0.0,17.0))
	return doc

func comparison(label: String, before: Dictionary, additions: Array, expected_local: bool, measure: bool = false) -> void:
	var after: Dictionary = before.duplicate(true)
	after.pieces.append_array(additions)
	check(TrackDocument.validate(before).is_empty() and TrackDocument.validate(after).is_empty(),label+" authored data is valid")
	var seed: Dictionary = {"enabled":true,"measure_append":true}
	var original: NativeTrack = TrackCompiler.compile(before,seed)
	check(original != null,label+" prepares predecessor")
	if original == null: return
	var baseline_rows: Array[float] = []
	var local_rows: Array[float] = []
	var metrics: Dictionary = {}
	for repetition: int in range(3 if measure else 1):
		var full_cache: Dictionary = seed.duplicate(false)
		full_cache.erase("section_partners") # Full section/raster miss with other caches warm.
		var local_cache: Dictionary = seed.duplicate(false)
		# Copy cache entry lists so all runs start from the same predecessor.
		full_cache.prepared = seed.get("prepared",[]).duplicate()
		local_cache.prepared = seed.get("prepared",[]).duplicate()
		var started: int = Time.get_ticks_usec()
		var baseline: NativeTrack = TrackCompiler.compile(after,full_cache)
		baseline_rows.append((Time.get_ticks_usec()-started)/1000.0)
		started = Time.get_ticks_usec()
		var incremental: NativeTrack = TrackCompiler.compile(after,local_cache)
		local_rows.append((Time.get_ticks_usec()-started)/1000.0)
		metrics = local_cache.get("append_metrics",{})
		check(metrics.get("local",false) == expected_local,label+" selects expected path")
		check(baseline != null and incremental != null,label+" both paths compile")
		if baseline == null or incremental == null: continue
		check(full_cache.cells == local_cache.cells and full_cache.paint_exclusion == local_cache.paint_exclusion,label+" raw surfaces and exclusion match exactly")
		check(PREPARED.fields(baseline) == PREPARED.fields(incremental),label+" final canonical track fields match")
		check(baseline.get_meta("compiler_road_topology") == incremental.get_meta("compiler_road_topology"),label+" compiled endpoint topology matches")
		if expected_local:
			check(metrics.raster_cells < metrics.grid_cells and metrics.rebuilt_sections <= additions.size()+2,label+" work stays around changed sections")
	print("ROAD_APPEND ",JSON.stringify({"case":label,"pieces":after.pieces.size(),"full_ms":baseline_rows,"incremental_ms":local_rows,"work":metrics}))

func run() -> void:
	if "--app" in OS.get_cmdline_user_args():
		await app_scenario()
		finish()
		return
	if "--geometry-construction" in OS.get_cmdline_user_args():
		construction_geometry()
		finish()
		return
	for count: int in [12,44,78]:
		var doc: Dictionary = dense(count)
		var end: Dictionary = RoadPieces.end_pose(doc.pieces[-1])
		comparison("fixed grid "+str(count),doc,[straight(end.position,end.heading,12.0,14.0)],true,true)
	var expanding: Dictionary = TrackDocument.create_blank()
	expanding.pieces = [straight(Vector2(28,32),0.0,22.0,8.0)]
	comparison("grow both axes",expanding,[straight(Vector2(50,32),37.0,58.0,16.0)],true)
	var joined: Dictionary = dense(56)
	var end: Dictionary = RoadPieces.end_pose(joined.pieces[-1])
	comparison("two successive additions",joined,[straight(end.position,0.0,7.0,8.0),straight(end.position+Vector2(7,0),0.0,12.0,8.0)],true)
	comparison("overlap replays previous roads",joined,[straight(Vector2(-50,-100),37.0,48.0,12.0)],true)
	var material: Dictionary = straight(end.position,0.0,8.0)
	material.surface = "gravel"
	comparison("explicit materials use full raster",joined,[material],false)
	var painted: Dictionary = joined.duplicate(true)
	painted.paint = [{"surface":2,"mode":"free","shape":"round","width":6.0,"points":[[end.position.x,25.0],[end.position.x+12.0,25.0]],"protect_road":false},{"surface":3,"mode":"free","shape":"square","width":6.0,"points":[[end.position.x,30.0],[end.position.x+12.0,30.0]],"protect_road":true}]
	comparison("protected and unprotected paint is replayed",painted,[straight(end.position,0.0,16.0)],true)
	var paint_growth: Dictionary = expanding.duplicate(true)
	paint_growth.paint = painted.paint
	comparison("growth exposes previously clipped paint",paint_growth,[straight(Vector2(50,32),37.0,58.0,16.0)],false)
	admission_limit()
	finish()

func mesh_keys(packet: Dictionary, excluded_tiles: Dictionary = {}) -> Array[String]:
	var keys: Array[String] = []
	for part: Dictionary in packet.parts:
		if not excluded_tiles.has(part.tile): keys.append(part.mesh_key)
	keys.sort()
	return keys

func construction_geometry() -> void:
	for theme: String in ["pine","storm","night_city"]:
		var doc: Dictionary = dense(78)
		doc.theme = theme
		var before: NativeTrack = TrackCompiler.compile(doc)
		check(before != null,theme+" fixture compiles")
		if before == null: continue
		var unchanged: Dictionary = ROAD_PREPARATION.run_editor(Callable(),before)
		doc = doc.duplicate(true)
		var tip: Dictionary = RoadPieces.end_pose(doc.pieces[-1])
		var straight_piece: Dictionary = straight(tip.position,tip.heading,8.0)
		var turn: Dictionary = RoadPieces.create("curve",RoadPieces.end_pose(straight_piece).position,tip.heading,8.0)
		var crossing: Dictionary = straight(Vector2(31,45),75.0,42.0)
		doc.pieces.append_array([straight_piece,turn,crossing])
		var after: NativeTrack = TrackCompiler.compile(doc)
		check(after != null,theme+" additions compile")
		if after == null: continue
		var partial: Dictionary = ROAD_PREPARATION.run_editor(Callable(),after,before)
		var full: Dictionary = ROAD_PREPARATION.run_editor(Callable(),after)
		check(partial.has("dirty_tiles") and not partial.parts.is_empty(),theme+" uses an incremental road packet")
		check(partial.get("source_pieces",doc.pieces.size()) < doc.pieces.size(),theme+" skips preparing distant pieces")
		var retained: Array[String] = mesh_keys(unchanged,partial.get("dirty_tiles",{}))
		check(not retained.is_empty(),theme+" keeps existing mesh tiles")
		retained.append_array(mesh_keys(partial))
		retained.sort()
		check(retained == mesh_keys(full),theme+" retains exact complete geometry with joins and crossings")
		print("CONSTRUCTION_GEOMETRY ",JSON.stringify({"theme":theme,"sources":partial.get("source_pieces"),"document_pieces":doc.pieces.size(),"dirty_tiles":partial.get("dirty_tiles",{}).size(),"full_meshes":full.parts.size(),"patch_meshes":partial.parts.size()}))

func admission_limit() -> void:
	var canvas := EditorCanvas.new()
	canvas.document = TrackDocument.create_blank()
	for index: int in range(36):
		canvas.document.pieces.append(straight(Vector2(-55,0),0.0,110.0))
	canvas.ghost = straight(Vector2(-20,20),0.0,40.0)
	canvas.confirm_piece()
	check(canvas.document.pieces.size() == 37,"append accepts the existing exact 4000-metre limit")
	canvas.ghost = straight(Vector2(-20,30),0.0,2.0)
	canvas.confirm_piece()
	check(canvas.document.pieces.size() == 37 and not canvas.ghost.is_empty(),"cached length rejects another piece over the limit")
	canvas.document.pieces[0].length = 105.0
	canvas.confirm_piece()
	check(canvas.document.pieces.size() == 38 and canvas.ghost.is_empty(),"editing an earlier piece invalidates the cached length")
	canvas.free()

func finish() -> void:
	print("INCREMENTAL_ROAD_APPEND: ",checks," checks, ",failures," failures")
	quit(0 if failures == 0 else 1)

func settled(app: Node, deadline_ms: int = 30000) -> bool:
	var deadline: int = Time.get_ticks_msec()+deadline_ms
	while Time.get_ticks_msec() < deadline:
		if not app.editor_state.preview_busy() and not app.editor_commits.unsettled() and not app.editor_world._building and not app.editor_writes.unsettled(app.library,app.document.id) and app.canvas.native_preview != null:
			return true
		await process_frame
	return false

func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var folder: String = "res://../docs/evidence/editor-road-append/"+RenderingServer.get_current_rendering_method()
	if "--profile-construction" in OS.get_cmdline_user_args():
		folder = "res://../docs/evidence/editor-road-construction/"+RenderingServer.get_current_rendering_method()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	check(root.get_texture().get_image().save_png(folder.path_join(label+".png")) == OK,"captured "+label)

func app_scenario() -> void:
	OS.set_environment("BMT_API_URL","")
	OS.set_environment("BMT_DEV_AUTH_KEY","")
	root.size = Vector2i(1280,720)
	var folder: String = "user://road_append_"+TrackLibrary.unique_id()
	var app: Node = (load("res://core/app.tscn") as PackedScene).instantiate()
	app.library = TrackLibrary.new(folder)
	app.records = LocalRecords.new(folder.path_join("records.json"))
	root.add_child(app)
	var startup_deadline: int = Time.get_ticks_msec()+90000
	while not app.startup_complete and Time.get_ticks_msec()<startup_deadline: await process_frame
	check(app.startup_complete,"offline App opens")
	var authored: Dictionary = dense(78)
	app.document = authored
	await app._show_screen("create")
	var ready: bool = await settled(app)
	check(ready,"initial 78-piece preview is ready")
	if not ready: return
	var canvas: EditorCanvas = app.canvas
	var retained: NativeTrack = canvas.visual_preview
	var before: Dictionary = app.document.duplicate(true)
	var clicks: Array[float] = []
	app.editor_raster_cache["measure_append"] = true
	for index: int in range(3):
		var end: Dictionary = RoadPieces.end_pose(app.document.pieces[-1])
		canvas.choose_piece("straight",{"position":end.position,"heading":end.heading,"width":8.0})
		canvas.ghost.length = 8.0
		var point: Vector2 = canvas.piece_accept_rect(canvas.ghost).get_center()
		var started: int = Time.get_ticks_usec()
		for pressed: bool in [true,false]:
			var touch := InputEventScreenTouch.new()
			touch.index = 1; touch.position = point; touch.pressed = pressed
			canvas._gui_input(touch)
		clicks.append((Time.get_ticks_usec()-started)/1000.0)
		check(app.document.pieces.size() == before.pieces.size()+index+1 and canvas.ghost.is_empty(),"each touch confirms one piece immediately")
		check(canvas.pending_road_pieces().size() == index+1,"new pieces draw over the retained scene")
		check(app.editor_state.preview_busy() and app.editor_preview_thread == null and canvas.visual_preview == retained,"rapid approvals keep the scene and coalesce the refresh")
		check(app.test_button.disabled,"test waits for the version that includes pending roads")
		if index < 2: await create_timer(0.10).timeout
	await capture("pending-three-roads")
	var began: int = Time.get_ticks_msec()
	check(await settled(app),"latest compile, scene and recovery write finish")
	var settled_ms: int = Time.get_ticks_msec()-began
	var committed: Dictionary = app.document.duplicate(true)
	var independent: NativeTrack = TrackCompiler.compile(committed)
	check(PREPARED.fields(canvas.native_preview) == PREPARED.fields(independent),"latest collision and complete compiled fields match a fresh compile")
	check(canvas.pending_road_pieces().is_empty() and canvas.visual_preview.metadata.creator_document.pieces == committed.pieces,"temporary roads retire only after the matching scene arrives")
	check(app.library.load_wip(committed.id) == JSON.parse_string(JSON.stringify(committed)),"latest recovery file contains all accepted roads")
	var metrics: Dictionary = app.editor_raster_cache.get("append_metrics",{})
	check(metrics.get("local",false) and metrics.get("rebuilt_sections",0) == 4,"live compiler rebuilds only three additions and their neighbour")
	print("ROAD_APPEND_APP ",JSON.stringify({"click_ms":clicks,"settled_from_capture_ms":settled_ms,"work":metrics}))
	if "--profile-construction" in OS.get_cmdline_user_args():
		var refresh: Dictionary = app.editor_world.visual.build_costs.get("editor_refresh",{})
		print("EDITOR_REFRESH ",JSON.stringify(refresh))
		if "--check-construction" in OS.get_cmdline_user_args():
			check(int(refresh.get("road_source_pieces",committed.pieces.size())) < committed.pieces.size(),"the running editor skips distant pieces")
	await capture("ready-three-roads")
	app._undo()
	check(await settled(app) and app.document.pieces == committed.pieces.slice(0,-1),"undo removes only the last addition")
	app._redo()
	check(await settled(app) and app.document == committed,"redo restores the exact document")
	app.queue_free()
	if is_instance_valid(GameSoundtrack.instance()): GameSoundtrack.instance().queue_free()
	await create_timer(0.25).timeout
