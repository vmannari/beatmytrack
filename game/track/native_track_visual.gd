class_name NativeTrackVisual
extends "res://track/creator_road_geometry.gd"
## Original matte track kit derived solely from native surface geometry.

const ART = preload("res://track/track_visual_assets.gd")
const VERTEX_PACKING = preload("res://rendering/mesh_vertex_packing.gd")
const STANDARD_FINISH_COLORS: Array[Color] = [Color("d4d5c5"), Color("252f32")]
const WINTER_FINISH_COLORS: Array[Color] = [Color("d1dee5"), Color("647987")]
const DESERT_FINISH_COLORS: Array[Color] = [Color("938267"), Color("635b4b")]
const WORN_ASPHALT_FINISH_COLORS: Array[Color] = [Color("b8b9ad"), Color("42494a")]
static var SURFACE_FACTORS: Texture2D:
	get: return ART.SURFACE_FACTORS
static var WINTER_ICE: Texture2D:
	get: return ART.WINTER_ICE
static var WINTER_ICE_FINISH: Texture2D:
	get: return ART.WINTER_ICE_FINISH
static var WINTER_SNOW: Texture2D:
	get: return ART.WINTER_SNOW
const COLORS: Array[Color] = TrackTheme.PINE # Legacy geometry-debug palette.
static var GRASS_TEXTURE: Texture2D:
	get: return ART.GRASS_TEXTURE
static var GRASS_ALBEDO: Texture2D:
	get: return ART.GRASS_ALBEDO
static var PINE_MEADOW: Texture2D:
	get: return ART.PINE_MEADOW
static var GRASS_RUNOFF: Texture2D:
	get: return ART.GRASS_RUNOFF
static var GRASS_MACRO: Texture2D:
	get: return ART.GRASS_MACRO
static var GRASS_NORMAL: Texture2D:
	get: return ART.GRASS_NORMAL
static var DUNE_FACTORS: Texture2D:
	get: return ART.DUNE_FACTORS
static var DESERT_APRON: Texture2D:
	get: return ART.DESERT_APRON
static var DUNE_ALBEDO: Texture2D:
	get: return ART.DUNE_ALBEDO
static var DESERT_ROAD_ALBEDO: Texture2D:
	get: return ART.DESERT_ROAD_ALBEDO
static var NIGHT_GROUND_ALBEDO: Texture2D:
	get: return ART.NIGHT_GROUND_ALBEDO
static var NIGHT_ASPHALT_WEAR: Texture2D:
	get: return ART.NIGHT_ASPHALT_WEAR
static var desert_road_reference: Vector2:
	get: return ART.desert_road_reference

const TERRAIN_SHADER: Shader = preload("res://track/terrain.gdshader")
const CREATOR_ROAD_SHADER: Shader = preload("res://track/creator_road.gdshader")
const NIGHT_TILE_SIZE: float = 16.0
const NIGHT_ROAD_GROUP_SIZE: float = 16.0


var editor_previous_track: NativeTrack
var editor_dirty_tiles: Dictionary = {}
var _editor_road_job: RefCounted
var editor_objects: NativeTrackVisual
var _editor_cover_layout: Dictionary = {}
var _editor_mask_bindings: Dictionary = {}
var _editor_mask_materials: Dictionary = {}
var editor_cover: NativeTrackVisual
var editor_scenery: NativeTrackVisual
var _editor_scenery_sources: Array = []
var _editor_object_revision: int = 0
var _editor_authored_batches: RefCounted
var _capture_editor_prop_arrays: bool = false
var editor_entry_covered: bool = false
var _upload_packed: bool = false
var _road_upload_mesh: ArrayMesh
var _road_section_key: String = ""
var _share_road_materials: bool = false
var _road_packer: RefCounted
var _mask_job: RefCounted
var _race_masks: Dictionary = {}
var _road_materials: Dictionary = {}
var reusable_road_meshes: Dictionary = {}
var install_vertices: int = 0
var install_peak_vertices: int = 0
var install_yields: int = 0
var _install_frame: int = -1
var road_uploads: int = 0
var road_reuses: int = 0
const INSTALL_VERTEX_BUDGET: int = 24576
var prepare_editor_roads: bool = true
var cache_road_meshes: bool = true
const ROAD_DISK_CACHE = preload("res://track/road_mesh_disk_cache.gd")
const ROAD_CACHE_BUDGET: int = 32 * 1024 * 1024
const ROAD_CACHE_MAX_ENTRIES: int = 8
static var _road_mesh_cache: Array[Dictionary] = []

static func race_roads_need_preparation(track: NativeTrack) -> bool:
	if track.metadata.get("creator_document",{}).get("pieces",[]).is_empty(): return false
	var theme: String = TrackTheme.normalized(str(track.metadata.get("theme","pine")))
	var key: Array = [track.content_hash,VERSION,theme,TrackTheme.palette(theme),true]
	for entry: Dictionary in _road_mesh_cache:
		if entry.key == key: return false
	var world_key: Array = [track.content_hash,VERSION,ContactShading.VERSION,CreatorPropVisual.VERSION,theme,TrackTheme.palette(theme),true]
	world_key.append([true,false,true,false,VisualGeometry.optimize_model_geometry])
	for entry: Dictionary in PREPARED_WORLDS.entries:
		if entry.key == world_key: return false
	# Production disk hits use verified numeric arrays on the CPU worker.
	# Legacy resource artifacts are disposable and rebuild once.
	return true


func _bind_grass(material: ShaderMaterial) -> void:
	material.set_shader_parameter("industrial_asphalt",theme_id == "night_city")
	if theme_id == "night_city": material.set_shader_parameter("night_asphalt_wear",NIGHT_ASPHALT_WEAR)
	material.set_shader_parameter("industrial_ground",theme_id == "night_city")
	if theme_id == "night_city": material.set_shader_parameter("night_ground_albedo",NIGHT_GROUND_ALBEDO)
	material.set_shader_parameter("winter_snow",theme_id == "winter")
	material.set_shader_parameter("surface_factors",SURFACE_FACTORS)
	material.set_shader_parameter("desert_dunes",theme_id == "desert")
	if theme_id == "desert":
		var sun_rotation: Vector3 = TrackTheme.DESERT_SUN_ROTATION
		material.set_shader_parameter("desert_sun_direction",Basis.from_euler(Vector3(deg_to_rad(sun_rotation.x),deg_to_rad(sun_rotation.y),deg_to_rad(sun_rotation.z))).z)
	material.set_shader_parameter("desert_apron",DESERT_APRON)
	material.set_shader_parameter("hybrid_grass",theme_id in ["pine","storm"])
	if not editor_preview or theme_id == "winter":
		material.set_shader_parameter("snow_albedo",WINTER_SNOW)
		material.set_shader_parameter("ice_albedo",WINTER_ICE)
		material.set_shader_parameter("ice_finish",WINTER_ICE_FINISH)
	if not editor_preview or theme_id == "desert":
		material.set_shader_parameter("dune_factors",DUNE_FACTORS)
		material.set_shader_parameter("dune_albedo",DUNE_ALBEDO)
		material.set_shader_parameter("desert_road_albedo",DESERT_ROAD_ALBEDO)
		material.set_shader_parameter("desert_road_reference",desert_road_reference)
	if not editor_preview or theme_id in ["pine","storm"]:
		material.set_shader_parameter("grass_albedo",PINE_MEADOW if theme_id == "pine" else GRASS_ALBEDO)
		material.set_shader_parameter("grass_macro_mask",GRASS_MACRO)
		material.set_shader_parameter("grass_normal",GRASS_NORMAL)


func build(track: NativeTrack, bridge: BridgePresentation, menu_slices: bool = false, restore_cached: bool = true) -> void:
	ground_support = bridge.road_surface
	world_built = false
	_menu_slices = menu_slices
	_slice_started = Time.get_ticks_usec() if menu_slices else 0
	theme_id = TrackTheme.normalized(str(track.metadata.get("theme", "pine")))
	desert_relief = bridge.visual_relief
	colors = TrackTheme.palette(theme_id)
	set_meta("spatial_mask_budget_bytes",track.cells.size()*(20 if desert_relief != null else 16))
	var visual_version: String = VERSION if partition_static_meshes and uniform_terrain_regions else VERSION+"/"+str(partition_static_meshes)+"/"+str(uniform_terrain_regions)
	var world_key: Array = [track.content_hash,visual_version,ContactShading.VERSION,CreatorPropVisual.VERSION,theme_id,colors,partition_night_ground]
	var world_options: Array = [scenery_lods,piece_road_materials,preserve_relief_surfaces,_suppress_night_fx,VisualGeometry.optimize_model_geometry]
	world_key.append(world_options)
	var reuse_world: bool = cache_race_world and not editor_preview
	if reuse_world and restore_cached:
		var identity_started: int = Time.get_ticks_usec() if profile_build else 0
		_world_disk_id = ""
		if persist_race_world and persist_road_meshes:
			var disk = load("res://track/prepared_world_disk_cache.gd")
			_world_disk_id = await disk.identity_cooperative(world_key,world_options,self) if _menu_slices else disk.identity(world_key,world_options)
		if _menu_slices and not _build_is_current(): return
		if profile_build: build_costs.world_disk_identity_us = Time.get_ticks_usec()-identity_started
		var restored: bool = await PREPARED_WORLDS.restore_cooperative(world_key,self) if _menu_slices else PREPARED_WORLDS.restore(world_key,self)
		if _menu_slices and not _build_is_current(): return
		if restored:
			race_road_packet = {}
			world_built = true
			return
	if _menu_slices and not editor_preview and not track.metadata.get("creator_document",{}).get("pieces",[]).is_empty():
		_mask_job = preload("res://editor/work_job.gd").start_owned(CreatorPreviewMasks.race_masks.bind(track),self,build_current)
	if reuse_world and persist_race_world: SurfaceShaderVariants.use_race_programs()
	var ground := ShaderMaterial.new()
	ground.shader = preload("res://track/ground.gdshader")
	ground.set_shader_parameter("surface_factors", SURFACE_FACTORS)
	ground.set_shader_parameter("ground_color", colors[1])
	ground.set_shader_parameter("painted_grass_texture", GRASS_TEXTURE)
	_bind_grass(ground)
	# Opaque roads/banks/props populate depth first. Their hidden terrain and
	# the kilometre-wide backdrop then fail depth before expensive shading.
	if theme_id in ["winter","desert"]: ground.render_priority = 2
	VisualGeometry.box(self, Vector3(1000, 0.1, 1000), Vector3(0, -0.15, 0), ground)
	SurfaceShaderVariants.specialize(ground)
	if theme_id == "night_city" and partition_night_ground and _lamps_inside_terrain(track):
		# This backdrop is hidden by the opaque terrain wherever lamps reach.
		# Keep moon/ambient light, but exclude pointless point-light evaluation.
		(get_child(get_child_count()-1) as MeshInstance3D).layers = 2
	var editor_first: int = get_child_count()
	build_stage = "terrain"
	if editor_preview and _menu_slices and prepare_editor_roads and not track.metadata.get("creator_document",{}).get("pieces",[]).is_empty() and track.editor_roads.get("parts",[]).is_empty():
		_editor_road_job = _start_editor_road_job(track)
	await _build_terrain(track)
	_tag_editor_children(editor_first,"terrain")
	if _menu_slices and not _build_is_current(): return
	# Scenery, terrain relief and roads use the same frozen track. Build the
	# other families while the CPU road job runs behind the covered editor.
	var staged_objects: bool = editor_preview and _editor_road_job != null and _menu_slices
	if staged_objects:
		await refresh_editor_objects(track,true,true)
		if not _build_is_current(): return
		if desert_relief != null:
			await desert_relief.apply(self,true)
			if not _build_is_current(): return
	editor_first = get_child_count()
	build_stage = "roads"
	await _build_creator_roads(track)
	_race_masks.clear()
	if _menu_slices and not _build_is_current(): return
	if track.metadata.get("creator_document",{}).get("pieces",[]).is_empty(): await _build_kerbs(track)
	_tag_editor_children(editor_first,"road")
	if _menu_slices and not _build_is_current(): return
	editor_first = get_child_count()
	build_stage = "barriers"
	await _build_barriers(track)
	_tag_editor_children(editor_first,"barrier")
	if _menu_slices and not _build_is_current(): return
	if staged_objects:
		for batch: Node in [editor_objects,editor_cover,editor_scenery]:
			if is_instance_valid(batch): move_child(batch,-1)
	elif editor_preview:
		await refresh_editor_objects(track,true,_menu_slices)
	else:
		build_stage = "cover"
		await _build_low_cover(track)
		build_stage = "objects"
		await _build_placed_objects(track)
	if _menu_slices and not _build_is_current(): return
	editor_first = get_child_count()
	var final_stage_started: int = Time.get_ticks_usec() if profile_build else 0
	bridge.build(self)
	if profile_build: build_costs.bridge_us = Time.get_ticks_usec()-final_stage_started
	_build_finish(track)
	final_stage_started = Time.get_ticks_usec() if profile_build else 0
	_build_snow_banks(track)
	if profile_build: build_costs.snow_us = Time.get_ticks_usec()-final_stage_started
	_tag_editor_children(editor_first,"features")
	if desert_relief != null: await desert_relief.apply(self,_menu_slices)
	if _menu_slices and not _build_is_current(): return
	build_stage = "partition"
	await _partition_bank_meshes()
	if _menu_slices and not _build_is_current(): return
	if theme_id == "night_city" and cache_race_world and not editor_preview:
		var light_budget: Node3D = preload("res://track/night_light_budget.gd").new()
		light_budget.name = "NightLightBudget"; add_child(light_budget)
	if reuse_world:
		build_stage = "cache"
		if _world_identity_job != null:
			_world_disk_id = await load("res://track/prepared_world_disk_cache.gd").identity_cooperative(world_key,world_options,self,_world_identity_job)
			_world_identity_job = null
			if not _build_is_current(): return
		if _menu_slices: await PREPARED_WORLDS.remember_cooperative(world_key,self,track)
		else: PREPARED_WORLDS.remember(world_key,self,track)
	if _menu_slices and not _build_is_current(): return
	world_built = true

func _tag_editor_children(first: int, role: String) -> void:
	if not editor_preview: return
	for index: int in range(first,get_child_count()): get_child(index).set_meta("editor_layer",role)

