extends SceneTree
## Render the bridge selector atlas from the production mesh builder.
## Pass the output PNG path after -- and run with a native renderer.

func _initialize() -> void:
	bake.call_deferred()

func bake() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1 or DisplayServer.get_name() == "headless":
		printerr("Pass the output PNG path and use a native renderer.")
		quit(1)
		return
	var viewport := SubViewport.new()
	viewport.size = Vector2i(512,192)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	root.add_child(viewport)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = 0.77
	viewport.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-53,-28,0)
	light.light_energy = 1.05
	viewport.add_child(light)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = 47.0
	viewport.add_child(camera)
	camera.position = Vector3(7,15,40)
	camera.look_at(Vector3(0,3.5,0))
	var card := Vector2i(256,96)
	var sheet := Image.create_empty(card.x,card.y*RoadPieces.CATALOG.BRIDGE_STYLES.size(),false,Image.FORMAT_RGBA8)
	var row: int = 0
	for style: String in RoadPieces.CATALOG.BRIDGE_STYLES:
		var span: Dictionary = RoadPieces.create("bridge",Vector2(-21,0),0,7.5)
		span.length = 42.0
		span.bridge_style = style
		var model := Node3D.new()
		viewport.add_child(model)
		CreatorBridgeVisual.build(model,[span],TrackTheme.normalized(style))
		model.get_node("BridgeUnderShadow").hide()
		for frame: int in range(4):
			viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
		var icon: Image = viewport.get_texture().get_image()
		icon.convert(Image.FORMAT_RGBA8)
		icon.resize(card.x,card.y,Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(icon,Rect2i(Vector2i.ZERO,card),Vector2i(0,card.y*row))
		row += 1
		model.free()
	var error: Error = sheet.save_png(args[0])
	viewport.free()
	quit(0 if error == OK else 1)
