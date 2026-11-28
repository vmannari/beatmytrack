extends "res://tests/test_editor_workflows_2026_11_17.gd"
## Real editor input, previews, and commits with disposable offline storage.

func fixture() -> void:
	var doc: Dictionary = TrackDocument.create_blank()
	doc.id = "road_picker_review"; doc.name = "Road picker"; doc["automatic_scenery"] = false
	var first: Dictionary = RoadPieces.create("taper",Vector2(-38,-12),18.0,14.0)
	var last: Dictionary = RoadPieces.create("straight",Vector2(5,20),12.0,10.0)
	doc.pieces = [first,last]
	await show_road_fixture(doc)

func show_road_fixture(doc: Dictionary) -> void:
	if is_instance_valid(app.canvas): await settle()
	app.canvas = null; app.editor_pending_tools.clear(); app.editor_view.clear()
	app.history.clear(); app.redo_history.clear(); app.editor_saved_snapshot.clear()
	app.document = doc
	await app._show_screen("create"); await settle()
	app.canvas.fit(); await frames(5)
	out = ProjectSettings.globalize_path("res://../docs/evidence/editor-road-picker/"+RenderingServer.get_current_rendering_method())
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--review-out="): out = argument.trim_prefix("--review-out=")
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
		mouse_button(at,true)
		check(picker() == null,"the unselected plus waits for release")
		mouse_button(at+Vector2(9,0),false); await frames(5)
		check(picker() != null,"one tap with slight drift opens an unselected plus")
		if picker() != null: await key(KEY_ESCAPE)
		if dimensions.x == 1280:
			var marker: Vector2 = app.canvas.to_screen(end.position)
			touch(app.canvas,marker,true)
			drag(app.canvas,marker+Vector2(36,0))
			touch(app.canvas,marker+Vector2(36,0),false)
			await settle()
			check(picker() == null and app.document.pieces[0] != first,"dragging away from the unselected marker still reshapes its road")
			app._undo(); await settle()
			check(app.document == initial,"Undo restores the endpoint after the drag")
		mouse_tap(start.lerp(at,0.5)); await frames(3)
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
		at = in_world(end.position)
		start = in_world(Vector2(first.position[0],first.position[1]))
		mouse_tap(start.lerp(at,0.5)); await frames(3)
		mouse_tap(start); await frames(3)
		check(app.canvas.selected_piece == 0 and app.canvas.selected_extension_end() == 0,"a partially connected section continues from its sole open end")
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
		# Select the road body and continue it through the visible footer action.
		mouse_tap(start.lerp(at,0.5)); await frames(3)
		var extend: Button = app.root_ui.find_child("ExtendFocusedRoad",true,false)
		check(extend != null and app.canvas.selected_extension_end() == 1,"selecting an isolated road offers its forward end in the dock")
		if extend == null: continue
		check(extend.size.y >= 48 and root.get_visible_rect().encloses(extend.get_global_rect()),"Add more stays reachable at this landscape size")
		await click_named("ExtendFocusedRoad"); await frames(3)
		check(picker() != null,"one click on Add more opens the existing picker")
		if picker() == null: continue
		await click_named("RoadPicker_straight"); await frames(3)
		ghost = app.canvas.ghost
		check(not ghost.is_empty() and Vector2(ghost.position[0],ghost.position[1]).is_equal_approx(end.position),"the default continuation uses the forward end")
		await key(KEY_ESCAPE)
		mouse_tap(start.lerp(at,0.5)); await frames(3)
		mouse_tap(at); mouse_tap(start); await frames(3)
		check(picker() == null and app.canvas.selected_extension_end() == 0,"tapping the opposite end changes the target without opening a menu")
		await click_named("ExtendFocusedRoad"); await frames(3)
		check(picker() != null,"the alternate end is reachable with the same footer action")
		if picker() == null: continue
		await click_named("RoadPicker_straight"); await frames(3)
		ghost = app.canvas.ghost
		check(not ghost.is_empty() and Vector2(ghost.position[0],ghost.position[1]).is_equal_approx(Vector2(first.position[0],first.position[1])) and float(ghost.width) == 14.0,"the chosen start endpoint supplies its exact pose and width")
		check(app.document == initial and app.history.is_empty(),"choosing either end through the dock leaves the draft and Undo untouched")
		await key(KEY_ESCAPE)
		for endpoint: int in range(2):
			mouse_tap(start.lerp(at,0.5)); await frames(4)
			var plus: Rect2 = app.canvas._extension_buttons.get(Vector2i(0,endpoint),Rect2())
			check(plus.size == Vector2(48,48) and Rect2(app.canvas.fit_area.call()).encloses(plus),"selected end "+str(endpoint)+" has a full visible target")
			if not plus.has_area(): continue
			check(not plus.intersects(app.canvas.piece_accept_rect(first)),"extension target clears the check mark")
			for handle: Vector2 in app.canvas.geometry_controls(first).values():
				check(not plus.grow(24).has_point(handle),"extension target clears adjustment handles")
			if endpoint == 0:
				await shot("03-selected-ends-"+str(dimensions.x)+"x"+str(dimensions.y))
				touch(app.canvas,plus.get_center(),true)
				drag(app.canvas,plus.get_center()+Vector2(9,0))
				touch(app.canvas,plus.get_center()+Vector2(9,0),false)
			else:
				var press: Vector2 = app.canvas.get_global_transform()*plus.get_center()
				mouse_button(press,true)
				mouse_button(press+Vector2(9,0),false)
			await frames(3)
			check(picker() != null,"one tap on the selected plus opens its picker")
			if picker() == null: continue
			await click_named("RoadPicker_curve"); await frames(3)
			ghost = app.canvas.ghost
			var pose: Dictionary = RoadPieces._pose(first,endpoint)
			check(not ghost.is_empty() and Vector2(ghost.position[0],ghost.position[1]).is_equal_approx(pose.position) and float(ghost.width) == RoadPieces.endpoint_width(first,endpoint),"selected plus continues from the exact tapped end")
			check(app.document == initial and app.history.is_empty(),"direct continuation previews without editing the draft")
			await key(KEY_ESCAPE)

