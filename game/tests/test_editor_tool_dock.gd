extends "res://tests/test_editor_cohesion_2026_11_16.gd"
## Native production-UI regression for picker input isolation and compact layout.

func run() -> void:
	create_timer(210).timeout.connect(func() -> void: quit(2))
	out = ProjectSettings.globalize_path("res://../.tmp/editor-tool-dock/"+str(OS.get_process_id()))
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--review-out="): out = argument.trim_prefix("--review-out=")
	DirAccess.make_dir_recursive_absolute(out)
	OS.set_environment("BMT_API_URL","")
	OS.set_environment("BMT_DEV_AUTH_KEY","")
	root.gui_embed_subwindows = true
	app = load("res://core/app.tscn").instantiate()
	var storage: String = out.path_join("storage")
	app.library = TrackLibrary.new(storage.path_join("tracks"))
	app.records = LocalRecords.new(storage.path_join("records.json"))
	app.cloud_root_override = storage.path_join("cloud")
	root.add_child(app)
	var deadline: int = Time.get_ticks_msec()+45000
	while not app.startup_complete and Time.get_ticks_msec()<deadline: await process_frame
	check(app.startup_complete,"offline editor fixture starts")
	if not app.startup_complete:
		quit(1)
		return
	for dimensions: Vector2i in [Vector2i(1280,720),Vector2i(960,432)]:
		root.size = dimensions
		root.content_scale_size = dimensions
		await fixture()
		var suffix := "%dx%d" % [dimensions.x,dimensions.y]
		shelf_presentation("Road")
		await shot("road-"+suffix)
		await click_named("EditorSurface")
		await frames()
		bounds()
		shelf_presentation("Surfaces")
		await shot("surfaces-"+suffix)
		await object_workflow(suffix)
		await placement_resume_workflow(suffix)
		await bridge_workflow(suffix)
	await localized_library()
	await live_group_rotation()
	await live_bump_width()
	await selected_container_colour()
	await object_covered_by_delete()
	await fence_placement_icons()
	await fixed_object_snap()
	await box_selection()
	await settle()
	app.queue_free()
	await frames(5)
	if is_instance_valid(GameSoundtrack.instance()): GameSoundtrack.instance().queue_free()
	await frames(5)
	print("EDITOR_TOOL_DOCK ",fixture_checks," checks / ",fixture_failures," failures")
	quit(0 if fixture_failures == 0 else 1)

func named(node_name: String) -> Control:
	return app.root_ui.find_child(node_name,true,false) as Control

func straight_highlight(button: Button) -> void:
	for state: StringName in [&"pressed",&"hover_pressed"]:
		var style: StyleBoxFlat = button.get_theme_stylebox(state)
		check(style.border_color == EditorStyle.ACCENT and style.border_width_bottom == 2,"selected " + str(button.name) + " has a cyan bottom edge")
		check(style.corner_radius_bottom_left == 0 and style.corner_radius_bottom_right == 0,"selected " + str(button.name) + " has a straight full-width highlight")

func shelf_presentation(category: String) -> void:
	var dock: Control = named("EditorToolDock")
	var title: Label = named("EditorShelfTitle")
	var divider: Control = named("EditorShelfDivider")
	check(title.is_visible_in_tree() and title.text == GameText.message(category),"shelf names the active category")
	check(title.size.y == EditorStyle.SHELF_HEADER_HEIGHT and divider.is_visible_in_tree(),"category uses the shared shelf header")
	check(dock.size.y == 129.0,"category uses the same shelf height as Objects")
	straight_highlight(app.editor_mode_buttons["road" if category == "Road" else "paint"])
	for card: EditorButton in app.editor_context.get_children():
		check(card.size == EditorStyle.SHELF_CARD_SIZE and card.caption.is_empty() and not card.accessibility_name.is_empty(),"category tool uses the same accessible visual card as Objects")
		if card.button_pressed: straight_highlight(card)

func targets_fit(parent: Control, targets: Array) -> void:
	for target: Control in targets:
		check(target != null and target.is_visible_in_tree() and parent.get_global_rect().encloses(target.get_global_rect()),"target fits "+str(target.name if target != null else "<missing>"))
		if target != null: check(target.size.x >= 48 and target.size.y >= 48,"full touch target "+str(target.name))

func picker_bounds(picker: Control) -> void:
	await frames()
	bounds()
	var rail: Control = named("EditorRailPanel")
	var header: Control = named("EditorTopBar")
	var dock: Control = named("EditorToolDock")
	check(rail.get_global_rect().position.y >= header.get_global_rect().end.y and rail.get_global_rect().end.y <= dock.get_global_rect().position.y,"picker leaves room for the category rail")
	var middle: float = (header.get_global_rect().end.y + dock.get_global_rect().position.y) * 0.5
	check(absf(rail.get_global_rect().get_center().y - middle) <= 1.0,"rail centers between the header and open picker")
	check(dock.get_global_rect().encloses(picker.get_global_rect()),"picker belongs to the dock")

func filter_objects(category: String) -> void:
	var browser: ObjectBrowser = app.object_browser
	var selector: OptionButton = browser.categories
	if selector.is_visible_in_tree():
		await click_named("ObjectCategory")
		var popup: PopupMenu = selector.get_popup()
		check(popup.visible,"compact category menu opens")
		var panel: StyleBox = popup.get_theme_stylebox("panel")
		var row_height: float = (popup.size.y - panel.get_minimum_size().y) / selector.item_count
		for index: int in range(selector.item_count):
			if selector.get_item_metadata(index) != category: continue
			await click(Vector2(popup.position) + Vector2(popup.size.x * 0.5,panel.get_margin(SIDE_TOP) + (index + 0.5) * row_height))
			break
	else:
		var tab: Control = named("Category_"+category)
		check(tab != null and tab.is_visible_in_tree(),"visible tab for "+category)
		if tab != null:
			var rect: Rect2 = tab.get_global_rect()
			await click(Vector2(rect.get_center().x,rect.position.y-2))
	check(browser.category == category,"object category selected: "+category)

