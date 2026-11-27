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
		await shot("road-"+suffix)
		await click_named("EditorSurface")
		await frames()
		bounds()
		await shot("surfaces-"+suffix)
		await object_workflow(suffix)
		await bridge_workflow(suffix)
	await localized_library()
	await settle()
	app.queue_free()
	await frames(5)
	if is_instance_valid(GameSoundtrack.instance()): GameSoundtrack.instance().queue_free()
	await frames(5)
	print("EDITOR_TOOL_DOCK ",fixture_checks," checks / ",fixture_failures," failures")
	quit(0 if fixture_failures == 0 else 1)

func named(node_name: String) -> Control:
	return app.root_ui.find_child(node_name,true,false) as Control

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
	check(dock.get_global_rect().encloses(picker.get_global_rect()),"picker belongs to the dock")

func object_workflow(suffix: String) -> void:
	await click_named("EditorObjects")
	await click_named("Category_All")
	await picker_bounds(app.object_browser)
	var browser: ObjectBrowser = app.object_browser
	var tile_view: Control = browser.tiles.get_parent()
	targets_fit(tile_view,browser.tiles.get_children())
	check(browser.previous.disabled and not browser.next.disabled,"catalogue announces the first available page")
	var first_page: String = (named("ObjectPageRange") as Label).text
	await click_named("NextObjects")
	check(browser.page == 1 and not browser.previous.disabled and first_page != (named("ObjectPageRange") as Label).text,"next page updates cards and range")
	await click_named("PreviousObjects")
	await frames(24)
	await shot("library-"+suffix)
	await click_named("Category_Props")
	while named("Asset_crate") == null and not browser.next.disabled:
		await click_named("NextObjects")
	await click_named("Asset_crate")
	check(app.canvas.mode == "place" and not browser.visible,"asset card arms placement")
	check(get_overlay_label("ObjectDockHint") == GameText.message("Tap to place"),"placement intent is visible")
	var snap: OptionButton = named("ObjectSnap")
	check(snap.is_visible_in_tree() and snap.get_parent().name == "ObjectDockSnap","snap is reachable during placement")
	await frames(12)
	await shot("place-"+suffix)
	var before: Dictionary = app.document.duplicate(true)
	var history: int = app.history.size()
	await click_named("EditorBrowseObjects")
	var empty: Vector2 = app.canvas.to_screen(Vector2(-12,6))
	await click(empty)
	tap(app.canvas,empty)
	check(app.document == before and app.history.size() == history and app.canvas.mode == "place","mouse and touch on the canvas cannot author while browsing")
	await click_named("Category_Nature")
	await click_named("CloseObjectLibrary")
	await click_named("EditorBrowseObjects")
	check(browser.category == "Nature","closing and reopening keeps the last browsed category")
	await key(KEY_ESCAPE)
	check(not browser.visible and app.canvas.mode == "place","Escape closes browsing and restores placement")
	tap(app.canvas,app.canvas.to_screen(Vector2.ZERO))
	await frames()
	check(app.canvas.selected_object == 0 and app.document == before,"occupied tap selects without duplicating")
	targets_fit(named("EditorDockBody"),[named("EditorBrowseObjects"),named("ObjectSizeControl"),named("ObjectOrientation"),named("ObjectOptions"),named("ObjectSelectMode")])
	await shot("selected-"+suffix)
	await click_named("ObjectOptions")
	var options: Control = named("ObjectOptions")
	var commands: Control = app.editor_tools_panel
	check(commands.get_global_rect().end.y < named("EditorToolDock").get_global_rect().position.y and commands.get_global_rect().has_point(Vector2(options.get_global_rect().get_center().x,commands.get_global_rect().get_center().y)),"object actions open directly above their trigger")
	var popover_actions: Array = [named("Strip_CopyObject"),named("Strip_MultiSelectObjects"),named("Strip_NextObject")]
	targets_fit(commands,popover_actions)
	for action: EditorButton in popover_actions:
		check(action.horizontal and not action.caption.is_empty(),"popover action has a visible label")
	await shot("object-options-"+suffix)
	await key(KEY_ESCAPE)
	check(not commands.visible and app.canvas.selected_object == 0,"Escape dismisses only the options")
	await click_named("ObjectOptions")
	await click_named("Strip_CopyObject")
	await settle()
	check(not commands.visible and app.document.objects.size() == before.objects.size()+1,"Copy closes the menu and adds one object")
	app._undo()
	await settle()
	check(app.document == before,"Undo removes the copied object")
	tap(app.canvas,app.canvas.to_screen(Vector2.ZERO))
	await frames()
	await click_named("ObjectOrientation")
	await shot("orientation-"+suffix)
	await click_named("Face_90")
	await settle()
	check(app.document.objects[0].rotation == 90.0,"orientation preset applies to the selected object")
	await key(KEY_ESCAPE)
	await click_named("ObjectPlaceMode")
	check(app.canvas.mode == "place" and app.canvas.stamp_rotation == 90.0,"Add more keeps the selected object's settings")
	await click_named("ObjectSelectMode")
	var after: Dictionary = app.document.duplicate(true)
	tap(app.canvas,app.canvas.to_screen(Vector2(-12,6)))
	check(app.canvas.mode == "objects" and app.document == after,"Done restores selection and stops stamping")
	await shot("select-"+suffix)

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
	if tabs.is_visible_in_tree(): targets_fit(browser,tabs.get_children())
	else:
		targets_fit(browser,[browser.categories])
		check(browser.categories.item_count == 7,"compact filter preserves every category")
	targets_fit(browser,browser.tiles.get_children())
	check(GameText.message("Tap to place") == "Zum Platzieren tippen","new placement copy is available in the loaded catalogue")
	TranslationServer.set_locale("en")
