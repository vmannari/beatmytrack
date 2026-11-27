extends "res://tests/review_editor_interactions_2026_11_14.gd"
## Native canvas guides, mouse brush previews and touch authoring in an offline App.

const ScaleGuide = preload("res://editor/canvas_scale.gd")

func _initialize() -> void:
	var renderer: String = RenderingServer.get_current_rendering_method()
	if DisplayServer.get_name() == "headless": renderer = "headless"
	out = ProjectSettings.globalize_path("res://../docs/evidence/editor-canvas-tools/" + renderer)
	super._initialize()

func direct_probes() -> void:
	for scale_index: int in range(81):
		var scale: float = 0.2 * pow(1.09, scale_index)
		var metres: float = ScaleGuide.interval_metres(scale)
		var mantissa: float = metres / pow(10.0, floorf(log(metres) / log(10.0) + 0.00001))
		check(is_equal_approx(mantissa, 1.0) or is_equal_approx(mantissa, 2.0) or is_equal_approx(mantissa, 5.0), "ruler uses a round metric distance")
		check(metres * scale >= 55.0 and metres * scale <= 140.0, "ruler remains legible across zoom levels")

func app_probes() -> void:
	app = load("res://core/app.tscn").instantiate()
	var storage: String = ProjectSettings.globalize_path("res://../build/editor-canvas-tools/" + str(OS.get_process_id()))
	app.library = TrackLibrary.new(storage.path_join("tracks"))
	app.records = LocalRecords.new(storage.path_join("records.json"))
	app.cloud_root_override = storage.path_join("cloud")
	root.add_child(app)
	while not app.startup_complete: await process_frame
	var doc: Dictionary = TrackDocument.create_blank()
	doc.id = "canvas_tools"
	doc.name = "Pine Bend"
	doc["automatic_scenery"] = false
	var entry: Dictionary = RoadPieces.create("straight", Vector2(-38, -15), 12.0, 10.0)
	entry.length = 40.0
	var end: Dictionary = RoadPieces.end_pose(entry)
	var bend: Dictionary = RoadPieces.create("curve", end.position, end.heading, entry.width)
	bend.radius = 22.0
	doc.pieces = [entry, bend]
	check(TrackDocument.validate(doc, false).is_empty(), "fixture is a valid editable track")
	app.document = doc
	await app._show_screen("create")
	await settle()
	for dimensions: Vector2i in [Vector2i(1280, 720), Vector2i(960, 432)]:
		root.size = dimensions
		root.content_scale_size = dimensions
		await frames()
		await click_named("EditorRoad")
		await key(KEY_F)
		await verify_grid()
		await shot("01-grid-%dx%d" % [dimensions.x, dimensions.y])
		var initial: Dictionary = app.document.duplicate(true)
		await key(KEY_PLUS)
		var c: EditorCanvas = app.canvas
		var anchor: Vector2 = c.to_screen(Vector2.ZERO)
		mouse_button(anchor, MOUSE_BUTTON_RIGHT, true)
		mouse_motion(anchor + Vector2(23, 17), MOUSE_BUTTON_MASK_RIGHT)
		mouse_button(anchor + Vector2(23, 17), MOUSE_BUTTON_RIGHT, false)
		await frames()
		check(c.to_screen(Vector2.ZERO).is_equal_approx(anchor + Vector2(23, 17)), "right-drag pans the grid origin by the pointer movement")
		await verify_grid()
		check(app.document == initial and app.history.is_empty(), "view changes leave the track and undo history intact")
		await key(KEY_F)
		await verify_road_button(dimensions)
		await verify_brush(dimensions)
	await settle()
	app.queue_free()
	await frames(6)
	if is_instance_valid(GameSoundtrack.instance()): GameSoundtrack.instance().queue_free()
	await create_timer(0.3).timeout

