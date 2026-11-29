class_name ObjectThumbnail
extends Button
## Small one-shot renders use exactly the placed-object mesh builder.
const CACHE_LIMIT: int = 48
const PREVIEW_SIZE := Vector2i(384,232)
const PREVIEW_VERSION: String = "prop-studio-3-readable-variants"
const CARD_SIZE := Vector2(118,92)
static var _images: Dictionary = {}
var _viewport: SubViewport
var _image: TextureRect
var _cache_key: String

const CACHE_BUDGET: int = 24 * 1024 * 1024
static var cache_bytes: int = 0
static var _sizes: Dictionary = {}
static var _active: WeakRef
var _kind: String
var _biome: String
var _color: String
var _tight_fit: bool
var _checked_shelf: bool

static func trim_cache() -> void:
	_images.clear(); _sizes.clear(); cache_bytes = 0

func _visible() -> bool:
	if not is_visible_in_tree() or not get_global_rect().intersects(get_viewport_rect()): return false
	var parent: Node = get_parent()
	while parent != null:
		if parent is ScrollContainer and not get_global_rect().intersects(parent.get_global_rect()): return false
		parent = parent.get_parent()
	return true

func _process(_delta: float) -> void:
	if _image.texture != null or DisplayServer.get_name() == "headless" or not _visible(): return
	if _images.has(_cache_key):
		var texture: Texture2D = _images[_cache_key]; _images.erase(_cache_key); _images[_cache_key] = texture
		_display_baked(texture)
		return
	if not _checked_shelf:
		_checked_shelf = true
		var path := shelf_path(_kind,_biome,RenderingServer.get_current_rendering_method())
		if ResourceLoader.exists(path):
			var prepared := load(path) as Texture2D
			if prepared != null and prepared.get_meta("preview_key","") == _cache_key:
				_display_baked(prepared)
				return
	if _active != null and _active.get_ref() != null: return
	_active = weakref(self)
	_viewport = _render_preview(self,_kind,_biome,_color)
	_image.texture = _viewport.get_texture()
	_bake_preview()

func _exit_tree() -> void:
	if _active != null and _active.get_ref() == self: _active = null

func _bake_preview() -> void:
	await RenderingServer.frame_post_draw
	if not is_inside_tree() or not is_instance_valid(_viewport): return
	var pixels: Image = _viewport.get_texture().get_image()
	if pixels != null and not pixels.is_empty():
		pixels.generate_mipmaps()
		var baked: ImageTexture = ImageTexture.create_from_image(pixels)
		baked.set_meta("object_preview_bounds",_preview_bounds(pixels))
		var bytes: int = pixels.get_data().size()*2+256
		while not _images.is_empty() and (_images.size() >= CACHE_LIMIT or cache_bytes+bytes > CACHE_BUDGET):
			var expired: String = _images.keys()[0]; cache_bytes -= int(_sizes[expired]); _sizes.erase(expired); _images.erase(expired)
		if bytes <= CACHE_BUDGET:
			_images[_cache_key] = baked; _sizes[_cache_key] = bytes; cache_bytes += bytes
		_display_baked(baked)
	else: _image.texture = null
	_viewport.queue_free(); _viewport = null
	if _active != null and _active.get_ref() == self: _active = null

static func _preview_bounds(pixels: Image) -> Rect2i:
	var full := Rect2i(Vector2i.ZERO,pixels.get_size())
	var used: Rect2i = pixels.get_used_rect()
	return used.grow(9).intersection(full) if used.has_area() else full

func _display_baked(texture: Texture2D) -> void:
	_image.texture = texture
	if texture != null: set_process(false)
	if not _tight_fit or texture == null: return
	if not texture.has_meta("object_preview_bounds"):
		var pixels: Image = texture.get_image()
		if pixels == null or pixels.is_empty(): return
		texture.set_meta("object_preview_bounds",_preview_bounds(pixels))
	var fitted := AtlasTexture.new()
	fitted.atlas = texture
	fitted.region = texture.get_meta("object_preview_bounds")
	fitted.filter_clip = true
	_image.texture = fitted

