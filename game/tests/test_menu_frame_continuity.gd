extends SceneTree
## Run each scenario in a fresh native process at 60 FPS. See --scenario and --output below.
const PAGE_NAMES := {
	"garage": "GaragePage", "tracks": "TrackBrowser", "daily": "TrackOfDayPage",
	"challenges": "ChallengesPage", "rivalry": "WeeklyRivalryPage", "profile": "OwnProfilePage",
}
# More than six missing 60 Hz frames, a single jump across almost half the page,
# or fewer than five visibly distinct steps catches a freeze/cut in a full slide.
# A long run of draws at the same visible position also looks frozen.
const MAX_DRAW_GAP_MS := 100.0
const MAX_VIEWPORT_STEP := 0.40
const MIN_MOVING_DRAWS := 5
const MAX_STILL_MS := 160.0

var app: Node
var scenario := "race"
var output := ""
var report_only := false
var errors: Array[String] = []
var routes: Array[Dictionary] = []
var first_studio_id := 0
var studio_receipts: Array[Dictionary] = []
var main_loop_ms := 0.0

func _initialize() -> void:
	main_loop_ms = Time.get_ticks_usec() / 1000.0
	run.call_deferred()

func run() -> void:
	if DisplayServer.get_name() == "headless":
		print("MENU_FRAME_CONTINUITY: skipped (requires native draws)")
		quit()
		return
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--scenario="): scenario = arg.trim_prefix("--scenario=")
		if arg.begins_with("--output="): output = ProjectSettings.globalize_path(arg.trim_prefix("--output="))
		if arg == "--report-only": report_only = true
	if scenario not in ["race", "cold", "prepared", "profile", "launch", "evicted"]:
		printerr("Use --scenario=race, cold, prepared, profile, launch or evicted")
		quit(2)
		return
	OS.set_environment("BMT_API_URL", "")
	root.size = Vector2i(1280, 720)
	var folder := "user://menu-frames-" + TrackLibrary.unique_id()
	var load_app_ms := Time.get_ticks_usec() / 1000.0
	app = load("res://core/app.tscn").instantiate()
	var instantiated_ms := Time.get_ticks_usec() / 1000.0
	app.records = LocalRecords.new(folder.path_join("records.json"))
	app.library = TrackLibrary.new(folder.path_join("tracks"))
	app.records.settings.music_enabled = false
	app.cloud_root_override = folder.path_join("cloud")
	if scenario == "launch":
		# A returning guest can use the ordinary sign-in/Continue path without
		# the new-player welcome overlay intercepting their first Garage tap.
		DirAccess.make_dir_recursive_absolute(folder)
		app.records.save_records()
	var started := Time.get_ticks_usec()
	root.add_child(app)
	while not app.startup_complete:
		await process_frame
	var startup_complete_ms := Time.get_ticks_usec() / 1000.0
	var startup_screen: String = app.screen
	await RenderingServer.frame_post_draw
	var first_menu_ms := Time.get_ticks_usec() / 1000.0
	# The disposable offline account starts at sign-in. Drive all measured
	# transitions through the Free Race menu's actual shared header and rail.
	var loader = app._garage_preloader
	var startup_studio_ready: bool = is_instance_valid(loader.studio) and loader.studio.prepared
	var startup_workshop := {
		"studio_exists": is_instance_valid(loader.studio), "prepared": startup_studio_ready,
		"foreground": loader.foreground, "menu_foreground": app._publishing_slots_foreground,
		"menu_drawn": loader._menu_drawn, "pressure": loader.pressure_requested.call(),
		"identity_busy": loader.identity_busy.call(), "failed_assets": loader._failed.size(),
		"pending_assets": loader._pending.size(), "vehicle": loader._pin.get("vehicle", ""),
		"warming": is_instance_valid(loader.studio) and loader.studio.warming,
	}
	if is_instance_valid(loader.studio):
		var room = loader.studio
		startup_workshop.setup_ready = room.get("_warm_setup_ready")
		startup_workshop.showroom_ready = room.showroom_ready
		startup_workshop.warm_draws = room.get("warm_draws")
		startup_workshop.size = str(room.size)
		startup_workshop.target_size = str(room.showroom_viewport.size) if is_instance_valid(room.showroom_viewport) else ""
		startup_workshop.prepared_window_size = str(room.get("_prepared_window_size"))
		startup_workshop.prepared_target_size = str(room.get("_prepared_target_size"))
	if scenario == "launch":
		await process_frame
		click("AgreeToDraftTerms")
		click("ContinueWithoutSignIn")
		var deadline := Time.get_ticks_msec() + 10000
		while Time.get_ticks_msec() < deadline and not is_instance_valid(app.root_ui.find_child("Tab_garage", true, false)):
			await process_frame
		if not is_instance_valid(app.root_ui.find_child("Tab_garage", true, false)):
			errors.append("Guest continuation did not present the Garage tab")
	else:
		app.race_area_mode = "free"
		app.rivalry.model = WeeklyRivalry.new(true)
		app._show_screen("tracks")
	await RenderingServer.frame_post_draw
	var first_tabs_ms := Time.get_ticks_usec() / 1000.0
	var prepared := false
	if scenario in ["prepared", "profile", "evicted"]:
		var deadline := Time.get_ticks_msec() + 45000
		while Time.get_ticks_msec() < deadline:
			if is_instance_valid(loader.studio) and loader.studio.prepared:
				prepared = true
				break
			await RenderingServer.frame_post_draw
		if not prepared: errors.append("workshop did not prepare while idle")
	if scenario == "evicted":
		loader.evict()
		if is_instance_valid(loader.studio): errors.append("eviction retained the prepared studio")
	prepared = is_instance_valid(loader.studio) and loader.studio.prepared
	var dwell := (Time.get_ticks_usec() - started) / 1000.0
	if scenario == "race":
		for lap: int in range(1, 3):
			for mode: Array in [["Mode_sun", "daily"], ["Mode_target", "challenges"], ["Mode_trophy", "rivalry"], ["Mode_flag", "tracks"]]:
				await trace(mode[0], mode[1], "%s-%d" % [mode[1], lap])
		await trace("Mode_sun", "daily", "rapid-first", 2)
		await trace("Mode_target", "challenges", "rapid-second", 2)
		await trace("Mode_flag", "tracks", "rapid-final")
		await trace("Mode_sun", "daily", "retarget-first", 2)
		await trace("Mode_target", "challenges", "retarget-second", 2)
		await trace("Mode_trophy", "rivalry", "retarget-final")
	else:
		await trace("Tab_garage", "garage", "garage-first")
		record_studio()
		if scenario in ["profile", "launch"]:
			await trace("MenuAccount", "profile", "garage-to-profile")
		else:
			await trace("Tab_tracks", "tracks", "garage-exit")
		await trace("Tab_garage", "garage", "garage-return")
		record_studio()
	var expected_visits := 14 if scenario == "race" else 3
	if routes.size() != expected_visits: errors.append("expected %d visits, recorded %d" % [expected_visits, routes.size()])
	var report := {
		"scenario": scenario, "renderer": RenderingServer.get_current_rendering_method(),
		"device": RenderingServer.get_video_adapter_name(), "startup_complete_ms": startup_complete_ms,
		"main_loop_ms": main_loop_ms, "load_app_ms": load_app_ms, "instantiated_ms": instantiated_ms,
		"add_app_ms": started / 1000.0, "app_ready_after_add_ms": startup_complete_ms - started / 1000.0,
		"first_menu_ms": first_menu_ms, "first_tabs_ms": first_tabs_ms, "startup_screen": startup_screen,
		"startup_studio_ready": startup_studio_ready, "startup_workshop": startup_workshop, "start_to_tap_ms": dwell,
		"prepared_before_tap": prepared, "routes": routes, "studio_receipts": studio_receipts, "errors": errors,
	}
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output)
		var file := FileAccess.open(output.path_join("frames.json"), FileAccess.WRITE)
		if file == null:
			errors.append("could not write frame trace to " + output)
		else:
			file.store_string(JSON.stringify(report, "  "))
			file.close()
	var music := root.get_node_or_null("AudioWorld")
	if music != null:
		music.set_process(false)
		for player: AudioStreamPlayer in music.find_children("*", "AudioStreamPlayer", true, false):
			player.stop()
			player.stream = null
	app.queue_free()
	await create_timer(0.3).timeout
	print("MENU_FRAME_CONTINUITY ", scenario, " ", routes.size(), " visits, failures ", errors)
	quit(0 if errors.is_empty() else 1)