func mouse_button(point: Vector2, button: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = button
	event.pressed = down
	root.push_input(event, true)

func mouse_motion(point: Vector2, buttons: int = 0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.button_mask = buttons
	root.push_input(event, true)

func verify_grid() -> void:
	if DisplayServer.get_name() == "headless": return
	var c: EditorCanvas = app.canvas
	var metres: float = ScaleGuide.interval_metres(c.scale_factor())
	var origin: Vector2 = c.to_screen(Vector2.ZERO)
	var pitch_step: Vector2 = (c.to_screen(Vector2(metres, metres)) - origin).abs()
	var area: Rect2 = c.fit_area.call()
	var overlay: Image = root.get_texture().get_image()
	c.hide()
	await frames()
	var terrain: Image = root.get_texture().get_image()
	c.show()
	await frames()
	# Sample each axis between perpendicular grid lines. A road selection or
	# the horizontal ruler cannot account for multiple world-aligned samples.
	for axis: int in range(2):
		var matches: int = 0
		var samples: int = 0
		for step: int in range(-10, 11):
			var p: Vector2 = origin + pitch_step * Vector2(0.26, 0.26)
			p[axis] = origin[axis] + step * pitch_step[axis]
			if not area.grow(-16).has_point(p): continue
			samples += 1
			if pixel_difference(terrain, overlay, p) > 0.012: matches += 1
		check(samples >= 2 and matches == samples, "visible major grid lines follow projected world axis " + str(axis))
	# The bottom-right scale has a light continuous horizontal measurement bar.
	var longest: int = 0
	for y: int in range(floori(area.end.y) - 36, floori(area.end.y)):
		var length: int = 0
		for x: int in range(floori(area.end.x) - 170, floori(area.end.x)):
			var ink: Color = overlay.get_pixel(x, y)
			if minf(ink.r, minf(ink.g, ink.b)) > 0.72:
				length += 1
				longest = maxi(longest, length)
			else:
				length = 0
	check(absf(longest - pitch_step.x) <= 4, "rendered scale bar matches the labelled world distance within the usable canvas")

func pixel_difference(before: Image, after: Image, point: Vector2) -> float:
	var highest: float = 0
	var centre := Vector2i(point.round())
	for y: int in range(centre.y - 2, centre.y + 3):
		for x: int in range(centre.x - 2, centre.x + 3):
			var delta: Color = before.get_pixel(x, y) - after.get_pixel(x, y)
			highest = maxf(highest, maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b))))
	return highest

func verify_road_button(dimensions: Vector2i) -> void:
	var c: EditorCanvas = app.canvas
	var initial: Dictionary = app.document.duplicate(true)
	var first: Dictionary = initial.pieces[0]
	var point: Vector2 = Vector2(first.position[0], first.position[1])
	await click(c.to_screen(point))
	var extend: Button = app.root_ui.find_child("ExtendFocusedRoad", true, false)
	check(extend != null and extend.is_visible_in_tree(), "single selection exposes the road continuation action")
	if extend == null: return
	check(root.get_visible_rect().encloses(extend.get_global_rect()) and extend.size.y >= 48, "road continuation fits the shelf and its touch target")
	await shot("02-select-road-%dx%d" % [dimensions.x, dimensions.y])
	await click_named("ExtendFocusedRoad")
	var picker: Control = app.root_ui.find_child("RoadPicker", true, false)
	check(picker != null and picker.is_visible_in_tree(), "continuation opens the piece choices")
	await key(KEY_ESCAPE)
	check(app.root_ui.find_child("RoadPicker", true, false) == null and c.ghost.is_empty() and app.document == initial and app.history.is_empty(), "Escape returns from the road picker without changing the document")

