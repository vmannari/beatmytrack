extends SceneTree

var failures := 0
var checks := 0

func _initialize() -> void: call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		print("FAIL: " + message)

func click(position: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	root.push_input(motion, true)
	await process_frame
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.global_position = position
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func open_choice(choice: OptionButton) -> PopupMenu:
	await click(root.get_final_transform() * choice.get_global_rect().get_center())
	var popup: PopupMenu = choice.get_popup()
	check(popup.visible, "mouse opens the handling menu")
	return popup


func pick(popup: PopupMenu, index: int) -> void:
	var style: StyleBox = popup.get_theme_stylebox("panel")
	var height: float = (popup.size.y - style.get_minimum_size().y) / popup.item_count
	var point := Vector2(popup.position) + Vector2(popup.size.x * 0.5, style.get_content_margin(SIDE_TOP) + height * (index + 0.5))
	await click(root.get_final_transform() * point)


func settle() -> void:
	for tick: int in range(4): await process_frame
	await RenderingServer.frame_post_draw


func capture(output: String, filename: String) -> void:
	if output.is_empty(): return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(filename)) == OK, "capture " + filename)


func finish_countdown(game: Node) -> void:
	game.countdown_ticks = 0
	game.race_cues.hide()
	await settle()


func compare(vehicle: String, track: NativeTrack, output: String) -> void:
	root.size = Vector2i(960, 432)
	root.content_scale_size = root.size
	var game: Node = load("res://core/game.tscn").instantiate()
	game.initial_track = track
	game.production_mode = true
	game.vehicle_id = vehicle
	root.add_child(game)
	while not game.preparation_complete: await process_frame
	game.set_physics_process(false)
	await process_frame
	var choice: OptionButton = game.hud.handling_test_choice
	check(choice != null and not choice.is_visible_in_tree(), vehicle + " selector clears countdown lights")
	if choice == null:
		game.queue_free()
		return
	await finish_countdown(game)
	for dimensions: Vector2i in [Vector2i(960, 432), Vector2i(1280, 720)]:
		root.size = dimensions
		root.content_scale_size = dimensions
		await settle()
		var tag: String = "%s-%dx%d" % [vehicle, dimensions.x, dimensions.y]
		check(choice.visible and choice.selected == 0, tag + " shows current handling after countdown")
		var popup: PopupMenu = await open_choice(choice)
		check(popup.item_count == 2 and popup.get_item_text(1) == "Refined handling", tag + " offers the refinement")
		check(Rect2i(Vector2i.ZERO, dimensions).encloses(Rect2i(popup.position, popup.size)), tag + " keeps both choices in the window")
		var menu_padding: float = popup.get_theme_stylebox("panel").get_minimum_size().y
		check((popup.size.y - menu_padding) / popup.item_count >= 48.0, tag + " provides at least 48 units per choice")
		await capture(output, tag + "-open.png")
		await pick(popup, 1)
		check(not popup.visible and game.handling_test_index == 0 and game.attempt_practice, tag + " mouse selects refined practice")
		await finish_countdown(game)
		await capture(output, tag + "-refined.png")
		popup = await open_choice(choice)
		await pick(popup, 0)
		check(not popup.visible and game.handling_test_index == -1 and not game.attempt_practice, tag + " mouse restores current handling")
		await finish_countdown(game)
	game.queue_free()
	await process_frame


func run() -> void:
	root.gui_embed_subwindows = true
	var output: String = OS.get_environment("BMT_HANDLING_TEST_CAPTURE")
	if not output.is_empty(): DirAccess.make_dir_recursive_absolute(output)
	var track := NativeTrack.read("res://resources/tracks/ellipse.json")
	for vehicle: String in ["kart", "electric", "hovercraft"]:
		await compare(vehicle, track, output)
	print("HANDLING_TEST_RACE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