func can_refresh_editor_geometry(before: NativeTrack, after: NativeTrack) -> bool:
	if not editor_preview or not world_built or before == null or theme_id != TrackTheme.normalized(str(after.metadata.get("theme","pine"))): return false
	if theme_id != "desert": return true
	# Moving a Desert road changes the elevation under the whole scene.
	var pieces: Array = after.metadata.get("creator_document",{}).get("pieces",[])
	return desert_relief != null and not pieces.is_empty() and pieces == before.metadata.get("creator_document",{}).get("pieces",[]) and before.half_extent == after.half_extent

func refresh_editor_geometry(track: NativeTrack, before: NativeTrack, pointer_active: Callable = Callable()) -> bool:
	# Prepare a transaction offscreen, keeping the actual current scene and
	# untouched road nodes. Publication happens only for the current revision.
	var stage := NativeTrackVisual.new()
	stage.editor_preview = true; stage.cache_road_meshes = false
	stage._menu_slices = true; stage._slice_started = Time.get_ticks_usec()
	stage.theme_id = theme_id; stage.colors = colors
	stage.editor_previous_track = before
	stage.profile_build = profile_build
	stage.build_current = build_current
	stage.set_meta("editor_transient",true)
	stage.hide(); add_child(stage)
	var timings: Dictionary = {}
	var phase_started: int = Time.get_ticks_usec() if profile_build else 0
	var document: Dictionary = track.metadata.get("creator_document",{})
	# Paint and prop footprints change shader masks independently of the road
	# vertices. Use the same geometry inputs as the road preparation cache.
	var keep_roads: bool = not document.get("pieces",[]).is_empty() and track.editor_roads.is_empty() and EDITOR_ROADS.geometry_inputs(before) == EDITOR_ROADS.geometry_inputs(track)
	if theme_id == "desert" and not keep_roads: stage.queue_free(); return false
	if not keep_roads:
		for child: Node in get_children():
			if child is MeshInstance3D and child.get_meta("editor_layer","") == "road" and child.mesh != null:
				stage.reusable_road_meshes[child.mesh.get_meta("editor_section_key","")] = child.mesh
	var job = preload("res://editor/work_job.gd").start(preload("res://editor/preview_ground.gd").bridge.bind(track),get_tree())
	while not job.done:
		await get_tree().process_frame
		if not _build_is_current(): job.cancel(); stage.queue_free(); return false
	if not _build_is_current(): stage.queue_free(); return false
	var bridge: BridgePresentation = job.result
	if bridge == null: stage.queue_free(); return false
	if profile_build:
		timings.support_ms = (Time.get_ticks_usec()-phase_started)/1000.0
		phase_started = Time.get_ticks_usec()
	stage.ground_support = bridge.road_surface
	if theme_id == "desert":
		# The field includes painted asphalt, bridge decks and the raster extent.
		# Only unchanged elevation can support the installed road, backdrop and props.
		stage.desert_relief = bridge.visual_relief
		if stage.desert_relief.field != desert_relief.field or stage.desert_relief.bounds != desert_relief.bounds:
			stage.queue_free(); return false
		stage.desert_relief.reuse_from(self,desert_relief)
	if not keep_roads and stage.prepare_editor_roads and not document.get("pieces",[]).is_empty() and track.editor_roads.get("parts",[]).is_empty():
		stage._editor_road_job = stage._start_editor_road_job(track)
	var first: int = stage.get_child_count()
	await stage._build_terrain(track); stage._tag_editor_children(first,"terrain")
	if profile_build:
		timings.terrain_ms = (Time.get_ticks_usec()-phase_started)/1000.0
		phase_started = Time.get_ticks_usec()
	if not _build_is_current(): stage.queue_free(); return false
	if not keep_roads:
		first = stage.get_child_count()
		await stage._build_creator_roads(track)
		if not _build_is_current(): stage.queue_free(); return false
		if document.get("pieces",[]).is_empty(): await stage._build_kerbs(track)
		stage._tag_editor_children(first,"road")
	if profile_build:
		timings.roads_ms = (Time.get_ticks_usec()-phase_started)/1000.0
		timings.road_source_pieces = 0 if keep_roads else stage.build_costs.get("road_source_pieces",-1)
		phase_started = Time.get_ticks_usec()
	first = stage.get_child_count()
	await stage._build_barriers(track); stage._tag_editor_children(first,"barrier")
	if not _build_is_current(): stage.queue_free(); return false
	first = stage.get_child_count()
	bridge.build(stage); stage._build_finish(track)
	if not keep_roads or not has_meta("winter_smooth_sections"): stage._build_snow_banks(track)
	stage._tag_editor_children(first,"features")
	if stage.desert_relief != null: await stage.desert_relief.apply(stage,true)
	if profile_build:
		timings.features_ms = (Time.get_ticks_usec()-phase_started)/1000.0
		phase_started = Time.get_ticks_usec()
	if not _build_is_current(): stage.queue_free(); return false
	# A new gesture can begin during preparation. Never change the rendered
	# road underneath it; the owner's build fence also observes newer drafts.
	while pointer_active.is_valid() and pointer_active.call():
		await get_tree().process_frame
		if not _build_is_current(): stage.queue_free(); return false
	var partial: bool = stage.get_meta("editor_road_partial",false)
	var existing: Dictionary = {}
	for child: Node in get_children():
		if not child is MeshInstance3D or child.get_meta("editor_layer","") != "road" or child.mesh == null: continue
		var key: String = str(child.mesh.get_meta("editor_section_key",""))
		if key.is_empty(): continue
		if not existing.has(key): existing[key] = []
		existing[key].append(child)
	for child: Node in stage.get_children():
		if not child is MeshInstance3D or child.get_meta("editor_layer","") != "road" or child.mesh == null: continue
		var key: String = str(child.mesh.get_meta("editor_section_key",""))
		if not existing.has(key) or existing[key].is_empty(): continue
		var retained: MeshInstance3D = existing[key].pop_front()
		remove_child(retained); stage.add_child(retained)
		retained.material_override = child.material_override; retained.transform = child.transform
		retained.layers = child.layers; retained.cast_shadow = child.cast_shadow
		if child.has_meta("editor_road_tile"): retained.set_meta("editor_road_tile",child.get_meta("editor_road_tile"))
		stage.remove_child(child); child.queue_free()
	for child: Node in get_children():
		var role: String = str(child.get_meta("editor_layer",""))
		if role.is_empty() or (keep_roads and role == "road"): continue
		if role == "road" and partial and child.has_meta("editor_road_tile") and not stage.editor_dirty_tiles.has(child.get_meta("editor_road_tile")): continue
		remove_child(child); child.queue_free()
	for child: Node in stage.get_children():
		stage.remove_child(child); add_child(child)
	ground_support = stage.ground_support
	if desert_relief != null and stage.desert_relief != null and (desert_relief.field != stage.desert_relief.field or before.half_extent != track.half_extent):
		_editor_cover_layout = {}
	desert_relief = stage.desert_relief
	road_uploads = stage.road_uploads; road_reuses = stage.road_reuses
	editor_dirty_tiles = stage.editor_dirty_tiles
	set_meta("editor_road_partial",partial or keep_roads)
	if not keep_roads:
		for name: String in ["winter_smooth_sections","winter_deposits","desert_clod_count","desert_bank_sections"]:
			if stage.has_meta(name): set_meta(name,stage.get_meta(name))
			elif has_meta(name): remove_meta(name)
	refresh_editor_road_masks(track)
	stage.queue_free()
	await refresh_editor_objects(track,true,true)
	if profile_build:
		timings.install_and_scenery_ms = (Time.get_ticks_usec()-phase_started)/1000.0
		build_costs.editor_refresh = timings
	# The caller needs the installed predecessor even if scenery yielded to a newer edit.
	return true


func _add_authored_batch(tool: SurfaceTool, batch_name: String, shader: Shader) -> void:
	tool.generate_normals()
	tool.index()
	var node := MeshInstance3D.new()
	node.name = batch_name
	_commit_prop_family(node,tool)
	var material := ShaderMaterial.new()
	material.shader = shader
	node.material_override = material
	add_child(node)

func _commit_prop_family(node: MeshInstance3D, tool: SurfaceTool) -> void:
	if not _capture_editor_prop_arrays:
		node.mesh = PropGeometry.commit(tool)
		_spatial_prop_objects(node,tool)
		return
	# A placement prototype only supplies CPU corners to the final draw batch.
	# The renderer starts its bounds with a positive epsilon at the first vertex.
	var arrays: Array = tool.commit_to_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bounds: AABB = tool.get_aabb().merge(AABB(vertices[0],Vector3.ONE*0.00001))
	node.set_meta("editor_prop_arrays",arrays)
	node.set_meta("editor_prop_hidden",tool.get_meta("prop_hidden_triangles",PackedInt32Array()))
	node.set_meta("editor_prop_bounds",bounds)

func _spatial_prop_objects(mesh: MeshInstance3D, tool: SurfaceTool) -> void:
	if not tool.has_meta("spatial_object_ends"): return
	var ends: PackedInt32Array = tool.get_meta("spatial_object_ends").duplicate()
	var hidden: PackedInt32Array = tool.get_meta("prop_hidden_triangles",PackedInt32Array()).duplicate(); hidden.sort()
	# SurfaceTool indexes shared vertices at commit. Group by the ordered draw
	# corners, adjusting each original assembly end for enclosed faces removed.
	for index: int in range(ends.size()): ends[index] -= hidden.bsearch(ends[index]/3)*3
	var count: int = mesh.mesh.surface_get_array_index_len(0)
	if count==0: count = mesh.mesh.surface_get_array_len(0)
	assert(ends[-1]==count,"Static prop ranges must cover the pruned draw stream.")
	mesh.set_meta("spatial_object_ends",ends)
	mesh.set_meta("spatial_object_centres",tool.get_meta("spatial_object_centres"))

func _partition_bank_meshes() -> void:
	if not partition_static_meshes or editor_preview: return
	# The road cache retains the original aggregate arrays. A completed preview
	# world retains the prepared chunks, avoiding another split at race startup.
	var resources: Dictionary = {}
	var bytes: int = int(get_meta("spatial_mask_budget_bytes",0))
	for child: Node in get_children(): bytes += PREPARED_WORLDS._resource_bytes(child,resources)
	for child: Node in get_children():
		if _menu_slices and not await _yield_build(): return
		if not child is MeshInstance3D or child.has_meta("spatial_mesh_family"): continue
		var material: ShaderMaterial = child.material_override as ShaderMaterial
		var bank: bool = material != null and theme_id == "winter" and material.shader.code.contains("smooth_road_bank")
		bank = bank or (material != null and theme_id == "desert" and material.get_shader_parameter("gravel") == true)
		var static_material: Material = child.material_override
		var props: bool = static_material is BaseMaterial3D and static_material.vertex_color_use_as_albedo
		props = props or child.name in ["LowCover","DesertLowCover"]
		var rigid_family: bool = child.name in ["WinterCraft","EgyptianStonework","NightFurniture"]
		props = props or rigid_family
		if not bank and not props: continue
		# Keep partial chunk families owned by this visual across slice waits.
		var lease: Node
		if rigid_family:
			lease = preload("res://race/install_staging.gd").new()
			remove_child(child); lease.staged = child; add_child(lease)
		var split_started: int = Time.get_ticks_usec() if profile_build else 0
		# These opaque material families use nonduplicating spatial draws. Keeping
		# a second complete aggregate would exceed the cache allowance on dense UGC.
		var parts: Array[MeshInstance3D] = await SpatialMeshChunks.add_cooperative(self,child,true,false,not rigid_family,maxi(0,PREPARED_WORLDS.MAX_BYTES-bytes),_yield_build if _menu_slices else Callable())
		if is_instance_valid(lease):
			if not _menu_slices or _build_is_current(): lease.staged = null
			lease.free()
		if profile_build: build_costs.partition_child_wall_max_us = maxi(int(build_costs.get("partition_child_wall_max_us",0)),Time.get_ticks_usec()-split_started)
		if _menu_slices and not _build_is_current(): return
		if parts.size() <= 1: continue
		for part: MeshInstance3D in parts:
			bytes += 512+part.mesh.surface_get_array_len(0)*96+part.mesh.surface_get_array_index_len(0)*4


func refresh_editor_objects(track: NativeTrack, refresh_cover: bool = true, sliced: bool = false) -> void:
	_editor_object_revision += 1
	var revision: int = _editor_object_revision
	if theme_id == "night_city" and partition_night_ground and get_child_count() > 0 and get_child(0) is MeshInstance3D:
		# Moving/scaling a lamp in the editor can expose the outer backdrop.
		(get_child(0) as MeshInstance3D).layers = 2 if _lamps_inside_terrain(track) else 1
	var objects: NativeTrackVisual = editor_objects
	if objects == null:
		objects = NativeTrackVisual.new()
		objects.editor_preview = true
		objects.theme_id = theme_id
		objects.colors = colors
		objects._editor_authored_batches = preload("res://editor/placed_object_batches.gd").new()
		add_child(objects)
		editor_objects = objects
	objects._menu_slices = sliced
	objects.ground_support = ground_support
	objects.desert_relief = desert_relief
	objects._slice_started = Time.get_ticks_usec()
	var current: Callable = func() -> bool: return revision == _editor_object_revision and (not sliced or is_inside_tree())
	await objects._editor_authored_batches.refresh(objects,track,sliced,current)
	if sliced and not is_inside_tree(): return
	if revision != _editor_object_revision: return
	var layout: Dictionary = {}
	if refresh_cover and theme_id != "winter":
		var entry: Dictionary = track.editor_cover_packet
		layout = _cover_layout(track) if entry.is_empty() else entry.layout
	var fresh: Array[Node3D] = [objects]
	if refresh_cover and (editor_cover == null or layout.is_empty() or layout != _editor_cover_layout):
		var cover := NativeTrackVisual.new()
		cover.editor_preview = true
		cover._menu_slices = sliced
		cover._slice_started = Time.get_ticks_usec()
		cover.theme_id = theme_id
		cover.colors = colors
		cover.visible = false
		add_child(cover)
		await cover._build_low_cover(track,layout)
		if sliced and not is_inside_tree(): return
		if revision != _editor_object_revision:
			cover.queue_free()
			return
		if editor_cover != null:
			remove_child(editor_cover)
			editor_cover.queue_free()
		editor_cover = cover
		_editor_cover_layout = layout
		fresh.append(cover)
		cover.visible = true
	var scenery: Array = track.metadata.get("scenery_objects",[])
	if editor_scenery == null or scenery != _editor_scenery_sources:
		var scenery_batch := NativeTrackVisual.new()
		scenery_batch.editor_preview = true
		scenery_batch._menu_slices = sliced
		scenery_batch._slice_started = Time.get_ticks_usec()
		scenery_batch.theme_id = theme_id
		scenery_batch.colors = colors
		scenery_batch.visible = false
		add_child(scenery_batch)
		var generated := NativeTrack.new()
		generated.metadata = {"creator_document":{"objects":[]},"scenery_objects":scenery}
		await scenery_batch._build_placed_objects(generated)
		if sliced and not is_inside_tree(): return
		if revision != _editor_object_revision:
			scenery_batch.queue_free()
			return
		if editor_scenery != null:
			remove_child(editor_scenery)
			editor_scenery.queue_free()
		editor_scenery = scenery_batch
		fresh.append(scenery_batch)
		scenery_batch.visible = true
		_editor_scenery_sources = scenery.duplicate(true)
	if world_built and desert_relief != null:
		_sync_editor_relief_instances(objects)
		for child: Node3D in fresh:
			if is_instance_valid(child): await desert_relief.apply(child,sliced)

