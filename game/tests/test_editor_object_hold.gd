extends "res://tests/test_editor_cohesion_2026_11_16.gd"

func pointer(point: Vector2, pressed: bool, finger: int = -1, canceled: bool = false) -> void:
	if finger >= 0:
		var event := InputEventScreenTouch.new()
		event.index = finger
		event.position = point
		event.pressed = pressed
		event.canceled = canceled
		root.push_input(event,true)
	else:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = pressed
		root.push_input(event,true)

func run() -> void:
	out = ProjectSettings.globalize_path("res://../build/editor-object-hold/"+RenderingServer.get_current_rendering_method())
	DirAccess.make_dir_recursive_absolute(out)
	OS.set_environment("BMT_API_URL","")
	OS.set_environment("BMT_DEV_AUTH_KEY","")
	root.size = Vector2i(1280,720)
	root.content_scale_size = root.size
	app = load("res://core/app.tscn").instantiate()
	var storage: String = out.path_join(str(OS.get_process_id()))
	app.library = TrackLibrary.new(storage.path_join("tracks"))
	app.records = LocalRecords.new(storage.path_join("records.json"))
	app.cloud_root_override = storage.path_join("cloud")
	root.add_child(app)
	var deadline: int = Time.get_ticks_msec()+90000
	while not app.startup_complete and Time.get_ticks_msec() < deadline: await process_frame
	check(app.startup_complete,"offline App starts")
	if app.startup_complete: await verify_hold()
	await settle()
	app.queue_free()
	await frames(8)
	if is_instance_valid(GameSoundtrack.instance()): GameSoundtrack.instance().queue_free()
	await frames(3)
	print("EDITOR_OBJECT_HOLD ",fixture_checks," checks / ",fixture_failures," failures")
	quit(0 if fixture_failures == 0 else 1)

func verify_hold() -> void:
	await fixture()
	await click_named("EditorObjects")
	var view: EditorCanvas = app.canvas
	var original: Dictionary = app.document.duplicate(true)
	var history_size: int = app.history.size()
	var first: Vector2 = view.to_screen(Vector2.ZERO)
	check(app.object_browser.visible and view.selected_object == -1,"opening Objects starts with the palette and no selection")
	await click(first)
	await create_timer(0.55).timeout
	check(app.object_browser.visible and view.selected_object == -1,"a short click leaves the palette open")
	pointer(first,true)
	check(view.selected_object == -1,"pressing down does not immediately select")
	await create_timer(0.55).timeout
	check(view.selected_object == 0 and not app.object_browser.visible,"holding the mouse selects before release and closes the palette")
	pointer(first,false)
	await frames()
	check(app.document == original and app.history.size() == history_size,"selection and release leave the track and undo history intact")
	if view.selected_object == 0: await shot("long-press-selection")
	await click_named("EditorObjects")
	var second: Vector2 = view.to_screen(Vector2(15,0))
	pointer(second,true,0)
	pointer(second,false,0,true)
	await create_timer(0.55).timeout
	check(view.selected_object != 1 and app.object_browser.visible,"a canceled touch cannot select")
	pointer(second,true,0)
	var motion := InputEventScreenDrag.new()
	motion.index = 0
	motion.position = second+Vector2(18,0)
	var before_pan: Vector2 = view.pan
	root.push_input(motion,true)
	await create_timer(0.55).timeout
	check(view.selected_object != 1 and app.object_browser.visible and view.pan.x > before_pan.x,"dragging cancels the hold and pans")
	pointer(motion.position,false,0)
	second = view.to_screen(Vector2(15,0))
	pointer(second,true,0)
	pointer(second+Vector2(30,0),true,1)
	await create_timer(0.55).timeout
	check(view.selected_object != 1 and app.object_browser.visible,"a second finger cancels the hold")
	pointer(second+Vector2(30,0),false,1)
	pointer(second,false,0)
	pointer(second,true,0)
	await create_timer(0.55).timeout
	check(view.selected_object == 1 and not app.object_browser.visible,"holding a finger selects another object before release")
	pointer(second,false,0)
	check(app.document == original and app.history.size() == history_size,"touch holds leave the track and undo history intact")
	await click_named("EditorObjects")
	app.object_browser.choose("crate")
	await frames()
	await click(view.to_screen(Vector2(-10,6)))
	check(app.document.objects.size() == original.objects.size()+1,"a normal click still places the chosen object")