func click(id: String) -> bool:
	var area: Control = app.root_ui
	if id.begins_with("Mode_"):
		area = app.race_mode_transition_rail if is_instance_valid(app.race_mode_transition_rail) else app.content
	var button := area.find_child(id, true, false) as BaseButton
	if not is_instance_valid(button) or not button.is_visible_in_tree():
		errors.append("unavailable %s on %s" % [id, app.screen])
		return false
	var pos := button.get_global_rect().get_center()
	if id == "MenuAccount": pos.x = button.get_global_rect().end.x - 20
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = pos
		event.global_position = pos
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		root.push_input(event, true)
	return true

func trace(button: String, destination: String, label: String, interrupt_after := 0) -> void:
	await process_frame
	var origin: String = app.screen
	if not is_instance_valid(app.menu_body_slot):
		errors.append("%s has no navigable menu body" % label)
		return
	var axis := "x" if "garage" in [origin, destination] else "y"
	var extent: float = app.menu_body_slot.size[axis]
	var previous_departure: Control = app.outgoing_menu_page
	var departure_offset: float = previous_departure.position[axis] / extent if is_instance_valid(previous_departure) else 0.0
	var began := Time.get_ticks_usec()
	var previous := began
	if not click(button): return
	var dispatch_ms := (Time.get_ticks_usec() - began) / 1000.0
	if app.screen != destination:
		errors.append("%s reached %s" % [label, app.screen])
		return
	var reversing_departure: bool = is_instance_valid(previous_departure) and previous_departure == app.menu_body and not is_instance_valid(app.outgoing_menu_page)
	var frames: Array[Dictionary] = []
	var settled_ms := -1.0
	var live_ms := -1.0
	var content_ms := -1.0
	var page: Control
	while Time.get_ticks_usec() - began < 30000000:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var elapsed := (now - began) / 1000.0
		var gap := (now - previous) / 1000.0
		previous = now
		var incoming: float = app.menu_body.position[axis] / extent
		var outgoing: float = app.outgoing_menu_page.position[axis] / extent if is_instance_valid(app.outgoing_menu_page) else -1.0
		if not is_instance_valid(page):
			page = app.content.find_child(PAGE_NAMES[destination], true, false)
		var visible := is_instance_valid(page) and page.is_visible_in_tree() and absf(incoming) < 1.0
		var moving := is_instance_valid(app.menu_page_motion)
		if visible and content_ms < 0: content_ms = elapsed
		if not moving and is_zero_approx(incoming) and visible and settled_ms < 0:
			settled_ms = elapsed
		if destination == "garage" and visible and live_ms < 0 and is_instance_valid(app._retained_garage):
			if live_workshop(app._retained_garage.showroom):
				live_ms = elapsed
		frames.append({
			"t": snappedf(elapsed, 0.01), "gap": snappedf(gap, 0.01),
			"in": snappedf(incoming, 0.0001), "out": snappedf(outgoing, 0.0001),
			"content": visible, "moving": moving,
		})
		if interrupt_after > 0 and frames.size() >= interrupt_after: break
		if settled_ms >= 0 and (destination != "garage" or live_ms >= 0) and elapsed > maxf(settled_ms, live_ms) + 350.0: break
	if interrupt_after == 0 and (settled_ms < 0 or (destination == "garage" and live_ms < 0)):
		errors.append("unfinished " + label)
	if interrupt_after == 0 and app.menu_body.mouse_behavior_recursive == Control.MOUSE_BEHAVIOR_DISABLED:
		errors.append("arrived page still rejects input: " + label)
	var route := {
		"label": label, "from": origin, "to": destination, "width_or_height": extent,
		"dispatch_ms": dispatch_ms, "first_frame_ms": frames[0].t, "content_ms": content_ms,
		"settled_ms": settled_ms, "full_room_ms": live_ms, "frames": frames,
		"reversing_departure": reversing_departure,
		"departure_offset": departure_offset,
	}
	check_motion(route, interrupt_after)
	routes.append(route)

