extends "res://tests/test_editor_finish_2026_11_17.gd"

func strip_bounds(panel: Control) -> void:
	var header: Control = app.root_ui.find_child("EditorTopBar",true,false)
	var dock: Control = app.root_ui.find_child("EditorToolDock",true,false)
	check(panel.size.x <= 64,"right menu is at most 64 units wide")
	check(panel.position.y >= header.get_global_rect().end.y+8 and panel.get_global_rect().end.y <= dock.get_global_rect().position.y-8,"strip stays between header and footer")
	check(root.get_visible_rect().encloses(panel.get_global_rect()),"strip stays inside viewport")
	for icon: Control in panel.find_child("StripActions",true,false).get_children():
		check(icon.size.x >= 48 and icon.size.y >= 48,"strip icon retains touch target")
		check(not icon.tooltip_text.is_empty() and not icon.accessibility_name.is_empty(),"icon has a meaningful tooltip and accessible name")
		check(icon.caption.is_empty(),"right strip has icons without persistent captions")

func active_choices() -> PopupMenu:
	for node: Node in app.root_ui.find_children("StripChoices","PopupMenu",true,false):
		if node.visible: return node
	return null

func menu_reviews() -> void:
	for dimensions: Vector2i in [Vector2i(1280,720),Vector2i(960,540)]:
		root.size = dimensions; root.content_scale_size = dimensions; await fixture()
		app._editor_category("paint"); await frames(6); await click_named("SurfaceOptions"); await frames(8)
		strip_bounds(app.editor_tools_panel)
		var original: Dictionary = app.document.duplicate(true)
		var history: int = app.history.size()
		await shot("12-brush-strip-"+str(dimensions.x))
		await click_named("Strip_BrushMaterial"); await frames(6)
		var choice: PopupMenu = active_choices()
		check(choice != null and choice.visible and choice.item_count == 7,"material icon opens labelled choices")
		await shot("13-material-choices-"+str(dimensions.x)); choice.hide(); await frames(4)
		check(app.document == original and app.history.size() == history,"dismissing choices does not change the track")
		await click_named("Strip_BrushMaterial"); await frames(3)
		choice = active_choices(); choice.id_pressed.emit(2); await frames(6)
		check(app.canvas.brush_surface == 3 and app.document == original,"material choice updates the brush without painting")
		if dimensions.x == 960:
			var original_position: Vector2i = root.position
			root.position = Vector2i(160,100); root.gui_embed_subwindows = false; root.grab_focus(); await frames(5)
			var native_icon: Node = app.root_ui.find_child("Strip_BrushMaterial",true,false)
			native_icon.call("_activate"); await frames(1)
			var native_choices: PopupMenu = native_icon.get("choices")
			check(native_choices != null and native_choices.visible and not native_choices.is_embedded(),"desktop native choice menu opens")
			if native_choices != null:
				var screen_bounds: Rect2 = root.get_screen_transform()*root.get_visible_rect()
				check(screen_bounds.encloses(Rect2(Vector2(native_choices.position),Vector2(native_choices.size))),"native popup stays anchored inside the moved game window")
				native_choices.hide()
			root.gui_embed_subwindows = true; root.position = original_position; await frames(5)
		await click_named("Strip_BrushShape"); await frames(4)
		choice = active_choices()
		check(choice.visible and choice.item_count == 2,"shape icon opens only shape choices")
		choice.id_pressed.emit(1); await frames(4)
		check(app.canvas.brush_shape == "square","shape choice reaches the existing controller")
		var protected_before: bool = app.canvas.protect_road
		await click_named("Strip_BrushProtectRoad"); await frames(5)
		check(app.canvas.protect_road != protected_before and app.document == original,"protection icon updates only brush state")
		await click_named("Strip_BrushClear"); await frames(6)
		var dialog: ConfirmationDialog = app.root_ui.find_child("ClearMapConfirmation",true,false)
		check(dialog != null and app.document == original,"Clear opens confirmation before changing anything")
		dialog.canceled.emit(); await frames(6)
		check(app.document == original and app.history.size() == history,"Clear cancellation preserves exact document and history")
		await click_named("Strip_BrushClear"); await frames(4)
		dialog = app.root_ui.find_child("ClearMapConfirmation",true,false); dialog.confirmed.emit(); await frames(6)
		check(app.document.pieces.is_empty() and app.document.objects.is_empty() and app.history.size() == history+1,"confirmed Clear is one history transaction")
		app._undo(); await settle(); check(app.document == original,"Undo restores the exact cleared track")
		await fixture()
		app._editor_category("paint"); app.canvas.paint_mode = "area"; app._build_editor_tools(); app.editor_tools_panel.show(); await frames(8)
		strip_bounds(app.editor_tools_panel); await shot("14-area-strip-"+str(dimensions.x))
		app.canvas.paint_points.append([0.0,0.0]); app._build_editor_tools(); await frames(5)
		check(app.root_ui.find_child("Strip_BrushClear",true,false).disabled,"Clear is unavailable while a preview is pending")
		await click_named("Strip_BrushRemovePoint"); await frames(5)
		check(app.canvas.paint_points.is_empty() and not app.root_ui.find_child("Strip_BrushClear",true,false).disabled,"removing the last preview point refreshes strip admission")
		app.editor_map_panel.show(); await frames(5)
		check(not app.editor_tools_panel.visible,"opening document commands closes the tools strip")
		app.editor_tools_panel.show(); await frames(5)
		check(not app.editor_map_panel.visible,"opening tool settings closes the document strip")
		app.editor_tools_panel.hide(); app.editor_map_panel.show(); await frames(8)
		strip_bounds(app.editor_map_panel); await shot("15-document-strip-"+str(dimensions.x))
		check(app.root_ui.find_child("Strip_SaveTrack",true,false) == null and app.root_ui.find_child("EditorSaveAction",true,false).visible,"Save stays in the header without a duplicate icon")
		var publish: Button = app.root_ui.find_child("Strip_PublishTrack",true,false)
		check(publish.disabled == app.publish_button.disabled,"publication icon mirrors existing admission state")
		var detail: CheckButton = app.root_ui.find_child("EditorDetailedScenery",true,false)
		var before: bool = detail.button_pressed
		await click_named("Strip_EditorDetailedScenery"); await frames(5)
		check(detail.button_pressed != before,"scenery icon forwards the existing toggle")
		await click_named("Strip_EditorDetailedScenery"); await frames(5)
		check(detail.button_pressed == before,"scenery review restores the original preview state")
		await click_named("CloseEditorMap"); await frames(4)
		check(not app.editor_map_panel.visible,"strip Close returns the canvas space")