static func make(kind: String, title: String, chosen: bool, action: Callable, biome: String = "pine", color: String = "", show_caption: bool = true) -> Button:
	var button: ObjectThumbnail = preview(kind,biome,color,not show_caption)
	button.name = "Asset_"+kind
	button.custom_minimum_size = Vector2(112,72)
	button.size_flags_horizontal = Control.SIZE_FILL
	button.accessibility_name = GameText.message(title)
	button.tooltip_text = button.accessibility_name+" / Select to place; adjust with the object controls"
	if CreatorCatalog.JUMP_ASSETS.has(kind): button.tooltip_text = button.accessibility_name+" / Tap the track to place"
	if kind in ["foam_block","gravel_trap","jump_timber_ramp"]:
		button.tooltip_text = GameText.message(title)+"\n"+GameText.message(CreatorCatalog.behavior(kind))
	button.toggle_mode = true
	button.button_pressed = chosen
	button.pressed.connect(action)
	EditorStyle.card(button,chosen)
	button._image.offset_left = 4
	button._image.offset_right = -4
	if not show_caption:
		button.focus_mode = Control.FOCUS_ALL
		button._image.offset_top = 3
		button._image.offset_bottom = -3
		return button
	button._image.offset_top = 1
	button._image.offset_bottom = -23
	var label: Label = EditorStyle.dock_label(GameText.message(title),16)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	label.offset_left = 4; label.offset_right = -4
	label.offset_top = -24; label.offset_bottom = -4
	return button

static func default_kind(theme: String) -> String:
	return "rock" if theme == "desert" else "light" if theme == "night_city" else "tree"

static func default_path(theme: String, method: String) -> String:
	return "res://editor/default_thumbnails/"+method+"-"+theme+".res"

static func shelf_path(kind: String, theme: String, method: String) -> String:
	return "res://editor/shelf_thumbnails/%s-%s/object-%s.res" % [method,TrackTheme.normalized(theme),kind]

static func preview_key(kind: String, biome: String, color: String = "") -> String:
	return kind+"/"+TrackTheme.normalized(biome)+"/"+preload("res://track/track_visual_identity.gd").VERSION+"/"+CreatorPropVisual.VERSION+"/"+PREVIEW_VERSION+"/"+(color if kind == "container" else "")+("/"+JumpProfiles.VERSION if kind == "jump" or CreatorCatalog.JUMP_ASSETS.has(kind) else "")

static func preview(kind: String, biome: String, color: String = "", tight_fit: bool = false) -> ObjectThumbnail:
	var button := ObjectThumbnail.new()
	button._tight_fit = tight_fit
	button._cache_key = preview_key(kind,biome,color)
	var cached: Texture2D = _images.get(button._cache_key)
	if cached != null: _images.erase(button._cache_key); _images[button._cache_key] = cached
	elif kind == default_kind(biome):
		var path: String = default_path(TrackTheme.normalized(biome),RenderingServer.get_current_rendering_method())
		if ResourceLoader.exists(path):
			var prepared: Texture2D = load(path)
			if prepared != null and prepared.get_meta("preview_key","") == button._cache_key: cached = prepared
	button._kind = kind; button._biome = biome; button._color = color
	var image := TextureRect.new()
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	button.add_child(image)
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button._image = image
	button._display_baked(cached)
	return button

