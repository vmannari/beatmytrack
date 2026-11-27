extends SceneTree
## Exercise real menu input and measure input dispatch separately from arrival.
const PAGES := {
	"garage": "GaragePage", "tracks": "TrackBrowser", "biome": "BiomePicker",
	"store": "StorePage", "settings": "SettingsPage", "profile": "OwnProfilePage",
	"daily": "TrackOfDayPage", "challenges": "ChallengesPage", "drafts": "DraftBrowser",
}

var app: Node
var checks := 0
var failures := 0
var samples: Array[Dictionary] = []
var output := ""

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", message)

func draw() -> void:
	if DisplayServer.get_name() == "headless":
		await process_frame
	else:
		await RenderingServer.frame_post_draw

func button_named(id: String) -> Button:
	var container: Control = app.root_ui
	if id.begins_with("Mode_"):
		container = app.race_mode_transition_rail if is_instance_valid(app.race_mode_transition_rail) else app.content
	elif id == "LoadTrack":
		container = app.content
	return container.find_child(id, true, false) as Button

func click(button: Button) -> void:
	var point := button.get_global_rect().get_center()
	# The car picker occupies the left side of the shared profile button.
	if button.name == "MenuAccount":
		point.x = button.get_global_rect().end.x - 20
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		root.push_input(event, true)

func active_destination(destination: String) -> Control:
	if app.screen != destination or not is_instance_valid(app.content):
		return null
	return app.content.find_child(PAGES[destination], true, false) as Control

func arrived(destination: String) -> bool:
	var page := active_destination(destination)
	return is_instance_valid(page) and page.is_visible_in_tree() and app.menu_page_motion == null

func observe_first_frame(sample: Dictionary, destination: String, prepared: Array, started: int) -> void:
	sample.first_draw_ms = (Time.get_ticks_usec() - started) / 1000.0
	var page := active_destination(destination)
	check(page == null or page in prepared, destination + " presents a frame before cold destination construction")
	if page != null or app.screen != destination or not is_instance_valid(app.outgoing_menu_page):
		return
	var slot: Rect2 = app.menu_body_slot.get_global_rect()
	check(app.outgoing_menu_page.position.length() > 0.0, destination + " starts moving on the first frame")
	check(not slot.intersects(app.menu_body.get_global_rect()), destination + " keeps unbuilt content outside the visible area")

func visit(button_id: String, destination: String) -> void:
	await process_frame
	var button := button_named(button_id)
	check(is_instance_valid(button) and button.is_visible_in_tree(), "available control " + button_id)
	if not is_instance_valid(button) or not button.is_visible_in_tree():
		return
	var prepared := app.find_children(PAGES[destination], "", true, false)
	var sample := {"from": app.screen, "to": destination}
	var first_image: Image
	var started := Time.get_ticks_usec()
	# Register before dispatch: a callback that builds the destination at the
	# end of this draw cannot inflate the timestamp of the frame just drawn.
	var first_frame := observe_first_frame.bind(sample, destination, prepared, started)
	if DisplayServer.get_name() == "headless":
		process_frame.connect(first_frame, CONNECT_ONE_SHOT)
	else:
		RenderingServer.frame_post_draw.connect(first_frame, CONNECT_ONE_SHOT)
	click(button)
	sample.dispatch_ms = (Time.get_ticks_usec() - started) / 1000.0
	check(app.screen == destination, destination + " accepts the request in the input callback")
	if sample.from == "garage" and destination == "store":
		var studio = app._retained_garage.showroom
		if is_instance_valid(studio.showroom_viewport):
			check(studio.showroom_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "departing Garage cancels its pending main draw")
		if is_instance_valid(studio.reflections):
			for view: SubViewport in studio.reflections.views:
				check(view.render_target_update_mode == SubViewport.UPDATE_DISABLED, "departing Garage cancels pending reflection draw")
	var immediate := active_destination(destination)
	check(immediate == null or immediate in prepared, destination + " uses prepared content or builds it after the input callback")
	var frames := 0
	var previous_draw := started
	sample.max_frame_ms = 0.0
	while Time.get_ticks_usec() - started < 12000000:
		await draw()
		frames += 1
		var now := Time.get_ticks_usec()
		var elapsed := (now - started) / 1000.0
		sample.max_frame_ms = maxf(sample.max_frame_ms, (now - previous_draw) / 1000.0)
		previous_draw = now
		if not sample.has("content_draw_ms") and active_destination(destination) != null:
			sample.content_draw_ms = elapsed
		if frames == 1 and not output.is_empty() and DisplayServer.get_name() != "headless":
			first_image = root.get_texture().get_image()
		if arrived(destination):
			sample.arrival_ms = elapsed
			break
	sample.frames = frames
	check(sample.has("arrival_ms"), "interactive destination " + destination)
	if not sample.has("arrival_ms"):
		var page := active_destination(destination)
		sample.screen = app.screen
		sample.page = str(page.get_path()) if is_instance_valid(page) else ""
		sample.visible = is_instance_valid(page) and page.is_visible_in_tree()
		sample.motion_running = app.menu_page_motion != null and app.menu_page_motion.is_running()
		sample.motion_valid = app.menu_page_motion != null and app.menu_page_motion.is_valid()
	samples.append(sample)
	print("MENU_VISIT ", JSON.stringify(sample))
	if first_image != null:
		first_image.save_png(output.path_join("%02d-%s-first.png" % [samples.size(), destination]))