func run() -> void:
	out = ProjectSettings.globalize_path("res://../docs/evidence/editor-strip-2026-11-17/"+("before" if "--before" in OS.get_cmdline_user_args() else RenderingServer.get_current_rendering_method()))
	DirAccess.make_dir_recursive_absolute(out)
	OS.set_environment("BMT_API_URL",""); OS.set_environment("BMT_DEV_AUTH_KEY","")
	root.size=Vector2i(1280,720); root.content_scale_size=root.size; root.gui_embed_subwindows=true
	app=load("res://core/app.tscn").instantiate()
	var storage: String = ProjectSettings.globalize_path("res://../build/editor-strip-2026-11-17/"+str(OS.get_process_id()))
	app.library=TrackLibrary.new(storage.path_join("tracks")); app.records=LocalRecords.new(storage.path_join("records.json")); app.cloud_root_override=storage.path_join("cloud")
	root.add_child(app)
	var deadline: int = Time.get_ticks_msec()+90000
	while not app.startup_complete and Time.get_ticks_msec()<deadline: await process_frame
	check(app.startup_complete,"isolated offline App starts")
	if app.startup_complete:
		if "--menus-only" in OS.get_cmdline_user_args(): await menu_reviews()
		else:
			await captures(); await menu_reviews(); await document_flow(); await object_flow()
	await settle(); app.queue_free(); await frames(8)
	if is_instance_valid(GameSoundtrack.instance()): GameSoundtrack.instance().queue_free()
	await frames(3); await create_timer(0.3).timeout
	var file := FileAccess.open(out.path_join("report.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":fixture_checks,"failures":fixture_failures,"renderer":RenderingServer.get_current_rendering_method(),"measurements":measurements},"\t")); file.close()
	print("EDITOR_STRIP ",fixture_checks," checks / ",fixture_failures," failures")
	quit(0 if fixture_failures == 0 else 1)