static func _render_preview(button: Button, kind: String, biome: String, color: String = "") -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = PREVIEW_SIZE
	viewport.msaa_3d=Viewport.MSAA_4X
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.gui_disable_input = true
	button.add_child(viewport)
	var kit := NativeTrackVisual.new()
	kit.theme_id = TrackTheme.normalized(biome)
	viewport.add_child(kit)
	var track := NativeTrack.new()
	var object: Dictionary = {"kind":kind,"position":[0,0],"rotation":0}
	if CreatorCatalog.JUMP_ASSETS.has(kind):
		object.kind = "jump"
		object["jump_profile"] = str(CreatorCatalog.JUMP_ASSETS[kind])
	if kind == "jump": object["jump_profile"] = JumpProfiles.default_for(biome)
	if kind == "container" and ContainerPaint.valid(color): object["color"] = color
	track.metadata = {"creator_document":{"objects":[object]}}
	track.tyre_origins = LooseTyres.positions(track.metadata.creator_document)
	kit._build_placed_objects(track)
	# Depth-projection volumes do not belong to the object silhouette bounds.
	for child: Node in kit.get_children():
		if child.is_in_group("contact_lighting"):
			kit.remove_child(child); child.queue_free()
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("c6d6df")
	environment.ambient_light_energy = 0.58
	world_environment.environment = environment
	viewport.add_child(world_environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-48,-38,0)
	light.light_color = Color("fff0d9")
	light.light_energy = 1.05
	viewport.add_child(light)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25,145,0)
	fill.light_color = Color("a9c5d5")
	fill.light_energy = 0.32
	viewport.add_child(fill)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	# Tall poles stay readable with a lower studio angle; flat road hazards
	# reveal their profile from a more elevated angle. These are menu cameras.
	var view := Vector3(7,5.5,-10) if kind in ["flag","light","gantry"] else Vector3(7,7.5,-10) if kind in ["oil","jump","speed_bump","pallet","pebbles","gravel_trap"] or CreatorCatalog.JUMP_ASSETS.has(kind) else Vector3(7,6.3,-10)
	camera.position = view
	viewport.add_child(camera)
	camera.look_at_from_position(camera.position,Vector3.ZERO)
	var bounds: AABB=_mesh_bounds(kit)
	if kind=="burning_car": bounds=bounds.merge(AABB(Vector3(-0.8,0.9,-0.45),Vector3(2.8,1.5,0.9)))
	if kind=="burning_barrel": bounds=bounds.merge(AABB(Vector3(-0.54,0.83,-0.54),Vector3(1.08,1.45,1.08)))
	var center: Vector3=bounds.get_center()
	var shadow := MeshInstance3D.new()
	shadow.name = "PreviewContact"
	var plane := PlaneMesh.new()
	plane.size = Vector2(maxf(0.35,bounds.size.x),maxf(0.35,bounds.size.z))*1.06
	shadow.mesh = plane
	shadow.position = Vector3(center.x,0.002,center.z)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shadow_material := ShaderMaterial.new()
	shadow_material.shader = preload("res://editor/prop_preview_shadow.gdshader")
	shadow.material_override = shadow_material
	viewport.add_child(shadow)
	var projected_min := Vector3(INF,INF,INF)
	var projected_max := Vector3(-INF,-INF,-INF)
	for index: int in range(8):
		var point: Vector3=camera.basis.transposed()*(bounds.get_endpoint(index)-center)
		projected_min=projected_min.min(point)
		projected_max=projected_max.max(point)
	var extent: Vector3=projected_max-projected_min
	camera.size=maxf(0.1,maxf(extent.y,extent.x/(float(PREVIEW_SIZE.x)/PREVIEW_SIZE.y))*1.14)
	camera.look_at_from_position(center+view,center)
	camera.current = true
	return viewport


static func _mesh_bounds(node: Node, parent: Transform3D = Transform3D.IDENTITY) -> AABB:
	if node.is_in_group("night_prop_effects"): return AABB()
	var result := AABB()
	var transform: Transform3D=parent*node.transform if node is Node3D else parent
	if node is MeshInstance3D: result=transform*node.get_aabb()
	if node is MultiMeshInstance3D and node.multimesh!=null:
		for index: int in range(node.multimesh.instance_count):
			var bounds: AABB=transform*node.multimesh.get_instance_transform(index)*node.multimesh.mesh.get_aabb()
			result=bounds if result.size==Vector3.ZERO else result.merge(bounds)
	for child: Node in node.get_children():
		var bounds: AABB=_mesh_bounds(child,transform)
		if bounds.size!=Vector3.ZERO: result=bounds if result.size==Vector3.ZERO else result.merge(bounds)
	return result