func command_reviews() -> void:
	root.size = Vector2i(1280,720)
	root.content_scale_size = root.size
	var doc: Dictionary = TrackDocument.create_blank()
	doc.id = "road_tangent_review"
	doc["automatic_scenery"] = false
	var straight: Dictionary = RoadPieces.create("straight",Vector2(-32,-12),0,10)
	var bend: Dictionary = RoadPieces.create("curve",RoadPieces.end_pose(straight).position,0,10)
	doc.pieces = [straight,bend]
	app.document = doc
	app.editor_view.clear()
	await app._show_screen("create")
	await settle()
	app.canvas.fit()
	var points: PackedVector2Array = RoadPieces.samples(bend)
	mouse_tap(in_world(points[points.size()/2]))
	await frames(4)
	var plus: Rect2 = app.canvas._extension_buttons.get(Vector2i(1,1),Rect2())
	check(plus.has_area(),"the 90-degree bend offers its exit button")
	var selected_flip: Rect2 = app.canvas.piece_flip_rect(bend)
	check(selected_flip.has_area() and not selected_flip.intersects(plus),"the selected bend has separate Flip and Add more targets")
	if plus.has_area():
		var end: Dictionary = RoadPieces.end_pose(bend)
		var delta: Vector2 = plus.get_center()-app.canvas.to_screen(end.position)
		check(absf(delta.x) < 0.1 and delta.y < -48,"the plus sits directly ahead of the upward-facing exit")
		await shot("04-bend-tangent")
	if selected_flip.has_area():
		var before: Dictionary = app.document.duplicate(true)
		tap(app.canvas,selected_flip.get_center())
		await settle()
		var mirrored: Dictionary = app.document.pieces[1]
		check(mirrored.flip and app.document.pieces[0] == straight and app.history.size() == 1,"touch Flip mirrors only the selected road in one undoable edit")
		check(RoadPieces._pose(mirrored,0) == RoadPieces._pose(bend,0),"Flip preserves the attached position and heading")
		app._undo()
		await settle()
		check(app.document == before,"undo restores the original bend exactly")
		app._redo()
		await settle()
		check(app.document.pieces[1] == mirrored,"redo restores the mirrored bend")
	for dimensions: Vector2i in [Vector2i(1280,720),Vector2i(960,432)]:
		root.size = dimensions
		root.content_scale_size = dimensions
		await fixture()
		var initial: Dictionary = app.document.duplicate(true)
		app.canvas.choose_piece("curve")
		await frames()
		var flip: Rect2 = app.canvas.piece_flip_rect(app.canvas.ghost)
		var remove: Button = app.canvas.get_node("CanvasDelete")
		var accept: Rect2 = app.canvas.piece_accept_rect(app.canvas.ghost)
		check(remove.is_visible_in_tree() and flip.size == Vector2(48,48),"preview offers Delete and a floating Flip target")
		check(is_equal_approx(accept.end.x+app.canvas.ROAD_ACTION_GAP,remove.position.x) and is_equal_approx(accept.position.y,remove.position.y),"Accept and Delete sit side by side")
		check(Rect2(app.canvas.fit_area.call()).encloses(flip) and not flip.intersects(accept),"Flip sits inside the working area clear of Accept")
		check(app.editor_context.get_node_or_null("RoadFlip") == null,"Flip is available on the canvas")
		check(flip.get_center().distance_to(app.canvas.to_screen(RoadPieces.end_pose(app.canvas.ghost).position)) <= app.canvas.ROAD_FLIP_MAX_DISTANCE+0.1,"Flip stays beside the open endpoint")
		var initial_flip: bool = app.canvas.ghost.flip
		var flip_point: Vector2 = app.canvas.get_global_transform()*flip.get_center()
		mouse_button(flip_point,true)
		mouse_button(flip_point+Vector2(28,0),false)
		check(app.canvas.ghost.flip == initial_flip,"releasing away from the Flip target cancels the press")
		mouse_tap(flip_point)
		await frames()
		check(app.canvas.ghost.flip != initial_flip and app.history.is_empty(),"mouse Flip mirrors the preview in place")
		await shot("05-grouped-road-actions-"+str(dimensions.x))
		await click_named("CanvasDelete")
		check(app.canvas.ghost.is_empty() and app.document == initial and app.history.is_empty(),"Delete discards only the preview")
		var first: Dictionary = app.document.pieces[0]
		var samples: PackedVector2Array = RoadPieces.samples(first)
		mouse_tap(in_world(samples[samples.size()/2]))
		await frames()
		check(app.canvas.selected_piece == 0 and remove.is_visible_in_tree(),"selected road offers Delete")
		await click_named("CanvasDelete")
		await settle()
		check(app.document.pieces == [initial.pieces[1]] and app.history.size() == 1,"Delete removes only the selected road")
		app._undo()
		await settle()
		check(app.document == initial,"Undo restores the deleted road exactly")
	await curve_corner_review()
	await viewport_and_history_review()
	await overlap_orientation_review()