func _sync_editor_relief_instances(objects: NativeTrackVisual) -> void:
	# Retained groups update only changed poses. Compute from their immutable
	# original poses so unchanged instances cannot receive the offset twice.
	for group: Dictionary in objects._editor_authored_batches.groups.values():
		if group.get("baked",false) or group.get("poses",[]).is_empty(): continue
		for node: Node3D in group.nodes:
			if not node is MultiMeshInstance3D: continue
			for i: int in range(group.poses.size()):
				var pose: Transform3D = group.poses[i]
				pose.origin.y += desert_relief.height(Vector2(pose.origin.x,-pose.origin.z))
				if node.multimesh.get_instance_transform(i) != pose: node.multimesh.set_instance_transform(i,pose)
			node.multimesh.set_meta("desert_road_relief",preload("res://track/desert_road_relief.gd").VERSION)


func _build_terrain(track: NativeTrack) -> void:
	var cells: PackedInt32Array = _terrain_cells(track)
	var present: Array[int] = []
	for kind: int in range(8):
		if cells.has(kind): present.append(kind)
	var packed: bool = theme_id in ["winter","desert"] and present.size() <= 4
	var high_present: bool = not packed and not present.is_empty() and present[-1] >= 4
	var slots := Vector4i(-1,-1,-1,-1)
	var low_channel := PackedInt32Array([0,1,2,3,-1,-1,-1,-1])
	if packed:
		for channel: int in range(present.size()):
			slots[channel] = present[channel]
			low_channel[present[channel]] = channel
	var surface := ShaderMaterial.new()
	surface.shader = preload("res://track/storm_terrain.gdshader") if theme_id == "storm" else TERRAIN_SHADER
	if theme_id in ["winter","desert"]: surface.render_priority = 1
	surface.set_shader_parameter("surface_factors", SURFACE_FACTORS)
	surface.set_shader_parameter("icy_road", theme_id == "winter")
	surface.set_shader_parameter("wet_road", theme_id == "storm")
	surface.set_shader_parameter("packed_sand", theme_id == "desert")
	surface.set_shader_parameter("painted_grass_texture", GRASS_TEXTURE)
	_bind_grass(surface)
	if theme_id == "pine" and present.has(2):
		surface.set_shader_parameter("grass_runoff",true)
		surface.set_shader_parameter("grass_runoff_albedo",GRASS_RUNOFF)
	surface.set_shader_parameter("terrain_high_present",high_present)
	surface.set_shader_parameter("terrain_packed",packed)
	surface.set_shader_parameter("terrain_slots",slots)
	surface.set_shader_parameter("map_texel", Vector2(1.0 / track.grid_width, 1.0 / track.grid_height))
	await _bind_terrain_grid(surface,track,cells,present,slots,packed,high_present,low_channel)
	if _menu_slices and not _build_is_current(): return
	for i: int in range(colors.size()):
		# Terrain sand uses the exact same theme tint as the road shoulder.
		surface.set_shader_parameter("color_" + str(i), colors[i].darkened(0.20) if i == 2 else colors[i])
	SurfaceShaderVariants.specialize(surface)
	var plane := PlaneMesh.new()
	plane.size = track.half_extent * 2.0
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	ground.material_override = surface
	ground.layers |= preload("res://track/water_reflection.gd").RECEIVER
	ground.position.y = -0.06 if not track.metadata.get("creator_document",{}).get("pieces",[]).is_empty() else 0.0
	# The flat coverage sheet must not cast a rectangular map-border shadow.
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if theme_id == "night_city" and partition_night_ground:
		_add_lit_terrain_tiles(track,surface,ground.position.y)
		ground.free()
	else:
		add_child(ground)
	if _mask_job != null:
		while not _mask_job.done:
			await get_tree().process_frame
			if not _build_is_current(): return
		if _mask_job.result is Dictionary: _race_masks = _mask_job.result
		_mask_job = null
	_build_raster_roads(track,surface)

func _bind_terrain_grid(surface: ShaderMaterial, track: NativeTrack, cells: PackedInt32Array, present: Array[int], slots: Vector4i, packed: bool, high_present: bool, low_channel: PackedInt32Array) -> void:
	var native: RefCounted = preload("res://track/geometry_acceleration.gd").raster()
	if native != null and native.has_method("terrain_masks"):
		var result: Dictionary = native.terrain_masks(cells,Vector2i(track.grid_width,track.grid_height),low_channel,uniform_terrain_regions)
		if not result.is_empty():
			for bank: String in ["low","high"]:
				var mask := Image.create_from_data(track.grid_width,track.grid_height,false,Image.FORMAT_RGBA8,result[bank])
				surface.set_shader_parameter("surface_"+bank,ImageTexture.create_from_image(mask))
			if uniform_terrain_regions:
				surface.set_shader_parameter("terrain_uniform_enabled",result.channel >= 0)
				surface.set_shader_parameter("terrain_region_channel",result.channel)
				surface.set_shader_parameter("terrain_region_low",result.in_low)
				surface.set_meta("terrain_uniform_cells",result.eligible)
				surface.set_meta("terrain_total_cells",cells.size())
			return
	# Write the same one-hot RGBA weights directly, including the original
	# high channels used to choose a spare channel for the uniform-region mask.
	var low_pixels := PackedByteArray()
	var high_pixels := PackedByteArray()
	var terrain_kinds := PackedByteArray()
	low_pixels.resize(cells.size()*4)
	high_pixels.resize(cells.size()*4)
	terrain_kinds.resize(cells.size())
	for y: int in range(track.grid_height):
		if _menu_yield_due():
			await get_tree().process_frame
			if not is_inside_tree(): return
			_slice_started = Time.get_ticks_usec()
		for i: int in range(y*track.grid_width,(y+1)*track.grid_width):
			var kind: int = cells[i]
			terrain_kinds[i] = kind
			if low_channel[kind] >= 0: low_pixels[i*4+low_channel[kind]] = 255
			if kind >= 4: high_pixels[i*4+kind-4] = 255
	var low := Image.create_from_data(track.grid_width,track.grid_height,false,Image.FORMAT_RGBA8,low_pixels)
	var high := Image.create_from_data(track.grid_width,track.grid_height,false,Image.FORMAT_RGBA8,high_pixels)
	if uniform_terrain_regions:
		var regions: Dictionary = TerrainUniformRegions.build(terrain_kinds,track.grid_width,track.grid_height,slots if packed else Vector4i(-1,-1,-1,-1))
		var occupied_channels: int = 0
		for kind: int in present:
			if low_channel[kind] >= 0: occupied_channels |= 1 << low_channel[kind]
			if kind >= 4: occupied_channels |= 1 << kind
		TerrainUniformRegions.bind(surface,high,regions,high_present,low,occupied_channels)
	else:
		surface.set_shader_parameter("surface_low",ImageTexture.create_from_image(low))
		surface.set_shader_parameter("surface_high",ImageTexture.create_from_image(high))

func _build_raster_roads(track: NativeTrack, material: Material) -> void:
	if not ROAD_HEIGHT.is_asphalt(track): return
	# Native and explicitly painted asphalt also sit on the road datum. Share
	# the exact terrain material/UVs, and merge each horizontal cell run.
	var authored: bool = not track.metadata.get("creator_document",{}).get("pieces",[]).is_empty()
	var top: float = ROAD_HEIGHT.RISE+(ROAD_HEIGHT.ROAD if authored else 0.0)
	var base: float = -0.06 if authored else 0.0
	var overlay: Image = _creator_overlay_mask(track,track.metadata.get("creator_document",{}).get("paint",[])) if authored else null
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count: int = 0
	for y: int in range(track.grid_height):
		var x: int = 0
		while x < track.grid_width:
			if track.cells[y*track.grid_width+x] != 0 or (authored and overlay.get_pixel(x,y).r > 0.5):
				x += 1
				continue
			var start: int = x
			x += 1
			while x < track.grid_width and track.cells[y*track.grid_width+x] == 0 and (not authored or overlay.get_pixel(x,y).r < 0.5): x += 1
			var a := Vector2(start*track.cell_size-track.half_extent.x,y*track.cell_size-track.half_extent.y)
			var b := Vector2(x*track.cell_size-track.half_extent.x,(y+1)*track.cell_size-track.half_extent.y)
			for p: Vector2 in [a,b,Vector2(a.x,b.y),a,Vector2(b.x,a.y),b]:
				tool.set_normal(Vector3.UP)
				tool.set_color(Color.WHITE)
				tool.set_uv2(Vector2.RIGHT)
				tool.set_uv((p+track.half_extent)/(track.half_extent*2.0))
				tool.add_vertex(Vector3(p.x,top,p.y))
			count += 1
	if count == 0: return
	# Close exposed raster edges down to the terrain; do not leave floating
	# road sheets or add internal walls between contiguous asphalt cells.
	for y: int in range(track.grid_height):
		for x: int in range(track.grid_width):
			if track.cells[y*track.grid_width+x] != 0 or (authored and overlay.get_pixel(x,y).r > 0.5): continue
			var a := Vector2(x*track.cell_size-track.half_extent.x,y*track.cell_size-track.half_extent.y)
			var corners: Array[Vector2] = [a,a+Vector2(track.cell_size,0),a+Vector2.ONE*track.cell_size,a+Vector2(0,track.cell_size)]
			for edge: int in range(4):
				var neighbor: Vector2i = Vector2i(x,y)+[Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT][edge]
				if neighbor.x >= 0 and neighbor.y >= 0 and neighbor.x < track.grid_width and neighbor.y < track.grid_height and track.cells[neighbor.y*track.grid_width+neighbor.x] == 0: continue
				var p: Vector2 = corners[edge]
				var q: Vector2 = corners[(edge+1)%4]
				var normal := Vector3(q.y-p.y,0,p.x-q.x).normalized()
				ASPHALT_EDGE.append(tool,Vector3(p.x,top,p.y),Vector3(q.x,top,q.y),normal,normal,base,base,
					(p+track.half_extent)/(track.half_extent*2.0),(q+track.half_extent)/(track.half_extent*2.0))
	var roads := MeshInstance3D.new()
	roads.name = "RasterRoadSurface"
	roads.mesh = tool.commit()
	var rim_material: ShaderMaterial = material.duplicate()
	if rim_material.has_meta("surface_dynamic_material"): rim_material = rim_material.get_meta("surface_dynamic_material").duplicate()
	rim_material.set_shader_parameter("raised_road_edge",true)
	SurfaceShaderVariants.specialize(rim_material)
	roads.material_override = rim_material
	roads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(roads)

func _lamps_inside_terrain(track: NativeTrack) -> bool:
	for object: Dictionary in track.metadata.get("creator_document",{}).get("objects",[])+track.metadata.get("scenery_objects",[]):
		if object.kind not in ["light","burning_barrel","lantern_post","burning_car","abandoned_warehouse"]: continue
		var scale_value: float = float(object.get("scale",1.0))
		var center := Vector2(object.position[0],object.position[1])
		# Conservative horizontal bound including the offset lamp head.
		var reach: float = (15.4 if object.kind=="light" else 19.6 if object.kind=="abandoned_warehouse" else 6.8 if object.kind=="burning_car" else 6.7)*scale_value
		if absf(center.x)+reach > track.half_extent.x or absf(center.y)+reach > track.half_extent.y: return false
	return true

func _add_lit_terrain_tiles(track: NativeTrack, surface: Material, height: float) -> void:
	var extent: Vector2 = track.half_extent
	var columns: int = ceili(extent.x*2.0/NIGHT_TILE_SIZE)
	var rows: int = ceili(extent.y*2.0/NIGHT_TILE_SIZE)
	for row: int in range(rows):
		for column: int in range(columns):
			var low := Vector2(column*NIGHT_TILE_SIZE-extent.x,row*NIGHT_TILE_SIZE-extent.y)
			var high := (low+Vector2.ONE*NIGHT_TILE_SIZE).min(extent)
			var mesh := SurfaceTool.new()
			mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
			for corner: Vector2 in [low,high,Vector2(low.x,high.y),low,Vector2(high.x,low.y),high]:
				mesh.set_normal(Vector3.UP)
				mesh.set_uv((corner+extent)/(extent*2.0))
				mesh.add_vertex(Vector3(corner.x,height,corner.y))
			var tile := MeshInstance3D.new()
			tile.layers |= preload("res://track/water_reflection.gd").RECEIVER
			tile.name = "LitTerrainTile"
			tile.mesh = mesh.commit()
			tile.material_override = surface
			tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(tile)


func _start_editor_road_job(track: NativeTrack) -> RefCounted:
	var entry: RefCounted = preload("res://editor/road_preparation_job.gd").take_entry(track)
	if entry != null: return entry
	return preload("res://editor/road_preparation_job.gd").start(track,get_tree(),true,editor_previous_track,ground_support,desert_relief,self)


