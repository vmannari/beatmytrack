extends "res://tests/test_editor_workflows_2026_11_17.gd"
## Real editor input, previews, and commits with disposable offline storage.

func fixture() -> void:
	if is_instance_valid(app.canvas): await settle()
	app.canvas = null; app.editor_pending_tools.clear(); app.editor_view.clear()
	app.history.clear(); app.redo_history.clear(); app.editor_saved_snapshot.clear()
	var doc: Dictionary = TrackDocument.create_blank()
	doc.id = "road_picker_review"; doc.name = "Road picker"; doc["automatic_scenery"] = false
	var first: Dictionary = RoadPieces.create("taper",Vector2(-38,-12),18.0,14.0)
	var last: Dictionary = RoadPieces.create("straight",Vector2(5,20),12.0,10.0)
	doc.pieces = [first,last]
	app.document = doc
	await app._show_screen("create"); await settle()
	app.canvas.fit(); await frames(5)
	out = ProjectSettings.globalize_path("res://../docs/evidence/editor-road-picker/"+RenderingServer.get_current_rendering_method())
	DirAccess.make_dir_recursive_absolute(out)

func picker() -> Control:
	return app.root_ui.find_child("RoadPicker",true,false) as Control

func mouse_button(point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point; event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT; event.pressed = pressed
	root.push_input(event,true)

func mouse_tap(point: Vector2) -> void:
	mouse_button(point,true); mouse_button(point,false)

func double_click(point: Vector2) -> void:
	mouse_tap(point); mouse_tap(point)

func in_world(point: Vector2) -> Vector2:
	return app.canvas.get_global_transform()*app.canvas.to_screen(point)

func verify_ring(menu: Control) -> void:
	var card_rects: Array[Rect2] = []
	for kind: String in RoadPieces.KINDS:
		var button: Button = menu.get_node_or_null("RoadPicker_"+kind)
		check(button != null and button.is_visible_in_tree() and not button.text.is_empty(),"ring has labelled choice "+kind)
		if button == null: continue
		var rect: Rect2 = button.get_global_rect()
		check(root.get_visible_rect().encloses(rect) and rect.size.x >= 48 and rect.size.y >= 48,"choice fits landscape and retains touch target: "+kind)
		for other: Rect2 in card_rects: check(not rect.intersects(other),"ring choices do not overlap")
		card_rects.append(rect)

func workflow_reviews() -> void:
	for dimensions: Vector2i in [Vector2i(1280,720),Vector2i(960,432)]:
		root.size = dimensions; root.content_scale_size = dimensions
		await fixture()
		bounds()
		var initial: Dictionary = app.document.duplicate(true)
		var first: Dictionary = app.document.pieces[0]
		var end: Dictionary = RoadPieces.end_pose(first)
		var at: Vector2 = in_world(end.position)
		var start: Vector2 = in_world(Vector2(first.position[0],first.position[1]))
		mouse_tap(at)
		check(picker() == null,"single click preserves existing selection")
		mouse_button(at,true)
		check(picker() == null,"second press does not open before release")
		mouse_button(at,false); await frames(5)
		var menu: Control = picker()
		check(menu != null,"double-click opens ring at an earlier piece's open end")
		if menu == null: continue
		verify_ring(menu)
		check(app.document == initial and app.history.is_empty() and app.canvas.ghost.is_empty(),"opening the ring authors nothing")
		await shot("01-open-end-"+str(dimensions.x)+"x"+str(dimensions.y))
		await key(KEY_ESCAPE)
		check(picker() == null and app.document == initial,"Escape closes without editing")
		double_click(at); await frames(3)
		mouse_button(Vector2(2,2),false); await frames(3)
		check(picker() != null,"an unmatched release cannot dismiss the picker")
		mouse_tap(Vector2(2,2)); await frames(3)
		check(picker() == null and app.document == initial,"outside click dismisses without editing behind the menu")
		mouse_tap(start); mouse_tap(at); await frames(3)
		check(picker() == null,"clicking two different endpoints does not open a picker")
		app.canvas.cancel_gesture(false)
		var by_touch: Vector2 = app.canvas.to_screen(end.position)
		tap(app.canvas,by_touch)
		touch(app.canvas,by_touch,true)
		var second_finger := InputEventScreenTouch.new()
		second_finger.index = 5; second_finger.position = by_touch+Vector2(75,0); second_finger.pressed = true
		app.canvas._gui_input(second_finger)
		second_finger.pressed = false; app.canvas._gui_input(second_finger)
		touch(app.canvas,by_touch,false); await frames(3)
		check(picker() == null and app.document == initial,"a second finger cancels tap recognition before pinch navigation")
		# The first pair is sent through the canvas's native finger path.
		tap(app.canvas,by_touch)
		tap(app.canvas,by_touch); await frames(4)
		check(picker() != null,"two native finger taps open the same ring")
		if picker() == null: continue
		await click_named("RoadPicker_curve"); await frames(4)
		var ghost: Dictionary = app.canvas.ghost
		check(picker() == null and ghost.get("kind","") == "curve","choosing a card closes the ring and starts a preview")
		if ghost.is_empty(): continue
		check(Vector2(ghost.position[0],ghost.position[1]).is_equal_approx(end.position) and is_equal_approx(float(ghost.heading),float(end.heading)),"preview starts at exact chosen position and outward tangent")
		check(float(ghost.width) == RoadPieces.endpoint_width(first,1),"taper continuation uses the chosen end's narrower width")
		check(app.document == initial and app.history.is_empty(),"preview still requires confirmation")
		await shot("02-continuation-preview-"+str(dimensions.x)+"x"+str(dimensions.y))
		double_click(at); await frames(3)
		check(picker() == null and app.document == initial and not app.canvas.ghost.is_empty(),"double-clicking with a pending preview does not open a second picker")
		await click(app.canvas.get_global_transform()*app.canvas.piece_accept_rect(app.canvas.ghost).get_center()); await settle()
		check(app.document.pieces.size() == initial.pieces.size()+1 and app.history.size() == 1,"confirmation appends exactly one road and one undo entry")
		double_click(at); await frames(3)
		check(picker() == null,"connected ends cannot open a branching picker")
		app._undo(); await settle()
		check(app.document == initial,"undo restores both original pieces exactly")
		double_click(start); await frames(3)
		check(picker() != null,"the first endpoint can also continue outwards")
		if picker() == null: continue
		await click_named("RoadPicker_straight"); await frames(3)
		ghost = app.canvas.ghost
		check(not ghost.is_empty() and is_equal_approx(float(ghost.heading),198.0) and float(ghost.width) == 14.0,"start-end extension reverses direction and uses the wide end")
		await key(KEY_ESCAPE)
		check(app.canvas.ghost.is_empty() and app.document == initial,"cancelling a continuation leaves the authored track exact")

func command_reviews() -> void:
	pass

func object_flow() -> void:
	pass
