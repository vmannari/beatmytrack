extends SceneTree
## Button activation to the first drawn interactive frame and to finished shelf art.

var app: Node
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", label)

func shelf_ready(category: String) -> bool:
	if category == "objects":
		var browser: Control = app.editor_state.object_browser
		if not browser.visible: return false
		var visible_count := 0
		for tile: Control in browser.tiles.get_children():
			if not tile.has_method("_visible") or not tile._visible(): continue
			visible_count += 1
			if tile._image.texture == null or tile._viewport != null: return false
		if visible_count == 0: return false
	elif category == "paint":
		var previews: Array[Node] = app.editor_state.context.find_children("SurfaceTexturePreview","",true,false)
		if previews.size() != 4: return false
		for preview: Node in previews:
			if preview._visible() and preview.texture == null: return false
	return true

func run() -> void:
	await process_frame
	OS.set_environment("BMT_API_URL","")
	OS.set_environment("BMT_DEV_AUTH_KEY","")
	root.size = Vector2i(1280,720)
	var folder := "user://editor-navigation-"+TrackLibrary.unique_id()
	app = load("res://core/app.tscn").instantiate()
	app.library = TrackLibrary.new(folder)
	app.records = LocalRecords.new(folder.path_join("records.json"))
	app.records.settings.music_enabled = false
	app.cloud_root_override = folder.path_join("cloud")
	root.add_child(app)
	var deadline := Time.get_ticks_msec()+120000
	while not app.startup_complete and Time.get_ticks_msec() < deadline:
		# Park unrelated Garage preparation while the offscreen fixture boots.
		app._publishing_slots_foreground = false
		if is_instance_valid(app._garage_preloader): app._garage_preloader.foreground = false
		await process_frame
	if not app.startup_complete:
		printerr("Menu startup timed out before the editor benchmark")
		quit(1)
		return
	app._publishing_slots_foreground = true
	app._garage_preloader.foreground = true
	var button: Button
	var chooser_started := Time.get_ticks_usec()
	if "--new" in OS.get_cmdline_user_args():
		app._show_screen("biome")
		while app.menu_page_motion != null: await process_frame
		app.content.find_child("Biome_winter",true,false).pressed.emit()
		button = app.content.find_child("CreateTrack",true,false)
	else:
		var draft: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/editor_review_user_track.json"))
		check(app.library.save_document(draft) == OK,"save the benchmark draft")
		chooser_started = Time.get_ticks_usec()
		app._show_screen("drafts")
		var browser: Control = app.content.find_child("DraftBrowser",true,false)
		while browser.scanning: await process_frame
		button = browser.find_child("ContinueEditing",true,false)
	await RenderingServer.frame_post_draw
	var chooser_ms := (Time.get_ticks_usec()-chooser_started)/1000.0
	if "--cancel" in OS.get_cmdline_user_args() or "--close" in OS.get_cmdline_user_args():
		if "--during-read" in OS.get_cmdline_user_args():
			deadline = Time.get_ticks_msec()+15000
			while app.editor_state.entry_script._thread == null and not app.editor_state.entry_script.done and Time.get_ticks_msec()<deadline:
				await process_frame
			check(app.editor_state.entry_script._thread != null and not app.editor_state.entry_script.done,"interrupt the live script reader")
		if "--during-controller" in OS.get_cmdline_user_args():
			deadline = Time.get_ticks_msec()+15000
			while app.editor_state.entry_script.compiler == null and not app.editor_state.entry_script.done and Time.get_ticks_msec()<deadline:
				await process_frame
			check(app.editor_state.entry_script.compiler != null and not app.editor_state.entry_script.done,"interrupt the controller read after the compiler is ready")
		button.grab_focus()
		button.pressed.emit()
		check(is_instance_valid(app._feature_loading),"loading cover accepts an immediate cancel")
		app._feature_loading.find_child("CancelFeatureLoading",true,false).pressed.emit()
		check(not is_instance_valid(app.canvas) and not is_instance_valid(app._feature_loading) and button.has_focus(),"cancel preserves the creator menu and focus")
		if "--cancel" in OS.get_cmdline_user_args():
			app._show_screen("settings")
			app._show_screen("garage")
			deadline = Time.get_ticks_msec()+60000
			while (not is_instance_valid(app._retained_garage) or app.editor_state.entry_script != null) and Time.get_ticks_msec()<deadline:
				await process_frame
			check(app.screen == "garage" and is_instance_valid(app._retained_garage) and not is_instance_valid(app.canvas),"the new destination owns navigation")
		app.queue_free()
		await process_frame
		GameSoundtrack.instance().queue_free()
		await create_timer(0.25).timeout
		print("EDITOR_INTERRUPTION_FAILURES ",failures)
		quit(1 if failures else 0)
		return
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--browse-ms="):
			var until := Time.get_ticks_msec()+int(argument.trim_prefix("--browse-ms="))
			var worst := 0
			var previous := Time.get_ticks_usec()
			while Time.get_ticks_msec()<until:
				await RenderingServer.frame_post_draw
				worst = maxi(worst,Time.get_ticks_usec()-previous)
				previous = Time.get_ticks_usec()
			print("EDITOR_BROWSE ",JSON.stringify({"worst_frame_ms":worst/1000.0}))
	print("EDITOR_ACTIVATE ",button.name)
	var started := Time.get_ticks_usec()
	button.pressed.emit()
	while app.screen != "create" or not is_instance_valid(app.canvas) or app.canvas.visual_preview == null or app.canvas.preparing or is_instance_valid(app._feature_loading):
		await RenderingServer.frame_post_draw
		if Time.get_ticks_usec()-started > 90000000: quit(1); return
	var open_ms := (Time.get_ticks_usec()-started)/1000.0
	print("EDITOR_OPEN ",JSON.stringify({"ms":open_ms,"chooser_ms":chooser_ms,"from_chooser_ms":(Time.get_ticks_usec()-chooser_started)/1000.0,"feature":app.feature_load_ms,"world":app.editor_world.preparation_metrics}))
	var document: Dictionary = app.document.duplicate(true)
	var world: Node = app.editor_world.visual
	for category: String in ["paint","objects","road","paint","objects","road"]:
		await RenderingServer.frame_post_draw
		started = Time.get_ticks_usec()
		app.editor_state.mode_buttons[category].pressed.emit()
		var handler_ms := (Time.get_ticks_usec()-started)/1000.0
		await RenderingServer.frame_post_draw
		var first_ms := (Time.get_ticks_usec()-started)/1000.0
		while not shelf_ready(category) and Time.get_ticks_usec()-started < 15000000:
			await RenderingServer.frame_post_draw
		var ready_ms := (Time.get_ticks_usec()-started)/1000.0
		check(shelf_ready(category) and app.editor_state.mode_buttons[category].button_pressed,category+" shows the selected tools and thumbnails")
		print("EDITOR_SWITCH ",JSON.stringify({"category":category,"handler_ms":handler_ms,"first_ms":first_ms,"ready_ms":ready_ms}))
	check(app.document == document and app.editor_world.visual == world,"switches preserve document and scene")
	# A return from the browser must load the on-disk revision and keep its camera usable.
	check(app.library.save_document(document) == OK,"store the current revision before reopening")
	started = Time.get_ticks_usec()
	app._show_screen("drafts")
	var browser: Control = app.content.find_child("DraftBrowser",true,false)
	while browser.scanning: await process_frame
	await RenderingServer.frame_post_draw
	var exit_ms := (Time.get_ticks_usec()-started)/1000.0
	started = Time.get_ticks_usec()
	browser.find_child("ContinueEditing",true,false).pressed.emit()
	while app.screen != "create" or not is_instance_valid(app.canvas) or app.canvas.visual_preview == null or app.canvas.preparing or is_instance_valid(app._feature_loading):
		await RenderingServer.frame_post_draw
		if Time.get_ticks_usec()-started > 90000000: quit(1); return
	print("EDITOR_REOPEN ",JSON.stringify({"ms":(Time.get_ticks_usec()-started)/1000.0,"exit_ms":exit_ms,"restored":app.editor_world.preparation_metrics.get("restored_scene",false)}))
	check(app.document.id == document.id and app.document.pieces == document.pieces and app.document.objects == document.objects,"reopened editor presents the saved revision")
	var detail: CheckButton = app.root_ui.find_child("EditorDetailedScenery",true,false)
	detail.button_pressed = true
	deadline = Time.get_ticks_msec()+45000
	while (app.editor_world.visual.editor_cover == null or not app.editor_world.visual.editor_cover.visible or app.editor_world._building) and Time.get_ticks_msec()<deadline:
		await RenderingServer.frame_post_draw
	check(is_instance_valid(app.editor_world.visual.editor_cover) and app.editor_world.visual.editor_cover.visible,"detailed scenery restores ground cover")
	detail.button_pressed = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	check(not is_instance_valid(app.editor_world.visual.editor_cover) or not app.editor_world.visual.editor_cover.visible,"planning view hides the decorative cover")
	# Editing the saved revision outside this editor must invalidate a retained scene.
	app._show_screen("drafts")
	var changed: Dictionary = app.library.load_document(str(document.id))
	changed.objects.append({"kind":"rock","position":[12.0,9.0],"rotation":0.0,"scale":1.0})
	check(app.library.save_document(changed) == OK,"save an external edit under the same draft ID")
	app._load_saved_document(str(document.id))
	deadline = Time.get_ticks_msec()+90000
	while (app.screen != "create" or not is_instance_valid(app.canvas) or app.canvas.visual_preview == null or app.canvas.preparing or is_instance_valid(app._feature_loading)) and Time.get_ticks_msec()<deadline:
		await RenderingServer.frame_post_draw
	check(is_instance_valid(app.canvas) and app.canvas.visual_preview != null and app.canvas.visual_preview.metadata.creator_document.objects == app.document.objects and app.document.objects.size() == document.objects.size()+1,"reopening uses the changed object list in the presented scene")
	check(not app.editor_world.preparation_metrics.get("restored_scene",false),"a changed draft rebuilds the scene")
	if "last_scene" in app.editor_state:
		app._show_screen("drafts")
		app.editor_memory.pressure_requested = true
		app.editor_memory.next_sample = 0
		app.editor_memory.tick(app)
		check(app.editor_state.last_scene.is_empty(),"memory pressure releases the detached scene")
	print("EDITOR_NAVIGATION_FAILURES ",failures)
	app.queue_free()
	await process_frame
	GameSoundtrack.instance().queue_free()
	await create_timer(0.25).timeout
	quit(1 if failures else 0)