func overlap_orientation_review() -> void:
	root.size = Vector2i(1280,720)
	root.content_scale_size = root.size
	var doc: Dictionary = TrackDocument.create_blank()
	doc.id = "road_orientation_review"
	doc["automatic_scenery"] = false
	var blocker: Dictionary = RoadPieces.create("straight",Vector2(10,18),0.0,6.0)
	var approach: Dictionary = RoadPieces.create("straight",Vector2(-28,0))
	doc.pieces = [blocker,approach]
	await show_road_fixture(doc)
	var initial: Dictionary = app.document.duplicate(true)
	var curve_button: Button
	for button: Node in app.editor_context.get_children():
		if button is Button and button.text == GameText.message("Curve"): curve_button = button; break
	check(curve_button != null,"road toolbar offers the Curve tool")
	if curve_button != null:
		await click(curve_button.get_global_rect().get_center())
		check(app.canvas.ghost.get("flip",false),"the toolbar previews the road on the clear side")
		await key(KEY_ESCAPE)
	mouse_tap(in_world(Vector2(-14,0))); await frames(4)
	check(app.canvas.selected_piece == 1 and app.canvas.selected_extension_end() == 1,"the approach selects its forward end")
	await click_named("ExtendFocusedRoad"); await frames(4)
	check(picker() != null,"the open approach still offers the road picker")
	if picker() == null: return
	await click_named("RoadPicker_curve"); await frames(4)
	var preview: Dictionary = app.canvas.ghost.duplicate(true)
	check(preview.get("flip",false) and RoadPieces._pose(preview,0) == {"position":Vector2.ZERO,"heading":0.0},"picker chooses the clear side and keeps the attachment")
	if preview.is_empty(): return
	check(app.document == initial and app.history.is_empty(),"orientation selection leaves the draft and undo history alone")
	await shot("11-clear-orientation")
	await click(app.canvas.get_global_transform()*app.canvas.piece_flip_rect(preview).get_center())
	check(not app.canvas.ghost.get("flip",true),"manual Flip can intentionally choose the overlapping side")
	await shot("12-manual-overlap")
	await click(app.canvas.get_global_transform()*app.canvas.piece_accept_rect(app.canvas.ghost).get_center())
	await settle()
	check(app.document.pieces.size() == 3 and not app.document.pieces[-1].flip and app.history.size() == 1,"confirmation keeps the chosen orientation in one undoable placement")
	app._undo(); await settle()
	check(app.document == initial,"Undo restores the previous roads exactly")

