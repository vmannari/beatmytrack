extends SceneTree
## Compare the race-only road builder with the editor's full section accounting.
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var checks: int = 0
	var failures: int = 0
	var roads = preload("res://editor/road_preparation.gd")
	preload("res://track/road_mesh_disk_cache.gd").directory = ""
	for theme: String in TrackTheme.IDS:
		var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/over_and_under.json"))
		doc.theme = theme
		var track := TrackCompiler.compile(doc)
		var packets: Array[Dictionary] = []
		for retain: bool in [true,false]:
			roads.trim_retained()
			var bridge := BridgePresentation.new(track)
			packets.append(roads.prepare(track,true,false,Callable(),false,{},"",bridge.road_surface,bridge.visual_relief,retain))
		for key: String in ["key","parts","metadata"]:
			checks += 1
			if packets[0].parts.is_empty() or var_to_bytes(packets[0][key]) != var_to_bytes(packets[1][key]):
				failures += 1
				printerr("FAIL ",theme," ordered race road packet field ",key)
		checks += 1
		if int(packets[1].section_hits)+int(packets[1].section_misses) != 0:
			failures += 1
			printerr("FAIL ",theme," race retained editor section work")
	print("RACE_ROAD_PACKET ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
