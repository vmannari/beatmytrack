extends SceneTree
## Run with a graphical renderer and an absolute output directory after --.

func _initialize() -> void: run.call_deferred()
func prop(kind: String, x: float, y: float, angle: float = 180.0) -> Dictionary:
	return {"kind":kind,"position":[x,y],"rotation":angle}
func run() -> void:
	root.size = Vector2i(1280,720)
	root.content_scale_size = root.size
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path():
		printerr("Supply an absolute output directory.")
		quit(1)
		return
	var directory := args[0]
	DirAccess.make_dir_recursive_absolute(directory)
	await studio(directory)
	for fixture: String in ["paddock-pine","paddock-winter","roadside-pine"]:
		var theme := "winter" if fixture == "paddock-winter" else "pine"
		var doc := TrackDocument.create_default()
		doc.theme = theme
		doc.name = "Club paddock"
		doc.points = [[-31,0],[0,0],[32,0],[41,-22],[0,-32],[-38,-22]]
		doc.layout = TrackDocument.road_layout(doc)
		doc.objects = [prop("shed",-8,8),prop("hut",0,7),prop("flag",2.3,6),prop("braking_board",8,5.9),prop("chevron",13,5.9)]
		if theme == "pine":
			doc.objects.append_array([prop("grandstand",7,9.2),prop("banner",-12,5.9),prop("hay_bale",4.8,6.0,166)])
		if fixture == "roadside-pine":
			doc.objects = [prop("parked_car",-8,6.8,165),prop("van",-2.7,7.5,190),prop("car_wreck",2.5,7.5,16),prop("log",9,6.8,168),prop("oil",-7,0.8,32),prop("puddle",7,-1.0,8)]
			doc.paint = [{"surface":3,"width":6.0,"shape":"round","points":[[4.0,12.0],[9.0,13.0],[17.0,11.0],[20.0,13.0]]}]
		doc["automatic_scenery"] = false
		var track := TrackCompiler.compile(doc)
		if track == null: printerr(TrackDocument.validate(doc)); quit(1); return
		if not await photograph(track,Vector2.ZERO,directory.path_join(fixture+".png")):
			quit(1)
			return
	var storm := NativeTrack.read("res://resources/tracks/storm_freight.json")
	var puddle: Dictionary = storm.hazard_objects.filter(func(o: Dictionary) -> bool: return o.kind == "puddle")[0]
	var center := Vector2(puddle.position[0],puddle.position[1])
	if not await photograph(storm,center-Vector2(5,0),directory.path_join("storm-freight.png")):
		quit(1)
		return
	preload("res://editor/road_preparation.gd").construction_script = null
	TrackCompiler.bases.clear()
	CreatorPropVisual.trim_cache()
	NativeTrackVisual.trim_editor_cache()
	SurfaceShaderVariants.cache.clear()
	SurfaceShaderVariants.prepared_keys.clear()
	for frame: int in range(4): await process_frame
	quit.call_deferred()


func photograph(track: NativeTrack, point: Vector2, path: String) -> bool:
	var race: Node = preload("res://core/game.tscn").instantiate()
	race.initial_track = track
	race.production_mode = true
	root.add_child(race)
	while not race.preparation_complete: await process_frame
	race.set_physics_process(false)
	race.set_process(false)
	race.countdown_ticks = 0
	race.paused = true
	race.hud.hide()
	race.race_cues.hide()
	race.sim.state.position = point
	race.sim.state.heading = PI*0.5
	race.previous_position = point
	race._process(0.0)
	race.camera.follow(point,Vector2.ZERO,PI*0.5,0,true)
	for i: int in range(4): await RenderingServer.frame_post_draw
	var saved := root.get_texture().get_image().save_png(path) == OK
	print("RACE_VIEW ",path.get_file())
	race.queue_free()
	await process_frame
	return saved


func studio(directory: String) -> void:
	var kinds := ["shed","hut","grandstand","hay_bale","banner","braking_board","chevron","flag",
		"log","parked_car","van","car_wreck","burning_car","oil","puddle"]
	for family: Array in CreatorCatalog.ASSETS+[["puddle","Puddle","Ground",["puddle"]]]:
		for kind: String in family[3]:
			if kind not in kinds: continue
			var theme: String = CreatorCatalog.OBJECT_BIOMES.get(kind,["pine"])[0]
			var tile := Button.new()
			root.add_child(tile)
			var viewport := ObjectThumbnail._render_preview(tile,kind,theme)
			viewport.size = Vector2i(768,464)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var pixels := viewport.get_texture().get_image()
			if pixels.get_used_rect().size.x < 4 or pixels.save_png(directory.path_join(kind+".png")) != OK:
				quit(1)
				return
			tile.free()