func viewport_and_history_review() -> void:
	root.size = Vector2i(960,432)
	root.content_scale_size = root.size
	await fixture()
	var canvas: EditorCanvas = app.canvas
	var continuation: Dictionary = canvas.road_continuation(Vector2i(1,1))
	var opposite: Dictionary = canvas.road_continuation(Vector2i(1,0))
	canvas.pan.x += 620
	canvas.refresh()
	await frames()
	var zoom: float = canvas.zoom
	canvas.choose_piece("curve")
	await frames(5)
	var bend: Dictionary = canvas.ghost.duplicate(true)
	var working: Rect2 = canvas.fit_area.call()
	check(working.encloses(canvas.piece_accept_rect(bend)) and canvas.zoom == zoom,"panned placement reveals the preview action without changing zoom")
	check(Vector2(bend.position[0],bend.position[1]).is_equal_approx(continuation.position),"revealing a preview preserves its intended attachment")
	await shot("08-preview-revealed")
	canvas.fit()
	canvas.choose_piece("curve",opposite)
	await frames(5)
	bend = canvas.ghost.duplicate(true)
	var bar: Control = app.root_ui.find_child("EditorTopBar",true,false)
	var anchor: Vector2 = canvas.to_screen(canvas._geometry_anchor(bend,"width"))
	canvas.pan.y += bar.get_global_rect().end.y-9.0-anchor.y
	canvas.refresh()
	await frames(5)
	anchor = canvas.to_screen(canvas._geometry_anchor(bend,"width"))
	var width: Vector2 = canvas.geometry_controls(bend).width
	check(bar.get_global_rect().has_point(anchor) and working.grow(-23.9).has_point(width),"width grip shifts clear when its road edge sits behind the header")
	await shot("09-width-clear-of-header")
	var widened: Dictionary = bend.duplicate(true)
	widened.width += 6.0
	var width_motion: Vector2 = canvas.to_screen(canvas._geometry_anchor(widened,"width"))-anchor
	touch(canvas,width,true)
	drag(canvas,width+width_motion)
	touch(canvas,width+width_motion,false)
	check(is_equal_approx(float(canvas.ghost.width),float(widened.width)),"the displaced handle still changes width by the intended amount")
	bend = canvas.ghost.duplicate(true)
	canvas.confirm_piece()
	await settle()
	canvas.fit()
	await frames(5)
	var index: int = app.document.pieces.size()-1
	var points: PackedVector2Array = RoadPieces.samples(bend)
	mouse_tap(in_world(points[points.size()/2])); await frames(4)
	check(canvas.selected_piece == index,"placed curve is selected before fine-tuning")
	var angle: Vector2 = canvas.geometry_controls(bend).angle
	touch(canvas,angle,true)
	drag(canvas,angle+Vector2(12,-23))
	touch(canvas,angle+Vector2(12,-23),false)
	await settle()
	var changed: Dictionary = app.document.pieces[index].duplicate(true)
	check(changed != bend,"the curve changes before Undo")
	app._undo(); await settle()
	check(app.document.pieces[index] == bend and canvas.selected_piece == index,"Undo restores the curve and keeps it selected")
	app._redo(); await settle()
	check(app.document.pieces[index] == changed and canvas.selected_piece == index,"Redo restores the adjusted curve and keeps it selected")
	await shot("10-selection-after-redo")
	canvas.selected_piece = 0
	app._build_editor_tools()
	await frames(4)
	await click_named("CanvasDelete"); await settle()
	check(app.document.pieces.size() == index and app.document.pieces[index-1] == changed,"deleting the earlier road shifts the curve without changing it")
	canvas.selected_piece = index-1
	app._build_editor_tools()
	app._undo(); await settle()
	check(canvas.selected_piece == index and app.document.pieces[index] == changed,"Undo follows the selected road past the restored earlier piece")
	app._redo(); await settle()
	check(canvas.selected_piece == index-1 and app.document.pieces[index-1] == changed,"Redo follows the same road when the earlier piece is removed again")