func verify_brush(dimensions: Vector2i) -> void:
	await click_named("EditorSurface")
	var c: EditorCanvas = app.canvas
	var initial: Dictionary = app.document.duplicate(true)
	var modes: OptionButton = app.root_ui.find_child("SurfacePlacementModes", true, false)
	modes.select(0)
	modes.item_selected.emit(0)
	await frames()
	var shape: OptionButton = app.root_ui.find_child("BrushShape", true, false)
	shape.select(0)
	shape.item_selected.emit(0)
	var width: HSlider = app.root_ui.find_child("BrushSizeSlider", true, false)
	width.value = 14
	var world := Vector2(-11, 12)
	var point: Vector2 = c.to_screen(world)
	var radius: float = width.value * 0.5
	var idle: Image
	if DisplayServer.get_name() != "headless": idle = root.get_texture().get_image()
	mouse_motion(point)
	await frames()
	check(c.brush_cursor_world().is_equal_approx(world), "hover describes the snapped point where the brush will paint")
	if idle != null:
		var hover: Image = root.get_texture().get_image()
		for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			check(pixel_difference(idle, hover, c.to_screen(world + direction * radius)) > 0.10, "round brush ink follows its projected radius")
	await shot("03-round-brush-%dx%d" % [dimensions.x, dimensions.y])
	var rail: Control = app.root_ui.find_child("EditorSurface", true, false)
	mouse_motion(rail.get_global_rect().get_center())
	await frames()
	check(c.brush_cursor_world() == Vector2.INF, "moving over chrome clears the canvas cursor")
	await click_named("SurfaceOptions")
	await click_named("Strip_BrushShape")
	var choices: PopupMenu = app.root_ui.find_child("StripChoices", true, false)
	if choices != null: choices.id_pressed.emit(1)
	await frames()
	check(choices != null and c.brush_shape == "square", "surface options select a square brush")
	await key(KEY_ESCAPE)
	mouse_motion(point)
	await frames()
	if idle != null:
		var square: Image = root.get_texture().get_image()
		check(pixel_difference(idle, square, c.to_screen(world + Vector2.ONE * radius)) > 0.1, "square brush includes its projected corner")
	check(app.document == initial and app.history.is_empty(), "previewing both brushes authors nothing")
	var finish: Vector2 = c.to_screen(world + Vector2(16, -5))
	touch(c, point, true)
	drag(c, finish)
	await frames()
	check(c.brush_cursor_world() == Vector2.INF and c.paint_points.size() >= 2 and app.document == initial, "touch previews the stroke while lifting the mouse cursor")
	await shot("04-touch-stroke-%dx%d" % [dimensions.x, dimensions.y])
	if idle != null: await verify_stroke_transparency(c, idle, finish)
	touch(c, finish, false)
	await settle()
	check(app.document.paint.size() == initial.paint.size() + 1 and app.history.size() == 1, "releasing the brush records a single undoable stroke")
	if app.document.paint.size() > initial.paint.size():
		var stroke: Dictionary = app.document.paint.back()
		check(stroke.shape == "square" and stroke.width == 14.0 and stroke.points.front() == [world.x, world.y], "stored shape, width and start agree with the preview")
	app._undo()
	await settle()
	check(app.document == initial and app.history.is_empty(), "undo restores the exact document after painting")
	await click_named("EditorMoveView")
	mouse_motion(point)
	await frames()
	check(c.navigation_override and c.brush_cursor_world() == Vector2.INF, "camera navigation suppresses the brush")
	await click_named("EditorMoveView")

func verify_stroke_transparency(c: EditorCanvas, idle: Image, start: Vector2) -> void:
	var end: Vector2 = c.to_screen(Vector2(-13, -25))
	drag(c, end)
	await frames()
	var once: Image = root.get_texture().get_image()
	if root.size == Vector2i(1280, 720): await shot("05-stroke-across-road")
	drag(c, start)
	drag(c, end)
	await frames()
	var retraced: Image = root.get_texture().get_image()
	# Both patches lie on the stroke centreline, well inside one material and
	# clear of the square tip. The asphalt here has much subtler grain than grass.
	for sample: Vector2 in [Vector2(3, 3.5), Vector2(-3.5, -8)]:
		var at := Vector2i(c.to_screen(sample).round())
		var sum_before: float = 0
		var sum_painted: float = 0
		var sum_squared: float = 0
		var sum_product: float = 0
		var colour_shift: float = 0
		var pixels: int = 0
		for y: int in range(at.y - 7, at.y + 8):
			for x: int in range(at.x - 7, at.x + 8):
				var ground: Color = idle.get_pixel(x, y)
				var tinted: Color = once.get_pixel(x, y)
				var before: float = ground.get_luminance()
				var painted: float = tinted.get_luminance()
				sum_before += before
				sum_painted += painted
				sum_squared += before * before
				sum_product += before * painted
				colour_shift += maxf(absf(ground.r - tinted.r), maxf(absf(ground.g - tinted.g), absf(ground.b - tinted.b)))
				pixels += 1
		var variance: float = sum_squared - sum_before * sum_before / pixels
		var covariance: float = sum_product - sum_before * sum_painted / pixels
		var surface := "grass" if sample.y > 0 else "asphalt"
		check(colour_shift / pixels > 0.035, "pending square stroke visibly tints " + surface)
		check(variance > 0.00001 and covariance > 0.12 * variance, "underlying texture remains visible through the stroke on " + surface)
		check(pixel_difference(once, retraced, at) <= 2.0 / 255.0, "retracing the same stroke preserves its opacity on " + surface)
	drag(c, start)