func library_presentation(browser: ObjectBrowser) -> void:
	var title: Label = named("ObjectLibraryTitle")
	var filters: Control = named("ObjectBrowserFilters")
	var navigator: Control = named("ObjectBrowserNavigation")
	var selection: Label = named("ObjectCurrentAsset")
	var dock: Control = named("EditorToolDock")
	var center: float = dock.get_global_rect().get_center().x
	check(title.is_visible_in_tree() and title.get_global_rect().end.x < filters.get_global_rect().position.x,"Objects title stays at the left of the centered filters")
	check(title.size.y == EditorStyle.SHELF_HEADER_HEIGHT and navigator.size.y == EditorStyle.SHELF_HEADER_HEIGHT,"the shorter header leaves space for the carousel previews: " + str(navigator.size.y))
	check(dock.size.y == 129.0,"Objects uses the same shelf height as Road and Surfaces")
	check(absf(filters.get_global_rect().get_center().x - center) <= 1.0 and absf(browser.carousel.get_global_rect().get_center().x - center) <= 1.0,"filters and carousel share the shelf center")
	check((dock.get_theme_stylebox("panel") as StyleBoxFlat).bg_color == EditorStyle.DOCK_BASE,"the shelf uses the editor's dark palette")
	var visible_selection: String = ""
	for tile: Button in browser.tiles.get_children():
		check(tile.size == EditorStyle.SHELF_CARD_SIZE and tile.find_children("*","Label",true,false).is_empty() and not tile.accessibility_name.is_empty(),"narrow thumbnail has an accessible name without a caption")
		if tile.button_pressed:
			visible_selection = tile.accessibility_name
			straight_highlight(tile)
	straight_highlight(app.editor_mode_buttons["objects"])
	if not browser.categories.is_visible_in_tree():
		straight_highlight(named("Category_"+browser.category) as Button)
	check(selection.is_visible_in_tree() == (not visible_selection.is_empty()) and selection.text == visible_selection,"the current object is named in the header")

func library_filter_positions(suffix: String) -> void:
	var browser: ObjectBrowser = app.object_browser
	var selector: OptionButton = browser.categories
	var tabs: Control = named("ObjectCategoryTabs")
	check(tabs.get_node_or_null("Category_Recent") == null,"the category tabs omit Recent")
	for index: int in range(selector.item_count):
		check(selector.get_item_metadata(index) != "Recent","the compact category list omits Recent")
	await filter_objects("All")
	var controls: Array = [selector] if selector.is_visible_in_tree() else tabs.get_children()
	var positions: Array[Rect2] = []
	for control: Control in controls: positions.append(control.get_global_rect())
	var selection: Label = named("ObjectCurrentAsset")
	check(selection.is_visible_in_tree(),"All shows the current object name")
	await shot("filters-all-" + suffix)
	for category: String in ["Buildings","Props","Nature","All"]:
		await filter_objects(category)
		for index: int in range(controls.size()):
			check(controls[index].is_visible_in_tree() and controls[index].get_global_rect() == positions[index],
				"category control stays in place after switching to " + category)
		if category == "Buildings":
			check(not selection.is_visible_in_tree(),"an unrelated category hides the object name")
			await shot("filters-buildings-" + suffix)
	browser.show_category("Recent")
	check(browser.category == "All","a retired category falls back to All")

func carousel_cards(browser: ObjectBrowser) -> Array[Control]:
	var visible: Array[Control] = []
	for tile: Control in browser.tiles.get_children():
		if browser.carousel.get_global_rect().encloses(tile.get_global_rect()): visible.append(tile)
	return visible

func swipe_library(origin: Vector2, movement: Vector2, touch_input: bool) -> void:
	if touch_input:
		var press := InputEventScreenTouch.new()
		press.position = origin; press.pressed = true
		root.push_input(press,true)
		await process_frame
		var drag_event := InputEventScreenDrag.new()
		drag_event.position = origin + movement
		drag_event.relative = movement
		root.push_input(drag_event,true)
		await process_frame
		var release := InputEventScreenTouch.new()
		release.position = origin + movement
		root.push_input(release,true)
	else:
		var press := InputEventMouseButton.new()
		press.position = origin; press.button_index = MOUSE_BUTTON_LEFT; press.pressed = true
		root.push_input(press,true)
		await process_frame
		var drag_event := InputEventMouseMotion.new()
		drag_event.position = origin + movement
		drag_event.button_mask = MOUSE_BUTTON_MASK_LEFT
		drag_event.relative = movement
		root.push_input(drag_event,true)
		await process_frame
		var release := InputEventMouseButton.new()
		release.position = origin + movement
		release.button_index = MOUSE_BUTTON_LEFT
		root.push_input(release,true)
	await create_timer(0.24).timeout

func check_shelf(bounds_before: Rect2, state: String) -> void:
	var current_bounds: Rect2 = named("EditorToolDock").get_global_rect()
	check(current_bounds == bounds_before,"shelf keeps its size and position %s (%s, expected %s)" % [state,current_bounds,bounds_before])