func _build_creator_roads(track: NativeTrack) -> void:
	piece_road_materials = RoadPieces.has_materials(track.metadata.get("creator_document",{}))
	if ground_support == null or ground_support.track != track: ground_support = ROAD_HEIGHT.new(track)
	var document: Dictionary = track.metadata.get("creator_document",{})
	var pieces: Array = document.get("pieces",[])
	if pieces.is_empty(): return
	var cache_key: Array = [track.content_hash,VERSION,theme_id,colors,partition_night_ground]
	if editor_preview and prepare_editor_roads: cache_key.append("editor-planning-2")
	var packet: Dictionary = track.editor_roads if editor_preview and prepare_editor_roads else race_road_packet
	# Planning and final racing streams must never share a cache identity.
	if editor_preview and prepare_editor_roads and not str(packet.get("key","")).begins_with("planning-2/"): packet = {}
	var geometry_key: String = str(packet.get("key",""))
	if cache_road_meshes and not _menu_slices and editor_preview and prepare_editor_roads and geometry_key.is_empty(): geometry_key = "planning-2/"+EDITOR_ROADS.key_for(track)
	var first_child: int = get_child_count()
	var restored: bool = false
	if cache_road_meshes and not (_menu_slices and editor_preview):
		restored = await _restore_road_meshes_cooperative(cache_key,geometry_key,track) if _menu_slices else _restore_road_meshes(cache_key,geometry_key,track)
	if restored:
		track.editor_roads = {}
		race_road_packet = {}
		if not geometry_key.is_empty(): _remember_road_meshes(cache_key,first_child,track,geometry_key)
		return
	if not editor_preview and not packet.get("parts",[]).is_empty():
		await _install_prepared_roads(track,packet)
		race_road_packet = {}
		if cache_road_meshes: _remember_road_meshes(cache_key,first_child,track,geometry_key)
		return
	if editor_preview and prepare_editor_roads and not _capture_road_arrays:
		if packet.get("parts",[]).is_empty():
			var job: RefCounted = _editor_road_job if _editor_road_job != null else _start_editor_road_job(track)
			_editor_road_job = null
			while not job.done:
				await get_tree().process_frame
				if not _build_is_current(): job.cancel(); return
			packet = job.result if job.result is Dictionary else {}
		if not packet.is_empty():
			if profile_build: build_costs.road_source_pieces = packet.get("source_pieces",pieces.size())
			await _install_prepared_roads(track,packet)
			track.editor_roads = {}
			if _menu_slices and not _build_is_current(): return
			if cache_road_meshes: _remember_road_meshes(cache_key,first_child,track,str(packet.key))
			return
	if cache_road_meshes and persist_road_meshes and not editor_preview and not _menu_slices:
		var stored: Dictionary = ROAD_DISK_CACHE.read_entry(cache_key)
		if not stored.is_empty():
			_admit_road_entry(stored)
			_install_road_entry(stored,cache_key)
			return
	var texture: ImageTexture = null if _capture_road_arrays else ImageTexture.create_from_image(_creator_overlay_mask(track,document.get("paint",[])))
	var road_texture: ImageTexture = null if _capture_road_arrays else ImageTexture.create_from_image(_creator_road_mask(track))
	await emit_road_geometry(track,texture,road_texture)
	if cache_road_meshes and (not _menu_slices or is_inside_tree()):
		_remember_road_meshes(cache_key,first_child,track)


func _install_prepared_roads(track: NativeTrack, packet: Dictionary) -> void:
	piece_road_materials = RoadPieces.has_materials(track.metadata.get("creator_document",{}))
	# Winter surface materials can acquire per-instance snow state. Legacy
	# unkeyed Night sections also need their original light partitioning.
	_share_road_materials = editor_preview or theme_id not in ["winter","night_city"]
	_road_packer = preload("res://track/geometry_acceleration.gd").roads()
	if _road_packer != null and not _road_packer.has_method("pack_road_vertices"): _road_packer = null
	_road_materials.clear()
	editor_dirty_tiles = packet.get("dirty_tiles",{})
	set_meta("editor_road_partial",packet.has("dirty_tiles"))
	if packet.get("winter_cover_key","") == track.content_hash and packet.get("winter_cover") is Dictionary:
		track.editor_winter_cover = packet.winter_cover
	var texture := ImageTexture.create_from_image(_creator_overlay_mask(track,track.metadata.creator_document.paint))
	var road_texture := ImageTexture.create_from_image(_creator_road_mask(track))
	if editor_preview and _menu_slices and packet.parts.size() > 1:
		# Publish texture/material preparation separately from the first batch of
		# mesh uploads, including a small cold editor that fits the vertex budget.
		install_yields += 1
		await get_tree().process_frame
		if not _build_is_current(): return
		_slice_started = Time.get_ticks_usec()
	for part: Dictionary in packet.parts:
		var arrays: Array = part.arrays
		_road_upload_mesh = _find_road_section(str(part.get("mesh_key","")))
		# Reusing an uploaded section consumes no upload budget.
		if _road_upload_mesh == null and not await _budget_install(arrays[Mesh.ARRAY_VERTEX].size()): return
		_upload_packed = bool(part.get("upload_packed",false))
		_road_section_key = str(part.get("mesh_key",""))
		if _road_upload_mesh != null: road_reuses += 1
		else: road_uploads += 1
		var first_child: int = get_child_count()
		match part.role:
			"road":
				var args: Array = part.arguments
				await _commit_creator_road(null,args[0],texture,road_texture,args[1],args[2],args[3],args[4],args[5],args[6],args[7],part.arrays,str(part.get("relief_version","")))
			"winter": _commit_winter_bank(null,texture,track.half_extent,road_texture,part.arrays)
			"kerb": await _build_kerbs(track,part.arrays)
		for index: int in range(first_child,get_child_count()):
			var child: MeshInstance3D = get_child(index) as MeshInstance3D
			if child != null and child.mesh != null and part.has("mesh_key"): child.mesh.set_meta("editor_section_key",part.mesh_key)
			if child != null and part.has("tile"): child.set_meta("editor_road_tile",part.tile)
		_road_upload_mesh = null
		_upload_packed = false
		_road_section_key = ""
	for name: String in packet.metadata: set_meta(name,packet.metadata[name])
	_share_road_materials = false
	_road_packer = null
	_road_materials.clear()

func _find_road_section(key: String) -> ArrayMesh:
	if key.is_empty(): return null
	if reusable_road_meshes.has(key): return reusable_road_meshes[key]
	for entry: Dictionary in _road_mesh_cache:
		for data: Dictionary in entry.meshes:
			if data.mesh.get_meta("editor_section_key","") == key: return data.mesh as ArrayMesh
	return null

func _budget_install(vertices: int) -> bool:
	if not _menu_slices: return true
	if not _build_is_current(): return false
	var ancestor: Node = get_parent()
	var budget_owner: NativeTrackVisual = self
	while ancestor != null:
		if ancestor is NativeTrackVisual and ancestor._menu_slices: budget_owner = ancestor
		ancestor = ancestor.get_parent()
	if budget_owner != self: return await budget_owner._budget_install(vertices)
	var frame: int = Engine.get_process_frames()
	if frame != _install_frame:
		_install_frame = frame; install_vertices = 0; _slice_started = Time.get_ticks_usec()
	var editing: bool = editor_preview and not editor_entry_covered
	var vertex_budget: int = 12288 if editing else INSTALL_VERTEX_BUDGET
	var time_budget: int = 2000 if editing else 4000
	if editor_entry_covered and OS.has_feature("pc"):
		vertex_budget = 2*INSTALL_VERTEX_BUDGET
		time_budget = 6000
	while install_vertices > 0 and (install_vertices+vertices > vertex_budget or Time.get_ticks_usec()-_slice_started >= time_budget):
		install_yields += 1
		await get_tree().process_frame
		if not _build_is_current(): return false
		frame = Engine.get_process_frames()
		if frame != _install_frame:
			_install_frame = frame; install_vertices = 0; _slice_started = Time.get_ticks_usec()
	install_vertices += vertices
	install_peak_vertices = maxi(install_peak_vertices,install_vertices)
	return true


func _road_mask_uniforms(shader: Shader, bindings: Dictionary) -> Dictionary:
	if not bindings.has(shader):
		var names: Dictionary = {}
		for uniform: Dictionary in shader.get_shader_uniform_list():
			if uniform.name in [&"map_extent",&"road_mask_texel",&"overlay_mask",&"verge_blend_mask",&"road_mask",&"exclusion"]:
				names[uniform.name] = true
		bindings[shader] = names
	return bindings[shader]

func _rebind_road_masks(material: ShaderMaterial, track: NativeTrack, textures: Dictionary) -> void:
	var names: Dictionary = _road_mask_uniforms(material.shader,textures)
	if names.has("map_extent"): material.set_shader_parameter("map_extent",track.half_extent)
	if names.has("road_mask_texel"): material.set_shader_parameter("road_mask_texel",Vector2(1.0/track.grid_width,1.0/track.grid_height))
	if names.has("overlay_mask"):
		if not textures.has("overlay"): textures.overlay = ImageTexture.create_from_image(_creator_overlay_mask(track,track.metadata.creator_document.paint))
		material.set_shader_parameter("overlay_mask",textures.overlay)
		if names.has("verge_blend_mask"): material.set_shader_parameter("verge_blend_mask",textures.overlay)
	if names.has("road_mask"):
		if not textures.has("road"): textures.road = ImageTexture.create_from_image(_creator_road_mask(track))
		material.set_shader_parameter("road_mask",textures.road)
	if names.has("exclusion"):
		if not textures.has("exclusion"):
			textures.exclusion = ImageTexture.create_from_image(_exclusion_image(track))
		material.set_shader_parameter("exclusion",textures.exclusion)

func _exclusion_image(track: NativeTrack) -> Image:
	var pixels := PackedByteArray()
	var native: RefCounted = preload("res://track/geometry_acceleration.gd").raster()
	if native != null and native.has_method("editor_exclusion_pixels"):
		pixels = native.editor_exclusion_pixels(track.kerbs.blocked)
	else:
		pixels.resize(track.kerbs.blocked.size())
		for i: int in range(pixels.size()): pixels[i] = 255 if track.kerbs.blocked[i] != 0 else 0
	return Image.create_from_data(track.grid_width,track.grid_height,false,Image.FORMAT_R8,pixels)

func refresh_editor_road_masks(track: NativeTrack, previous: NativeTrack = null) -> void:
	# Cached mesh resources/materials belong to other scenes too. Give this
	# retained scene its own changed bindings without touching their copies.
	var rebound: Dictionary = {}
	var retained: bool = editor_preview and not cache_road_meshes and not _editor_mask_bindings.is_empty() and _compatible_masks(previous,track)
	var scene_materials: Dictionary = {}
	var textures: Dictionary = _editor_mask_bindings if retained else {}
	if retained:
		if textures.has("overlay") and track.editor_overlay_mask.get_data() != previous.editor_overlay_mask.get_data(): textures.overlay.update(track.editor_overlay_mask)
		if textures.has("road") and track.editor_road_mask.get_data() != previous.editor_road_mask.get_data(): textures.road.update(track.editor_road_mask)
		if textures.has("exclusion") and track.kerbs.blocked != previous.kerbs.blocked: textures.exclusion.update(_exclusion_image(track))
	for node: Node in find_children("*","MeshInstance3D",true,false):
		var source: ShaderMaterial = node.material_override as ShaderMaterial
		if source == null: continue
		var id: int = source.get_instance_id()
		if retained and _editor_mask_materials.has(id):
			scene_materials[id] = true
			continue
		if not rebound.has(id):
			rebound[id] = source
			if source.shader != null and not _road_mask_uniforms(source.shader,textures).is_empty():
				var material: ShaderMaterial = source.duplicate()
				_rebind_road_masks(material,track,textures)
				rebound[id] = material
				if editor_preview and not cache_road_meshes: scene_materials[material.get_instance_id()] = true
		node.material_override = rebound[id]
	if editor_preview and not cache_road_meshes:
		_editor_mask_bindings = textures
		_editor_mask_materials = scene_materials

func _compatible_masks(previous: NativeTrack, track: NativeTrack) -> bool:
	if previous == null or track.half_extent != previous.half_extent or track.grid_width != previous.grid_width or track.grid_height != previous.grid_height: return false
	if track.editor_road_mask == null or previous.editor_road_mask == null or track.editor_overlay_mask == null or previous.editor_overlay_mask == null: return false
	return track.editor_road_mask.get_format() == previous.editor_road_mask.get_format() and track.editor_overlay_mask.get_format() == previous.editor_overlay_mask.get_format()


func _restore_road_meshes(key: Array, geometry_key: String = "", target: NativeTrack = null) -> bool:
	for index: int in range(_road_mesh_cache.size()):
		var entry: Dictionary = _road_mesh_cache[index]
		if entry.key.slice(1) != key.slice(1): continue
		if entry.key != key and (geometry_key.is_empty() or entry.get("geometry_key","") != geometry_key): continue
		_road_mesh_cache.remove_at(index)
		_road_mesh_cache.append(entry)
		_install_road_entry(entry,key,target)
		return true
	return false


func _install_road_entry(entry: Dictionary, key: Array, target: NativeTrack = null) -> void:
	var rebound: Dictionary = {}
	var textures: Dictionary = {}
	for data: Dictionary in entry.meshes:
		# Only immutable road resources are shared. Every scene owns new nodes.
		var instance := MeshInstance3D.new()
		instance.mesh = data.mesh
		instance.material_override = data.material
		if entry.key != key and target != null:
			var source_id: int = data.material.get_instance_id()
			if not rebound.has(source_id):
				rebound[source_id] = data.material.duplicate()
				_rebind_road_masks(rebound[source_id],target,textures)
			instance.material_override = rebound[source_id]
		instance.transform = data.transform
		instance.layers = data.layers
		instance.cast_shadow = data.shadow
		add_child(instance)
	for name: String in entry.metadata: set_meta(name,entry.metadata[name])


func _restore_road_meshes_cooperative(key: Array, geometry_key: String = "", target: NativeTrack = null) -> bool:
	for index: int in range(_road_mesh_cache.size()):
		var entry: Dictionary = _road_mesh_cache[index]
		if entry.key.slice(1) != key.slice(1): continue
		if entry.key != key and (geometry_key.is_empty() or entry.get("geometry_key","") != geometry_key): continue
		_road_mesh_cache.remove_at(index)
		_road_mesh_cache.append(entry)
		await _install_road_entry_cooperative(entry,key,target)
		return true
	return false