func rapid_clicks(buttons: Array, destination: String, draw_between: bool) -> void:
	for id: String in buttons:
		var button := button_named(id)
		check(is_instance_valid(button) and button.is_visible_in_tree(), "rapid navigation can reach " + id)
		if not is_instance_valid(button):
			return
		click(button)
		if draw_between:
			await draw()
	var deadline := Time.get_ticks_msec() + 5000
	while not arrived(destination) and Time.get_ticks_msec() < deadline:
		await draw()
	await create_timer(0.45).timeout
	check(arrived(destination), "last rapid selection settles on " + destination)
	check(is_instance_valid(app.menu_body) and app.menu_body.position.is_equal_approx(Vector2.ZERO), destination + " settles at its normal origin")
	check(is_instance_valid(app.menu_body) and app.menu_body.mouse_behavior_recursive != Control.MOUSE_BEHAVIOR_DISABLED, destination + " accepts input")

func check_armed_garage_departure() -> void:
	if DisplayServer.get_name() == "headless": return
	click(button_named("Tab_garage"))
	var deadline := Time.get_ticks_msec() + 20000
	var studio = app._retained_garage.showroom
	while Time.get_ticks_msec() < deadline:
		if arrived("garage") and studio.showroom_ready and studio.get("preparing") != true:
			break
		await draw()
	check(is_instance_valid(studio.reflections) and studio.reflections.views.size() == 2, "live Garage supplies both reflection targets")
	if not is_instance_valid(studio.reflections): return
	# A click can precede a requested but unsubmitted native render.
	studio.showroom_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	studio.reflections.request_draw()
	click(button_named("Tab_store"))
	check(studio.showroom_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Store retracts the armed showroom draw before rendering")
	for view: SubViewport in studio.reflections.views:
		check(view.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Store retracts each armed reflection before rendering")
	click(button_named("Tab_garage"))
	check(app._retained_garage.showroom == studio, "immediate return restores the same full showroom")
	check(studio.showroom_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "return slides in the last rendered showroom")
	for view: SubViewport in studio.reflections.views:
		check(view.render_target_update_mode == SubViewport.UPDATE_DISABLED, "return holds the reflection during travel")
	var submitted: int = studio.render_requests
	while app.menu_page_motion != null and Time.get_ticks_msec() < deadline: await draw()
	check(studio.render_requests > submitted, "the same showroom resumes drawing on arrival")

func run() -> void:
	OS.set_environment("BMT_API_URL", "")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = ProjectSettings.globalize_path(arg.trim_prefix("--output="))
			DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(1280, 720)
	var directory := "user://menu-transition-" + TrackLibrary.unique_id()
	app = load("res://core/app.tscn").instantiate()
	app.library = TrackLibrary.new(directory.path_join("tracks"))
	app.records = LocalRecords.new(directory.path_join("records.json"))
	app.records.settings.music_enabled = false
	app.cloud_root_override = directory.path_join("cloud")
	root.add_child(app)
	while not app.startup_complete:
		await process_frame
	app.race_area_mode = "free"
	app._show_screen("tracks")
	await draw()
	for route: Array in [
		["Tab_garage", "garage"], ["Tab_store", "store"], ["Tab_create", "biome"],
		["LoadTrack", "drafts"], ["MenuSettings", "settings"], ["MenuAccount", "profile"],
		["Tab_tracks", "tracks"], ["Mode_sun", "daily"], ["Mode_target", "challenges"],
		["Mode_flag", "tracks"],
	]:
		await visit(route[0], route[1])
	await rapid_clicks(["Mode_sun", "Mode_target", "Mode_flag"], "tracks", true)
	check(not is_instance_valid(app.race_mode_transition_rail), "race mode arrival removes the temporary rail")
	await rapid_clicks(["Tab_store", "MenuSettings", "MenuAccount", "Tab_create"], "biome", true)
	# All three clicks share an input batch. Only the last callback may
	# populate the destination when the first visible frame is presented.
	await rapid_clicks(["MenuSettings", "Tab_store", "MenuAccount"], "profile", false)
	check(app.content.find_child("SettingsPage", true, false) == null and app.content.find_child("StorePage", true, false) == null, "cancelled builds leave no controls in the final page")
	await check_armed_garage_departure()
	if not output.is_empty():
		var file := FileAccess.open(output.path_join("timings.json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(samples, "  "))
		file.close()
	var music := root.get_node_or_null("AudioWorld")
	if music != null:
		music.set_process(false)
		for player: AudioStreamPlayer in music.find_children("*", "AudioStreamPlayer", true, false):
			player.stop()
			player.stream = null
	app.queue_free()
	await create_timer(0.2).timeout
	print("MENU_TRANSITION_LOADING: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
