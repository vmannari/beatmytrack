extends TextureRect
## One-shot previews built by the same terrain/hazard builders as the track.
const SIZE := Vector2i(160,96)
const LIMIT: int = 20
const BUDGET: int = 4*1024*1024
const PUDDLE: int = 8
static var cache: Dictionary = {}
static var cache_bytes: int = 0
static var captures: int = 0
static var hits: int = 0
static var _active: WeakRef
var surface: int = 1
var biome: String = "pine"
var source_world: Node
var centered: bool = false
var provenance: Dictionary = {}
var _viewport: SubViewport
var _checked_shelf: String

static func trim_cache() -> void:
	cache.clear(); cache_bytes = 0

func _key() -> String:
	var race_lighting: bool = is_instance_valid(source_world) and source_world.race_lighting_preview
	return TrackTheme.normalized(biome)+"/"+str(surface)+"/"+str(race_lighting)+"/"+NativeTrackVisual.VERSION

func prepared_path() -> String:
	var lighting := "-race" if is_instance_valid(source_world) and source_world.race_lighting_preview else ""
	return "res://editor/shelf_thumbnails/%s-%s/surface-%d%s.res" % [RenderingServer.get_current_rendering_method(),TrackTheme.normalized(biome),surface,lighting]

func _ready() -> void:
	name = "SurfaceTexturePreview"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if is_instance_valid(source_world) and source_world.has_signal("preview_lighting_changed"):
		source_world.preview_lighting_changed.connect(_lighting_changed)
	if centered:
		set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		offset_left = -27; offset_right = 27; offset_top = -16; offset_bottom = 16
	else:
		set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		offset_left = -22; offset_right = 22; offset_top = 5; offset_bottom = 31

func _lighting_changed() -> void:
	texture = null
	set_process(true)

func _process(_delta: float) -> void:
	if texture != null or DisplayServer.get_name() == "headless" or not _visible(): return
	if is_instance_valid(source_world) and TrackTheme.normalized(source_world.theme_id) != TrackTheme.normalized(biome): return
	var key: String = _key()
	if cache.has(key):
		var entry: Dictionary = cache[key]
		cache.erase(key); cache[key] = entry
		texture = entry.texture; provenance = entry.provenance; hits += 1
		set_process(false)
		return
	if is_instance_valid(source_world) and key != _checked_shelf:
		_checked_shelf = key
		var path := prepared_path()
		var prepared := load(path) as ImageTexture if ResourceLoader.exists(path) else null
		if prepared != null and prepared.get_meta("preview_key","") == key:
			texture = prepared
			provenance = prepared.get_meta("provenance")
			_remember(key,prepared,prepared.get_meta("cache_bytes"))
			set_process(false)
			return
	if _active != null and _active.get_ref() != null: return
	_active = weakref(self)
	_capture(key)

func _visible() -> bool:
	if not is_visible_in_tree() or not get_global_rect().intersects(get_viewport_rect()): return false
	var parent: Node = get_parent()
	while parent != null:
		if parent is ScrollContainer and not get_global_rect().intersects(parent.get_global_rect()): return false
		parent = parent.get_parent()
	return true

func _exit_tree() -> void:
	if _active != null and _active.get_ref() == self: _active = null

func _capture(key: String) -> void:
	_viewport = SubViewport.new()
	_viewport.size = SIZE
	_viewport.own_world_3d = true
	_viewport.gui_disable_input = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	var kit := NativeTrackVisual.new()
	kit.theme_id = TrackTheme.normalized(biome)
	kit.colors = TrackTheme.palette(kit.theme_id)
	_viewport.add_child(kit)
	var track := NativeTrack.new()
	track.grid_width = 4; track.grid_height = 4; track.cell_size = 6
	track.half_extent = Vector2(12,12)
	track.cells.resize(16); track.cells.fill(0 if surface == PUDDLE else surface)
	track.metadata = {"theme":kit.theme_id,"creator_document":{"pieces":[],"objects":[]}}
	if surface == PUDDLE:
		track.metadata.creator_document.objects = [{"kind":"puddle","position":[0.0,0.0],"rotation":0.0}]
		kit.ground_support = preload("res://track/road_surface_height.gd").new(track)
	await kit._build_terrain(track)
	if not is_inside_tree(): return
	if surface == PUDDLE: kit._build_placed_objects(track)
	var environment := Environment.new()
	var sunlight := DirectionalLight3D.new()
	if is_instance_valid(source_world) and source_world.environment != null:
		environment = source_world.environment.duplicate()
		sunlight.rotation = source_world.sunlight.rotation
		sunlight.light_color = source_world.sunlight.light_color
		sunlight.light_energy = source_world.sunlight.light_energy
	else:
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		preload("res://presentation/circuit_lighting.gd").apply(kit.theme_id,environment,sunlight)
	var ambient := WorldEnvironment.new()
	ambient.environment = environment
	_viewport.add_child(ambient); _viewport.add_child(sunlight)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 8
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_viewport.add_child(camera)
	var height: float = source_world.camera.position.y if is_instance_valid(source_world) and source_world.camera != null else 20.0
	camera.position = Vector3(0,height,0)
	camera.look_at(Vector3.ZERO,Vector3.FORWARD)
	camera.current = true
	provenance = {"biome":kit.theme_id,"surface":surface,"textures":{},"puddle":false}
	for node: Node in kit.find_children("*","MeshInstance3D",true,false):
		var material: ShaderMaterial = node.material_override as ShaderMaterial
		if material == null: continue
		if material.shader.resource_path == "res://track/liquid_film.gdshader":
			provenance.puddle = bool(material.get_shader_parameter("water"))
		for uniform: String in ["grass_albedo","snow_albedo","dune_albedo","night_ground_albedo","surface_factors"]:
			var artwork: Texture2D = material.get_shader_parameter(uniform) as Texture2D
			if artwork != null: provenance.textures[uniform] = artwork.resource_path
	for frame: int in range(3):
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		if not is_inside_tree() or not is_instance_valid(_viewport): return
	var pixels: Image = _viewport.get_texture().get_image()
	if key == _key() and pixels != null and not pixels.is_empty():
		pixels.generate_mipmaps()
		var baked: ImageTexture = ImageTexture.create_from_image(pixels)
		var bytes: int = pixels.get_data().size()*2+256
		_remember(key,baked,bytes)
		texture = baked; captures += 1
		set_process(false)
	_viewport.queue_free(); _viewport = null
	if _active != null and _active.get_ref() == self: _active = null

func _remember(key: String, baked: Texture2D, bytes: int) -> void:
	while not cache.is_empty() and (cache.size() >= LIMIT or cache_bytes+bytes > BUDGET):
		var first: String = cache.keys()[0]
		cache_bytes -= int(cache[first].bytes)
		cache.erase(first)
	if bytes <= BUDGET:
		cache[key] = {"texture":baked,"bytes":bytes,"provenance":provenance}
		cache_bytes += bytes