func object_workflow(suffix: String) -> void:
	await click_named("EditorObjects")
	await filter_objects("All")
	await picker_bounds(app.object_browser)
	var browser: ObjectBrowser = app.object_browser
	var shelf_bounds: Rect2 = named("EditorToolDock").get_global_rect()
	targets_fit(browser.carousel,carousel_cards(browser))
	check(browser.previous.disabled and not browser.next.disabled,"carousel has a forward action at the starting edge")
	var first_card: Node = browser.tiles.get_child(0)
	await click_named("NextObjects")
	await create_timer(0.24).timeout
	check(browser.carousel.scroll_horizontal == browser.carousel.snap_stride and not browser.previous.disabled and first_card == browser.tiles.get_child(0),"next arrow scrolls the existing cards by one")
	await click_named("PreviousObjects")
	await create_timer(0.24).timeout
	var carousel_center: Vector2 = browser.carousel.get_global_rect().get_center()
	var untouched: Dictionary = app.document.duplicate(true)
	var stamp_before: String = browser.current
	await swipe_library(carousel_center,Vector2(-190,0),true)
	check(browser.carousel.scroll_horizontal > browser.carousel.snap_stride and browser.current == stamp_before and browser.visible,"touch drag scrolls without choosing an asset")
	await swipe_library(carousel_center,Vector2(190,0),false)
	check(browser.carousel.scroll_horizontal == 0 and app.document == untouched and browser.visible,"mouse drag returns to the start without authoring")
	await frames(24)
	library_presentation(browser)
	await shot("library-"+suffix)
	await library_filter_positions(suffix)
	await click_named("ObjectLibraryOptions")
	var library_options: PopupMenu = (named("ObjectLibraryOptions") as MenuButton).get_popup()
	var populate_index: int = library_options.get_item_index(ObjectBrowser.POPULATE_ACTION)
	check(library_options.visible and library_options.item_count == 1 and populate_index >= 0 and library_options.get_item_text(populate_index) == GameText.message("Populate"),"the library menu keeps Populate without snap options")
	library_options.hide()
	var before_population: Dictionary = app.document.duplicate(true)
	library_options.id_pressed.emit(ObjectBrowser.POPULATE_ACTION)
	check(is_instance_valid(app.object_population_panel),"Populate still opens the existing scenery preview")
	if is_instance_valid(app.object_population_panel): app._close_object_population(false)
	await settle()
	check(app.document == before_population,"dismissing scenery preview leaves the draft intact")
	await filter_objects("Props")
	browser.reveal_asset("crate")
	await frames()
	var browsed_position: int = browser.carousel.scroll_horizontal
	await click_named("Asset_crate")
	check(app.canvas.mode == "place" and not browser.visible,"asset card arms placement")
	check(get_overlay_label("ObjectDockHint") == GameText.message("Tap to place"),"placement intent is visible")
	check(named("ObjectSnap") == null and named("ObjectDockSnap") == null,"the placement dock has no snap selector")
	await frames(12)
	check_shelf(shelf_bounds,"after picking a card")
	var place_group: Control = named("EditorDockBody")
	check(absf(place_group.get_global_rect().get_center().x - shelf_bounds.get_center().x) <= 1.0,"placement controls are centered")
	check(named("ObjectSizeControl").get_parent() == named("ObjectOrientation").get_parent() and named("ObjectExactValue") == null,"idle placement groups Size and Rotate without numeric fields")
	for name: String in ["ObjectSizeControl","ObjectOrientation"]:
		var control: EditorButton = named(name) as EditorButton
		check(control.caption.is_empty() and control.text.is_empty() and not control.accessibility_name.is_empty(),"bottom adjustment controls use icons with accessible names")
	await shot("place-"+suffix)
	await click_named("ObjectSizeControl")
	check(named("ObjectAdjustmentSlider").is_visible_in_tree() and place_group.is_ancestor_of(named("ObjectAdjustmentSlider")),"placement edits use the shared slider in the dock")
	await click_named("ObjectOrientation")
	check(app.editor_object_property == "rotation" and named("RotationAngle") != null,"placement can switch to rotation directly")
	check(named("ObjectControlsBack") == null,"the placement dock has one close button")
	await shot("place-adjustment-"+suffix)
	await click_named("ObjectOrientation")
	check(app.canvas.mode == "place" and app.editor_object_property.is_empty(),"tapping the active tab closes the adjustment and keeps the placement brush ready")
	check_shelf(shelf_bounds,"throughout placement adjustments")
	app._editor_module.run_editor_hint("Temporary test feedback")
	await frames()
	var feedback: Control = named("EditorShelfFeedback")
	check(feedback.is_visible_in_tree() and feedback.get_global_rect().end.y < shelf_bounds.position.y,"feedback appears above the controls")
	check_shelf(shelf_bounds,"while displaying feedback")
	app._editor_module.run_clear_editor_hint()
	await frames()
	var before: Dictionary = app.document.duplicate(true)
	var history: int = app.history.size()
	await click_named("EditorBrowseObjects")
	check(browser.carousel.scroll_horizontal == browsed_position and browser.category == "Props","browsing resumes at the same card position")
	var empty: Vector2 = app.canvas.to_screen(Vector2(-12,6))
	await click(empty)
	tap(app.canvas,empty)
	check(app.document == before and app.history.size() == history and app.canvas.mode == "place","mouse and touch on the canvas cannot author while browsing")
	await filter_objects("Nature")
	await click_named("CloseObjectLibrary")
	await click_named("EditorBrowseObjects")
	check(browser.category == "Nature","closing and reopening keeps the last browsed category")
	await key(KEY_ESCAPE)
	check(not browser.visible and app.canvas.mode == "place","Escape closes browsing and restores placement")
	tap(app.canvas,app.canvas.to_screen(Vector2.ZERO))
	await frames()
	check(app.canvas.selected_object == 0 and app.document == before,"occupied tap selects without duplicating")
	targets_fit(named("EditorDockBody"),[named("EditorBrowseObjects")])
	var floating: Control = named("ObjectMapTools")
	var tools: Array = [named("ObjectSizeControl"),named("ObjectOrientation"),named("RemoveObject")]
	targets_fit(floating,tools)
	var buttons: Array[Node] = floating.find_children("*","Button",true,false).filter(func(button: Control) -> bool: return button.is_visible_in_tree())
	check(buttons == tools,"the floating toolbar contains only Size, Rotate and Delete in that order")
	for index: int in range(tools.size()):
		var tool: EditorButton = tools[index]
		check(tool.caption.is_empty() and tool.text.is_empty() and tool.glyph == ["object_resize","object_rotate","object_delete"][index],"object toolbar uses flat canvas glyphs without text")
		check(tool.accessibility_name == GameText.message(["Size","Rotate","Delete"][index]),"icon retains its accessible name")
	await object_map_anchor(floating)
	check_shelf(shelf_bounds,"after selecting a placed object")
	await shot("selected-"+suffix)
	await click_named("ObjectSizeControl")
	var slider: HSlider = named("ObjectAdjustmentSlider") as HSlider
	check(slider.is_visible_in_tree() and not named("ObjectSize").is_visible_in_tree(),"Size starts with a slider and keeps exact entry folded away")
	await drag_adjustment(slider,"scale",suffix)
	await settle()
	check(float(app.document.objects[0].scale) > 1.0,"dragging the Size slider resizes the selected object")
	await key(KEY_ESCAPE)
	app._undo()
	await settle()
	check(app.document == before,"one Undo restores the entire slider gesture")
	tap(app.canvas,app.canvas.to_screen(Vector2.ZERO))
	await frames()
	await click_named("ObjectSizeControl")
	var zoom: float = app.canvas.scale_factor()
	var ruler: Rect2 = EditorCanvas.ScaleGuide.ruler_rect(app._editor_fit_area(),EditorCanvas.ScaleGuide.interval_metres(zoom)*zoom)
	check(not floating.get_global_rect().intersects(app.canvas.get_global_transform() * ruler),"floating Size leaves the map ruler visible")
	await shot("selected-size-"+suffix)
	await click_named("ObjectOrientation")
	check(app.editor_object_property == "rotation" and (named("ObjectOrientation") as Button).button_pressed,"the other tab switches from Size directly to Rotate")
	await click_named("ObjectControlsBack")
	var dock_options: Control = named("ObjectSelectionOptions")
	check(named("EditorShelfTitle").is_ancestor_of(dock_options),"secondary actions are reached from the dock header")
	await click_named("ObjectSelectionOptions")
	var commands: Control = named("ObjectActions")
	check(commands != null and named("ObjectSizeControl") == null and named("RemoveObject") == null,"secondary actions replace the toolbar without duplicating its icons")
	var action_bounds: Rect2 = floating.get_global_rect()
	var dock_anchor_x: float = dock_options.get_global_rect().get_center().x
	check(action_bounds.position.x <= dock_anchor_x and action_bounds.end.x >= dock_anchor_x and action_bounds.end.y < shelf_bounds.position.y,"secondary actions open above their dock button")
	check(not floating.get_global_rect().has_point(app.canvas.to_screen(Vector2.ZERO)),"the actions leave the selected object visible")
	var actions: Array = [named("ObjectPlaceMode"),named("CopyObject"),named("MultiSelectObjects")]
	targets_fit(floating,actions)
	for action: EditorButton in actions:
		check(action.glyph.is_empty() and not action.caption.is_empty(),"each secondary action shows a single label")
	check(named("NextObject") == null,"cycling is hidden for an isolated object")
	await shot("object-options-"+suffix)
	await key(KEY_ESCAPE)
	check(named("ObjectActions") == null and app.canvas.selected_object == 0,"Escape dismisses only the options")
	await click_named("ObjectSelectionOptions")
	await click_named("CopyObject")
	await settle()
	check(named("ObjectActions") == null and app.document.objects.size() == before.objects.size()+1,"Copy closes the menu and adds one object")
	tap(app.canvas,app.canvas.to_screen(Vector2(2,2)))
	await frames()
	var first_pick: int = app.canvas.selected_object
	await click_named("ObjectSelectionOptions")
	check(named("NextObject") != null,"cycling appears when the pick has nearby alternatives")
	if named("NextObject") != null:
		await click_named("NextObject")
		check(app.canvas.selected_object != first_pick and app.canvas.selected_object in [0,before.objects.size()],"Next object cycles between the two nearby objects")
	app._undo()
	await settle()
	check(app.document == before,"Undo removes the copied object")
	tap(app.canvas,app.canvas.to_screen(Vector2.ZERO))
	await frames()
	await click_named("RemoveObject")
	await settle()
	check(named("ObjectActions") == null and app.document.objects.size() == before.objects.size()-1,"the Delete icon directly removes the selected object")
	app._undo()
	await settle()
	check(app.document == before,"Undo restores the deleted object")
	tap(app.canvas,app.canvas.to_screen(Vector2.ZERO))
	await frames()
	await click_named("ObjectOrientation")
	check_shelf(shelf_bounds,"while adjusting orientation")
	check(not named("RotationAngle").is_visible_in_tree() and named("Face_90") == null,"Rotate opens one slider with exact entry folded away")
	await shot("orientation-"+suffix)
	await drag_adjustment(named("ObjectAdjustmentSlider") as HSlider,"rotation",suffix,true)
	await click_named("ObjectOrientation")
	await click_named("ObjectExactValue")
	var precise: SpinBox = named("RotationAngle") as SpinBox
	check(precise.is_visible_in_tree() and precise.get_line_edit().has_focus(),"the value readout opens a focused precision field on demand")
	precise.get_line_edit().text = "13.37"
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	root.push_input(enter,true)
	await settle()
	check(is_equal_approx(float(app.document.objects[0].rotation),13.37),"the precision field still accepts a custom angle")
	await key(KEY_ESCAPE)
	await click_named("ObjectSelectionOptions")
	await click_named("ObjectPlaceMode")
	check(app.canvas.mode == "place" and is_equal_approx(app.canvas.stamp_rotation,13.37),"Add more keeps the selected object's settings")
	var close: EditorButton = named("ObjectSelectMode") as EditorButton
	check(close.glyph == "close" and close.caption.is_empty(),"object editing ends with an X")
	await click_named("ObjectSelectMode")
	var after: Dictionary = app.document.duplicate(true)
	tap(app.canvas,app.canvas.to_screen(Vector2(-12,6)))
	check(browser.visible and app.canvas.mode == "objects" and app.document == after,"X returns straight to the catalogue and stops stamping")
	check_shelf(shelf_bounds,"after returning to the catalogue")
	await shot("select-"+suffix)

