extends "res://tests/test_editor_workflows_2026_11_17.gd"
## Issue repair, reachable preview controls, and camera interruption in the offline App.

func fixture() -> void:
	if is_instance_valid(app.canvas): await settle()
	app.canvas = null
	app.editor_pending_tools.clear()
	app.editor_pending_id = ""
	app.editor_view.clear()
	app.history.clear()
	app.redo_history.clear()
	var doc: Dictionary = TrackDocument.create_blank()
	doc.id = "authoring_review"
	doc.name = "Orchard Circuit"
	doc["automatic_scenery"] = false
	# The first piece has a 4 m gap at its start and a closer, 2 m gap at its exit.
	for x: float in [-14.0,-46.0,16.0]:
		doc.pieces.append(RoadPieces.create("straight",Vector2(x,0),0.0,8.0))
	check(TrackDocument.validate(doc).is_empty(),"repair fixture is a valid creator document")
	app.document = doc
	await app._show_screen("create")
	await settle()
	app.canvas.fit()
	await frames()

func workflow_reviews() -> void:
	var phase: String = "before" if "--baseline" in OS.get_cmdline_user_args() else "after"
	out = ProjectSettings.globalize_path("res://../docs/evidence/editor-authoring-review/"+phase+"-"+RenderingServer.get_current_rendering_method())
	DirAccess.make_dir_recursive_absolute(out)
	for dimensions: Vector2i in [Vector2i(1280,720),Vector2i(960,432)]:
		root.size = dimensions
		root.content_scale_size = dimensions
		await fixture()
		var initial: Dictionary = app.document.duplicate(true)
		await click(app.editor_issue_button.get_global_rect().get_center())
		await frames()
		check(app.canvas.selected_piece == 0 and app.canvas.issue_marker.is_equal_approx(Vector2(-14,0)),"first issue identifies the intended start end")
		var area: Rect2 = app.canvas.fit_area.call()
		check(app.canvas.to_screen(app.canvas.issue_marker).distance_to(area.get_center()) <= 2.0,"focused issue is centred in usable canvas")
		await shot("repair-"+str(dimensions.y))
		await click_text("Connect")
		await settle()
		check(RoadPieces._partner(app.document.pieces,0,0) == [[1,1]],"Connect closes the marked gap")
		check(RoadPieces._partner(app.document.pieces,0,1).is_empty(),"Connect leaves the closer opposite gap open")
		check(app.document.pieces.slice(1) == initial.pieces.slice(1) and app.history.size() == 1,"repair leaves neighbours exact and adds one Undo")
		app._undo()
		await settle()
		check(app.document == initial,"Undo restores both gaps exactly")
		# Focus the isolated outer end, using the actual Issues control.
		for i: int in range(app.editor_issues.size()):
			await click(app.editor_issue_button.get_global_rect().get_center())
			if app.canvas.issue_marker.is_equal_approx(Vector2(-46,0)): break
		var add: Button = app.root_ui.find_child("ExtendFocusedRoad",true,false)
		check(add != null and add.is_visible_in_tree(),"distant gap offers a timed-gesture-free continuation")
		await shot("extend-"+str(dimensions.y))
		if add != null:
			check(add.size.x >= 48 and add.size.y >= 48,"repair action retains a full logical touch target")
			await click(add.get_global_rect().get_center())
			var menu: Control = app.root_ui.find_child("RoadPicker",true,false)
			check(menu != null,"contextual action opens the endpoint picker")
			if menu != null:
				check(app.canvas.road_picker_open,"picker suspends editing annotations")
				await shot("picker-"+str(dimensions.y))
				await key(KEY_ESCAPE)
				check(not app.canvas.road_picker_open and app.canvas.issue_marker.is_equal_approx(Vector2(-46,0)) and app.document == initial,"dismissing the picker restores the same repair selection")
				await click(add.get_global_rect().get_center())
			await click_named("RoadPicker_taper")
			check(app.canvas.ghost.position == [-46.0,0.0] and is_equal_approx(app.canvas.ghost.heading,180.0),"footer picker previews from the highlighted outward end")
			await key(KEY_ESCAPE)
			check(app.document == initial and app.history.is_empty(),"cancelled continuation leaves history and roads exact")
		if dimensions.y == 432:
			var overlay: Control = app.root_ui.find_child("EditorOverlay",true,false)
			overlay.offset_left = 36
			overlay.offset_right = -18
			overlay.offset_top = 6
			await frames(8)
			var safe: Rect2 = overlay.get_global_rect()
			for control: String in ["EditorTopBar","EditorRailPanel","EditorToolDock"]:
				check(safe.encloses((overlay.find_child(control,true,false) as Control).get_global_rect()),"simulated landscape insets contain "+control)
			app.canvas.choose_piece("curve")
			var usable: Rect2 = app.canvas.fit_area.call()
			app.canvas.pan += usable.position+Vector2(5,7)-app.canvas.to_screen(RoadPieces.end_pose(app.canvas.ghost).position)
			check(usable.encloses(app.canvas.piece_accept_rect(app.canvas.ghost)),"simulated inset keeps preview confirmation reachable")
			overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			await key(KEY_ESCAPE)
		await click_named("EditorSurface")
		check(app.root_ui.find_child("ExtendFocusedRoad",true,false) == null and app.canvas.issue_marker == Vector2.INF,"changing tool exits issue repair")
		await click_named("EditorRoad")
		area = app.canvas.fit_area.call()
		for kind: String in RoadPieces.KINDS:
			app.canvas.choose_piece(kind)
			var piece: Dictionary = app.canvas.ghost
			app.canvas.zoom = 0.42
			var start := Vector2(piece.position[0],piece.position[1])
			app.canvas.pan += area.get_center()-app.canvas.to_screen(start)
			var targets: Array[Vector2] = [app.canvas.to_screen(start),app.canvas.to_screen(RoadPieces.end_pose(piece).position)]
			if kind == "spline":
				for node: Vector2 in SplineRoad.points(piece): targets.append(app.canvas.to_screen(node))
				targets.append(app.canvas.spline_width_handle(piece))
			else:
				targets.append(app.canvas.geometry_controls(piece).width)
			var mark: Rect2 = app.canvas.piece_accept_rect(piece)
			for target: Vector2 in targets:
				check(not mark.grow(24).has_point(target),kind+" check clears fixed editing targets")
			if kind == "curve":
				await shot("curve-"+str(dimensions.y))
				app.canvas.pan += area.position+Vector2(2,3)-mark.get_center()
				mark = app.canvas.piece_accept_rect(piece)
				check(area.encloses(mark),"check at shelf/rail corner stays fully reachable")
				await click(app.canvas.get_global_transform()*mark.get_center())
				await settle()
				check(app.canvas.ghost.is_empty() and app.history.size() == 1,"edge check commits once")
				if app.history.size() == 1: app._undo(); await settle()
			await key(KEY_ESCAPE)