func _install_road_entry_cooperative(entry: Dictionary, key: Array, target: NativeTrack = null) -> void:
	var rebound: Dictionary = {}
	var textures: Dictionary = {}
	var slice_started: int = Time.get_ticks_usec()
	for data: Dictionary in entry.meshes:
		# Only immutable road resources are shared. Every scene owns new nodes.
		var instance := MeshInstance3D.new()
		instance.mesh = data.mesh
		instance.material_override = data.material
		if entry.key != key and target != null:
			var source_id: int = data.material.get_instance_id()
			if not rebound.has(source_id):
				rebound[source_id] = data.material.duplicate()
				_rebind_road_masks(rebound[source_id],target,textures)
			instance.material_override = rebound[source_id]
		instance.transform = data.transform
		instance.layers = data.layers
		instance.cast_shadow = data.shadow
		add_child(instance)
		if _menu_slices and Time.get_ticks_usec()-slice_started >= 4000:
			await get_tree().process_frame
			if not _build_is_current(): return
			slice_started = Time.get_ticks_usec()
	for name: String in entry.metadata: set_meta(name,entry.metadata[name])


func _remember_road_meshes(key: Array, first_child: int, track: NativeTrack, geometry_key: String = "") -> void:
	var meshes: Array[Dictionary] = []
	# Disk artifacts may be larger than the idle memory LRU, while remaining
	# bounded. They are restored directly into the active world, never retained.
	var bytes: int = track.grid_width * track.grid_height * 16
	if bytes > ROAD_DISK_CACHE.MAX_RESIDENT_BYTES: return
	for index: int in range(first_child,get_child_count()):
		var instance: MeshInstance3D = get_child(index) as MeshInstance3D
		if instance == null or not instance.mesh is ArrayMesh: return
		var mesh: ArrayMesh = instance.mesh
		for surface: int in range(mesh.get_surface_count()):
			bytes += mesh.surface_get_array_len(surface)*96 + mesh.surface_get_array_index_len(surface)*4
		meshes.append({"mesh":instance.mesh,"material":instance.material_override,"transform":instance.transform,"layers":instance.layers,"shadow":instance.cast_shadow})
	if meshes.is_empty() or bytes > ROAD_DISK_CACHE.MAX_RESIDENT_BYTES: return
	var metadata: Dictionary = {}
	for name: String in ["winter_smooth_sections","winter_deposits","desert_clod_count","desert_bank_sections"]:
		if has_meta(name): metadata[name] = get_meta(name)
	var entry: Dictionary = {"key":key.duplicate(true),"meshes":meshes,"metadata":metadata,"bytes":bytes,"geometry_key":geometry_key}
	_admit_road_entry(entry)
	if persist_road_meshes and not _menu_slices and not editor_preview:
		ROAD_DISK_CACHE.write_entry(entry)


static func request_saved_road_bake(track: NativeTrack, owner_tree: SceneTree) -> void:
	preload("res://track/road_cache_bakes.gd").start(track,owner_tree)


static func _admit_road_entry(entry: Dictionary) -> void:
	if int(entry.bytes) <= 0 or int(entry.bytes) > ROAD_CACHE_BUDGET: return
	for index: int in range(_road_mesh_cache.size()-1,-1,-1):
		if _road_mesh_cache[index].key == entry.key or (not str(entry.get("geometry_key","")).is_empty() and _road_mesh_cache[index].get("geometry_key","") == entry.geometry_key): _road_mesh_cache.remove_at(index)
	var total: int = int(entry.bytes)
	for existing: Dictionary in _road_mesh_cache: total += int(existing.bytes)
	while not _road_mesh_cache.is_empty() and (_road_mesh_cache.size() >= ROAD_CACHE_MAX_ENTRIES or total > ROAD_CACHE_BUDGET):
		total -= int(_road_mesh_cache.pop_front().bytes)
	_road_mesh_cache.append(entry)
	EDITOR_ROADS.account_gpu(_road_mesh_cache)

static func trim_editor_cache() -> void:
	_road_mesh_cache.clear()
	preload("res://editor/road_preparation.gd").account_gpu(_road_mesh_cache)
	preload("res://editor/road_preparation.gd").trim_retained()

static func trim_private_road_cache(release_bytes: int) -> void:
	# Removing exact aliases saves nothing. Prefer independent older roads;
	# live scenes retain their resources and verified disk fallback remains.
	var released: int = 0
	for entry: Dictionary in _road_mesh_cache.duplicate():
		if released >= release_bytes: break
		var private_bytes: int = maxi(0,int(entry.bytes)-PREPARED_WORLDS.shared_road_bytes([entry]))
		if private_bytes == 0: continue
		_road_mesh_cache.erase(entry)
		released += private_bytes
	EDITOR_ROADS.account_gpu(_road_mesh_cache)

static func reserve_editor_sections() -> void:
	# Bound the combined idle cache at its existing 32 MiB while reserving
	# half for local CPU work. Live editor/race nodes still own their resources.
	var bytes: int = 0
	for entry: Dictionary in _road_mesh_cache: bytes += int(entry.bytes)
	while not _road_mesh_cache.is_empty() and bytes > ROAD_CACHE_BUDGET/2:
		bytes -= int(_road_mesh_cache.pop_front().bytes)
	EDITOR_ROADS.account_gpu(_road_mesh_cache)
	EDITOR_ROADS.reserve_sections()



func _creator_overlay_mask(track: NativeTrack, paint: Array) -> Image:
	if _race_masks.has("overlay") and paint == track.metadata.get("creator_document",{}).get("paint",[]): return _race_masks.overlay
	if track.editor_overlay_mask != null and paint == track.metadata.get("creator_document",{}).get("paint",[]): return track.editor_overlay_mask
	return CreatorPreviewMasks.overlay(track,paint)


func _creator_road_mask(track: NativeTrack) -> Image:
	if _race_masks.has("road"): return _race_masks.road
	return track.editor_road_mask if track.editor_road_mask != null else CreatorPreviewMasks.road(track)



func _submit_road(prepared_arrays: Array, color: Color, mask: Texture2D, road_mask: Texture2D, extent: Vector2, gravel: bool, grass: bool, kerb: bool, asphalt_surface: bool, edge_fringe: bool, road_marking: bool, prepared_relief: String) -> void:
	if _capture_road_arrays:
		super._submit_road(prepared_arrays,color,mask,road_mask,extent,gravel,grass,kerb,asphalt_surface,edge_fringe,road_marking,prepared_relief)
		return
	var solid: bool = asphalt_surface and not edge_fringe and ground_support != null and ground_support.lift > 0.0
	var grass_shoulder: bool = gravel and theme_id == "pine" and ground_support != null and ground_support.lift > 0.0
	var instance := MeshInstance3D.new()
	var mesh: ArrayMesh = _road_upload_mesh if _road_upload_mesh != null else ArrayMesh.new()
	if _road_upload_mesh == null: mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,prepared_arrays)
	if not prepared_relief.is_empty(): mesh.set_meta("desert_road_relief",prepared_relief)
	# Night sections still need the unindexed corner stream below. Desert's
	# final deformation retains its indexed input and original surface layout.
	if theme_id not in ["night_city","desert"] and not _upload_packed:
		mesh = await VERTEX_PACKING.pack_cooperative(mesh,_yield_build if _menu_slices else Callable(),_road_packer)
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if theme_id == "desert" and gravel else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material_key: Array = [color,gravel,grass,kerb,asphalt_surface,edge_fringe,road_marking,solid,grass_shoulder]
	if _share_road_materials and _road_materials.has(material_key):
		instance.material_override = _road_materials[material_key]
		add_child(instance)
		return
	var material := ShaderMaterial.new()
	material.shader = preload("res://track/storm_creator_road.gdshader") if theme_id == "storm" and not grass and not gravel else CREATOR_ROAD_SHADER
	# The new asphalt rim is a solid with outward-facing normals. Drawing its
	# hidden backs lets them compete with top-edge samples at equal depth.
	if asphalt_surface and not edge_fringe and ground_support != null and ground_support.lift > 0.0:
		material.shader = preload("res://track/raised_wet_asphalt.gdshader") if theme_id == "storm" else preload("res://track/raised_asphalt.gdshader")
	if theme_id == "desert": material.shader = preload("res://track/desert_road.gdshader")
	if theme_id == "winter": material.shader = preload("res://track/winter_creator_road.gdshader")
	material.set_shader_parameter("surface_factors", SURFACE_FACTORS)
	material.set_shader_parameter("painted_grass_texture", GRASS_TEXTURE)
	_bind_grass(material)
	if theme_id == "pine" and (grass or gravel or edge_fringe):
		material.set_shader_parameter("grass_runoff",true)
		material.set_shader_parameter("grass_runoff_albedo",GRASS_RUNOFF)
	material.set_shader_parameter("grass_color", colors[1])
	material.set_shader_parameter("overlay_mask",mask)
	material.set_shader_parameter("verge_blend_mask",mask)
	material.set_shader_parameter("road_mask",road_mask)
	material.set_shader_parameter("piece_materials",piece_road_materials)
	material.set_shader_parameter("gravel_road_base",TrackTheme.DESERT[0])
	material.set_shader_parameter("road_mask_texel",Vector2(1.0/road_mask.get_width(),1.0/road_mask.get_height()))
	material.set_shader_parameter("sand_color",TrackTheme.DESERT_SHOULDER if theme_id == "desert" else colors[2].darkened(0.20))
	material.set_shader_parameter("map_extent",extent)
	material.set_shader_parameter("road_color",color)
	material.set_shader_parameter("asphalt_base_color",colors[0])
	material.set_shader_parameter("icy_road",theme_id == "winter" and color == colors[0] and not gravel and not grass and not kerb)
	material.set_shader_parameter("wet_road",theme_id == "storm" and not gravel and not grass and (asphalt_surface or road_marking or kerb))
	material.set_shader_parameter("gravel",gravel)
	material.set_shader_parameter("grass_shoulder",grass_shoulder)
	material.set_shader_parameter("packed_sand",theme_id == "desert")
	material.set_shader_parameter("grass",grass)
	material.set_shader_parameter("kerb",kerb)
	material.set_shader_parameter("asphalt_surface",asphalt_surface)
	material.set_shader_parameter("edge_fringe",edge_fringe)
	material.set_shader_parameter("raised_road_edge",asphalt_surface and ground_support != null and ground_support.lift > 0.0)
	material.set_shader_parameter("road_marking",road_marking)
	material.set_shader_parameter("winter_width_data",theme_id == "winter" and asphalt_surface and not edge_fringe)
	SurfaceShaderVariants.specialize(material)
	if _share_road_materials: _road_materials[material_key] = material
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if theme_id == "desert" and gravel else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if theme_id == "night_city" and partition_night_ground and _road_section_key.is_empty():
		await _add_lit_road_parts(instance)
		instance.free()
	else:
		add_child(instance)

func _add_lit_road_parts(source: MeshInstance3D) -> void:
	# Keep every triangle and its attributes. Smaller spatial groups allow the
	# Compatibility renderer to associate local lamps with each road section.
	var arrays: Array = source.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	if arrays[Mesh.ARRAY_TEX_UV] != null: uv = arrays[Mesh.ARRAY_TEX_UV]
	if arrays[Mesh.ARRAY_TEX_UV2] != null: uv2 = arrays[Mesh.ARRAY_TEX_UV2]
	var vertex_colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var groups: Dictionary = {}
	for first: int in range(0,vertices.size(),3):
		var center: Vector3 = (vertices[first]+vertices[first+1]+vertices[first+2])/3.0
		var cell := Vector2i(floori(center.x/NIGHT_ROAD_GROUP_SIZE),floori(center.z/NIGHT_ROAD_GROUP_SIZE))
		if not groups.has(cell):
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			groups[cell] = tool
		var tool: SurfaceTool = groups[cell]
		for index: int in range(first,first+3):
			tool.set_normal(normals[index])
			if not uv.is_empty(): tool.set_uv(uv[index])
			if not uv2.is_empty(): tool.set_uv2(uv2[index])
			if not vertex_colors.is_empty(): tool.set_color(vertex_colors[index])
			tool.add_vertex(vertices[index])
	for cell: Vector2i in groups:
		var part := MeshInstance3D.new()
		part.name = "LitRoadSection"
		part.mesh = await VERTEX_PACKING.pack_cooperative((groups[cell] as SurfaceTool).commit(),_yield_build if _menu_slices else Callable())
		part.material_override = source.material_override
		part.cast_shadow = source.cast_shadow
		add_child(part)


func _authored_barrier_cells(track: NativeTrack) -> PackedByteArray:
	return preload("res://track/terrain_uniform_regions.gd").authored_barrier_cells(track,editor_preview)

func _terrain_cells(track: NativeTrack) -> PackedInt32Array:
	return preload("res://track/terrain_uniform_regions.gd").terrain_cells(track,editor_preview)

func _build_barriers(track: NativeTrack) -> void:
	if _menu_slices and not _build_is_current(): return
	var authored: PackedByteArray = _authored_barrier_cells(track)
	# New drafts usually contain only the hidden perimeter and authored props.
	# A native search skips the open terrain before allocating barrier surfaces.
	var barrier: int = track.cells.find(4)
	while barrier >= 0 and not authored.is_empty() and authored[barrier] != 0:
		barrier = track.cells.find(4,barrier+1)
	if barrier < 0: return
	var cap := SurfaceTool.new()
	var sides := SurfaceTool.new()
	cap.begin(Mesh.PRIMITIVE_TRIANGLES)
	sides.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count: int = 0
	# Merged top faces and exposed perimeter only: no interior wall seams.
	for r: Array in track.rectangles:
		if _menu_yield_due():
			await get_tree().process_frame
			if not is_inside_tree(): return
			_slice_started = Time.get_ticks_usec()
		if int(r[4]) != 4:
			continue
		var x: float = float(r[0]) * track.cell_size - track.half_extent.x
		var z: float = float(r[1]) * track.cell_size - track.half_extent.y
		var w: float = float(r[2]) * track.cell_size
		var h: float = float(r[3]) * track.cell_size
		if authored.is_empty():
			_quad(cap, Vector3(x, 0.65, z), Vector3(x+w, 0.65, z), Vector3(x+w, 0.65, z+h), Vector3(x, 0.65, z+h))
			count += 1
		else:
			# Exclude authored prop meshes and the new-map safety boundary.
			# Other barriers retain their exact native tops and perimeter.
			for row: int in range(int(r[1]),int(r[1]+r[3])):
				var start: int = int(r[0])
				for column: int in range(start,int(r[0]+r[2])+1):
					if column == int(r[0]+r[2]) or authored[row*track.grid_width+column] != 0:
						if column > start:
							var p := Vector3(start*track.cell_size-track.half_extent.x,0.65,row*track.cell_size-track.half_extent.y)
							var span: float = (column-start)*track.cell_size
							_quad(cap,p,p+Vector3.RIGHT*span,p+Vector3(span,0,track.cell_size),p+Vector3.BACK*track.cell_size)
							count += 1
						start = column+1
	for y: int in range(track.grid_height):
		if _menu_yield_due():
			await get_tree().process_frame
			if not is_inside_tree(): return
			_slice_started = Time.get_ticks_usec()
		for x: int in range(track.grid_width):
			if track.cells[y * track.grid_width + x] != 4:
				continue
			if not authored.is_empty() and authored[y*track.grid_width+x] != 0: continue
			var a := Vector3(x * track.cell_size - track.half_extent.x, 0.65, y * track.cell_size - track.half_extent.y)
			var corners: Array[Vector3] = [a, a+Vector3.RIGHT*track.cell_size, a+Vector3(1,0,1)*track.cell_size, a+Vector3.BACK*track.cell_size]
			var neighbors: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
			for edge: int in range(4):
				var n: Vector2i = Vector2i(x,y) + neighbors[edge]
				if n.x >= 0 and n.y >= 0 and n.x < track.grid_width and n.y < track.grid_height and track.cells[n.y * track.grid_width + n.x] == 4:
					continue
				var p: Vector3 = corners[edge]
				var q: Vector3 = corners[(edge+1)%4]
				_quad(sides, p, q, q-Vector3.UP*0.65, p-Vector3.UP*0.65)
	if count:
		_commit(cap, colors[4].lightened(0.17))
		_commit(sides, colors[4].darkened(0.16))