func drag_adjustment(slider: HSlider, property: String, suffix: String, cancel: bool = false) -> void:
	check(slider != null and slider.is_visible_in_tree(),"selected adjustment exposes a visible slider")
	if slider == null or not slider.is_visible_in_tree(): return
	var rect: Rect2 = slider.get_global_rect()
	var dock: Control = named("ObjectMapTools")
	if not dock.visible: dock = named("EditorToolDock")
	var dock_before: Rect2 = dock.get_global_rect()
	var document_before: Dictionary = app.document.duplicate(true)
	var selected: int = app.canvas.selected_object
	var original: float = float(app.document.objects[selected].get(property,1.0))
	var history: int = app.history.size()
	check(named("ObjectControlStrip").size.y <= 64,"selected adjustment fits on one row")
	var at: Vector2 = Vector2(rect.position.x+rect.size.x*0.54,rect.get_center().y)
	var press := InputEventMouseButton.new()
	press.position = at
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	root.push_input(press,true)
	await frames()
	var initial: float = float(app.canvas.object_adjustment.get(selected,{}).get(property,original))
	var motion := InputEventMouseMotion.new()
	motion.position = at+Vector2(rect.size.x*0.2,0)
	motion.relative = motion.position-at
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	var began: int = Time.get_ticks_usec()
	root.push_input(motion,true)
	var batches: RefCounted = app.editor_world.visual.editor_objects._editor_authored_batches
	var shown_at: int = 0
	var deadline: int = Time.get_ticks_msec()+1000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var live: float = float(app.canvas.object_adjustment.get(selected,{}).get(property,original))
		if not is_equal_approx(live,initial) and is_equal_approx(float(batches.sources[selected].get(property,original)),live):
			shown_at = Time.get_ticks_usec()
			break
	await frames()
	var changed: float = float(app.canvas.object_adjustment.get(selected,{}).get(property,original))
	check(not is_equal_approx(changed,original) and not is_equal_approx(changed,initial),"map outline follows the slider while the pointer stays down")
	check(shown_at != 0 and is_equal_approx(float(batches.sources[selected].get(property,original)),changed),"native object updates before releasing the slider")
	if shown_at != 0: print("OBJECT_ADJUSTMENT ",property," ",suffix," ",(shown_at-began)/1000.0," ms")
	for index: int in app.canvas.object_indices():
		if index == selected: continue
		var key: String = "position" if property == "rotation" else property
		var changed_item: Variant = app.canvas.object_adjustment[index][key]
		check(changed_item != document_before.objects[index].get(key,1.0) and batches.sources[index][key] == changed_item,"group adjustment updates every selected native object before release")
	check(dock.get_global_rect() == dock_before,"panel stays still under the pointer")
	if app.canvas.object_indices().size() == 1:
		var position: Array = app.canvas.object_adjustment.get(selected,document_before.objects[selected]).position
		check(not dock_before.has_point(app.canvas.to_screen(Vector2(position[0],position[1]))),"the floating controls leave the adjusted object visible")
	check(app.document == document_before,"drag previews leave the saved document untouched")
	check(app.history.size() == history,"the slider does not write history before release")
	await shot("live-"+property+"-"+suffix)
	if cancel: await key(KEY_ESCAPE)
	var release := InputEventMouseButton.new()
	release.position = motion.position
	release.button_index = MOUSE_BUTTON_LEFT
	root.push_input(release,true)
	await frames()
	if cancel:
		deadline = Time.get_ticks_msec()+1000
		while not is_equal_approx(float(batches.sources[selected].get(property,original)),original) and Time.get_ticks_msec() < deadline:
			await process_frame
		check(app.document == document_before and app.history.size() == history and app.canvas.object_adjustment.is_empty(),"Escape cancels a drag without adding an edit")
		check(is_equal_approx(float(batches.sources[selected].get(property,original)),original),"cancel restores the rendered object")
	else:
		check(app.history.size() == history+1 and is_equal_approx(float(app.document.objects[selected][property]),changed),"the slider commits the last preview as one undo step")

