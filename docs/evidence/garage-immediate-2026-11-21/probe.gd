extends SceneTree

var app
var out: String
var dwell: int
var stats: Dictionary = {}
var first_studio: Node

func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): out = arg.trim_prefix("--output=")
		if arg.begins_with("--dwell="): dwell = int(arg.trim_prefix("--dwell="))
	run.call_deferred()

func run() -> void:
	var began := Time.get_ticks_usec()
	app = load("res://core/app.tscn").instantiate()
	root.add_child(app)
	while not app.startup_complete: await process_frame
	# The offline account screen has no menu header. Enter the ordinary Race
	# page, then drive the Garage through its actual header button.
	app._show_screen("tracks")
	app._publishing_slots_foreground = true
	var loader = app.get("_garage_preloader")
	if is_instance_valid(loader) and "foreground" in loader: loader.foreground = true
	await RenderingServer.frame_post_draw
	stats.initial_menu_ms = (Time.get_ticks_usec() - began) / 1000.0
	var first_menu := Time.get_ticks_usec()
	while Time.get_ticks_usec() < first_menu + 1000 * dwell: await RenderingServer.frame_post_draw
	if dwell < 0:
		while Time.get_ticks_usec() < first_menu + 45000000:
			if is_instance_valid(loader.studio) and loader.studio.prepared: break
			await RenderingServer.frame_post_draw
	stats.prepared_before_tap = is_instance_valid(loader.studio) and loader.studio.prepared
	await process_frame
	stats.dwell_ms = (Time.get_ticks_usec() - first_menu) / 1000.0
	stats.first = await enter_garage("first")
	if stats.first.get("ready", false):
		# Allow a stable comparison alongside the actual first completed render.
		for i in 6: await RenderingServer.frame_post_draw
		save_frames(first_studio, "settled")
		await process_frame
		app._show_screen("settings")
		for i in 3: await RenderingServer.frame_post_draw
		await process_frame
		stats.reentry = await enter_garage("reentry")
	stats.renderer = RenderingServer.get_current_rendering_method()
	stats.device = RenderingServer.get_video_adapter_name()
	var report := FileAccess.open(out.path_join("report.json"), FileAccess.WRITE)
	report.store_string(JSON.stringify(stats, "  "))
	report.close()
	print("GARAGE_TAP_BENCH ",JSON.stringify(stats))
	var passed: bool = stats.first.get("ready",false) and stats.get("reentry",{}).get("same_studio",false)
	# Finish actual music and GUI playbacks after the final recorded draw.
	var music = root.get_node_or_null("AudioWorld")
	if music != null:
		music.set_process(false)
		for player: AudioStreamPlayer in music.find_children("*","AudioStreamPlayer",true,false):
			player.stop()
			player.stream = null
	app.queue_free()
	await create_timer(0.3).timeout
	quit(0 if passed else 1)

func enter_garage(tag: String) -> Dictionary:
	var button: Button = app.root_ui.find_child("Tab_garage",true,false)
	var row: Dictionary = {"ready":false,"from":app.screen,"tag":tag}
	if button == null or not button.is_visible_in_tree(): return row
	var point := button.get_global_rect().get_center()
	row.before = monitors()
	row.feature_ms_before = app.feature_load_ms.duplicate()
	var started := Time.get_ticks_usec()
	for pressed: bool in [true,false]:
		var ev := InputEventMouseButton.new()
		ev.position = point
		ev.global_position = point
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		root.push_input(ev,true)
	row.dispatch_ms = (Time.get_ticks_usec() - started) / 1000.0
	row.feature_ms_after = app.feature_load_ms.duplicate()
	var last := started
	var stage := ""
	row.stages = []
	row.draws = 0
	row.max_frame_ms = 0.0
	while Time.get_ticks_usec() < started + 30000000:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var ms := (now - started) / 1000.0
		row.draws += 1
		row.max_frame_ms = maxf(row.max_frame_ms,(now-last)/1000.0)
		last = now
		if app.screen != "garage": continue
		if not row.has("page_ms"): row.page_ms = ms
		var page = app._retained_garage
		if not is_instance_valid(page): continue
		var studio = page.showroom
		if not is_instance_valid(studio) or not studio.is_visible_in_tree(): continue
		var next: String
		if not studio.showroom_ready:
			if is_instance_valid(studio.car): next = "building_room" if studio.car.model_ready else "building_car"
			elif not studio.has_method("_work_allowed") or studio._work_allowed(): next = "waiting_on_resources_or_build"
			else: next = "waiting_for_idle_or_motion"
		elif studio.get("preparing")==true: next = "drawing_full_room"
		else: next = "interactive"
		if next != stage:
			stage = next
			row.stages.append({"stage":stage,"ms":ms,"loads":str(studio.get("_loads")),"monitors":monitors()})
		if not studio.showroom_ready or studio.get("preparing")==true or studio.get("interaction_ready")==false: continue
		if not is_instance_valid(studio.car) or not studio.car.model_ready: continue
		var cover = studio.find_child("GarageOpeningPicture",true,false)
		if is_instance_valid(cover) and cover.is_visible_in_tree(): continue
		var refl = studio.reflections
		if refl == null or not refl.enabled or refl.views.size()!=2: continue
		if not refl.floor_material.get_shader_parameter("reflection_enabled") or not refl.deck_material.get_shader_parameter("reflection_enabled"): continue
		if not row.has("full_render_ms"): row.full_render_ms = ms
		if app.menu_page_motion != null and app.menu_page_motion.is_running(): continue
		row.ready = true
		row.interactive_draw_ms = ms
		row.same_studio = first_studio == studio
		if tag == "first": first_studio = studio
		row.vehicle = studio.car.vehicle_id
		row.script = studio.get_script().resource_path
		row.main_view = str(studio.showroom_viewport.size)
		row.msaa = [studio.showroom_viewport.msaa_3d,refl.views[0].msaa_3d,refl.views[1].msaa_3d]
		row.reflection_view = str(refl.views[0].size)
		row.reflection_draws = Array(refl.draw_requests)
		row.meshes = studio.camera.get_parent().find_children("*","MeshInstance3D",true,false).size()
		row.camera = str(studio.camera.transform)
		row.after = monitors()
		save_frames(studio,tag)
		if tag == "first": row.base_identity = base_identity(studio.car)
		break
	print("GARAGE_TAP_ENTRY ",JSON.stringify(row))
	return row

func monitors() -> Dictionary:
	var base: Resource = ResourceLoader.get_cached_ref("res://vehicle/modular_car_base.gd")
	return {"base_hits":base.hits if base != null else 0,
		"draw_pipelines":Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW),
		"surface_pipelines":Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE),
		"specialized_pipelines":Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)}

func base_identity(car) -> Dictionary:
	var base = load("res://vehicle/modular_car_base.gd")
	var holder = load(base.path_for(car)).instantiate()
	var data = holder.get_meta("modular_car_base",{})
	var validation = load("res://vehicle/prepared_asset_sources.gd")
	var saved = validation.runtime_projection(data.get("sources",{}))
	var current = validation.runtime_hashes(car.model_id)
	var diff: Array = []
	for path: String in current:
		if current[path]!=saved.get(path): diff.append(path)
	holder.free()
	return {"correct_key":data.get("key",[])==base.key_for(car),"source_differences":diff}

func save_frames(studio, tag: String) -> void:
	root.get_texture().get_image().save_png(out.path_join(tag+"-screen.png"))
	studio.showroom_viewport.get_texture().get_image().save_png(out.path_join(tag+"-room.png"))
