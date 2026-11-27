extends SceneTree
## Measure the first actionable sign-in frame and actual Garage card presses.
## Load the App dynamically so parsing the probe doesn't prewarm its features.
## Use a fresh APPDATA and --output=<directory>. --capture-views writes PNGs.
## --cars=kart,electric selects a shorter route. --music-on keeps menu music enabled.
## --sign-in-only stops after the first accepted click. --first-input-budget-ms=2000
## fails the probe when the click takes longer than that from engine start.
## --simulate-foreground keeps off-screen automation eligible for Garage preparation.
var app: Node
var entry: Node
var output := ""
var capture := false
var music := false
var first_input_budget_ms := 0
var first_press_seen := false
var errors: Array[String] = []
var metrics: Dictionary = {"cars": []}
var page: Control
var vehicles: PackedStringArray = ["kart","forklift","electric","hovercraft","super_rally","compact"]

func _initialize() -> void:
	run.call_deferred()

func click(button: BaseButton) -> void:
	var point := button.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var input := InputEventMouseButton.new()
		input.position = point
		input.global_position = point
		input.button_index = MOUSE_BUTTON_LEFT
		input.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		input.pressed = pressed
		root.push_input(input, true)

func keep_fixture_foreground() -> void:
	if not is_instance_valid(entry): return
	entry._foreground = true
	if not is_instance_valid(entry.app): return
	entry.app._publishing_slots_foreground = true
	if is_instance_valid(entry.app._garage_preloader): entry.app._garage_preloader.foreground = true

func capture_view(label: String) -> void:
	if capture:
		if root.get_texture().get_image().save_png(output.path_join(label + ".png")) != OK:
			errors.append("Could not save " + label)

func garage_ready() -> bool:
	if not is_instance_valid(page) or not is_instance_valid(page.showroom): return false
	var view: Control = page.showroom
	if view.get("preparing") == true or not view.showroom_ready: return false
	if not is_instance_valid(view.car) or not view.car.model_ready: return false
	var cover := view.find_child("GarageOpeningPicture", true, false) as Control
	if is_instance_valid(cover) and cover.is_visible_in_tree(): return false
	if view.showroom_viewport.msaa_3d != Viewport.MSAA_4X: return false
	if not is_instance_valid(view.reflections) or view.reflections.views.size() != 2: return false
	return (view.reflections.enabled
		and view.reflections.floor_material.get_shader_parameter("reflection_enabled")
		and view.reflections.deck_material.get_shader_parameter("reflection_enabled"))