func live_group_rotation() -> void:
	await fixture()
	await click_named("EditorObjects")
	app.object_browser.choose("crate")
	tap(app.canvas,app.canvas.to_screen(Vector2.ZERO))
	await frames()
	await click_named("ObjectSelectionOptions")
	await click_named("MultiSelectObjects")
	tap(app.canvas,app.canvas.to_screen(Vector2(15,0)))
	await frames()
	check(app.canvas.object_indices().size() == 2,"two actual map selections form a rotation group")
	check(not (named("ObjectSizeControl") as Button).disabled,"manually selected groups can also change size")
	await click_named("ObjectOrientation")
	var before: Dictionary = app.document.duplicate(true)
	await drag_adjustment(named("ObjectAdjustmentSlider") as HSlider,"rotation","group")
	await settle()
	check(app.document.objects[1].position != before.objects[1].position,"releasing group rotation commits the second object's position")
	app._undo()
	await settle()
	check(app.document == before,"one Undo restores every object in a rotated group")

func live_bump_width() -> void:
	await fixture()
	await click_named("EditorObjects")
	app.object_browser.choose("speed_bump")
	var point: Vector2 = app.canvas.to_screen(Vector2(-12,-18))
	tap(app.canvas,point)
	await settle()
	tap(app.canvas,point)
	await frames()
	check(app.canvas.selected_object >= 0 and app.document.objects[app.canvas.selected_object].kind == "speed_bump","the placed speed bump exposes Width")
	await click_named("ObjectWidth")
	check((named("ObjectWidth") as EditorButton).glyph == "object_width","the width-only control uses horizontal arrows")
	var before: Dictionary = app.document.duplicate(true)
	await drag_adjustment(named("ObjectAdjustmentSlider") as HSlider,"span","bump")
	app._undo()
	await settle()
	check(app.document == before,"one Undo restores the speed bump width")
	tap(app.canvas,point)
	await frames()
	await click_named("ObjectSelectionOptions")
	check(named("FitRoadWidth") != null and named("FitRoadWidth").is_visible_in_tree(),"the bump's Fit road action is available in More")

func selected_container_colour() -> void:
	await fixture()
	await click_named("EditorObjects")
	app.object_browser.choose("container")
	var point: Vector2 = app.canvas.to_screen(Vector2(-24,14))
	tap(app.canvas,point)
	await settle()
	tap(app.canvas,point)
	await frames()
	var index: int = app.canvas.selected_object
	check(index >= 0 and app.document.objects[index].kind == "container","select the placed colour-customisable object")
	var colour: ColorPickerButton = named("ContainerColour") as ColorPickerButton
	check(colour != null and colour.is_visible_in_tree(),"the selected container adds a Colour icon")
	if colour == null: return
	var floating: Control = named("ObjectMapTools")
	var tools: Array = [named("ObjectSizeControl"),named("ObjectOrientation"),colour,named("RemoveObject")]
	targets_fit(floating,tools)
	var buttons: Array[Node] = floating.find_children("*","Button",true,false).filter(func(button: Control) -> bool: return button.is_visible_in_tree())
	check(buttons == tools and colour.text.is_empty() and not colour.has_node("ToolCaption"),"Colour adds only an icon between Rotate and Delete")
	check(colour.accessibility_name == GameText.message("Container colour"),"the palette icon has an accessible name")
	await shot("selected-container")
	var original: Dictionary = app.document.duplicate(true)
	var history: int = app.history.size()
	await click_named("ContainerColour")
	check(colour.get_popup().visible,"the Colour icon opens the existing picker")
	if not colour.get_popup().visible: return
	colour.get_picker().color_changed.emit(Color("#58705b"))
	check(app.document == original and app.history.size() == history,"editing the picker leaves the document untouched until close")
	colour.get_popup().hide()
	await settle()
	check(ContainerPaint.value(app.document.objects[index]) == "#58705b" and app.history.size() == history+1,"the selected object's colour commits on close in one edit")
	await shot("selected-container-recoloured")
	app._undo()
	await settle()
	check(app.document == original,"Undo restores the original container colour")

func object_covered_by_delete() -> void:
	await fixture()
	await click_named("EditorObjects")
	app.object_browser.choose("crate")
	var canvas: EditorCanvas = app.canvas
	await click(canvas.to_screen(Vector2.ZERO))
	var floating: Control = named("ObjectMapTools")
	var initial_position: Vector2 = floating.position
	var covered: Vector2 = named("RemoveObject").get_global_rect().get_center()
	var world: Vector2 = canvas.to_world(covered)
	# Put a second prop exactly under the original Delete position.
	app.document.objects[1].position = [world.x,world.y]
	canvas.queue_redraw()
	await frames()
	check(not floating.get_global_rect().has_point(covered),"the toolbar prefers empty space around nearby objects")
	var before: Dictionary = app.document.duplicate(true)
	var history: int = app.history.size()
	# Also exercise the hit guard when there is no room to move the toolbar.
	floating.position = initial_position
	var remove: EditorButton = named("RemoveObject") as EditorButton
	check(remove.get_global_rect().has_point(covered) and not remove.call("_has_point",remove.get_global_transform().affine_inverse()*covered),"Delete yields its hit area to a covered object")
	await click(covered)
	check(canvas.selected_object == 1 and app.document == before and app.history.size() == history,"clicking the covered object selects it without deleting anything")
	await click(canvas.to_screen(Vector2.ZERO))
	floating.position = initial_position
	for down: bool in [true,false]:
		var event := InputEventScreenTouch.new()
		event.position = covered
		event.index = 0
		event.pressed = down
		root.push_input(event,true)
		await process_frame
	await frames()
	check(canvas.selected_object == 1 and app.document == before and app.history.size() == history,"touch also selects the covered object without deleting anything")

