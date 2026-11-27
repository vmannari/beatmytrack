extends "res://tests/test_incremental_road_append.gd"
## Shared fingerprints for the native and portable editor builders.

const SECTIONS = preload("res://editor/road_sections.gd")
const GROUND = preload("res://editor/preview_ground.gd")
const GOLDENS = "res://tests/fixtures/editor_edit_geometry.json"

func fixture(theme: String) -> Dictionary:
	var doc: Dictionary = TrackDocument.create_blank()
	doc.id = "edit_geometry"; doc.theme = theme; doc["automatic_scenery"] = false
	var turn: Dictionary = RoadPieces.create("curve",Vector2(-18,-20),0.0,8.0)
	var tip: Dictionary = RoadPieces.end_pose(turn)
	doc.pieces = [straight(Vector2(-36,-20),0.0,18.0),turn,
		RoadPieces.create("hairpin",tip.position,tip.heading,8.0),
		RoadPieces.create("spline",Vector2(-26,18),20.0,8.0),
		RoadPieces.create("bridge",Vector2(-22,-45),90.0,8.0)]
	doc.paint = [{"surface":2,"mode":"line","shape":"round","width":6.0,"points":[[-20,-28],[-6,-10]],"protect_road":false}]
	doc.objects = [{"kind":"rock","position":[-11.0,15.0],"rotation":0.0}]
	return doc

func compiled(doc: Dictionary) -> NativeTrack:
	var track: NativeTrack = TrackCompiler.compile(doc)
	if track == null: return null
	CreatorPreviewMasks.prepare(track,doc.paint,{})
	track.editor_ground_key = GROUND.key_for(track)
	return track

func terrain_signature(visual: NativeTrackVisual) -> String:
	for child: Node in visual.get_children():
		if not child is MeshInstance3D or child.material_override == null or not child.material_override.has_meta("surface_dynamic_material"): continue
		var material: ShaderMaterial = child.material_override.get_meta("surface_dynamic_material")
		if material == null or material.get_shader_parameter("surface_low") == null: continue
		var masks: Array = []
		for uniform: String in ["surface_low","surface_high"]:
			masks.append(material.get_shader_parameter(uniform).get_image().get_data())
		for uniform: String in ["terrain_slots","terrain_packed","terrain_region_channel","terrain_region_low","terrain_uniform_enabled"]:
			masks.append(material.get_shader_parameter(uniform))
		return SECTIONS.digest(masks)
	return ""

func run() -> void:
	if "--transactions" in OS.get_cmdline_user_args():
		for theme: String in ["pine","winter","desert"]: await transactions(theme)
		finish()
		return
	var portable: bool = "--fallback" in OS.get_cmdline_user_args()
	if portable:
		preload("res://track/geometry_acceleration.gd").enabled = false
		SECTIONS.native_streams = false
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GOLDENS))
	var backend: String = "portable" if portable else "native"
	for theme: String in TrackTheme.IDS:
		var doc: Dictionary = fixture(theme)
		var errors: Array[String] = TrackDocument.validate(doc)
		check(errors.is_empty(),theme+" accepts the mixed road fixture "+str(errors))
		if not errors.is_empty(): continue
		var track: NativeTrack = compiled(doc)
		var parts: Array = []
		for part: Dictionary in ROAD_PREPARATION.run_editor(Callable(),track).parts:
			parts.append([part.role,part.get("arguments",[]),part.tile,part.mesh_key])
		var view := NativeTrackVisual.new()
		view.editor_preview = true; view.theme_id = theme; view.colors = TrackTheme.palette(theme)
		await view._build_terrain(track)
		var sample: Dictionary = {"mesh_sections":parts.size(),"roads":SECTIONS.digest(parts),"ground":track.editor_ground_key,
			"terrain":terrain_signature(view),"collision":SECTIONS.digest([track.cells,track.deck_cells,track.kerbs.triangles,track.snow_banks.triangles])}
		view.free()
		check(not parts.is_empty() and not sample.terrain.is_empty(),theme+" produces road geometry and both terrain masks")
		print("EDIT_GEOMETRY ",JSON.stringify({"backend":backend,"theme":theme,"sample":sample}))
		var original: Dictionary = expected[theme]
		original.mesh_sections = int(original.mesh_sections)
		check(original == sample,theme+" reproduces the original geometry and mask bytes")
	finish()