func run() -> void:
	OS.set_environment("BMT_API_URL", "")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output = ProjectSettings.globalize_path(arg.trim_prefix("--output="))
		if arg == "--capture-views": capture = true
		if arg == "--music-on": music = true
		if arg.begins_with("--first-input-budget-ms="): first_input_budget_ms = arg.trim_prefix("--first-input-budget-ms=").to_int()
		if arg.begins_with("--cars="): vehicles = arg.trim_prefix("--cars=").split(",",false)
	if DisplayServer.get_name() == "headless" or output.is_empty():
		printerr("A native renderer and --output directory are required.")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(1280, 720)
	# This drives the shipping entry point with its ordinary save paths. The
	# caller redirects the OS data directory into the private output folder.
	var profile_dir := ProjectSettings.globalize_path("user://").replace("\\","/").simplify_path()
	if not profile_dir.begins_with(output.replace("\\","/").simplify_path().trim_suffix("/") + "/"):
		printerr("Use an isolated user data directory inside --output.")
		quit(2)
		return
	var fixture := FileAccess.open("user://local_records.json", FileAccess.WRITE)
	fixture.store_string(JSON.stringify({"schema":2, "records":{}, "settings":{"music_enabled":music}}))
	fixture.close()
	var start := Time.get_ticks_usec()
	entry = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(entry)
	if "--simulate-foreground" in OS.get_cmdline_user_args(): process_frame.connect(keep_fixture_foreground)
	var deadline := Time.get_ticks_msec() + 300000
	var first_button: BaseButton
	var terms: BaseButton
	var guest: BaseButton
	while Time.get_ticks_msec() < deadline:
		await RenderingServer.frame_post_draw
		terms = entry.find_child("AgreeToDraftTerms", true, false) as BaseButton
		guest = entry.find_child("ContinueWithoutSignIn", true, false) as BaseButton
		first_button = terms if is_instance_valid(terms) and terms.is_visible_in_tree() else guest
		if first_button != null and first_button.is_visible_in_tree() and not first_button.disabled: break
	if not is_instance_valid(first_button) or not first_button.is_visible_in_tree() or first_button.disabled:
		errors.append("Sign-in never drew an actionable control")
		finish()
		return
	metrics.first_menu_ms = Time.get_ticks_usec() / 1000.0
	metrics.app_to_menu_ms = metrics.first_menu_ms - start / 1000.0
	first_button.pressed.connect(func() -> void: first_press_seen = true, CONNECT_ONE_SHOT)
	click(first_button)
	metrics.first_input_ms = Time.get_ticks_usec() / 1000.0
	metrics.first_control = first_button.name
	if not first_press_seen or (first_button == terms and not terms.button_pressed):
		errors.append("The first drawn sign-in control did not accept input")
	if first_input_budget_ms > 0 and metrics.first_input_ms >= first_input_budget_ms:
		errors.append("First accepted click exceeded the %d ms budget" % first_input_budget_ms)
	print("FIRST_MENU ", metrics.first_menu_ms)
	print("FIRST_SIGN_IN_INPUT ", metrics.first_input_ms)
	capture_view("account")
	if "--sign-in-only" in OS.get_cmdline_user_args():
		finish()
		return
	if first_button == terms and "--wait-at-sign-in" in OS.get_cmdline_user_args():
		var first_card := entry.find_child("AccountCard", true, false)
		terms.grab_focus()
		var idle_deadline := Time.get_ticks_msec() + 45000
		while Time.get_ticks_msec() < idle_deadline and (entry.app == null or not entry.app.startup_complete):
			# Off-screen native test windows do not retain desktop focus.
			keep_fixture_foreground()
			await RenderingServer.frame_post_draw
		if not is_instance_valid(terms) or not is_instance_valid(first_card) or entry.app == null or not entry.app.startup_complete:
			errors.append("Account form disappeared during idle preparation")
			finish()
			return
		if not terms.button_pressed or not terms.has_focus() or first_card.account != entry.app.online or not entry.app.root_ui.is_ancestor_of(first_card):
			errors.append("Idle preparation lost the account, consent or keyboard focus")
	if first_button != guest:
		if not is_instance_valid(guest) or guest.disabled:
			errors.append("Guest control unavailable")
			finish()
			return
		click(guest)
	var garage: BaseButton
	while Time.get_ticks_msec() < deadline:
		await RenderingServer.frame_post_draw
		app = entry.get("app")
		if not is_instance_valid(app) or not is_instance_valid(app.root_ui): continue
		garage = app.root_ui.find_child("Tab_garage", true, false) as BaseButton
		if garage != null and garage.is_visible_in_tree(): break
	if not is_instance_valid(garage) or not garage.is_visible_in_tree():
		errors.append("Guest continuation did not reach the header")
		finish()
		return
	metrics.first_tabs_ms = Time.get_ticks_usec() / 1000.0
	click(garage)
	while Time.get_ticks_msec() < deadline:
		await RenderingServer.frame_post_draw
		page = app._retained_garage
		if not is_instance_valid(page) or not page.is_visible_in_tree(): continue
		if absf(app.menu_body.position.x) < app.menu_body_slot.size.x and garage_ready(): break
	if not garage_ready():
		errors.append("Garage did not present its live car and reflections")
		finish()
		return
	metrics.first_live_garage_ms = Time.get_ticks_usec() / 1000.0
	metrics.tab_to_live_ms = metrics.first_live_garage_ms - metrics.first_tabs_ms
	print("FIRST_LIVE_GARAGE ", metrics.first_live_garage_ms, " tab ", metrics.tab_to_live_ms)
	while app.menu_page_motion != null: await RenderingServer.frame_post_draw
	await create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	capture_view("garage-first")
	for id: String in vehicles:
		await select_car(id)
	finish()

func select_car(id: String) -> void:
	var button := page.find_child("GarageCar_" + id, true, false) as Button
	if not is_instance_valid(button):
		errors.append("Missing Garage button for " + id)
		return
	page.gallery.ensure_control_visible(button)
	await process_frame
	await RenderingServer.frame_post_draw
	var start := Time.get_ticks_usec()
	click(button)
	var show_ms := -1.0
	var ready_ms := -1.0
	var max_gap := 0.0
	var last := start
	while Time.get_ticks_usec() - start < 180000000:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var elapsed := (now - start) / 1000.0
		max_gap = maxf(max_gap, (now - last) / 1000.0)
		last = now
		var view: Control = page.showroom
		if view.vehicle_id != id or not view.car.model_ready or not view.turntable.is_visible_in_tree(): continue
		if view.incoming_reveal != null and view.incoming_reveal.visibility <= 0.0: continue
		if show_ms < 0.0: show_ms = elapsed
		if view.car_motion == null:
			ready_ms = elapsed
			break
	if ready_ms < 0: errors.append("Car reveal did not finish for " + id)
	metrics.cars.append({"vehicle": id, "visible_ms": show_ms, "settled_ms": ready_ms, "max_frame_ms": max_gap})
	print("CAR_PRESS ", id, " visible ", show_ms, " complete ", ready_ms, " gap ", max_gap)
	await create_timer(0.45).timeout
	await RenderingServer.frame_post_draw
	capture_view("garage-" + id)

func finish() -> void:
	metrics.errors = errors
	metrics.renderer = RenderingServer.get_current_rendering_method()
	metrics.adapter = RenderingServer.get_video_adapter_name()
	var file := FileAccess.open(output.path_join("performance.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(metrics, "  "))
	file.close()
	print("MENU_FIRST_INPUT ", JSON.stringify(metrics))
	# The native mixer outlives the test scene. Drain the sounds started by
	# the actual input before quitting, including a one-click measurement.
	var audio := root.get_node("AudioWorld")
	for player: AudioStreamPlayer in [audio.menu_player] + audio.ui_players:
		player.stream_paused = false
		player.stop()
		player.stream = null
	entry.queue_free()
	await create_timer(0.35).timeout
	quit(0 if errors.is_empty() else 1)
