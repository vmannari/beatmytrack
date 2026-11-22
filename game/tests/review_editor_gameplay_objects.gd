extends SceneTree
## Matched preview and track-furniture views from the production model builders.

const OUTPUT = "res://../docs/evidence/editor-gameplay-objects-2026-11-18"
const ORIGINAL = ["crate", "barrel", "chevron"]
const ADDED = ["foam_block", "jump_timber_ramp", "gravel_trap"]

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var before: bool = "--before" in OS.get_cmdline_user_args()
	var folder: String = ProjectSettings.globalize_path(OUTPUT).path_join(RenderingServer.get_current_rendering_method())
	DirAccess.make_dir_recursive_absolute(folder)
	root.size = Vector2i(960,540)
	root.content_scale_size = root.size
	var result: Error = await capture(ORIGINAL,folder.path_join("props-before.png" if before else "props-after.png"))
	if result == OK and not before: result = await capture(ADDED,folder.path_join("new-objects.png"))
	if result == OK and not before: result = await capture_course(folder)
	print("GAMEPLAY_OBJECT_VIEWS: ",error_string(result))
	quit(0 if result == OK else 1)

func capture(kinds: Array, path: String) -> Error:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",8)
	root.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for kind: String in kinds:
		var panel := ColorRect.new()
		panel.color = Color("222b2b")
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(panel)
		var owner := Button.new()
		panel.add_child(owner)
		var view: SubViewport = ObjectThumbnail._render_preview(owner,kind,"pine")
		view.size = Vector2i(304,370)
		if kind in ADDED:
			var camera: Camera3D = view.get_camera_3d()
			camera.size *= float(ObjectThumbnail.PREVIEW_SIZE.x)/ObjectThumbnail.PREVIEW_SIZE.y
			camera.keep_aspect = Camera3D.KEEP_WIDTH
		var preview := SubViewportContainer.new()
		preview.position = Vector2(5,68)
		panel.add_child(preview)
		view.reparent(preview)
		var label := Label.new()
		label.text = str(CreatorCatalog.family(kind)[1])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size",24)
		panel.add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		label.offset_top = -80
		label.offset_bottom = -40
	for frame: int in range(5):
		await process_frame
		await RenderingServer.frame_post_draw
	var result: Error = root.get_texture().get_image().save_png(path)
	row.free()
	await process_frame
	return result

func capture_course(folder: String) -> Error:
	var doc: Dictionary = TrackDocument.create_blank()
	doc["automatic_scenery"] = false
	var road: Dictionary = RoadPieces.create("straight",Vector2(-42,0),0,10)
	road.length = 84.0
	doc.pieces = [road]
	doc.objects = [
		{"kind":"jump","jump_profile":"timber_ramp_v1","position":[-14,0],"rotation":0},
		{"kind":"foam_block","position":[3,0],"rotation":0},
		{"kind":"gravel_trap","position":[15,0],"rotation":0},
		{"kind":"chevron","position":[-2,5],"rotation":0},
		{"kind":"crate","position":[-4,6],"rotation":25},
		{"kind":"barrel","position":[-5,6],"rotation":0},
	]
	var track: NativeTrack = TrackCompiler.compile(doc)
	if track == null: return ERR_INVALID_DATA
	var stage := Node3D.new()
	root.add_child(stage)
	var visual := NativeTrackVisual.new()
	stage.add_child(visual)
	await visual.build(track,BridgePresentation.new(track),false,false)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	stage.add_child(environment)
	var sun := DirectionalLight3D.new()
	stage.add_child(sun)
	TrackTheme.apply_lighting("pine",environment.environment,sun)
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 23.0
	camera.look_at_from_position(Vector3(7,26,19),Vector3.ZERO)
	camera.current = true
	var car := CarVisual.new()
	stage.add_child(car)
	car.rotation.y = -PI*0.5
	car.position = Vector3(-5.0,0.05,0.0)
	var result: Error = await shot(folder.path_join("course-intact.png"))
	if result != OK:
		stage.free()
		return result
	var sim := VehicleSimulation.new(VehicleCatalog.config("compact"))
	sim.reset(Vector2(-4,0),PI*0.5); sim.state.velocity = Vector2(14,0)
	var frame := DriveFrame.new(); frame.throttle = 255
	for tick in range(90):
		sim.step(frame,track)
		if not sim.state.prop_fragments.is_empty(): break
	for tick in range(40): sim.step(frame,track)
	var snapshot: Array = sim.state.snapshot()
	visual.update_light_props(sim.state)
	var debris: MultiMeshInstance3D = visual.get_node_or_null("FoamPieces")
	if visual.light_instances[0].visible or debris == null or debris.multimesh.instance_count != BreakableProps.FOAM_PIECES or sim.state.snapshot() != snapshot:
		stage.free()
		return ERR_INVALID_DATA
	car.position = VisualGeometry.world(sim.state.position)+Vector3.UP*0.05
	camera.size = 8.8
	camera.look_at_from_position(Vector3(8,12,11),Vector3(6,0,0))
	result = await shot(folder.path_join("course-broken.png"))
	# A cached world must own fresh presentation state on Retry.
	var cache = preload("res://track/prepared_world_cache.gd")
	var key: Array = ["foam-review",track.content_hash]
	cache.remember(key,visual,track)
	var restored := NativeTrackVisual.new()
	stage.add_child(restored)
	if not cache.restore(key,restored): result = ERR_INVALID_DATA
	else:
		restored.update_light_props(VehicleState.new())
		if not restored.light_instances[0].visible or restored.get_node("FoamPieces").multimesh.instance_count != 0: result = ERR_INVALID_DATA
	var single := NativeTrack.new()
	single.metadata = {"creator_document":{"objects":[doc.objects[1]]}}
	var foam_only := NativeTrackVisual.new()
	foam_only._build_placed_objects(single)
	foam_only.update_light_props(sim.state)
	var single_pieces: MultiMeshInstance3D = foam_only.get_node_or_null("FoamPieces")
	if foam_only.has_node("WoodFragments") or single_pieces == null or single_pieces.multimesh.instance_count != BreakableProps.FOAM_PIECES: result = ERR_INVALID_DATA
	foam_only.free()
	stage.free()
	await process_frame
	return result

func shot(path: String) -> Error:
	for frame in range(5): await RenderingServer.frame_post_draw
	return root.get_texture().get_image().save_png(path)