func check_motion(route: Dictionary, interrupted: int) -> void:
	# Retargeting to the page that is still on-screen can be a tiny rollback.
	# Its first observed position is relative to the preceding rendered original.
	var previous: float = 1.0 - minf(1.0, absf(route.departure_offset)) * 0.5 if route.reversing_departure else 0.0
	var largest_step := 0.0
	var largest_gap := 0.0
	var tail_gap := 0.0
	var moving_draws := 0
	var visible_position := previous
	var advanced_ms := 0.0
	var longest_hold_ms := 0.0
	for frame: Dictionary in route.frames:
		if route.settled_ms >= 0 and frame.t > route.settled_ms + 0.011:
			tail_gap = maxf(tail_gap, frame.gap)
			continue
		# The departing page can move while the incoming page is still outside
		# the clipped viewport. Count the average of their visible displacements.
		var progress := (minf(1.0, absf(frame.out)) + maxf(0.0, 1.0 - absf(frame["in"]))) * 0.5 if frame.moving else 1.0
		var step := absf(progress - previous)
		if step >= 0.005: moving_draws += 1
		longest_hold_ms = maxf(longest_hold_ms, frame.t - advanced_ms)
		if absf(progress - visible_position) >= 0.005:
			advanced_ms = frame.t
			visible_position = progress
		largest_step = maxf(largest_step, step)
		largest_gap = maxf(largest_gap, frame.gap)
		previous = progress
	route.max_gap_ms = largest_gap
	route.max_jump_pct = largest_step * 100.0
	route.movement_draws = moving_draws
	route.max_after_ms = tail_gap
	route.longest_hold_ms = longest_hold_ms
	print("FRAME_ROUTE %s gap %.1f ms, largest step %.1f%%, %d moving draws, hold %.1f ms, tail %.1f ms" % [route.label, largest_gap, route.max_jump_pct, moving_draws, longest_hold_ms, tail_gap])
	if report_only: return
	if largest_gap > MAX_DRAW_GAP_MS:
		errors.append("%s froze for %.1f ms" % [route.label, largest_gap])
	if largest_step > MAX_VIEWPORT_STEP:
		errors.append("%s jumped %.1f%% of the viewport" % [route.label, route.max_jump_pct])
	if interrupted == 0 and not route.reversing_departure and moving_draws < MIN_MOVING_DRAWS:
		errors.append("%s drew only %d visible steps" % [route.label, moving_draws])
	if not route.reversing_departure and longest_hold_ms > MAX_STILL_MS:
		errors.append("%s held the same visible position for %.1f ms" % [route.label, longest_hold_ms])

