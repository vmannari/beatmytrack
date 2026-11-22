extends SceneTree
## Measure numeric preparation and installing that packet into a fresh renderer.
const Roads = preload("res://editor/road_preparation.gd")
var rows: Array[Dictionary] = []

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var selected: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--fixture="): selected = argument.trim_prefix("--fixture=")
	for fixture: String in ["spline_circuit","over_and_under","dust_cloud"]:
		if not selected.is_empty() and fixture != selected: continue
		var document: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/"+fixture+".json"))
		var track: NativeTrack = TrackCompiler.compile(document)
		var began: int = Time.get_ticks_usec()
		var packet: Dictionary = Roads.prepare(track,true)
		var cpu_ms: float = (Time.get_ticks_usec()-began)/1000.0
		if packet.get("parts",[]).is_empty(): quit(1); return
		var support := BridgePresentation.new(track)
		var samples: Array[float] = []
		for repetition: int in range(3):
			var world := NativeTrackVisual.new()
			world.theme_id = TrackTheme.normalized(str(document.theme))
			world.colors = TrackTheme.palette(world.theme_id)
			world.ground_support = support.road_surface
			world.preserve_relief_surfaces = true
			root.add_child(world)
			await process_frame
			began = Time.get_ticks_usec()
			world._menu_slices = true
			world._slice_started = began
			await world._install_prepared_roads(track,packet)
			samples.append((Time.get_ticks_usec()-began)/1000.0)
			if world.road_uploads != packet.parts.size(): quit(1); return
			world.free()
		rows.append({"track":fixture,"road_ms":cpu_ms,"install_ms":samples,"sections":packet.parts.size()})
		print("CREATOR_ROAD_INSTALL ",JSON.stringify(rows[-1]))
	var output: String = OS.get_environment("BMT_LOADING_OUTPUT")
	if not output.is_empty(): FileAccess.open(output,FileAccess.WRITE).store_string(JSON.stringify(rows,"  "))
	quit(1 if rows.is_empty() else 0)