func fence_placement_icons() -> void:
	await fixture()
	await click_named("EditorObjects")
	app.object_browser.choose("fence")
	await frames()
	var dock: Control = named("EditorToolDock")
	var shelf: Rect2 = dock.get_global_rect()
	var modes: Control = named("ObjectPlacement")
	var mode_bounds: Rect2 = modes.get_global_rect()
	var buttons: Array = [named("Placement_single"),named("Placement_line"),named("Placement_curve"),named("Placement_edge")]
	targets_fit(modes,buttons)
	for index: int in range(buttons.size()):
		var button: EditorButton = buttons[index]
		check(button.text.is_empty() and button.caption.is_empty() and button.glyph == "fence_placement_"+["single","line","curve","edge"][index],"fence mode has a distinct icon without text")
		check(button.accessibility_name == GameText.message(["Single","Line","Curve","Road edge"][index]),"fence mode has an accessible name")
	await shot("fence-placement-icons")
	for index: int in [1,2,3,0]:
		var name: String = "Placement_"+["single","line","curve","edge"][index]
		await click_named(name)
		check((named(name) as Button).button_pressed,"the selected fence icon stays highlighted")
		check(app.object_browser.placement == ["single","line","curve","road edge"][index],"the icon selects the matching placement mode")
		check(app.canvas.mode == ("place" if index == 0 else "run") and app.canvas.run_shape == ("curve" if index == 2 else "line") and app.canvas.free_run == (index != 3),"the mode configures the live fence placement")
		check(named("ObjectPlacement").get_global_rect() == mode_bounds and (named("ObjectOrientation") as Button).disabled == (index != 0),"fence modes stay in place when rotation is automatic")
		check_shelf(shelf,"when changing fence placement")
		if index == 2: await shot("fence-placement-curve")

func fixed_object_snap() -> void:
	await fixture()
	await click_named("EditorObjects")
	app.object_browser.choose("crate")
	var canvas: EditorCanvas = app.canvas
	var view_state = preload("res://editor/view_state.gd")
	var point := Vector2(-24.3,14.4)
	var snapped := Vector2(-24.25,14.5)
	for legacy_value: float in [0.0,1.0]:
		view_state.restore(canvas,{"object_snap":legacy_value})
		check(canvas.object_position(point) == snapped,"legacy view state cannot change the fixed grid")
	check(not view_state.capture(canvas,false).has("object_snap"),"editor view state has no mutable object snap preference")
	var index: int = app.document.objects.size()
	tap(canvas,canvas.to_screen(point))
	await settle()
	check(app.document.objects.size() == index+1 and app.document.objects.back().position == [snapped.x,snapped.y],"a placement tap lands on the quarter-metre grid")
	await click(canvas.to_screen(snapped))
	check(canvas.selected_object == index and named("ObjectSnap") == null,"selection works without a snap selector")
	var start: Vector2 = canvas.to_screen(snapped)
	var finish: Vector2 = canvas.to_screen(snapped+Vector2(3.61,-1.34))
	touch(canvas,start,true)
	drag(canvas,finish)
	touch(canvas,finish,false)
	await settle()
	check(app.document.objects[index].position == [-20.75,13.25],"moving an object snaps the displacement in quarter-metre steps")
	await click_named("EditorObjects")
	app.object_browser.choose("fence")
	await frames()
	await click_named("Placement_line")
	check(canvas.free_run and app.object_browser.placement == "line","fence uses free line placement")
	start = canvas.to_screen(Vector2(-34.34,-12.41))
	finish = canvas.to_screen(Vector2(-20.12,-12.41))
	touch(canvas,start,true)
	drag(canvas,finish)
	check(not canvas.run_preview.is_empty(),"dragging a fence produces a preview")
	if not canvas.run_preview.is_empty():
		var first: Dictionary = canvas.run_preview.front()
		var last: Dictionary = canvas.run_preview.back()
		var first_edge := Vector2(first.position[0]-first.length*0.5,first.position[1])
		var last_edge := Vector2(last.position[0]+last.length*0.5,last.position[1])
		check(first_edge.is_equal_approx(Vector2(-34.25,-12.5)) and last_edge.is_equal_approx(Vector2(-20,-12.5)),"dragged fence endpoints use the same quarter-metre grid: %s to %s" % [first_edge,last_edge])
	touch(canvas,finish,false)
	await settle()