func road_nodes(view: NativeTrackVisual) -> Dictionary:
	var result: Dictionary = {}
	for child: Node in view.get_children():
		if child is MeshInstance3D and child.get_meta("editor_layer","") == "road":
			result[child.get_instance_id()] = child.mesh.get_instance_id()
	return result

func feature_meshes(view: NativeTrackVisual) -> Array:
	var result: Array = []
	for child: Node in view.get_children():
		if child is MeshInstance3D and child.get_meta("editor_layer","") == "features":
			result.append(SECTIONS.digest(child.mesh.surface_get_arrays(0)))
	result.sort()
	return result

func transactions(theme: String) -> void:
	var doc: Dictionary = fixture(theme)
	var before: NativeTrack = compiled(doc)
	check(before != null,theme+" prepares the original track")
	if before == null: return
	var world := EditorWorld.new(); world.theme_id = theme; root.add_child(world)
	var canvas := EditorCanvas.new(); root.add_child(canvas); canvas.document = doc; world.follow_canvas(canvas)
	world.show_track(before)
	while world._building: await process_frame
	var old_roads: Dictionary = road_nodes(world.visual)
	var features: Array = feature_meshes(world.visual)
	var ground: String = terrain_signature(world.visual)
	var painted: Dictionary = doc.duplicate(true)
	painted.paint.append({"surface":2,"mode":"line","shape":"round","width":5.0,"points":[[26,24],[31,29]],"protect_road":true})
	var after: NativeTrack = compiled(painted)
	world.show_track(after)
	while world._building: await process_frame
	var painted_ground: String = terrain_signature(world.visual)
	check(not old_roads.is_empty() and road_nodes(world.visual) == old_roads,theme+" paint retains the installed road nodes and meshes")
	check(not ground.is_empty() and painted_ground != ground,theme+" presents the painted terrain")
	check(feature_meshes(world.visual) == features,theme+" retained roads preserve the original bridge, finish and snow features")
	var armed: Array[bool] = [true]
	var restore_during_install: Callable = func(child: Node) -> void:
		if armed[0] and child.get_meta("editor_layer","") == "terrain":
			armed[0] = false
			world.show_track(after)
	world.visual.child_entered_tree.connect(restore_during_install)
	world.show_track(before)
	while world._building: await process_frame
	check(not armed[0] and world._visual_track == after and terrain_signature(world.visual) == painted_ground,theme+" a superseding edit after the geometry swap restores the latest ground")
	world.visual.child_entered_tree.disconnect(restore_during_install)
	if theme == "desert":
		var expanded: Dictionary = painted.duplicate(true)
		expanded.paint.append({"surface":0,"mode":"line","shape":"round","width":8.0,"points":[[30,12],[44,18]],"protect_road":false})
		var old_view: int = world.visual.get_instance_id()
		var old_field: PackedFloat32Array = world.visual.desert_relief.field
		world.show_track(compiled(expanded))
		while world._building: await process_frame
		check(world.visual.get_instance_id() != old_view and old_field != world.visual.desert_relief.field,"painted asphalt replaces the Desert world when its elevation changes")
		var prepared := NativeTrackVisual.new()
		prepared.editor_preview = true; prepared._menu_slices = true; root.add_child(prepared)
		var mesh := BoxMesh.new()
		mesh.set_meta("desert_road_relief",world.visual.desert_relief.VERSION)
		for index: int in range(32):
			var part := MeshInstance3D.new(); part.mesh = mesh; prepared.add_child(part)
		var started: int = Engine.get_process_frames()
		prepared._slice_started = Time.get_ticks_usec()
		await world.visual.desert_relief.apply(prepared,true)
		check(Engine.get_process_frames()-started < 32,"prepared Desert meshes share the available frame budget")
		prepared.free()
	world.queue_free(); canvas.queue_free()
	await process_frame
