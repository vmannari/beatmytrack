extends "res://tests/test_incremental_road_append.gd"
## End-to-end timings from an editor action through presentation and recovery.

var app: Node
var measurements: Dictionary = {}

func run() -> void:
	# Let the autoloads finish attaching before the App builds its controls.
	await process_frame
	OS.set_environment("BMT_API_URL","")
	OS.set_environment("BMT_DEV_AUTH_KEY","")
	root.size = Vector2i(1280,720)
	var folder: String = "user://edit_cycle_"+TrackLibrary.unique_id()
	app = (load("res://core/app.tscn") as PackedScene).instantiate()
	app.library = TrackLibrary.new(folder)
	app.records = LocalRecords.new(folder.path_join("records.json"))
	app.cloud_root_override = folder.path_join("cloud")
	root.add_child(app)
	var deadline: int = Time.get_ticks_msec()+90000
	while not app.startup_complete and Time.get_ticks_msec() < deadline:
		await process_frame
	check(app.startup_complete,"offline app starts")
	var draft: Dictionary = dense(78)
	if "--saved-circuit" in OS.get_cmdline_user_args():
		draft = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/editor_review_user_track.json"))
	var edit: Button
	if "--draft-browser" in OS.get_cmdline_user_args():
		check(app.library.save_document(draft) == OK,"save the selected draft before entering its browser")
		await app._show_screen("drafts")
		var browser: Control = app.content.find_child("DraftBrowser",true,false)
		while browser.scanning: await process_frame
		await process_frame
		edit = browser.find_child("ContinueEditing",true,false)
		check(is_instance_valid(edit) and not edit.disabled,"the saved draft has an editing action")
		if failures: finish(); return
	else:
		app.document = draft.duplicate(true)
	var started: int = Time.get_ticks_usec()
	if is_instance_valid(edit):
		edit.pressed.emit()
		deadline = Time.get_ticks_msec()+90000
		while (app.screen != "create" or not is_instance_valid(app.canvas)) and Time.get_ticks_msec() < deadline: await process_frame
		check(is_instance_valid(app.canvas) and app.document.id == draft.id,"the browser opens the selected draft")
		if failures: finish(); return
	else:
		await app._show_screen("create")
	await measure_ready("open",started)
	var canvas: EditorCanvas = app.canvas
	var tip: Dictionary = RoadPieces.end_pose(app.document.pieces[-1])
	canvas.choose_piece("straight",{"position":tip.position,"heading":tip.heading,"width":8.0})
	canvas.ghost.length = 8.0
	started = Time.get_ticks_usec()
	canvas.confirm_piece()
	check(app.document.pieces.size() == draft.pieces.size()+1,"road confirmation appends one piece")
	await measure_ready("road",started)
	var road_doc: Dictionary = app.document.duplicate(true)
	app._editor_category("paint")
	canvas.paint_mode = "line"
	canvas.brush_surface = 2
	canvas.paint_points = [[-14.0,12.0],[14.0,-8.0]]
	started = Time.get_ticks_usec()
	canvas.confirm_paint()
	check(app.document.paint.size() == draft.paint.size()+1,"brush adds one stroke")
	await measure_ready("paint",started)
	var painted_doc: Dictionary = app.document.duplicate(true)
	started = Time.get_ticks_usec()
	app._undo()
	check(app.document == road_doc,"undo restores the exact road document")
	await measure_ready("undo_paint",started)
	started = Time.get_ticks_usec()
	app._redo()
	check(app.document == painted_doc,"redo restores the exact brush stroke")
	await measure_ready("redo_paint",started)
	app._editor_category("objects")
	app._choose_object("rock" if draft.theme == "desert" else "tree")
	started = Time.get_ticks_usec()
	canvas._place(canvas.to_screen(Vector2(6,11)))
	check(app.document.objects.size() == draft.objects.size()+1,"placing the prop updates the draft")
	await measure_ready("prop",started)
	print("EDIT_CYCLE ",JSON.stringify(measurements))
	app.queue_free()
	if is_instance_valid(GameSoundtrack.instance()): GameSoundtrack.instance().queue_free()
	await create_timer(0.25).timeout
	finish()

func measure_ready(label: String, started: int) -> void:
	var handler_ms: float = (Time.get_ticks_usec()-started)/1000.0
	var ready: bool = await settled(app,90000)
	if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw
	var elapsed_ms: float = (Time.get_ticks_usec()-started)/1000.0
	check(ready and app.canvas.visual_preview == app.canvas.native_preview,label+" presents the latest compiled scene")
	var preview: NativeTrack = app.canvas.visual_preview
	check(preview != null and preview.metadata.creator_document.pieces == app.document.pieces and preview.metadata.creator_document.paint == app.document.paint and preview.metadata.creator_document.objects == app.document.objects,label+" presents the authored pieces, paint and objects")
	if label != "open":
		check(app.library.load_wip(app.document.id) == JSON.parse_string(JSON.stringify(app.document)),label+" saves the exact recovery document")
	measurements[label] = elapsed_ms
	print("EDIT_STEP ",JSON.stringify({"action":label,"ready_ms":elapsed_ms,"handler_ms":handler_ms,"geometry":app.editor_world.visual.build_costs.get("editor_refresh",{})}))
	var pictures: String = OS.get_environment("BMT_EDITOR_PROFILE_IMAGES")
	if not pictures.is_empty() and DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(pictures)
		var image: Image = app.editor_world.viewport.get_texture().get_image()
		check(image.save_png(pictures.path_join(label+".png")) == OK,label+" saves the rendered world")
		if label == "prop" and "--settled-view" in OS.get_cmdline_user_args():
			# Compare the same camera again once asynchronous shader specialization settles.
			var viewport: SubViewport = app.editor_world.viewport
			viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			var previous: float = -1.0
			var quiet: int = 0
			for frame: int in range(90):
				await RenderingServer.frame_post_draw
				var compiled: float = Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)+Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)+Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
				quiet = quiet+1 if previous == compiled else 0
				previous = compiled
				if frame >= 12 and quiet >= 8: break
			check(quiet >= 8,"settled view reaches stable shader pipeline counts")
			check(viewport.get_texture().get_image().save_png(pictures.path_join("settled_prop.png")) == OK,"saves the settled prop view")