func pan_button(c: EditorCanvas, button: MouseButton, pressed: bool, point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = point
	event.pressed = pressed
	c._gui_input(event)

func command_reviews() -> void:
	var doc: Dictionary = TrackDocument.create_blank()
	var c: EditorCanvas = canvas(doc,"run")
	var at := Vector2(500,310)
	var original: Dictionary = doc.duplicate(true)
	var edits: Array = []
	c.edit_started.connect(func() -> void: edits.append(true))
	for button: MouseButton in [MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE,MOUSE_BUTTON_LEFT]:
		c.run_start = c.to_world(at)
		var anchor: Vector2 = c.run_start
		var initial_pan: Vector2 = c.pan
		var space := InputEventKey.new()
		if button == MOUSE_BUTTON_LEFT:
			space.physical_keycode = KEY_SPACE
			space.pressed = true
			Input.parse_input_event(space)
			Input.flush_buffered_events()
		pan_button(c,button,true,at)
		c._move(at+Vector2(40,0))
		pan_button(c,button,false,at+Vector2(40,0))
		if button == MOUSE_BUTTON_LEFT:
			space = space.duplicate()
			space.pressed = false
			Input.parse_input_event(space)
			Input.flush_buffered_events()
		check(c.pan != initial_pan and c.run_start == anchor,"desktop pan keeps established run anchor: "+str(button))
	c.mode = "paint"
	c.paint_mode = "line"
	c.paint_points = [[-10.0,-4.0],[10.0,4.0]]
	var saved: Array = c.paint_points.duplicate(true)
	touch(c,at,true)
	check(c.paint_points != saved,"paint probe begins a provisional point")
	pan_button(c,MOUSE_BUTTON_RIGHT,true,at)
	pan_button(c,MOUSE_BUTTON_RIGHT,false,at)
	check(c.paint_points == saved,"taking over with camera rolls back just the provisional point")
	c.paint_points = saved.duplicate(true)
	c.paint_before_gesture = [saved[0]]
	c.navigation_override = true
	touch(c,at,true)
	var other := InputEventScreenTouch.new()
	other.index = 8
	other.position = at+Vector2(80,10)
	other.pressed = true
	c._gui_input(other)
	other.pressed = false
	other.canceled = true
	c._gui_input(other)
	touch(c,at,false)
	check(c.paint_points == saved and doc == original and edits.is_empty(),"pinch and cancellation preserve completed paint and history")
	c.navigation_override = false
	c.mode = "run"
	c.run_start = c.to_world(at)
	var run_anchor: Vector2 = c.run_start
	touch(c,at,true)
	other.canceled = false
	other.pressed = true
	c._gui_input(other)
	touch(c,at,false)
	var remaining := InputEventScreenDrag.new()
	remaining.index = other.index
	remaining.position = other.position+Vector2(50,20)
	c._gui_input(remaining)
	other.position = remaining.position
	other.pressed = false
	c._gui_input(other)
	check(c.run_start == run_anchor and not c.drawing_run and doc == original and edits.is_empty(),"remaining finger after a pinch keeps navigating without placing a run")
	c.free()

func object_flow() -> void:
	# A second document exercises the full construction and practice loop.
	var doc: Dictionary = TrackDocument.create_blank()
	doc.id = "authoring_loop"
	doc["automatic_scenery"] = false
	app.canvas = null
	app.editor_view.clear()
	app.history.clear()
	app.redo_history.clear()
	app.document = doc
	await app._show_screen("create")
	await settle()
	for index: int in range(4):
		await click_text("Curve")
		var piece: Dictionary = app.canvas.ghost
		check(piece.get("kind","") == "curve","palette click previews curve "+str(index+1))
		if piece.is_empty(): return
		await click(app.canvas.get_global_transform()*app.canvas.piece_accept_rect(piece).get_center())
		await settle()
	check(app.document.pieces.size() == 4 and RoadPieces.connected_route(app.document.pieces).ok,"eight palette/check taps create one closed loop")
	app._undo()
	await settle()
	check(not RoadPieces.connected_route(app.document.pieces).ok,"one Undo reopens the loop")
	app._redo()
	await settle()
	check(RoadPieces.connected_route(app.document.pieces).ok,"Redo closes it again")
	await click_text("Start line")
	var start: Vector2 = RoadPieces.samples(app.document.pieces[0])[3]
	tap(app.canvas,app.canvas.to_screen(start))
	await settle()
	check(app.document.has("start_line") and not app.test_button.disabled,"one start-line choice and tap enable practice")
	app.canvas.stamp_rotation = 127.5
	var saved: Dictionary = app.document.duplicate(true)
	var depth: int = app.history.size()
	var zoom: float = app.canvas.zoom
	var restored: Dictionary = app.library.load_wip(doc.id)
	check(restored == JSON.parse_string(JSON.stringify(saved)) and RoadPieces.connected_route(restored.pieces).ok,"autosave recovers the complete closed track in the saved JSON format")
	await click(app.test_button.get_global_rect().get_center())
	var deadline: int = Time.get_ticks_msec()+90000
	while Time.get_ticks_msec()<deadline and (not is_instance_valid(app.game) or is_instance_valid(app.race_loading) or not app.game.preparation_complete):
		await process_frame
	check(is_instance_valid(app.game) and not is_instance_valid(app.race_loading),"one Test action enters practice")
	if not is_instance_valid(app.game): return
	app.game.set_physics_process(false)
	var edit: Button = app.game.hud.find_child("EditHere",true,false)
	check(edit != null and edit.is_visible_in_tree(),"Edit here is visible in practice")
	if edit == null: return
	await click(edit.get_global_rect().get_center())
	await frames(8)
	await settle()
	check(not is_instance_valid(app.game) and app.document == saved and app.history.size() == depth,"Edit here returns to the same track with history intact")
	check(is_equal_approx(app.canvas.zoom,zoom) and app.canvas.stamp_rotation == 127.5,"practice return retains zoom and object settings")