func box_selection() -> void:
	await fixture()
	var canvas: EditorCanvas = app.canvas
	app.document.objects = [object(-13,-15),object(12,-11),object(18,11)]
	app.document.objects[1].scale = 1.25
	app._save_draft(true)
	await settle()
	var original: Dictionary = app.document.duplicate(true)
	var history: int = app.history.size()
	var pan_before: Vector2 = canvas.pan
	var start: Vector2 = canvas.to_screen(Vector2(-56,-25))
	var finish: Vector2 = canvas.to_screen(Vector2(35,-7))
	touch(canvas,start,true)
	drag(canvas,finish)
	check(canvas.selection_box.has_area() and canvas.pan == pan_before,"a one-finger swipe on empty ground draws a box instead of panning")
	await shot("box-selection-drag")
	touch(canvas,finish,false)
	await frames()
	check(canvas.selection_box == Rect2() and canvas.object_indices() == [0,1] and canvas.selected_roads == [0],"the box selects its two props and enclosed road")
	check(app.document == original and app.history.size() == history,"selecting the box keeps the document and history intact")
	if canvas.object_indices() != [0,1] or canvas.selected_roads != [0]: return
	check(not named("ObjectMapTools").visible and not named("ObjectSelectionOptions").visible,"the mixed selection puts its tools in the dock")
	await shot("box-selection-mixed")
	await click_named("ObjectSizeControl")
	await drag_adjustment(named("ObjectAdjustmentSlider") as HSlider,"scale","box")
	await settle()
	var scale: float = float(app.document.objects[0].get("scale",1.0))
	check(scale > 1.0 and is_equal_approx(float(app.document.objects[1].scale)/scale,1.25),"the group scales proportionally")
	check(app.document.pieces == original.pieces and app.document.objects[2] == original.objects[2],"scaling leaves roads and unselected props intact")
	await click_named("ObjectOrientation")
	await drag_adjustment(named("ObjectAdjustmentSlider") as HSlider,"rotation","box")
	await settle()
	check(app.document.objects[0].rotation != 0 and app.document.objects[1].rotation == app.document.objects[0].rotation and app.document.pieces == original.pieces,"the group rotates while roads keep their exact geometry")
	await click_named("ObjectControlsBack")
	var before_delete: Dictionary = app.document.duplicate(true)
	history = app.history.size()
	await click_named("RemoveObject")
	await settle()
	check(app.document.objects == [original.objects[2]] and app.document.pieces == original.pieces.slice(1),"Delete removes the entire mixed selection in one action")
	check(app.history.size() == history+1 and not canvas.has_map_selection(),"mixed deletion creates one undo step and clears the selection")
	app._undo()
	await settle()
	check(app.document == before_delete,"one Undo restores the deleted roads and props")

	var road_start: Vector2 = canvas.to_screen(Vector2(56,26))
	var road_finish: Vector2 = canvas.to_screen(Vector2(-35,14))
	touch(canvas,road_start,true)
	drag(canvas,road_finish)
	var cancelled := InputEventScreenTouch.new()
	cancelled.index = 4
	cancelled.position = road_finish
	cancelled.canceled = true
	canvas._gui_input(cancelled)
	check(not canvas.selection_box.has_area() and not canvas.has_map_selection(),"cancelling a swipe discards its selection box")
	var press := InputEventMouseButton.new()
	press.position = road_start
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	root.push_input(press,true)
	var motion := InputEventMouseMotion.new()
	motion.position = road_finish
	motion.relative = road_finish-road_start
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion,true)
	var release := InputEventMouseButton.new()
	release.position = road_finish
	release.button_index = MOUSE_BUTTON_LEFT
	root.push_input(release,true)
	await frames()
	check(canvas.selected_roads == [2] and canvas.object_indices().is_empty(),"a reverse mouse drag can select a road on its own")
	var remove: Control = named("RemoveObject")
	check(named("ObjectSizeControl") == null and named("ObjectOrientation") == null and remove != null and remove.is_visible_in_tree(),"a road-only selection shows Delete by itself")
	await shot("box-selection-road")
	await click_named("ObjectSelectMode")
	check(not canvas.has_map_selection() and app.document == before_delete,"X clears the selection without editing the document")

	await click_named("EditorObjects")
	app.object_browser.choose("crate")
	await frames()
	start = canvas.to_screen(Vector2(-38,-27))
	finish = canvas.to_screen(Vector2(25,6))
	touch(canvas,start,true)
	drag(canvas,finish)
	touch(canvas,finish,false)
	await frames()
	check(canvas.object_indices() == [0,1] and canvas.selected_roads.is_empty() and app.document == before_delete,"swiping with the placement brush selects props without placing a new one")
	await click_named("ObjectSelectMode")
	check(canvas.mode == "place" and canvas.stamp_kind == "crate" and not canvas.has_map_selection(),"X clears the box selection and returns to the placement brush")

func object_map_anchor(floating: Control) -> void:
	var canvas: EditorCanvas = app.canvas
	var old_pan: Vector2 = canvas.pan
	var original_position: Vector2 = floating.position
	var area: Rect2 = app._editor_module.run_editor_fit_area()
	check(floating.is_visible_in_tree() and not floating.get_global_rect().has_point(canvas.to_screen(Vector2.ZERO)),"floating controls leave the prop accessible")
	canvas.pan += Vector2(30,-12)
	canvas.queue_redraw()
	await frames()
	check(floating.position.distance_to(original_position) >= 15,"floating controls follow the object as the view pans")
	canvas.pan.y += area.end.y-12-canvas.to_screen(Vector2.ZERO).y
	canvas.queue_redraw()
	await frames()
	check(floating.is_visible_in_tree() and area.encloses(floating.get_global_rect()) and floating.get_global_rect().end.y < canvas.to_screen(Vector2.ZERO).y,"tools move above an object near the bottom of the canvas")
	canvas.pan = old_pan+Vector2(0,-2000)
	canvas.queue_redraw()
	await frames()
	check(not floating.is_visible_in_tree(),"an offscreen object leaves no floating controls over the map")
	canvas.pan = old_pan
	canvas.queue_redraw()
	await frames()

func placement_resume_workflow(suffix: String) -> void:
	await fixture()
	await click_named("EditorObjects")
	await filter_objects("Props")
	app.object_browser.reveal_asset("container")
	await frames()
	await click_named("Asset_container")
	await click_named("ObjectOptions")
	check(named("ContainerColour") != null and named("ContainerColour").is_visible_in_tree(),"container colour is available in placement actions")
	await click_named("ObjectControlsBack")
	app._edit_object_control("scale",1.5)
	app._edit_object_control("rotation",37.5)
	app._edit_object_control("color","#58705b")
	await frames()
	var canvas: EditorCanvas = app.canvas
	var before: Dictionary = app.document.duplicate(true)
	var history: int = app.history.size()
	var ground: Vector2 = canvas.to_screen(Vector2(-24,14))
	var expected: Dictionary = canvas.placement_object(ground)
	await click(canvas.to_screen(Vector2.ZERO))
	check(canvas.mode == "objects" and canvas.selected_object == 0 and named("ObjectMapTools").visible,"placement temporarily selects the first object")
	tap(canvas,canvas.to_screen(Vector2(15,0)))
	await frames()
	check(canvas.mode == "objects" and canvas.selected_object == 1 and app.object_browser.current == "container","selecting another prop keeps the menu's placement asset")
	var cancel := InputEventScreenTouch.new()
	cancel.index = 4; cancel.position = ground; cancel.canceled = true
	touch(canvas,ground,true)
	canvas._gui_input(cancel)
	check(canvas.mode == "objects" and canvas.selected_object == 1,"cancelled empty touch keeps the temporary selection")
	var pan_before: Vector2 = canvas.pan
	touch(canvas,ground,true)
	drag(canvas,ground+Vector2(22,0))
	touch(canvas,ground+Vector2(22,0),false)
	check(canvas.mode == "objects" and canvas.selected_object == 1 and canvas.pan == pan_before,"a swipe across empty ground leaves the temporary selection and camera intact")
	await frames()
	await click(ground)
	check(canvas.mode == "place" and canvas.selected_object == -1 and not named("ObjectMapTools").visible,"empty-ground click closes the map tools and resumes placing")
	check(app.document == before and app.history.size() == history and canvas.placement_object(ground) == expected,"dismissal keeps the draft and exact placement settings")
	await shot("resumed-container-"+suffix)
	tap(canvas,ground)
	await settle()
	check(app.document.objects.size() == before.objects.size()+1 and app.document.objects.back() == expected,"the following tap places the original brush with its settings")
	app._undo()
	await settle()
	check(app.document == before,"Undo removes only the newly placed object")

	app._editor_category("objects")
	app.object_browser.choose("barrier")
	app._object_placement("line")
	tap(canvas,ground)
	var start: Vector2 = canvas.run_start
	check(start != Vector2.INF,"line placement has a pending start")
	tap(canvas,canvas.to_screen(Vector2.ZERO))
	await frames()
	check(canvas.mode == "objects" and canvas.selected_object == 0,"line placement can temporarily select a prop")
	tap(canvas,canvas.to_screen(Vector2(-11,14)))
	await frames()
	check(canvas.mode == "run" and canvas.selected_object == -1 and canvas.run_start == start and canvas.run_shape == "line" and app.document == before,"empty ground restores the exact pending line without completing it")
	tap(canvas,canvas.to_screen(Vector2(-11,14)))
	await settle()
	var additions: Array = app.document.objects.slice(before.objects.size())
	check(not additions.is_empty() and additions.all(func(object: Dictionary) -> bool: return object.kind == "barrier"),"the next tap completes the preserved barrier run")
	app._undo()
	await settle()
	check(app.document == before,"Undo removes the resumed barrier run")