func _build_low_cover(track: NativeTrack, layout: Dictionary = {}) -> void:
	if theme_id == "winter":
		WinterScenery.build_cover(self,track)
		return
	if layout.is_empty(): layout = _cover_layout(track)
	var packet: Dictionary = track.editor_cover_packet
	if not packet.is_empty() and packet.layout == layout:
		track.editor_cover_packet = {}
		for key: String in packet.counts: set_meta(key,packet.counts[key])
		scenic_count = packet.scenic_count
		if packet.uploads.is_empty(): return
		var mesh := ArrayMesh.new()
		for upload: Dictionary in packet.uploads:
			if not await _budget_install(upload.arrays[Mesh.ARRAY_VERTEX].size()): return
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,upload.arrays)
		mesh.set_meta("desert_road_relief",packet.relief_version)
		_install_low_cover(mesh)
		return
	var scenery: SurfaceTool = await _make_low_cover(track,layout)
	if scenery != null: _install_low_cover(scenery.commit())

func _make_low_cover(track: NativeTrack, layout: Dictionary) -> SurfaceTool:
	# Owner rejected standing grass blades; meadow uses the static surface only.
	var scenery := SurfaceTool.new()
	scenery.begin(Mesh.PRIMITIVE_TRIANGLES)
	if theme_id == "desert": scenery.set_uv2(Vector2.ZERO)
	if theme_id == "desert":
		# Refreshes replace the batch, so its diagnostics describe this build only.
		for key: String in ["desert_stones","desert_large_stones","desert_scrub","desert_roadside_stones"]:
			set_meta(key,0)
		await _desert_roadside_cover(scenery,layout.roadside)
		if _menu_slices and not _build_is_current(): return null
	var foliage: Color = TrackTheme.foliage(theme_id)
	var stone: Color = TrackTheme.stone(theme_id)
	# Jittered sites are visited in deterministic mixed order across the map,
	# so the fixed budget cannot fill the top rows and leave the bottom bare.
	# This stays presentation-only, with no per-frame work or simulation RNG.
	# Baked vertex colors reduce the entire prop kit to one mesh/material.
	var stride: int = maxi(1, ceili(3.7 / track.cell_size))
	var jitter: int = maxi(1,floori(stride*0.4))
	for site: Vector2i in layout.sites:
		if _menu_yield_due():
			await get_tree().process_frame
			if not is_inside_tree(): return null
			_slice_started = Time.get_ticks_usec()
		var seed_value: int = (site.x * 73856093 ^ site.y * 19349663) & 0x7fffffff
		var cell := Vector2i(site.x+(seed_value%(jitter*2+1))-jitter,site.y+((seed_value/11)%(jitter*2+1))-jitter)
		# Preserve the original site budget and stone population while replacing grass.
		if theme_id in ["pine","storm"] and seed_value % 4 != 0: continue
		var center := Vector3((cell.x+0.5)*track.cell_size-track.half_extent.x, 0.014, (cell.y+0.5)*track.cell_size-track.half_extent.y)
		var scale_value: float = 0.8 + (seed_value % 11) * 0.035
		var turn: float = (seed_value % 37) * 0.17
		if theme_id == "desert":
			_desert_cover(scenery,center,seed_value,turn)
			scenic_count += 1
			continue
		# Trees are exclusively compiled solid objects; tiny cover is decorative.
		var color: Color = stone if seed_value % 4 == 0 else foliage
		var height: float = 0.08 if seed_value % 4 == 0 else 0.22
		_mound(scenery, center, Vector3(0.18 if seed_value % 4 == 0 else 0.4, height, 0.14 if seed_value % 4 == 0 else 0.3) * scale_value, turn, color)
		_mound(scenery, center + Vector3(0.5, 0, 0.25), Vector3(0.10 if seed_value % 4 == 0 else 0.24, height * 0.6, 0.08 if seed_value % 4 == 0 else 0.2), turn+1.2, color.darkened(0.08))
		scenic_count += 1
	if scenic_count or int(get_meta("desert_roadside_stones",0)) > 0:
		scenery.generate_normals()
		return scenery
	return null

