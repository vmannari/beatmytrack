extends SceneTree
## Measure button-to-editor time and inspect the background on every native draw.
var app: Node
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", label)

func draw() -> void:
	if DisplayServer.get_name() == "headless":
		await process_frame
	else:
		await RenderingServer.frame_post_draw

func observe(label: String, start: Callable) -> void:
	var began := Time.get_ticks_msec()
	start.call()
	var ready_ms := -1
	var uncovered := 0
	var covered := 0
	var intermediate := 0
	var warm_sizes: Array[Vector2i] = []
	while Time.get_ticks_msec() - began < 30000:
		await draw()
		var ready: bool = is_instance_valid(app.canvas) and app.canvas.visual_preview != null and not app.canvas.preparing
		var world: Control = app.editor_world
		if is_instance_valid(world) and world.preparing_materials:
			for child: Node in world.get_children():
				if child is SubViewport and child != world.viewport and child.size not in warm_sizes:
					warm_sizes.append(child.size)
			for child: Node in world.viewport.get_children():
				if child is SubViewport:
					check(child.size == Vector2i(128,128), label + " keeps material samples at their intended size")
		var loading := is_instance_valid(app._feature_loading)
		if DisplayServer.get_name() != "headless" and "--timings" not in OS.get_cmdline_user_args():
			var frame := root.get_texture().get_image()
			loading = true
			for offset: Vector2 in [Vector2(0.25,0.5), Vector2(0.75,0.3), Vector2(0.75,0.8)]:
				var point := Vector2i(Vector2(frame.get_size()) * offset)
				if not frame.get_pixelv(point).is_equal_approx(MenuStyle.INK): loading = false
		if loading:
			check(uncovered == 0, label + " never returns to loading after reveal")
			covered += 1
		elif not ready:
			intermediate += 1
		else:
			if uncovered == 0: ready_ms = Time.get_ticks_msec() - began
			uncovered += 1
			if uncovered >= 3: break
	check(covered > 0, label + " draws the loading screen")
	check(intermediate == 0, label + " keeps the background covered until the track is ready")
	check(uncovered >= 3, label + " reveals the usable editor")
	check(warm_sizes.is_empty(), label + " presents only the track viewport")
	check(app.root_ui.focus_behavior_recursive != Control.FOCUS_BEHAVIOR_DISABLED, label + " restores keyboard input")
	print("EDITOR_ENTRY ", JSON.stringify({"route":label,"ready_ms":ready_ms,"covered_frames":covered,
		"partial_frames":intermediate,"warmup_sizes_in_container":str(warm_sizes),"feature_ms":app.feature_load_ms,
		"preparation":app.editor_world.preparation_metrics if is_instance_valid(app.editor_world) else {}}))

func run() -> void:
	OS.set_environment("BMT_API_URL", "")
	root.size = Vector2i(1280,720)
	create_timer(120,true,false,true).timeout.connect(func() -> void:
		printerr("Editor entry test timed out")
		quit(1))
	var directory := "user://editor-entry-" + TrackLibrary.unique_id()
	app = load("res://core/app.tscn").instantiate()
	app.library = TrackLibrary.new(directory.path_join("tracks"))
	app.records = LocalRecords.new(directory.path_join("records.json"))
	app.records.settings.music_enabled = false
	app.cloud_root_override = directory.path_join("cloud")
	root.add_child(app)
	while not app.startup_complete: await process_frame
	app._show_screen("biome")
	while app.menu_page_motion != null: await process_frame
	var picker: Button = app.content.find_child("Biome_winter", true, false)
	app.document.id = "editor_entry_winter"
	picker.pressed.emit()
	await draw()
	var create: Button = app.content.find_child("CreateTrack", true, false)
	create.grab_focus()
	create.pressed.emit()
	var cancel: Button = app._feature_loading.find_child("CancelFeatureLoading", true, false)
	cancel.pressed.emit()
	await draw()
	check(app.screen == "biome" and not is_instance_valid(app._feature_loading) and create.has_focus(),
		"cancelling a cold load keeps the biome selection and keyboard focus")
	await observe("new Winter track", create.pressed.emit)
	var draft := TrackDocument.create_default()
	draft.id = "editor_entry_draft"
	draft.theme = "desert"
	check(app.library.save_document(draft) == OK, "save Desert fixture")
	app._show_screen("drafts")
	var browser: Control = app.content.find_child("DraftBrowser", true, false)
	while browser.scanning: await process_frame
	await draw()
	var edit: Button = browser.find_child("ContinueEditing", true, false)
	await observe("saved Desert draft", edit.pressed.emit)
	check(app.document.id == draft.id and app.editor_world.theme_id == "desert", "opens the selected draft")
	var stored: Dictionary = app.library.load_document(draft.id)
	app._show_screen("drafts")
	app._load_saved_document(draft.id)
	if DisplayServer.get_name() != "headless":
		var deadline := Time.get_ticks_msec() + 10000
		while not app.editor_world.preparing_materials and app.canvas.preparing and Time.get_ticks_msec() < deadline:
			await process_frame
		check(app.editor_world.preparing_materials, "cancel while the GPU is preparing the draft")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape, true)
	check(app.screen == "drafts" and not is_instance_valid(app._feature_loading), "Escape returns to the draft browser during preparation")
	for i in range(4): await draw()
	check(app.screen == "drafts" and app.library.load_document(draft.id) == stored, "cancelled preparation leaves the saved draft intact")
	app.queue_free()
	await process_frame
	GameSoundtrack.instance().queue_free()
	await create_timer(0.3).timeout
	print("EDITOR_ENTRY_FAILURES ", failures)
	quit(1 if failures else 0)
