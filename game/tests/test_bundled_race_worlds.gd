extends "res://tests/test_prepared_world_disk_cache.gd"
## Compare the installed renderer's real nodes, resources and simultaneous draws.
const Bundled = preload("res://race/bundled_race_world.gd")
const Roads = preload("res://editor/road_preparation.gd")

func run() -> void:
	var chosen := OS.get_cmdline_user_args()
	var cases: Array[Dictionary] = []
	for entry: Dictionary in BuiltinTracks.entries():
		cases.append({"name":entry.name,"path":entry.path,"native":true})
	var dir := "res://resources/cloud_tracks/"
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir+"index.json"))
	for name: String in index.documents.values():
		var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir+name))
		doc = doc.get("document",doc)
		cases.append({"name":doc.name,"path":dir+name,"native":false})
	var method: String = Bundled.renderer()
	check(not method.is_empty(),"native rendering and source identity qualify")
	check(Bundled.VARIANT.install(PackedScene.new(),[],PackedInt32Array([0,9])) == null,"damaged mesh references are refused")
	if not method.is_empty(): await cancelled_read(BuiltinTracks.entries()[0].path)
	for item: Dictionary in cases:
		if not chosen.is_empty() and item.name.to_lower() not in chosen: continue
		await compare_track(item,method)
	Roads.construction_script = null
	TrackCompiler.bases.clear()
	CreatorPropVisual.trim_cache()
	SurfaceShaderVariants.cache.clear()
	SurfaceShaderVariants.prepared_keys.clear()
	for frame: int in range(3): await process_frame
	print("BUNDLED_RACE_WORLDS ",checks," checks, ",failures," failures")
	quit.call_deferred(1 if failures else 0)

func cancelled_read(path: String) -> void:
	var track := NativeTrack.read(path)
	var old := Node.new()
	root.add_child(old)
	Bundled.prefetch(track,old)
	check(Bundled.READS.pending.size() == 1,"one mesh load for a race")
	var shared_path: String = Bundled.ROOT+track.compiled_content_hash+".shared.res"
	var request = Bundled.READS.pending.get(shared_path)
	check(request != null and request.scene_requested,"the committed race starts material preparation alongside the mesh read")
	old.free()
	var next := Node.new()
	root.add_child(next)
	Bundled.prefetch(track,next)
	check(Bundled.READS.pending.size() == 1,"a fresh race can take over a pending read")
	check(request != null and Bundled.READS.pending.get(shared_path) == request and request.cover.get_ref() == next,"the replacement cover owns the original material and mesh reads")
	var staged: Resource = Bundled.READS.read_scene(shared_path,Bundled.scene_path(track.compiled_content_hash,Bundled.renderer()))
	Bundled.prefetch(track,next)
	check(staged != null and staged == request.scene and staged == Bundled.READS.read_scene(shared_path,Bundled.scene_path(track.compiled_content_hash,Bundled.renderer())),"qualifying cover shares one material scene across preparation and installation")
	var programs: Node = root.get_node_or_null("BundledRacePrograms")
	check(programs != null and not programs.shaders.is_empty() and programs.shaders.size() <= programs.LIMIT and programs.retained_bytes > 0 and programs.retained_bytes <= programs.SOURCE_LIMIT,"installed shader retention is bounded independently of world entries")
	if programs != null:
		programs.notification(Node.NOTIFICATION_OS_MEMORY_WARNING)
		check(programs.shaders.is_empty(),"memory warning drops retained shader references")
	next.free()
	var deadline: int = Time.get_ticks_msec()+10000
	while not Bundled.READS.pending.is_empty() and Time.get_ticks_msec() < deadline: await process_frame
	check(Bundled.READS.pending.is_empty(),"cancelled reads retire without holding a world")
	if programs != null: check(programs.retained_bytes == 0,"retiring a read cannot repopulate programs after pressure")

func compare_track(item: Dictionary, method: String) -> void:
	var t: NativeTrack
	if item.native: t = NativeTrack.read(item.path)
	else:
		var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(item.path))
		t = TrackCompiler.compile(doc.get("document",doc))
	check(t != null and Bundled.available(t,method),item.name+" local track is eligible")
	var ground: Dictionary = preload("res://race/race_ground_preparation.gd").run(func() -> bool: return false,t,false)
	var gates: PackedByteArray = var_to_bytes(t._race_gates)
	t._race_gates = {}
	var installed_gates: bool = preload("res://race/bundled_checkpoints.gd").restore(t)
	check(installed_gates and var_to_bytes(t._race_gates) == gates,item.name+" exact checkpoint layout and approaches")
	var bridge: BridgePresentation = ground.bridge
	var fresh := NativeTrackVisual.new()
	fresh.preserve_relief_surfaces = true
	fresh.cache_race_world = true
	fresh.persist_race_world = false
	fresh.persist_road_meshes = false
	# Built-in grids can carry the same authored road pieces as creator documents.
	if not t.metadata.get("creator_document",{}).get("pieces",[]).is_empty():
		fresh.race_road_packet = Roads.with_winter_cover(Roads.prepare(t,true,false,Callable(),false,{},"",bridge.road_surface,bridge.visual_relief),t,Callable())
	root.add_child(fresh)
	WORLDS.trim_cache()
	await fresh.build(t,bridge,true,false)
	var expected: Dictionary = WORLDS.entries[-1]
	var actual: Dictionary = Bundled.read(t,expected.key)
	check(not actual.is_empty(),item.name+" installed resources decode")
	if actual.is_empty(): fresh.free(); return
	var other: Array = expected.key.duplicate(true)
	other[5] = []
	check(Bundled.read(t,other).is_empty(),item.name+" custom palette uses ordinary rendering")
	other = expected.key.duplicate(true)
	other[7][0] = false
	check(Bundled.read(t,other).is_empty(),item.name+" different scenery quality uses ordinary rendering")
	var cell: int = t.cells[0]
	t.cells[0] = cell + 1
	check(Bundled.read(t,expected.key).is_empty(),item.name+" changed geometry with original track ID is refused")
	t.cells[0] = cell
	check(actual.props == expected.props and actual.tyres == expected.tyres and actual.scenic_count == expected.scenic_count and actual.metadata == expected.metadata,item.name+" dynamic props, tyres and scenery counts")
	var a: Node3D = expected.scene.instantiate()
	var b: Node3D = actual.scene.instantiate()
	var original := node_signature(a)
	var installed := node_signature(b)
	var matched: bool = hash_value(original) == hash_value(installed)
	if not matched: printerr("FIRST_DIFF ",item.name," ",first_difference(original,installed,"world"))
	check(matched,item.name+" complete node, mesh, material and instance signature")
	a.free(); b.free()
	await compare_views(expected.scene,actual.scene,item.name)
	print("WORLD_CHECK ",item.name," structure=",matched)
	fresh.free()
	WORLDS.trim_cache()
	NativeTrackVisual.trim_editor_cache()
	await process_frame