func _install_low_cover(mesh: ArrayMesh) -> void:
	var instance := MeshInstance3D.new()
	instance.name = "DesertLowCover" if theme_id == "desert" else "LowCover"
	instance.mesh = mesh
	var material := VisualGeometry.material(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	# Tiny rocks and stems need soft diffuse planes, not black toon dots.
	if theme_id == "desert": material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
	if theme_id != "desert": VisualGeometry.ink(material)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	instance.material_override = material
	if theme_id == "desert":
		var mineral := ShaderMaterial.new()
		mineral.shader = preload("res://track/desert_pebbles.gdshader")
		mineral.set_shader_parameter("surface_factors",SURFACE_FACTORS)
		instance.material_override = mineral
	add_child(instance)

static func prepare_entry_cover(track: NativeTrack, cancelled: Callable) -> Dictionary:
	var builder := NativeTrackVisual.new()
	builder.theme_id = "desert"
	var layout: Dictionary = builder._cover_layout(track)
	# The unattached CPU builder has slicing disabled and never suspends.
	var generate: Callable = builder._make_low_cover
	var scenery: SurfaceTool = generate.call(track,layout)
	var counts: Dictionary = {}
	for key: String in ["desert_stones","desert_large_stones","desert_scrub","desert_roadside_stones"]:
		counts[key] = builder.get_meta(key,0)
	var packet: Dictionary = {"layout":layout,"counts":counts,"scenic_count":builder.scenic_count,"uploads":[]}
	builder.free()
	if cancelled.call(): return {}
	if scenery != null:
		var relief: RefCounted = preload("res://track/desert_road_relief.gd").new(track)
		var arrays: Array = EDITOR_ROADS.unpack_intermediate(scenery.commit_to_arrays(),true)
		packet.uploads = relief.prepare_uploads(cancelled,[arrays],Transform3D.IDENTITY,true,true)
		packet.relief_version = relief.VERSION
		if packet.uploads.is_empty(): return {}
	return packet


func _desert_cover(tool: SurfaceTool, center: Vector3, seed_value: int, turn: float) -> void:
	# Sparse, uneven stone groups and shrubs; no repeated four-bead clusters.
	# Their full footprint fits the checked 1.2 m radius, in one opaque batch.
	var mixed: int = (seed_value^(seed_value>>13))&0x7fffffff
	var shades: Array[Color] = [Color("b5b0a3"),Color("bfb9ab"),Color("aaa89f"),Color("cac2b1")]
	var scrub: bool = (mixed>>6)%5 == 0
	var stones: int = [1,1,2,3][(mixed>>4)%4]
	if scrub: stones = 1 if mixed%3 == 0 else 0
	for i: int in range(stones):
		var variation: int = ((mixed>>(i*3))^(mixed*(i+7)))&0x7fffffff
		var angle: float = turn+float(i)*2.399
		var offset := Vector3((float((variation>>7)%21)-10.0)*0.045,0,(float((variation>>13)%21)-10.0)*0.040)
		var dimensions := Vector3(0.18+float((variation>>5)%9)*0.024,0.10+float((variation>>9)%7)*0.016,0.14+float((variation>>15)%7)*0.023)
		if i > 0: dimensions *= 0.52+float((variation>>19)%5)*0.06
		# Occasional larger weathered stone; still low and outside road/deck cells.
		if i == 0 and mixed%13 == 0:
			dimensions = Vector3(0.48,0.27,0.31)
			set_meta("desert_large_stones",int(get_meta("desert_large_stones",0))+1)
		_desert_rock(tool,center+offset,dimensions,angle,variation,shades[(variation>>7)%shades.size()].srgb_to_linear())
		set_meta("desert_stones",int(get_meta("desert_stones",0))+1)
	if scrub:
		_desert_scrub(tool,center,1.0+float((mixed>>11)%5)*0.09,turn,mixed)
		set_meta("desert_scrub",int(get_meta("desert_scrub",0))+1)


func _cover_layout(track: NativeTrack) -> Dictionary:
	var desert: bool = theme_id == "desert"
	var native: RefCounted = preload("res://track/geometry_acceleration.gd").raster()
	var selected: Array = []
	if native != null and native.has_method("editor_cover_sites"):
		var objects := PackedVector2Array()
		for object: Dictionary in track.metadata.get("creator_document",{}).get("objects",[])+track.metadata.get("scenery_objects",[]):
			objects.append(Vector2(object.position[0],object.position[1]))
		var result: Dictionary = native.editor_cover_sites(track.cells,track.deck_cells,Vector2i(track.grid_width,track.grid_height),track.half_extent,track.cell_size,desert,objects)
		if result.has("sites"): selected = result.sites
		else: selected = _portable_cover_sites(track,desert)
	else: selected = _portable_cover_sites(track,desert)
	return {"theme":theme_id,"extent":track.half_extent,"spacing":track.cell_size,"sites":selected,"roadside":_desert_roadside_sites(track) if desert else []}

func _portable_cover_sites(track: NativeTrack, desert: bool) -> Array:
	var stride: int = maxi(1,ceili(3.7/track.cell_size))
	var jitter: int = maxi(1,floori(stride*0.4))
	var selected: Array = []
	for site: Vector2i in _scenery_sites(track,stride):
		var seed_value: int = (site.x*73856093 ^ site.y*19349663)&0x7fffffff
		var cell := Vector2i(site.x+(seed_value%(jitter*2+1))-jitter,site.y+((seed_value/11)%(jitter*2+1))-jitter)
		if _cover_clear(track,cell,1.2 if desert else 1.3): selected.append(site)
		if selected.size() == 480: break
	return selected

func _desert_roadside_sites(track: NativeTrack) -> Array:
	var accepted: Array = []
	var count: int = mini(track.route.size(),192)
	for station: int in range(count):
		var index: int = station*track.route.size()/count
		var point: Vector2 = track.route[index]
		var tangent: Vector2 = (track.route[(index+1)%track.route.size()]-track.route[(index-1+track.route.size())%track.route.size()]).normalized()
		var normal := Vector2(-tangent.y,tangent.x)
		var width: float = track.route_widths[index]*0.5 if track.route_widths.size() == track.route.size() else 5.0
		var seed_value: int = absi(int(point.x*1731.0+point.y*7919.0))
		for side: int in [-1,1]:
			var center: Vector2 = point+normal*side*(width+0.85+float(seed_value%11)*0.10)
			var cell := Vector2i(floori((center.x+track.half_extent.x)/track.cell_size),floori((track.half_extent.y-center.y)/track.cell_size))
			if not _cover_clear(track,cell,0.48): continue
			accepted.append([center,tangent,seed_value])
	return accepted

func _desert_roadside_cover(tool: SurfaceTool, sites: Array) -> void:
	for site: Array in sites:
		if _menu_yield_due() and not await _yield_build(): return
		var center: Vector2 = site[0]
		var tangent: Vector2 = site[1]
		var seed_value: int = site[2]
		for stone_index: int in range(1+(seed_value>>11)%2):
			var radius: float = 0.07+float((seed_value>>(stone_index*4))%7)*0.011
			var origin: Vector3 = VisualGeometry.world(center+tangent*(float(stone_index)*0.24-0.12))+Vector3.UP*0.014
			var color: Color = Color("b1aa9d").lerp(Color("c1bbad"),float((seed_value>>4)%9)/8.0).srgb_to_linear()
			_desert_rock(tool,origin,Vector3(radius*1.2,radius*0.48,radius*0.76),float(seed_value%31)*0.2,seed_value+stone_index*23,color)
			set_meta("desert_roadside_stones",int(get_meta("desert_roadside_stones",0))+1)


func _desert_rock(tool: SurfaceTool, center: Vector3, dimensions: Vector3, turn: float, seed_value: int, color: Color) -> void:
	tool.set_uv2(Vector2(1.0,0.0))
	# Asymmetric, flattened weathered stones with broad worn top planes and
	# irregular bevels; distinct lengths/widths avoid round polygon pellets.
	var lower: Array[Vector3] = []
	var upper: Array[Vector3] = []
	var angles: Array[float] = [0.0,0.65,1.55,2.25,3.3,4.0,4.95,5.65]
	var radial: Array[float] = [1.0,0.79,1.08,0.83,0.91,1.12,0.82,1.03]
	for i: int in range(8):
		var angle: float = angles[i]+turn
		var variation: int = ((seed_value>>(i%4)*5)^(seed_value*(i+3)))&0x7fffffff
		var radius: float = radial[(i+seed_value%8)%8]*(0.94+float(variation%7)*0.014)
		var offset := Vector3(cos(angle)*dimensions.x*radius,0,sin(angle)*dimensions.z*radius)
		lower.append(center+offset+Vector3.UP*0.004)
		upper.append(center+offset*(0.66+float((variation>>5)%7)*0.018)+Vector3(dimensions.x*0.12,dimensions.y*(0.65+float((variation>>11)%7)*0.035),-dimensions.z*0.12))
	var crown: Vector3 = center+Vector3(dimensions.x*0.08,dimensions.y*0.86,-dimensions.z*0.08)
	tool.set_smooth_group(0)
	tool.set_color(color)
	for i: int in range(8):
		var next: int = (i+1)%8
		_quad(tool,lower[next],lower[i],upper[i],upper[next])
		for vertex: Vector3 in [upper[next],crown,upper[i]]: tool.add_vertex(vertex)
	tool.set_uv2(Vector2.ZERO)


func _desert_scrub(tool: SurfaceTool, center: Vector3, size: float, turn: float, seed_value: int) -> void:
	# Fine bent stems, twig forks and narrow straw tips form a dry scrub bush;
	# no broad radial leaf triangles or green star-shaped rosettes.
	var stem: Color = Color("b3a88d").srgb_to_linear()
	var straw: Color = Color("cfc3a3").srgb_to_linear()
	for branch: int in range(5):
		var variation: int = ((seed_value>>(branch*3))^(seed_value*(branch+3)))&0x7fffffff
		var angle: float = turn+float(variation%101)*0.0622
		var axis := Vector3(cos(angle),0,sin(angle))
		var side := Vector3(-axis.z,0,axis.x)
		var root: Vector3 = center+axis*0.045*size
		var knee: Vector3 = center+(axis*0.10+Vector3.UP*(0.16+float(variation%5)*0.018))*size
		var tip: Vector3 = center+(axis*(0.19+float((variation>>7)%5)*0.024)+Vector3.UP*(0.28+float((variation>>12)%5)*0.024))*size
		_desert_twig(tool,root,knee,0.016*size,0.011*size,stem)
		_desert_twig(tool,knee,tip,0.011*size,0.004*size,stem.lerp(straw,0.40))
		var fork: Vector3 = knee+(axis*0.12+side*0.075+Vector3.UP*0.09)*size
		_desert_twig(tool,knee,fork,0.008*size,0.002*size,straw)
		_desert_straw_bundle(tool,tip,size,angle,straw)
		_desert_straw_bundle(tool,fork,size*0.72,angle+0.6,straw)


func _desert_straw_bundle(tool: SurfaceTool, center: Vector3, size: float, turn: float, color: Color) -> void:
	# Small frayed bundles, with narrow curved blades instead of flat broad leaves.
	for blade: int in range(5):
		var angle: float = turn+float(blade)*2.399
		var axis := Vector3(cos(angle),0,sin(angle))
		var side := Vector3(-axis.z,0,axis.x)*0.007*size
		var end: Vector3 = center+(axis*(0.060+float(blade%3)*0.020)+Vector3.UP*(0.065+float(blade%4)*0.019))*size
		var bend: Vector3 = center.lerp(end,0.55)+axis*0.020*size
		tool.set_color(color)
		for vertex: Vector3 in [center-side,bend,end,bend,center+side,end]: tool.add_vertex(vertex)


func _desert_twig(tool: SurfaceTool, a: Vector3, b: Vector3, start_radius: float, end_radius: float, color: Color) -> void:
	var direction: Vector3 = (b-a).normalized()
	var side: Vector3 = direction.cross(Vector3.RIGHT).normalized()
	var other: Vector3 = direction.cross(side).normalized()
	for face: int in range(3):
		var angle: float = float(face)*TAU/3.0
		var next: float = float(face+1)*TAU/3.0
		var radial: Vector3 = side*cos(angle)+other*sin(angle)
		var next_radial: Vector3 = side*cos(next)+other*sin(next)
		tool.set_color(color)
		_quad(tool,a+radial*start_radius,a+next_radial*start_radius,b+next_radial*end_radius,b+radial*end_radius)


func _scenery_sites(track: NativeTrack, stride: int) -> Array[Vector2i]:
	return preload("res://track/scenery_placement.gd").sites(track,stride)

func _cover_clear(track: NativeTrack, cell: Vector2i, radius: float) -> bool:
	return preload("res://track/scenery_placement.gd").clear(track,cell,radius)

func _build_placed_objects(track: NativeTrack) -> void:
	# Captured prop prototypes contribute only their geometry. The final editor
	# batch builds the same contact shadows once, in their spatial groups.
	if not _capture_editor_prop_arrays: ContactShading.build_props(self,track)
	if theme_id == "winter": WinterScenery.build_authored(self,track)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count: int = 0
	var birch_tool := PropGeometry.model()
	var vehicle_tool := PropGeometry.model()
	var has_birch := false
	var has_vehicles := false
	var stone_tool := SurfaceTool.new()
	stone_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone_count: int = 0
	var ink_tool := SurfaceTool.new()
	ink_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ink_count: int = 0
	var egypt_tool := SurfaceTool.new(); egypt_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var egypt_count: int = 0
	var winter_craft_tool:=SurfaceTool.new(); winter_craft_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	if scenery_lods and not editor_preview:
		winter_craft_tool.set_meta("scenery_lods_enabled",true)
		ink_tool.set_meta("scenery_lods_enabled",true)
		for object: Dictionary in track.metadata.get("creator_document",{}).get("objects",[])+track.metadata.get("scenery_objects",[]):
			if object.kind == "container" or (theme_id == "pine" and object.kind == "tree"):
				tool.set_meta("scenery_lods_enabled",true)
				break
	var winter_craft_count: int=0
	var night_tool:=SurfaceTool.new(); night_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var night_count: int=0
	var night_sources: bool=false
	var placed_objects: Array = CreatorPropVisual.GUARDRAIL.prepare(track.metadata.get("creator_document",{}).get("objects",[])+track.metadata.get("scenery_objects",[]))
	for object: Dictionary in placed_objects:
		if _menu_yield_due():
			await get_tree().process_frame
			if not is_inside_tree(): return
			_slice_started = Time.get_ticks_usec()
		var center := Vector3(float(object.position[0]),0.014,-float(object.position[1]))
		if ground_support != null: center.y += ground_support.ground(Vector2(center.x,-center.z))
		if theme_id == "winter" and str(object.kind) in WinterScenery.TYPES: continue
		var object_scale: float = float(object.get("scale",1.0))
		if object.kind in PropNight.KINDS: night_sources=true
		if object.kind in PropNight.KINDS and object.kind!="burning_barrel":
			CreatorPropVisual.append(night_tool,self,object.kind,center,object_scale,deg_to_rad(float(object.rotation)))
			night_count+=1
			continue
		if object.kind in PropWinterCraft.KINDS and object.kind not in PropWinterCraft.BREAKABLE:
			CreatorPropVisual.append(winter_craft_tool,self,object.kind,center,object_scale,deg_to_rad(float(object.rotation)))
			winter_craft_count+=1
			continue
		if object.kind in PropEgypt.KINDS:
			CreatorPropVisual.append(egypt_tool,self,object.kind,center,object_scale,deg_to_rad(float(object.rotation)))
			egypt_count += 1
			continue
		if object.kind == "light" and theme_id == "night_city":
			var lamp := OmniLight3D.new()
			lamp.name = "StreetLamp"
			lamp.position = center+(Vector3(0.4,4.65,0)*object_scale).rotated(Vector3.UP,deg_to_rad(float(object.rotation)))
			lamp.light_color = Color("ffda98")
			lamp.light_energy = 5.0
			lamp.omni_range = 15.0*object_scale
			lamp.omni_attenuation = 1.2
			lamp.shadow_enabled = false
			lamp.light_cull_mask = 1
			add_child(lamp)
			var glow := VisualGeometry.material(Color("ffe3ae"))
			glow.emission_enabled = true
			glow.emission = Color("ffda98")
			VisualGeometry.box(self,Vector3(0.8,0.06,0.32)*object_scale,lamp.position,glow)
		if object.kind in CreatorCatalog.SOFT:
			var node := Node3D.new()
			add_child(node)
			node.position = center
			node.rotation.y = deg_to_rad(float(object.rotation))
			node.set_meta("prop_origin",center)
			node.set_meta("prop_yaw",node.rotation.y)
			if object.kind=="burning_barrel": BurningBarrelVisual.build(node,self,object_scale)
			elif object.kind in BreakableProps.KINDS:
				BreakablePropVisual.build(node,self,object.kind,object_scale)
				BreakablePropVisual.ensure_debris(self,object.kind in PropWinterCraft.BREAKABLE,object.kind == "foam_block")
			else:
				var prop_tool := SurfaceTool.new()
				prop_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
				CreatorPropVisual.append(prop_tool,self,object.kind,Vector3.ZERO,object_scale,0)
				_finish_prop_mesh(prop_tool,node)
			light_instances.append(node)
			continue
		if object.kind == "tree" and theme_id == "pine":
			_pine(tool,center,1.25*object_scale,-deg_to_rad(float(object.rotation)),TrackTheme.foliage(theme_id))
			count += 1
			continue
		if object.kind == "log":
			CreatorPropVisual.append(birch_tool,self,object.kind,center,object_scale,deg_to_rad(float(object.rotation)))
			has_birch = true
			continue
		if object.kind in ["parked_car","van","car_wreck"]:
			CreatorPropVisual.append(vehicle_tool,self,object.kind,center,object_scale,deg_to_rad(float(object.rotation)))
			has_vehicles = true
			continue
		if object.kind in PropNature.STONES:
			CreatorPropVisual.append(stone_tool,self,object.kind,center,object_scale,deg_to_rad(float(object.rotation)))
			stone_count += 1
			continue
		if object.kind in ["tree","barrier"]:
			if object.kind == "tree": _pine(ink_tool,center,1.25*object_scale,-deg_to_rad(float(object.rotation)),TrackTheme.foliage(theme_id))
			else: CreatorPropVisual.append(ink_tool,self,object.kind,center,object_scale,deg_to_rad(float(object.rotation)),float(object.get("length",-1.0)))
			ink_count += 1
			continue
		if CreatorPropVisual.append(tool,self,object.kind,center,object_scale,deg_to_rad(float(object.rotation)),float(object.get("length",-1.0)),ContainerPaint.value(object) if object.kind == "container" else "",true,object.get("_guardrail",{})):
			count += 1
			continue
		if object.kind == "tree":
			_pine(tool,center,1.25*object_scale,-deg_to_rad(float(object.rotation)),TrackTheme.foliage(theme_id))
		elif object.kind == "rock":
			_mound(tool,center,Vector3(0.95,0.5,0.9)*object_scale,deg_to_rad(float(object.rotation)),TrackTheme.stone(theme_id))
		elif object.kind in ["boulder","slate","cliff"]:
			var size: Vector2 = CreatorObjects.size_of(object)
			var height: float = {"boulder":2.0,"slate":0.65,"cliff":3.4}[object.kind]*object_scale
			var turn: float = deg_to_rad(float(object.rotation))
			_mound(tool,center,Vector3(size.x*0.5,height,size.y*0.5),turn,TrackTheme.stone(theme_id))
			if object.kind == "cliff":
				for x: float in [-0.3,0.1,0.35]:
					_mound(tool,center+Vector3(size.x*x,0,0).rotated(Vector3.UP,turn),Vector3(size.x*0.19,height*(0.8+x),size.y*0.47),turn+x,TrackTheme.stone(theme_id).darkened(0.08))
		elif object.kind in CreatorObjects.GROUND_HAZARDS or object.kind in ["jump","speed_bump"]:
			HazardVisual.build(self,object)
			if ground_support != null: (get_child(get_child_count()-1) as Node3D).position.y += ground_support.ground(Vector2(object.position[0],object.position[1]))
			continue
		elif object.kind in ["tyre_wall","tyre_stack"]: continue # Shared instanced mesh below.
		else: continue # Barrier/water/dirt already rendered from exact native cells.
		count += 1
	if night_count>0:
		night_tool.index()
		var night_mesh:=MeshInstance3D.new(); night_mesh.name="NightFurniture"
		_commit_prop_family(night_mesh,night_tool)
		night_mesh.material_override=PropNight.material()
		add_child(night_mesh)
	if night_sources: NightPropEffects.build(self,track.metadata.get("creator_document",{}).get("objects",[])+track.metadata.get("scenery_objects",[]))
	if winter_craft_count>0:
		winter_craft_tool.index()
		var winter_mesh:=MeshInstance3D.new(); winter_mesh.name="WinterCraft"
		_commit_prop_family(winter_mesh,winter_craft_tool)
		winter_mesh.material_override=PropWinterCraft.material()
		add_child(winter_mesh)
	if egypt_count > 0:
		# Preserve the cached stone faces and cut-edge normals across assembly.
		egypt_tool.index()
		var egypt_mesh := MeshInstance3D.new()
		egypt_mesh.name = "EgyptianStonework"
		_commit_prop_family(egypt_mesh,egypt_tool)
		egypt_mesh.material_override = PropEgypt.material()
		add_child(egypt_mesh)
	if has_birch:
		_add_authored_batch(birch_tool,"BirchDeadwood",preload("res://track/birch_bark.gdshader"))
	if has_vehicles:
		_add_authored_batch(vehicle_tool,"TracksideVehicles",preload("res://track/trackside_coachwork.gdshader"))
	if stone_count > 0:
		stone_tool.generate_normals()
		stone_tool.index()
		var outcrop := MeshInstance3D.new()
		outcrop.name = "Outcrops"
		_commit_prop_family(outcrop,stone_tool)
		outcrop.material_override = preload("res://track/outcrop_surface.tres")
		add_child(outcrop)
	if count > 0:
		tool.generate_normals()
		tool.index()
		var mesh := MeshInstance3D.new()
		_commit_prop_family(mesh,tool)
		var material := VisualGeometry.material(Color.WHITE)
		material.vertex_color_use_as_albedo = true
		# Small roof seams and foliage use their silhouettes, not intersecting ink hulls.
		material.vertex_color_is_srgb = true
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh.material_override = material
		add_child(mesh)

	if ink_count > 0:
		ink_tool.generate_normals()
		ink_tool.index()
		var ink_mesh := MeshInstance3D.new()
		_commit_prop_family(ink_mesh,ink_tool)
		var ink_material := VisualGeometry.material(Color.WHITE)
		ink_material.vertex_color_use_as_albedo = true
		ink_material.vertex_color_is_srgb = true
		ink_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		VisualGeometry.ink(ink_material)
		ink_mesh.material_override = ink_material
		add_child(ink_mesh)

	if not track.tyre_origins.is_empty():
		var stack := SurfaceTool.new()
		stack.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tyre(stack,Vector3.ZERO)
		_tyre(stack,Vector3.UP*0.30)
		stack.generate_normals()
		if theme_id != "winter": stack.index()
		var stack_mesh: ArrayMesh = stack.commit()
		if theme_id == "winter": stack_mesh = CreatorPropVisual.WINTER_FINISH.apply(stack_mesh,"tyre_stack")
		stack_mesh = VERTEX_PACKING.pack(stack_mesh)
		if scenery_lods and not editor_preview:
			var distant:=SurfaceTool.new();distant.begin(Mesh.PRIMITIVE_TRIANGLES)
			_tyre(distant,Vector3.ZERO,16);_tyre(distant,Vector3.UP*0.30,16)
			distant.generate_normals()
			if theme_id != "winter": distant.index()
			var detail: ArrayMesh=distant.commit()
			if theme_id=="winter":detail=CreatorPropVisual.WINTER_FINISH.apply(detail,"tyre_stack")
			stack_mesh=VERTEX_PACKING.with_detail(stack_mesh,VERTEX_PACKING.pack(detail),0.028)
		tyre_instances = preload("res://track/tyre_batches.gd").new()
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = stack_mesh
		instances.instance_count = track.tyre_origins.size()
		tyre_instances.multimesh = instances
		_tyre_positions.clear()
		_tyre_spins.clear()
		var rubber := VisualGeometry.material(Color.WHITE)
		rubber.vertex_color_use_as_albedo = true
		rubber.vertex_color_is_srgb = true
		rubber.cull_mode = BaseMaterial3D.CULL_DISABLED
		tyre_instances.material_override = rubber
		add_child(tyre_instances)
		update_tyres(VehicleState.new(),track.tyre_origins)


func _tyre(tool: SurfaceTool, center: Vector3, radial: int = 20) -> void:
	# Rounded carcass, open bead, moulded shoulder and restrained tread cuts.
	var profile: Array = [Vector2(0.24,0.025),Vector2(0.38,0.025),Vector2(0.455,0.045),Vector2(0.48,0.095),Vector2(0.48,0.225),Vector2(0.455,0.275),Vector2(0.36,0.29),Vector2(0.24,0.285),Vector2(0.23,0.11),Vector2(0.24,0.025)]
	var colors: Array = [Color("2e3737"),Color("394342"),Color("3a4342"),Color("303938"),Color("3a4342"),Color("505956"),Color("454e4b"),Color("242f2e"),Color("242f2e")]
	CreatorPropVisual._lathe(tool,self,center,1,0,profile,colors,false,radial)
	PropGeometry.ring(tool,center+Vector3.UP*0.290,Vector3.UP,0.395,0.38,0.006,Color("636b61"),24 if radial==20 else 16)
	for i: int in range(24):
		var a: float = TAU*i/24
		var b: float = a+0.028
		var p := Vector3(cos(a)*0.482,0.096,sin(a)*0.482)
		var q := Vector3(cos(b)*0.482,0.096,sin(b)*0.482)
		var r := Vector3(cos(b+0.055)*0.482,0.224,sin(b+0.055)*0.482)
		var t := Vector3(cos(a+0.055)*0.482,0.224,sin(a+0.055)*0.482)
		PropGeometry.face(tool,[center+p,center+q,center+r,center+t],Color("242e2d"))


func _colored_box(tool: SurfaceTool, center: Vector3, dimensions: Vector3, turn: float, color: Color) -> void:
	var vertices := PackedVector3Array()
	for y: int in range(2):
		for z: int in range(2):
			for x: int in range(2):
				vertices.append(center+((Vector3(x,y,z)-Vector3.ONE*0.5)*dimensions).rotated(Vector3.UP,turn))
	var faces: Array[Array] = [[0,1,3,2],[4,6,7,5],[0,4,5,1],[2,3,7,6],[0,2,6,4],[1,5,7,3]]
	for index: int in range(faces.size()):
		var face: Array = faces[index]
		tool.set_color(color.lightened(0.04 if index == 1 else 0.0).darkened(0.07 if index > 3 else 0.0))
		_quad(tool,vertices[face[0]],vertices[face[1]],vertices[face[2]],vertices[face[3]])


func _mound(tool: SurfaceTool, center: Vector3, dimensions: Vector3, turn: float, color: Color) -> void:
	# Two irregular bevel rings create broad stone / scrub planes, no spheres.
	var lower := PackedVector3Array()
	var upper := PackedVector3Array()
	for i: int in range(7):
		var angle: float = TAU * i / 7.0
		var radial: Vector3 = Vector3(cos(angle) * dimensions.x, 0, sin(angle) * dimensions.z).rotated(Vector3.UP,turn)
		lower.append(center + radial * (0.91 + (i%3)*0.06))
		upper.append(center + radial * 0.57 + Vector3(0.06, dimensions.y * (0.7+(i%2)*0.14), 0.03))
	var top: Vector3 = center + Vector3(0.1, dimensions.y, -0.03)
	for i: int in range(7):
		var j: int = (i+1)%7
		tool.set_color(color.darkened(0.08 if i%3 == 0 else 0.0))
		_quad(tool, lower[j], lower[i], upper[i], upper[j])
		tool.set_color(color.lightened(0.045))
		for v: Vector3 in [upper[j], top, upper[i]]: tool.add_vertex(v)


func _pine(tool: SurfaceTool, center: Vector3, scale_value: float, turn: float, color: Color) -> void:
	CreatorPropVisual.pine(tool,self,center,scale_value,turn,color)


func _build_finish(track: NativeTrack) -> void:
	var document: Dictionary = track.metadata.get("creator_document",{})
	# New drafts keep an internal fallback route for practice. Only paint a
	# starting line there after the author places one on a road.
	if editor_preview and not document.is_empty() and document.get("base_track","") == "" and document.get("layout",{}).is_empty() and not document.has("start_line"): return
	var side := Vector2(track.finish_forward.y, -track.finish_forward.x)
	# Paint the local finish road, not every disconnected lane intersected by
	# the deliberately broad practice gate. Gate timing data stays unchanged.
	var road_kind: int = track.cell_at(track.finish_center)
	var widths := Vector2.ZERO
	for direction: int in [-1,1]:
		for step: int in range(1, ceili(track.finish_half_width / track.cell_size) + 1):
			var distance: float = step * track.cell_size
			if track.cell_at(track.finish_center + side * distance * direction) != road_kind:
				break
			widths[0 if direction < 0 else 1] = distance
	var authored: bool = not RoadPieces.road_frame(track.metadata.get("creator_document",{}).get("pieces",[]),track.finish_center,track.finish_forward).is_empty()
	if authored: widths = Vector2.ONE*track.finish_half_width
	_build_faded_finish(track,side,widths)


func _build_faded_finish(track: NativeTrack, side: Vector2, widths: Vector2) -> void:
	var palette: Array[Color] = WINTER_FINISH_COLORS if theme_id == "winter" else DESERT_FINISH_COLORS if theme_id == "desert" else WORN_ASPHALT_FINISH_COLORS
	var prefix: String = "WinterSnowFinish" if theme_id == "winter" else "DesertSandFinish" if theme_id == "desert" else "WornAsphaltFinish"
	var pale := SurfaceTool.new()
	var dark := SurfaceTool.new()
	pale.begin(Mesh.PRIMITIVE_TRIANGLES)
	dark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cell: float = 0.54
	var columns: int = ceili((widths.x+widths.y)/cell)
	# Muted pigment is worked into the road surface in every biome. Small
	# deterministic gaps and uneven edges reveal the surface under the paint.
	for row: int in range(2):
		for column: int in range(columns):
			var low: float = -widths.x+column*cell
			var high: float = minf(widths.y,low+cell)
			if high <= low: continue
			var edge_wear: float = 0.006+float((column*5+row*7)%4)*0.003
			var along_half: float = cell*0.5-edge_wear
			var across_half: float = (high-low)*0.5-edge_wear*0.7
			var across_wear: float = (float((column*7+row*3)%5)-2.0)*0.008
			var along_wear: float = (float((column*3+row*5)%5)-2.0)*0.007
			var center2: Vector2 = track.finish_center+side*((low+high)*0.5+across_wear)+track.finish_forward*((float(row)-0.5)*cell+along_wear)
			var center: Vector3 = VisualGeometry.world(center2)+Vector3.UP*((0.030 if theme_id == "winter" else 0.017)+(ground_support.ground(center2) if ground_support != null else 0.0))
			var across: Vector3 = VisualGeometry.world(side)*maxf(0.02,across_half)
			var along: Vector3 = VisualGeometry.world(track.finish_forward)*maxf(0.02,along_half)
			var tool: SurfaceTool = pale if (column+row)%2 == 0 else dark
			var corners: Array[Vector3] = [center-across-along,center+across-along,center+across+along,center-across+along]
			var texcoords: Array[Vector2] = [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]
			for index: int in [0,2,1,0,3,2]:
				tool.set_uv(texcoords[index])
				tool.add_vertex(corners[index])
	_commit(pale,palette[0],prefix+"Pale")
	_commit(dark,palette[1],prefix+"Dark")
	for marking_name: String in [prefix+"Pale",prefix+"Dark"]:
		var marking := get_node(marking_name) as MeshInstance3D
		var pigment := ShaderMaterial.new()
		pigment.shader = preload("res://track/desert_finish.gdshader")
		pigment.set_shader_parameter("pigment_color",palette[0 if marking_name.ends_with("Pale") else 1])
		pigment.set_shader_parameter("wear_texture",SURFACE_FACTORS)
		marking.material_override = pigment
		marking.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _commit(tool: SurfaceTool, color: Color, node_name: String = "") -> void:
	tool.generate_normals()
	var instance := MeshInstance3D.new()
	instance.mesh = tool.commit()
	var material := VisualGeometry.material(color)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if theme_id == "storm" and node_name in ["FinishLight","FinishDark"]:
		material.albedo_color = color.darkened(0.10)
		material.roughness = 0.24
		material.metallic_specular = 0.5
		material.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
		material.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	instance.material_override = material
	if not node_name.is_empty(): instance.name = node_name
	add_child(instance)


func _finish_prop_mesh(tool: SurfaceTool, parent: Node3D) -> void:
	tool.generate_normals()
	tool.index()
	var mesh := MeshInstance3D.new()
	mesh.mesh = PropGeometry.commit(tool)
	var material := VisualGeometry.material(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = material
	parent.add_child(mesh)


func _submit_kerbs(track: NativeTrack, prepared_arrays: Array) -> void:
	if _capture_road_arrays:
		super._submit_kerbs(track,prepared_arrays)
		return
	var mesh := MeshInstance3D.new()
	var surface_mesh: ArrayMesh = _road_upload_mesh if _road_upload_mesh != null else ArrayMesh.new()
	if _road_upload_mesh == null: surface_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,prepared_arrays)
	surface_mesh = await VERTEX_PACKING.pack_cooperative(surface_mesh,_yield_build if _menu_slices else Callable(),_road_packer)
	mesh.mesh = surface_mesh
	if _share_road_materials and _road_materials.has("kerb"):
		mesh.material_override = _road_materials["kerb"]
		add_child(mesh)
		return
	var material := ShaderMaterial.new()
	material.shader = preload("res://track/kerb.gdshader")
	material.set_shader_parameter("surface_factors",SURFACE_FACTORS)
	if theme_id == "desert":
		material.set_shader_parameter("sand_berm",true)
		material.set_shader_parameter("red",Color("ad8955"))
		material.set_shader_parameter("pale_color",Color("bbae91"))
	material.set_shader_parameter("exclusion",ImageTexture.create_from_image(_exclusion_image(track)))
	material.set_shader_parameter("map_extent",track.half_extent)
	if _share_road_materials: _road_materials["kerb"] = material
	mesh.material_override = material
	add_child(mesh)

func _build_snow_banks(track: NativeTrack) -> void:
	if has_meta("winter_smooth_sections"): return
	if track.snow_banks.triangles.is_empty(): return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for triangle: Dictionary in track.snow_banks.triangles:
		var points := PackedVector3Array()
		for i: int in range(3): points.append(VisualGeometry.world(triangle.points[i])+Vector3.UP*(0.025+triangle.heights[i]*(0.94+0.12*sin(triangle.points[i].x*0.65)*sin(triangle.points[i].y*0.51))))
		var normal: Vector3 = (points[2]-points[0]).cross(points[1]-points[0]).normalized()
		var order: Array = [0,1,2] if normal.y >= 0.0 else [0,2,1]
		if normal.y < 0.0: normal = -normal
		for i: int in order:
			tool.set_normal(normal)
			tool.add_vertex(points[i])
	var mesh := MeshInstance3D.new()
	mesh.name = "WinterSnowBanks"
	var material := ShaderMaterial.new()
	material.shader = preload("res://track/winter_bank.gdshader")
	_bind_grass(material)
	material.set_shader_parameter("icy_road",true)
	SurfaceShaderVariants.specialize(material)
	mesh.material_override = material
	tool.index()
	tool.generate_normals()
	mesh.mesh = tool.commit()
	add_child(mesh)



func _submit_winter_bank(prepared_arrays: Array, mask: Texture2D, extent: Vector2, road_mask: Texture2D) -> void:
	if _capture_road_arrays:
		super._submit_winter_bank(prepared_arrays,mask,extent,road_mask)
		return
	var mesh := MeshInstance3D.new()
	mesh.name = "WinterSnowBanks"
	var surface_mesh: ArrayMesh = _road_upload_mesh if _road_upload_mesh != null else ArrayMesh.new()
	if _road_upload_mesh == null: surface_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,prepared_arrays)
	mesh.mesh = surface_mesh
	if _share_road_materials and _road_materials.has("winter"):
		mesh.material_override = _road_materials["winter"]
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mesh)
		return
	var material := ShaderMaterial.new()
	material.shader = preload("res://track/winter_bank.gdshader")
	_bind_grass(material)
	material.set_shader_parameter("icy_road",true)
	material.set_shader_parameter("smooth_road_bank",true)
	material.set_shader_parameter("overlay_mask",mask)
	material.set_shader_parameter("road_mask",road_mask)
	material.set_shader_parameter("map_extent",extent)
	SurfaceShaderVariants.specialize(material)
	if _share_road_materials: _road_materials["winter"] = material
	mesh.material_override = material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mesh)