func live_workshop(room) -> bool:
	if not room.showroom_ready or room.get("preparing") == true or room.get("interaction_ready") == false: return false
	if not room.is_visible_in_tree() or not is_instance_valid(room.car) or not room.car.model_ready: return false
	var reflections = room.reflections
	if not is_instance_valid(reflections) or not reflections.enabled or reflections.views.size() != 2: return false
	var cover := room.find_child("GarageOpeningPicture", true, false) as Control
	return (not is_instance_valid(cover) or not cover.is_visible_in_tree()) and reflections.floor_material.get_shader_parameter("reflection_enabled") and reflections.deck_material.get_shader_parameter("reflection_enabled")

func record_studio() -> void:
	if not is_instance_valid(app._retained_garage): return
	var room = app._retained_garage.showroom
	if not is_instance_valid(room.car) or not is_instance_valid(room.reflections):
		errors.append("missing interactive car or workshop reflections")
		return
	if first_studio_id == 0: first_studio_id = room.get_instance_id()
	if first_studio_id != room.get_instance_id():
		errors.append("return replaced the live workshop")
	var cover = room.find_child("GarageOpeningPicture", true, false)
	var reflections = room.reflections
	var receipt := {
		"vehicle": room.car.vehicle_id, "car_ready": room.car.model_ready,
		"main_4x_msaa": room.showroom_viewport.msaa_3d == Viewport.MSAA_4X,
		"reflection_targets": reflections.views.size(), "enabled": reflections.enabled,
		"floor_reflecting": reflections.floor_material.get_shader_parameter("reflection_enabled"),
		"deck_reflecting": reflections.deck_material.get_shader_parameter("reflection_enabled"),
		"opening_cover": is_instance_valid(cover) and cover.is_visible_in_tree(),
		"same_studio": room.get_instance_id() == first_studio_id,
	}
	studio_receipts.append(receipt)
	if not receipt.car_ready or receipt.opening_cover or receipt.reflection_targets != 2 or not receipt.enabled or not receipt.floor_reflecting or not receipt.deck_reflecting or not receipt.main_4x_msaa:
		errors.append("workshop appearance or interaction failed")