func curve_corner_review() -> void:
	root.size = Vector2i(1280,720)
	root.content_scale_size = root.size
	var doc: Dictionary = TrackDocument.create_blank()
	doc.id = "curve_corner_review"; doc.name = "Curve controls"; doc["automatic_scenery"] = false
	doc.pieces = [RoadPieces.create("straight",Vector2(10,7),0.0,14.0)]
	await show_road_fixture(doc)
	app.canvas.choose_piece("curve",app.canvas.road_continuation(Vector2i(0,0)))
	app.canvas.zoom = 1.45
	app.canvas.pan = Vector2(150,-35)
	app.canvas.refresh()
	await frames(5)
	for flipped: bool in [false,true]:
		var piece: Dictionary = app.canvas.ghost
		check(piece.flip == flipped,"both curve directions are checked")
		var end: Dictionary = RoadPieces.end_pose(piece)
		var tangent: Vector2 = Vector2.from_angle(deg_to_rad(float(end.heading)))
		var normal := Vector2(-tangent.y,tangent.x)
		var corner: Vector2 = app.canvas.to_screen(Vector2(end.position)+normal*float(piece.width)*(-0.5 if flipped else 0.5))
		check(Vector2(app.canvas.geometry_controls(piece).angle).distance_to(corner) < 0.01,"angle grip sits on the inside corner of the open end")
		await shot("06-curve-corner-"+("mirrored" if flipped else "original"))
		if not flipped:
			var flip: Rect2 = app.canvas.piece_flip_rect(piece)
			tap(app.canvas,flip.get_center())
			app.canvas.pan += Vector2(0,175)
			app.canvas.refresh()
			await frames()
	var canvas: EditorCanvas = app.canvas
	var handle: Vector2 = canvas.geometry_controls(canvas.ghost).angle
	var angle: float = float(canvas.ghost.get("angle",90.0))
	touch(canvas,handle,true)
	await create_timer(0.18).timeout
	check(is_zero_approx(canvas._road_control_opacity) and not canvas.get_node("CanvasDelete").visible,"a held angle grip fades out the other controls")
	drag(canvas,handle+Vector2(-32,10))
	check(canvas.geometry_drag == "angle" and float(canvas.ghost.get("angle",90.0)) != angle,"the held angle grip still adjusts the curve")
	await shot("07-curve-angle-held")
	touch(canvas,handle+Vector2(-32,10),false)
	await create_timer(0.18).timeout
	check(is_equal_approx(canvas._road_control_opacity,1.0) and canvas.get_node("CanvasDelete").visible,"release restores the floating controls")
	var endpoint: Vector2 = canvas.to_screen(RoadPieces.end_pose(canvas.ghost).position)
	touch(canvas,endpoint,true)
	await create_timer(0.18).timeout
	check(canvas.endpoint_drag == 1 and is_zero_approx(canvas._road_control_opacity),"holding an endpoint also fades the other controls")
	canvas.cancel_gesture(false)
	await create_timer(0.18).timeout
	check(is_equal_approx(canvas._road_control_opacity,1.0),"cancel restores the floating controls")
	await key(KEY_ESCAPE)

func object_flow() -> void:
	pass
