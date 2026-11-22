extends "profile_loading_fixes.gd"
## Play the first race on every installed track in one ordinary offline session.

func run() -> void:
	OS.set_environment("BMT_API_URL","")
	root.size = Vector2i(1280,720)
	var output: String = OS.get_environment("BMT_LOADING_OUTPUT")
	if output.is_empty(): printerr("Set BMT_LOADING_OUTPUT to a JSON file."); quit(1); return
	var app: Node = load("res://core/app.tscn").instantiate()
	var folder: String = "user://catalog-timing"
	DirAccess.make_dir_recursive_absolute(folder)
	app.records = load("res://persistence/local_records.gd").new(folder+"/records.json")
	app.records.settings.selected_car = "compact"
	app.records.settings.music_enabled = false
	app.library = load("res://persistence/track_library.gd").new(folder+"/tracks")
	app.cloud_root_override = folder+"/cloud"
	app.race_profile_enabled = true
	root.add_child(app)
	while not app.startup_complete: await process_frame
	check(not app.online.configured,"private offline App")
	app._garage_preloader.idle_ms = 100000000
	app._garage_preloader.foreground = false
	app._garage_preloader.set_process(false)
	load("res://vehicle/vehicle_catalog.gd").selected = "compact"
	var disk = load("res://track/prepared_world_disk_cache.gd")
	var cases: Array[Dictionary] = []
	for item: Dictionary in BuiltinTracks.entries(): cases.append({"name":item.name,"path":item.path,"native":true})
	var source: String = "res://resources/cloud_tracks/"
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source+"index.json"))
	for filename: String in index.documents.values():
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source+filename))
		cases.append({"name":data.get("document",data).name,"path":source+filename,"native":false})
	cases.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.path < b.path)
	if "--reverse" in OS.get_cmdline_user_args(): cases.reverse()
	var seen: Dictionary = {}
	var catalog: Array[Dictionary] = []
	for item: Dictionary in cases:
		var track: NativeTrack
		if item.native: track = NativeTrack.read(item.path)
		else:
			var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(item.path))
			track = load("res://editor/track_compiler.gd").compile(data.get("document",data))
		check(track != null and not seen.has(track.content_hash),item.name+" unique compiled track")
		if track == null: break
		seen[track.content_hash] = true
		track.metadata.cloud_version = "private-catalog-timing"
		app._show_screen("tracks")
		app.selected_track = track
		var started: int = Time.get_ticks_usec()
		await app._start_race(track,false,true)
		var elapsed: float = (Time.get_ticks_usec()-started)/1000.0
		check(is_instance_valid(app.game) and app.game.preparation_complete,item.name+" completed race installation")
		if not is_instance_valid(app.game): break
		var game: Node = app.game
		game.set_physics_process(false)
		game.hitch_diagnostics.persist_enabled = false
		check(game.car.vehicle_id == "compact" and game.sim.state.tick == 0 and game.countdown_ticks == 360 and game.track_session.target_laps == 5,item.name+" car, countdown and driving rules")
		catalog.append({"name":item.name,"path":item.path,"id":track.content_hash,"ready_ms":elapsed,
			"installed_world":game.track_ground.build_costs.get("bundled_world_hit",false),
			"installed_checkpoints":game.preparation_costs.get("ground_worker",{}).get("installed_checkpoints",false)})
		var deadline: int = Time.get_ticks_msec()+5000
		while not disk.pending_writes.is_empty() and Time.get_ticks_msec() < deadline: await process_frame
		app._leave_race()
		for frame: int in range(8): await process_frame
		var result: Dictionary = {"renderer":RenderingServer.get_current_rendering_method(),"catalog":catalog,"checks":checks,"failures":failures}
		FileAccess.open(output,FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
		print("CATALOG_RACE ",item.name," ",elapsed)
	app.queue_free()
	load("res://soundtrack/audio_world.gd").instance().queue_free()
	for frame: int in range(20): await process_frame
	print("CATALOG_RACE_COMPLETE ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
