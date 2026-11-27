extends "res://tests/test_incremental_road_append.gd"
## Compare entry and placement shortcuts with the full compiler and renderer.
const APPEND = preload("res://editor/object_append_preview.gd")
const PACKING = preload("res://rendering/mesh_vertex_packing.gd")
const ACCELERATION = preload("res://track/geometry_acceleration.gd")

func check_uploads() -> void:
	var native: RefCounted = ACCELERATION.roads()
	check(native != null and native.has_method("index_editor_upload"),"installed tile accelerator is available")
	if native == null or not native.has_method("index_editor_upload"): return
	var doc: Dictionary = dense(78)
	var track: NativeTrack = TrackCompiler.compile(doc)
	ROAD_PREPARATION.prepare_worker(track,true)
	var packet: Dictionary = ROAD_PREPARATION.run_editor(Callable(),track)
	var original_vertices := 0
	var upload_vertices := 0
	for part: Dictionary in packet.parts:
		var streams: Array = part.arrays
		original_vertices += streams[Mesh.ARRAY_VERTEX].size()
		var indexed: Array = native.index_editor_upload(streams)
		upload_vertices += streams[Mesh.ARRAY_VERTEX].size() if indexed.is_empty() else indexed[Mesh.ARRAY_VERTEX].size()
		if indexed.is_empty() or DisplayServer.get_name() == "headless": continue
		var before := ArrayMesh.new()
		before.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,streams)
		var after := ArrayMesh.new()
		after.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,indexed)
		var direct: Dictionary = after.get("_surfaces")[0]
		before = await PACKING.pack_cooperative(before,Callable(),native)
		after = await PACKING.pack_cooperative(after,Callable(),native)
		var a: Dictionary = before.get("_surfaces")[0]
		var b: Dictionary = after.get("_surfaces")[0]
		if native.editor_upload_is_packed(indexed):
			check(direct == a,"certified tile matches the original encoded vertices and bounds")
		check(a == b,"encoded surface matches for "+str(part.tile)+" "+str(part.role))
	print("ROAD_UPLOAD vertices_before=",original_vertices," vertices_after=",upload_vertices)
	check(upload_vertices < original_vertices,"worker reduces the actual vertices uploaded")
	for theme: String in ["pine","desert","night_city","storm"]:
		var visual := NativeTrackVisual.new()
		visual.theme_id = theme
		var plan: Dictionary = visual._cover_layout(track)
		check(plan.sites == visual._portable_cover_sites(track,theme == "desert"),theme+" cover order and exclusions agree")
		visual.free()

func compare(doc: Dictionary, kind: String, at: Vector2, expected: bool) -> void:
	var before: NativeTrack = TrackCompiler.compile(doc)
	var original: String = track_digest(before)
	var next := doc.duplicate(true)
	next.objects.append({"kind":kind,"position":[at.x,at.y],"rotation":0.0})
	var track: NativeTrack = APPEND.compile(next,before,Callable())
	check((track != null) == expected,kind+" selects the correct path")
	if track != null:
		var ordinary: NativeTrack = TrackCompiler.compile(next)
		check(PREPARED.fields(track) == PREPARED.fields(ordinary),kind+" complete simulation, route and authoring data match")
		check(original == track_digest(before),kind+" preserves the predecessor")

func track_digest(t: NativeTrack) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(var_to_bytes(PREPARED.fields(t)))
	return hash.finish().hex_encode()

func check_object_compilation() -> void:
	var pine: Dictionary = dense(78)
	var sand: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/editor_review_user_track.json"))
	compare(pine,"tree",Vector2(6,11),true)
	compare(sand,"rock",Vector2(6,11),true)
	compare(pine,"cone",Vector2(-5,-2),true)
	compare(pine,"tree",Vector2(205,202),false)
	compare(pine,"puddle",Vector2(12,8),false)
	pine.automatic_scenery = true
	compare(pine,"tree",Vector2(6,11),false)

func check_cover() -> void:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/editor_review_user_track.json"))
	var track: NativeTrack = TrackCompiler.compile(doc)
	var false_callback: Callable = func() -> bool: return false
	var relief = preload("res://track/desert_road_relief.gd").new(track)
	var checksums: Array = []
	for prepared: bool in [false,true]:
		var node := NativeTrackVisual.new()
		root.add_child(node)
		node.theme_id = "desert"
		node.editor_preview = true
		node._menu_slices = true
		node._slice_started = Time.get_ticks_usec()
		if prepared: track.editor_cover_packet = NativeTrackVisual.prepare_entry_cover(track,false_callback)
		await node._build_low_cover(track)
		await relief.apply(node,true)
		var mesh: ArrayMesh = node.get_node("DesertLowCover").mesh
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		for i: int in range(mesh.get_surface_count()): digest.update(var_to_bytes(mesh.surface_get_arrays(i)))
		var sig: Array = [mesh.get_surface_count(),digest.finish().hex_encode(),node.scenic_count,node.get_meta("desert_stones"),node.get_meta("desert_roadside_stones")]
		checksums.append(sig)
		print("COVER ",sig)
		node.free()
	check(checksums[0]==checksums[1],"prepared cover matches complete renderer surface streams and counts")


func check_prop_bounds() -> void:
	var kinds: Array = [["pine","tree"],["desert","rock"],["pine","cone"],["night_city","bench"],["winter","snow_lantern"]]
	for pair: Array in kinds:
		var track := NativeTrack.new()
		track.metadata = {"creator_document":{"objects":[{"kind":pair[1],"position":[6.0,11.0],"rotation":37.0}]},"scenery_objects":[]}
		var expected := NativeTrackVisual.new()
		var candidate := NativeTrackVisual.new()
		for kit: NativeTrackVisual in [expected,candidate]:
			kit.theme_id = pair[0]
			kit.colors = TrackTheme.palette(pair[0])
			kit.editor_preview = true
			kit._capture_editor_prop_arrays = kit == candidate
			kit._build_placed_objects(track)
		# A capture omits the contact group supplied by the final placement batch.
		var originals: Array = expected.get_children().filter(func(node: Node) -> bool: return not node.is_in_group("contact_lighting"))
		var captured: Array = candidate.get_children().filter(func(node: Node) -> bool: return not node.is_in_group("contact_lighting"))
		check(originals.size() == captured.size(),pair[1]+" captures every drawable object component")
		for i: int in range(mini(captured.size(),originals.size())):
			var child: Node = captured[i]
			if child.has_meta("editor_prop_bounds"):
				var original: MeshInstance3D = originals[i] as MeshInstance3D
				check(original != null and original.mesh.get_aabb() == child.get_meta("editor_prop_bounds"),pair[1]+" preserves the bounds used for batching")
		expected.free()
		candidate.free()

func run() -> void:
	await process_frame
	check_object_compilation()
	check_prop_bounds()
	await check_uploads()
	if DisplayServer.get_name() != "headless": await check_cover()
	finish()
