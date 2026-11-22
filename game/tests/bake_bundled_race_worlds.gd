extends SceneTree
## Offline bake. Use the pinned native renderer so instance buffers, generated
## images and specialized materials have the same representation as a race.
const ROADS = preload("res://editor/road_preparation.gd")
const WORLDS = preload("res://track/prepared_world_cache.gd")
const ARTIFACT = preload("res://track/prepared_world_artifact.gd")

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var gates_only: bool = args.size() == 2 and args[1] == "--gates"
	var identity_only: bool = args.size() == 2 and (args[1] == "--identities" or gates_only)
	if (args.size() != 1 and not identity_only) or (not identity_only and DisplayServer.get_name() == "headless"):
		printerr("Pass an output directory. Baking scenes requires a native renderer.")
		quit(1)
		return
	var output: String = args[0]
	DirAccess.make_dir_recursive_absolute(output)
	var cases: Array[Dictionary] = []
	for item: Dictionary in BuiltinTracks.entries(): cases.append({"path":item.path,"native":true})
	var root_path := "res://resources/cloud_tracks/"
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root_path+"index.json"))
	for name: String in index.documents.values(): cases.append({"path":root_path+name,"native":false})
	var tracks: Dictionary = {}
	preload("res://track/road_mesh_disk_cache.gd").directory = ""
	preload("res://race/checkpoint_layout_disk_cache.gd").directory = ""
	for item: Dictionary in cases:
		var track: NativeTrack
		if item.native: track = NativeTrack.read(item.path)
		else:
			var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(item.path))
			track = TrackCompiler.compile(doc.get("document",doc))
		if track == null or (not identity_only and not await bake(track,output)):
			printerr("Race world bake failed for ",item.path)
			quit(1)
			return
		if gates_only and not bake_gates(track,output):
			printerr("Checkpoint round trip failed for ",item.path)
			quit(1)
			return
		tracks[track.content_hash] = [track.metadata.get("theme","pine"),preload("res://race/bundled_world_geometry.gd").digest(track)]
	var manifest := FileAccess.open(output.path_join("tracks.json"),FileAccess.WRITE)
	if manifest == null: quit(1); return
	manifest.store_string(JSON.stringify({"tracks":tracks,"engine":Engine.get_version_info().hash,"visual":NativeTrackVisual.VERSION,"props":CreatorPropVisual.VERSION,"contact":ContactShading.VERSION},"  "))
	manifest.close()
	print("BAKED_RACE_WORLDS ",tracks.size())
	quit()

func bake_gates(track: NativeTrack, output: String) -> bool:
	var session := TrackSession.new()
	session._configure(track,"",{},false)
	var versions: Array = [RaceRules.KEY,TrackSession.NOTICE_LAYOUT_VERSION,RaceRules.CHECKPOINT_LAYOUT_VERSION]
	var key: String = session.LAYOUT_CACHE.key_for(track,versions,true)
	var format = preload("res://race/checkpoint_layout_artifact.gd")
	var payload: PackedByteArray = format.encode(track._race_gates,track,versions)
	if key.is_empty() or payload.is_empty() or var_to_bytes(format.new().decode(payload,track,versions)) != var_to_bytes(track._race_gates):
		return false
	var data := Resource.new()
	data.set_meta("platform",OS.get_name()+"/"+Engine.get_architecture_name())
	data.set_meta("identity",key)
	data.set_meta("payload",payload)
	return ResourceSaver.save(data,output.path_join(track.compiled_content_hash+".gates.res"),ResourceSaver.FLAG_COMPRESS) == OK

func bake(track: NativeTrack, output: String) -> bool:
	var visual := NativeTrackVisual.new()
	visual.preserve_relief_surfaces = true
	visual.cache_race_world = true
	visual.persist_race_world = false
	visual.persist_road_meshes = false
	var bridge := BridgePresentation.new(track)
	if not track.metadata.get("creator_document",{}).get("pieces",[]).is_empty():
		var packet: Dictionary = ROADS.prepare(track,true,false,Callable(),false,{},"",bridge.road_surface,bridge.visual_relief)
		visual.race_road_packet = ROADS.with_winter_cover(packet,track,Callable())
	root.add_child(visual)
	WORLDS.trim_cache()
	await visual.build(track,bridge,true,false)
	var ok: bool = visual.world_built and not WORLDS.entries.is_empty()
	if ok:
		var entry: Dictionary = WORLDS.entries[-1]
		var artifact := ARTIFACT.new()
		artifact.cache_id = track.content_hash
		artifact.scene = entry.scene
		artifact.world_metadata = entry.metadata
		artifact.prop_indices = PackedInt32Array(entry.props)
		artifact.tyre_index = entry.tyres
		artifact.scenic_count = entry.scenic_count
		artifact.estimated_bytes = entry.bytes
		ok = ResourceSaver.save(artifact,output.path_join(track.content_hash+".res"),ResourceSaver.FLAG_COMPRESS) == OK
	visual.free()
	WORLDS.trim_cache()
	NativeTrackVisual.trim_editor_cache()
	return ok