func get_overlay_label(node_name: String) -> String:
	return (named(node_name) as Label).text

func bridge_workflow(suffix: String) -> void:
	await click_named("EditorRoad")
	app.canvas.choose_piece("bridge",{"position":Vector2(-24,0),"heading":0.0,"width":8.0})
	await frames(5)
	var index: int = app.document.pieces.size()
	var initial: Dictionary = app.canvas.ghost.duplicate(true)
	await click_named("BridgeStyle")
	var picker: Control = named("BridgeStylePicker")
	await picker_bounds(picker)
	var cards: Control = named("BridgeStyleCards")
	check(cards.get_child_count() == 6 and (named("BridgeStyle_"+str(app.document.theme)) as Button).button_pressed,"all six preview cards are present and the current style is highlighted")
	targets_fit(picker,cards.get_children())
	for card: Button in cards.get_children():
		var texture: AtlasTexture = card.get_child(0).texture
		check(texture.region.size == Vector2(256,96) and not card.accessibility_name.is_empty(),"native preview and accessible name are available")
	await shot("bridge-gallery-"+suffix)
	await key(KEY_ENTER)
	var canvas_point: Vector2 = picker.get_global_rect().get_center()-Vector2(0,160)
	tap(app.canvas,canvas_point)
	check(app.document.pieces.size() == index and app.canvas.ghost == initial,"gallery isolates road authoring inputs")
	await key(KEY_ESCAPE)
	check(not picker.visible and app.canvas.ghost == initial,"Escape leaves the bridge preview pending")
	await click_named("BridgeStyle")
	await click_named("BridgeStyle_night_city")
	check(not picker.visible and app.canvas.ghost.bridge_style == "night_city" and app.document.pieces.size() == index,"style choice updates only the pending span")
	app.canvas.confirm_piece()
	await settle()
	check(app.document.pieces.size() == index+1,"selected bridge is placed")
	if app.document.pieces.size() <= index: return
	app.canvas.selected_piece = index
	app._build_editor_tools()
	await frames(5)
	check(app.document.pieces[index].bridge_style == "night_city","placement retains the selected style")
	await click_named("BridgeStyle")
	check((named("BridgeStyle_night_city") as Button).button_pressed,"reopening highlights the saved style")
	await shot("bridge-placed-gallery-"+suffix)
	await click_named("BridgeStyle_storm")
	await settle()
	check(app.document.pieces[index].bridge_style == "storm","a placed bridge can change style")
	app._undo()
	await settle()
	check(app.document.pieces[index].bridge_style == "night_city","Undo restores the previous structure")
	app._redo()
	await settle()
	check(app.document.pieces[index].bridge_style == "storm","Redo restores the new structure")
	var saved: Error = app.library.save_wip(app.document)
	check(saved == OK and app.library.load_wip(app.document.id).pieces[index].bridge_style == "storm","style survives a draft round trip")
	app.canvas.selected_piece = index
	app._build_editor_tools()
	await frames(5)
	var toolbar: Control = app.editor_context.get_parent()
	for control: Control in app.editor_context.get_children():
		check(toolbar.get_global_rect().encloses(control.get_global_rect()),"bridge toolbar fits its "+str(control.name))
	await shot("bridge-selected-"+suffix)

func localized_library() -> void:
	TranslationServer.set_locale("de")
	await fixture()
	await click_named("EditorObjects")
	await picker_bounds(app.object_browser)
	var browser: ObjectBrowser = app.object_browser
	var tabs: Control = named("ObjectCategoryTabs")
	if tabs.is_visible_in_tree():
		for tab: Button in tabs.get_children(): filter_target_fits(browser,tab)
	else:
		filter_target_fits(browser,browser.categories)
		check(browser.categories.item_count == CreatorCatalog.CATEGORIES.size()+1,"compact filter preserves All and every category")
	var original_size: Vector2i = root.size
	var original_logical_size: Vector2i = root.content_scale_size
	root.size = Vector2i(760,432)
	root.content_scale_size = root.size
	await frames(12)
	check(browser.categories.is_visible_in_tree(),"the tighter localized shelf uses the compact selector")
	await library_filter_positions("compact-de")
	root.size = original_size
	root.content_scale_size = original_logical_size
	await frames(12)
	targets_fit(browser.carousel,carousel_cards(browser))
	check(GameText.message("Tap to place") == "Zum Platzieren tippen","new placement copy is available in the loaded catalogue")
	browser.choose("crate")
	tap(app.canvas,app.canvas.to_screen(Vector2.ZERO))
	await frames()
	check((named("ObjectSelectionOptions") as EditorButton).accessibility_name == "Mehr","the dock's icon-only More action has a localized name")
	await click_named("ObjectOrientation")
	check((named("ObjectAdjustmentSlider") as HSlider).accessibility_name == GameText.message("Rotate"),"rotation slider has a localized name")
	TranslationServer.set_locale("en")

func filter_target_fits(browser: ObjectBrowser, button: Button) -> void:
	check(browser.get_global_rect().encloses(button.get_global_rect()),"filter fits: "+str(button.name))
	var center: float = button.size.x * 0.5
	check(button.size.x >= 48 and button.call("_has_point",Vector2(center,-3.9)) and button.call("_has_point",Vector2(center,43.9)),"compact filter retains its 48-unit touch target")
