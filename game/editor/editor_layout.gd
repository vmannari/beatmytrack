extends RefCounted
const Strip = preload("res://editor/editor_icon_strip.gd")
const BridgePicker = preload("res://editor/bridge_style_picker.gd")
## Editor presentation: a shared header, navigation rail and one contextual dock.
## Authoring state and commands belong to the editor controller and EditorCanvas.

static func _reset(control: Control) -> void:
	control.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	control.position = Vector2.ZERO
	control.size_flags_horizontal = Control.SIZE_FILL
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER

static func install(editor: Node, overlay: Control) -> void:
	var header := PanelContainer.new()
	header.name = "EditorTopBar"
	header.add_theme_stylebox_override("panel",EditorStyle.workspace_panel())
	overlay.add_child(header)
	header.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	header.offset_left = 16; header.offset_right = -16
	header.offset_top = 12; header.offset_bottom = 68
	var row := HBoxContainer.new()
	row.name = "EditorTopBarRow"
	row.add_theme_constant_override("separation",8)
	header.add_child(row)
	var identity: HBoxContainer = overlay.get_node("EditorIdentityAndHistory")
	identity.reparent(row); _reset(identity)
	(identity.get_child(0) as PanelContainer).add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	var name_label: Label = identity.find_child("TrackName",true,false)
	var name_row: HBoxContainer = name_label.get_parent()
	var rename: Button = name_row.get_node("RenameTrack")
	rename.get_parent().remove_child(rename); rename.queue_free()
	var document := Button.new()
	document.name = "EditorDocumentName"
	document.custom_minimum_size = Vector2(200,48)
	document.tooltip_text = GameText.message("Rename track")
	EditorStyle.quiet(document)
	document.pressed.connect(editor.run_rename_track)
	name_row.add_child(document)
	name_label.reparent(document)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	name_label.offset_left = 10; name_label.offset_right = -26
	name_label.custom_minimum_size = Vector2.ZERO
	name_label.add_theme_font_size_override("font_size",18)
	var edit_hint := EditorButton.new()
	edit_hint.glyph = "pencil"
	edit_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edit_hint.focus_mode = Control.FOCUS_NONE
	EditorStyle.transparent_button(edit_hint)
	document.add_child(edit_hint)
	edit_hint.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	edit_hint.offset_left = -32; edit_hint.offset_right = -4
	edit_hint.modulate = EditorStyle.MUTED
	var saved: Label = overlay.get_node("EditorSaveLabel")
	_reset(saved)
	saved.custom_minimum_size = Vector2(110,0)
	saved.clip_text = true
	saved.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	saved.add_theme_font_size_override("font_size",13)
	saved.add_theme_color_override("font_color",EditorStyle.MUTED)
	saved.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	var history: PanelContainer = overlay.get_node("EditorHistory")
	history.reparent(row); _reset(history)
	history.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	EditorStyle.quiet(editor.editor_state.undo); EditorStyle.quiet(editor.editor_state.redo)
	var old_view: Control = overlay.get_node("EditorViewControls")
	var view := HBoxContainer.new()
	view.name = "EditorViewControls"
	view.add_theme_constant_override("separation",2)
	row.add_child(view)
	for button: Button in old_view.get_children():
		button.reparent(view); _reset(button)
		(button as EditorButton).caption = ""
		button.text = ""
		button.custom_minimum_size = Vector2(48,48)
		EditorStyle.quiet(button)
	old_view.get_parent().remove_child(old_view); old_view.queue_free()
	var actions: HBoxContainer = overlay.get_node("EditorHeaderActions")
	actions.reparent(row); _reset(actions)
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	saved.reparent(actions); actions.move_child(saved,1)
	# Publication is a document action; it does not need a disabled canvas slot.
	var document_actions: Control = editor.editor_state.share_button.get_parent()
	editor.editor_state.publish_button.reparent(document_actions)
	document_actions.move_child(editor.editor_state.publish_button,3)
	editor.editor_state.publish_button.custom_minimum_size = Vector2(0,48)
	for button: Control in actions.get_children():
		if button is Button:
			button.custom_minimum_size.y = 48
			if button != editor.editor_state.test_button: EditorStyle.quiet(button)
			if button.name == "EditorSaveAction": button.custom_minimum_size.x = 64
	var close: Button = overlay.get_node("CloseEditor")
	close.reparent(actions); _reset(close); EditorStyle.quiet(close)
	for button: Button in [editor.editor_state.undo,editor.editor_state.redo,close]: button.custom_minimum_size = Vector2(48,48)
	var dock := PanelContainer.new()
	dock.name = "EditorToolDock"
	dock.add_theme_stylebox_override("panel",EditorStyle.dock_panel())
	overlay.add_child(dock)
	dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	dock.offset_left = 16; dock.offset_right = -16; dock.offset_bottom = -12
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",4)
	dock.add_child(column)
	var feedback_layer := Control.new()
	feedback_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.add_child(feedback_layer)
	var feedback_panel := PanelContainer.new()
	feedback_panel.name = "EditorShelfFeedback"
	feedback_panel.add_theme_stylebox_override("panel",EditorStyle.dock_panel())
	feedback_layer.add_child(feedback_panel)
	feedback_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	feedback_panel.offset_left = 112; feedback_panel.offset_right = -112
	feedback_panel.offset_bottom = -12
	feedback_panel.hide()
	var heading := HBoxContainer.new()
	heading.name = "EditorDockHeading"
	heading.add_theme_constant_override("separation",14)
	feedback_panel.add_child(heading)
	editor.editor_state.status.reparent(heading); _reset(editor.editor_state.status)
	editor.editor_state.status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor.editor_state.status.custom_minimum_size = Vector2(0,22)
	editor.editor_state.status.autowrap_mode = TextServer.AUTOWRAP_OFF
	editor.editor_state.status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	editor.editor_state.status.clip_text = true
	editor.editor_state.status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	editor.editor_state.status.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	editor.editor_state.status.add_theme_color_override("font_color",EditorStyle.MUTED)
	editor.editor_state.save_button.reparent(heading); _reset(editor.editor_state.save_button)
	var move_start: Button = EditorStyle.button(GameText.message("Move start"),editor.editor_state.canvas.choose_start_line)
	move_start.name = "MoveBlockedStart"
	EditorStyle.dock_button(move_start,"tile")
	move_start.hide()
	heading.add_child(move_start)
	var workspace := HBoxContainer.new()
	workspace.name = "EditorWorkspace"
	workspace.add_theme_constant_override("separation",12)
	column.add_child(workspace)
	var rail: PanelContainer = overlay.get_node("EditorRailPanel")
	var rail_style: StyleBoxFlat = EditorStyle.dock_panel()
	rail_style.set_content_margin_all(8)
	rail.add_theme_stylebox_override("panel",rail_style)
	for key: String in editor.editor_state.mode_buttons:
		var button: EditorButton = editor.editor_state.mode_buttons[key]
		button.glyph = {"road":"road","paint":"surfaces","objects":"objects"}[key]
		button.caption = ""
		button.clip_text = true
		button.tooltip_text = GameText.message(button.text)
		button.accessibility_name = button.tooltip_text
		button.custom_minimum_size.x = 74
		button.focus_mode = Control.FOCUS_ALL
		var artwork := TextureRect.new()
		artwork.name = "CategoryArtwork"
		artwork.texture = EditorButton.ILLUSTRATIONS[button.glyph]
		artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
		artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		button.add_child(artwork)
		artwork.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		artwork.offset_left = -28; artwork.offset_right = 28
		artwork.offset_top = -20; artwork.offset_bottom = 20
		EditorStyle.dock_button(button,"shelf")
	var tool_column := VBoxContainer.new()
	tool_column.name = "EditorToolContent"
	tool_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tool_column.add_theme_constant_override("separation",4)
	workspace.add_child(tool_column)
	tool_column.resized.connect(request_arrange.bind(editor))
	var shelf_title: Label = EditorStyle.shelf_title("")
	shelf_title.name = "EditorShelfTitle"
	tool_column.add_child(shelf_title)
	var detail: Label = EditorStyle.dock_label("",14,EditorStyle.MUTED)
	detail.name = "EditorShelfContext"
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	shelf_title.add_child(detail)
	detail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	detail.offset_left = 122
	detail.offset_right = -122
	detail.clip_text = true
	var shelf_divider: HSeparator = EditorStyle.shelf_divider()
	shelf_divider.name = "EditorShelfDivider"
	tool_column.add_child(shelf_divider)
	var body := HBoxContainer.new()
	body.name = "EditorDockBody"
	body.custom_minimum_size.y = EditorStyle.SHELF_CARD_SIZE.y
	body.add_theme_constant_override("separation",8)
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tool_column.add_child(body)
	_install_object_identity(editor,shelf_title,body)
	editor.editor_state.object_controls_panel.reparent(body); _reset(editor.editor_state.object_controls_panel)
	editor.editor_state.object_controls_panel.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	var old_palette: Control = editor.editor_state.palette
	var palette := HBoxContainer.new()
	palette.name = "EditorPalette"
	body.add_child(palette)
	var palette_content: Control = old_palette.get_child(0)
	palette_content.reparent(palette)
	palette_content.size_flags_horizontal = Control.SIZE_FILL
	old_palette.get_parent().remove_child(old_palette); old_palette.queue_free()
	editor.editor_state.palette = palette
	editor.editor_state.palette.size_flags_horizontal = Control.SIZE_FILL
	(editor.editor_state.palette.get_child(0) as PanelContainer).add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	(editor.editor_state.context.get_parent() as ScrollContainer).horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	(editor.editor_state.context.get_parent() as ScrollContainer).custom_minimum_size.y = 56
	var tool_divider: VSeparator = EditorStyle.dock_divider()
	tool_divider.name = "DockToolDivider"
	body.add_child(tool_divider)
	var map_tools := PanelContainer.new()
	map_tools.name = "ObjectMapTools"
	map_tools.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_tools.add_theme_stylebox_override("panel",EditorStyle.dock_panel())
	map_tools.hide()
	overlay.add_child(map_tools)
	overlay.move_child(map_tools,editor.editor_state.tools_panel.get_index())
	var map_row := HBoxContainer.new()
	map_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_row.add_theme_constant_override("separation",6)
	map_tools.add_child(map_row)
	map_tools.minimum_size_changed.connect(func() -> void: request_arrange(editor))
	editor.editor_state.canvas.draw.connect(_place_object_tools.bind(editor,map_tools))
	install_menu_panel(editor.editor_state.tools_panel,editor.editor_state.inspector,"Surfaces")
	var map_scroll: ScrollContainer = editor.editor_state.map_panel.get_child(0)
	install_menu_panel(editor.editor_state.map_panel,map_scroll,"Track")
	editor.editor_state.inspector.minimum_size_changed.connect(func() -> void: request_arrange(editor))
	editor.editor_state.tools_panel.visibility_changed.connect(func() -> void:
		if editor.editor_state.tools_panel.visible: editor.editor_state.map_panel.hide()
		request_arrange(editor))
	editor.editor_state.map_panel.visibility_changed.connect(func() -> void:
		if editor.editor_state.map_panel.visible: editor.editor_state.tools_panel.hide()
		request_arrange(editor))
	editor.editor_state.surface_toolbar.reparent(body); _reset(editor.editor_state.surface_toolbar)
	editor.editor_state.surface_toolbar.size_flags_horizontal = Control.SIZE_FILL
	editor.editor_state.surface_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	editor.editor_state.surface_toolbar.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	editor.editor_state.object_browser.reparent(tool_column); _reset(editor.editor_state.object_browser)
	editor.editor_state.object_browser.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	editor.editor_state.object_browser.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor.editor_state.object_browser.close_requested.connect(set_picker.bind(editor,false))
	editor.editor_state.object_browser.input_blocked = func() -> bool:
		return is_instance_valid(editor.editor_state.object_population_panel) or editor.editor_state.map_panel.visible or editor.editor_state.tools_panel.visible
	var bridge_picker := BridgePicker.new()
	bridge_picker.name = "BridgeStylePicker"
	bridge_picker.hide()
	tool_column.add_child(bridge_picker)
	bridge_picker.close_requested.connect(set_bridge_picker.bind(editor,false))
	bridge_picker.style_chosen.connect(func(style: String) -> void:
		set_bridge_picker(editor,false)
		editor.run_set_bridge_style(style))
	# Loading is a compact status in the same dock, never a centre-screen card.
	editor.editor_state.loading.reparent(heading); _reset(editor.editor_state.loading)
	editor.editor_state.loading.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	feedback_panel.minimum_size_changed.connect(func() -> void: request_arrange(editor))
	editor.editor_state.loading.visibility_changed.connect(func() -> void: request_arrange(editor))
	for panel: Control in [header,dock]: panel.minimum_size_changed.connect(request_arrange.bind(editor))
	overlay.resized.connect(request_arrange.bind(editor))
	set_picker(editor,false,false)
	request_arrange(editor)

static func _install_object_identity(editor: Node, shelf_title: Label, body: HBoxContainer) -> void:
	var browse: Button = EditorStyle.button("",set_picker.bind(editor,true))
	browse.name = "EditorBrowseObjects"
	browse.custom_minimum_size = EditorStyle.SHELF_CARD_SIZE
	browse.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	EditorStyle.dock_button(browse,"shelf")
	body.add_child(browse)
	var status := HBoxContainer.new()
	status.name = "ObjectDockStatus"
	status.alignment = BoxContainer.ALIGNMENT_CENTER
	status.add_theme_constant_override("separation",10)
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shelf_title.add_child(status)
	status.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	status.offset_left = 104; status.offset_right = -104
	var title: Label = EditorStyle.dock_label("",17)
	title.name = "ObjectDockName"
	status.add_child(title)
	var divider: VSeparator = EditorStyle.dock_divider()
	divider.name = "ObjectDockStatusDivider"
	divider.custom_minimum_size.y = 16
	status.add_child(divider)
	var hint: Label = EditorStyle.dock_label("",14,EditorStyle.MUTED)
	hint.name = "ObjectDockHint"
	status.add_child(hint)
	var close := EditorButton.make("","close",editor.run_edit_object_control.bind("mode","objects"))
	close.name = "ObjectSelectMode"
	close.tooltip_text = GameText.message("Browse objects")
	close.accessibility_name = close.tooltip_text
	close.focus_mode = Control.FOCUS_ALL
	close.custom_minimum_size = Vector2(48,EditorStyle.SHELF_HEADER_HEIGHT)
	EditorStyle.shelf_header_button(close)
	shelf_title.add_child(close)
	close.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	close.offset_left = -48
	var options := EditorButton.make("","more",func() -> void:
		editor.run_object_property_editing("" if editor.editor_state.object_property == "actions" else "actions"))
	options.name = "ObjectSelectionOptions"
	options.tooltip_text = GameText.message("More")
	options.accessibility_name = options.tooltip_text
	options.focus_mode = Control.FOCUS_ALL
	options.custom_minimum_size.x = 48
	options.toggle_mode = true
	EditorStyle.shelf_header_button(options)
	options.hide()
	shelf_title.add_child(options)
	options.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	options.offset_left = -96
	options.offset_right = -48

static func _refresh_object_identity(editor: Node, browse: Button, status: HBoxContainer, selected: bool, placing: bool) -> void:
	var canvas: EditorCanvas = editor.editor_state.canvas
	var group_count: int = canvas.object_indices().size() if selected else 0
	var road_count: int = canvas.selected_roads.size()
	var object: Dictionary = editor.editor_state.document.objects[canvas.selected_object] if group_count > 0 else {}
	var kind: String = str(object.kind) if not object.is_empty() else canvas.stamp_kind if placing else ""
	var biome: String = editor.editor_state.object_browser.biome
	if kind == "jump":
		var profile: String = JumpProfiles.id(object) if selected else canvas.stamp_jump_profile
		kind = CreatorCatalog.jump_asset(profile,biome)
	var color: String = str(object.get("color",ContainerPaint.DEFAULT)) if selected else canvas.stamp_container_color
	var title: Label = status.get_node("ObjectDockName")
	var hint: Label = status.get_node("ObjectDockHint")
	title.text = GameText.message("Browse objects" if kind.is_empty() else "Objects" if group_count > 1 else CreatorCatalog.label(kind))
	hint.text = "" if selected else GameText.message("Drag to select" if kind.is_empty() else "Draw to place" if canvas.mode == "run" else "Tap to place")
	if group_count > 1: title.text = GameText.message("%d selected") % group_count
	if road_count > 0:
		title.text = GameText.plural("{count} road","{count} roads",road_count)
		if group_count > 0: title.text = GameText.plural("{count} object","{count} objects",group_count)+" + "+title.text
	hint.visible = not hint.text.is_empty()
	status.get_node("ObjectDockStatusDivider").visible = hint.visible
	browse.tooltip_text = GameText.message("Browse objects")
	browse.accessibility_name = browse.tooltip_text if kind.is_empty() else browse.tooltip_text+" · "+title.text
	var highlighted: bool = selected or placing
	if browse.get_meta("highlighted",false) != highlighted:
		browse.set_meta("highlighted",highlighted)
		EditorStyle.dock_button(browse,"shelf",highlighted)
	if group_count != 1 and not placing: kind = ""
	var key: Array = [kind,biome,color if kind == "container" else ""]
	if key == browse.get_meta("preview_key",[]): return
	browse.set_meta("preview_key",key)
	var previous: Control = browse.find_child("ObjectDockPreview",false,false)
	if previous != null:
		browse.remove_child(previous)
		previous.queue_free()
	var preview: Control
	if kind.is_empty():
		var graphic := TextureRect.new()
		graphic.texture = EditorButton.ILLUSTRATIONS["objects"]
		graphic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		graphic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview = graphic
	else:
		var thumbnail: ObjectThumbnail = ObjectThumbnail.preview(kind,biome,key[2],true)
		EditorStyle.transparent_button(thumbnail)
		thumbnail.focus_mode = Control.FOCUS_NONE
		preview = thumbnail
	preview.name = "ObjectDockPreview"
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	browse.add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview.offset_left = 4; preview.offset_right = -4
	preview.offset_top = 4; preview.offset_bottom = -4

static func set_picker(editor: Node, opened: bool, rebuild: bool = true) -> void:
	if not is_instance_valid(editor.editor_state.canvas): return
	var overlay: Control = editor.mount.get_node_or_null("EditorOverlay")
	if overlay == null: return
	editor.editor_state.canvas.cancel_gesture(false)
	if opened:
		editor.editor_state.canvas.navigation_override = false
		editor.editor_state.tools_panel.hide()
		editor.editor_state.object_property = ""
	overlay.set_meta("object_picker_open",opened)
	if rebuild: editor.run_build_editor_tools()

static func bridge_style_button(editor: Node, style: String) -> Button:
	var label: String = GameText.message(RoadPieces.CATALOG.BRIDGE_STYLES[style])
	var button: Button = EditorStyle.button(label,set_bridge_picker.bind(editor,true))
	button.name = "BridgeStyle"
	button.custom_minimum_size = Vector2(136,56)
	button.set_meta("bridge_style",style)
	EditorStyle.dock_value(button,GameText.message("Bridge style"))
	return button

static func set_bridge_picker(editor: Node, opened: bool) -> void:
	var dock: Control = editor.mount.get_node_or_null("EditorOverlay/EditorToolDock")
	var body: Control = dock.find_child("EditorDockBody",true,false)
	var picker: Control = dock.find_child("BridgeStylePicker",true,false)
	var button: Control = body.find_child("BridgeStyle",true,false)
	if opened:
		if button == null: return
		editor.editor_state.canvas.cancel_gesture(false)
		editor.editor_state.tools_panel.hide()
		editor.editor_state.map_panel.hide()
		picker.show_selection(button.get_meta("bridge_style"))
	else: picker.hide()
	body.visible = not opened
	dock.find_child("EditorShelfTitle",true,false).visible = not opened
	dock.find_child("EditorShelfDivider",true,false).visible = not opened
	editor.editor_state.canvas.tool_picker_open = opened
	request_arrange(editor)

static func selection_changed(editor: Node) -> void:
	if is_instance_valid(editor.editor_state.canvas) and editor.editor_state.canvas.mode == "objects" and editor.editor_state.canvas.has_map_selection():
		var overlay: Control = editor.mount.get_node_or_null("EditorOverlay")
		if overlay != null: overlay.set_meta("object_picker_open",false)
	editor.run_build_editor_tools()

static func refresh(editor: Node, category: String) -> void:
	var dock: Control = editor.mount.get_node_or_null("EditorOverlay/EditorToolDock")
	if dock == null: return
	var overlay: Control = editor.mount.get_node_or_null("EditorOverlay")
	var objects: bool = category == "objects"
	if not objects: overlay.set_meta("object_picker_open",false)
	var picker: bool = objects and bool(overlay.get_meta("object_picker_open",false))
	var bridge_picker: Control = dock.find_child("BridgeStylePicker",true,false)
	var bridge_button: Button = editor.editor_state.context.find_child("BridgeStyle",false,false)
	var bridge_open: bool = category == "road" and bridge_picker.visible and bridge_button != null
	if not bridge_open: bridge_picker.hide()
	var canvas: EditorCanvas = editor.editor_state.canvas
	canvas.tool_picker_open = picker or bridge_open
	var selected: bool = canvas.mode == "objects" and canvas.has_map_selection()
	var group: bool = selected and (not canvas.selected_roads.is_empty() or canvas.object_indices().size() > 1)
	var placing: bool = canvas.mode in ["place","run"]
	var adjusting: bool = objects and editor.editor_state.object_property != ""
	var active: bool = objects and not picker and (selected or placing)
	var body: Control = dock.find_child("EditorDockBody",true,false)
	var browse: Button = body.get_node("EditorBrowseObjects")
	var shelf_title: Label = dock.find_child("EditorShelfTitle",true,false)
	var browser: ObjectBrowser = editor.editor_state.object_browser
	var map_tools: PanelContainer = overlay.get_node("ObjectMapTools")
	var on_map: bool = active and selected and not group
	var destination: Control = map_tools.get_child(0) if on_map else body
	var property_scroll: ScrollContainer = editor.editor_state.object_controls.get_parent()
	property_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE if on_map and not adjusting else Control.MOUSE_FILTER_STOP
	for control: Control in [editor.editor_state.object_controls_panel,editor.editor_state.palette]:
		if control.get_parent() == destination: continue
		control.reparent(destination)
		_reset(control)
	if not on_map:
		body.move_child(editor.editor_state.object_controls_panel,1)
		body.move_child(editor.editor_state.palette,2)
		map_tools.hide()
	var options: Button = shelf_title.get_node("ObjectSelectionOptions")
	options.visible = selected and active and canvas.selected_roads.is_empty() and (not group or canvas.multi_select)
	options.set_pressed_no_signal(options.visible and editor.editor_state.object_property == "actions")
	browser.visible = picker
	shelf_title.text = GameText.message(str(editor.editor_state.mode_buttons[category].text))
	shelf_title.visible = not picker and not bridge_open
	dock.find_child("EditorShelfDivider",true,false).visible = shelf_title.visible
	body.visible = not picker and not bridge_open
	var object_status: HBoxContainer = shelf_title.get_node("ObjectDockStatus")
	object_status.visible = objects and not picker
	var close: Button = shelf_title.get_node("ObjectSelectMode")
	close.visible = active
	close.tooltip_text = GameText.message("Clear selection" if group else "Browse objects")
	close.accessibility_name = close.tooltip_text
	browse.visible = object_status.visible and not group
	if object_status.visible: _refresh_object_identity(editor,browse,object_status,selected,placing)
	editor.editor_state.object_controls_panel.visible = active
	editor.editor_state.palette.visible = not objects or (on_map and not adjusting and editor.editor_state.context.get_child_count() > 0)
	var surface_toolbar: Control = editor.editor_state.surface_toolbar
	var brush_in_header: bool = category == "paint" and canvas.paint_mode != "area"
	var surface_parent: Control = shelf_title if brush_in_header else body
	if surface_toolbar.get_parent() != surface_parent:
		surface_toolbar.reparent(surface_parent)
		_reset(surface_toolbar)
	surface_toolbar.visible = category == "paint"
	body.get_node("DockToolDivider").visible = category == "paint" and not brush_in_header
	if objects:
		for button: EditorButton in editor.editor_state.context.get_children():
			button.custom_minimum_size = Vector2(66,52)
			button.compact = true
			button.focus_mode = Control.FOCUS_ALL
			EditorStyle.dock_button(button,"danger" if button.glyph == "trash" else "quiet")
	else:
		_compact_controls(editor.editor_state.palette)
		if category == "paint": _compact_controls(surface_toolbar)
		if brush_in_header:
			EditorStyle.shelf_header_button(surface_toolbar.find_child("SurfacePlacementModes",true,false) as Button,"tile")
			surface_toolbar.find_child("BrushSizeSlider",true,false).custom_minimum_size.y = EditorStyle.SHELF_HEADER_HEIGHT
			surface_toolbar.find_child("SurfaceOptions",true,false).custom_minimum_size.y = EditorStyle.SHELF_HEADER_HEIGHT
			surface_toolbar.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
		var road_catalog: bool = category == "road" and canvas.selected_piece < 0 and canvas.ghost.is_empty()
		for control: Control in editor.editor_state.context.get_children():
			if control is not EditorButton: continue
			if road_catalog or (category == "paint" and control.glyph.begins_with("terrain_")):
				_style_shelf_art(control)
	var detail: Label = shelf_title.get_node("EditorShelfContext")
	detail.text = ""
	if category == "paint":
		detail.text = GameText.message("Puddle") if canvas.mode == "place" else GameText.message(preload("res://editor/surface_labels.gd").title(canvas.brush_surface,browser.biome))
	elif category == "road":
		var kind: String = str(canvas.ghost.get("kind",""))
		if kind.is_empty() and canvas.selected_piece >= 0 and canvas.selected_piece < editor.editor_state.document.pieces.size():
			kind = str(editor.editor_state.document.pieces[canvas.selected_piece].kind)
		if not kind.is_empty(): detail.text = GameText.message(preload("res://editor/road_piece_catalog.gd").title(kind))
	EditorStyle.menu_tree(editor.editor_state.inspector)
	var commands: ScrollContainer = editor.editor_state.map_panel.find_child("EditorMenuScroll",true,false)
	if commands != null and commands.get_child_count() > 0 and not editor.editor_state.map_panel.has_meta("strip_source"): EditorStyle.menu_tree(commands.get_child(0))
	Strip.refresh(editor.editor_state.tools_panel)
	for key: String in editor.editor_state.mode_buttons:
		EditorStyle.dock_button(editor.editor_state.mode_buttons[key],"shelf",key == category)
	editor.editor_state.status.tooltip_text = editor.editor_state.status.text
	request_arrange(editor)

static func request_arrange(editor: Node) -> void:
	if not is_instance_valid(editor.editor_state.canvas) or editor.editor_state.canvas.has_meta("layout_pending"): return
	var canvas: EditorCanvas = editor.editor_state.canvas
	canvas.set_meta("layout_pending",true)
	_arrange_canvas.call_deferred(editor,canvas.get_instance_id())

static func _arrange_canvas(editor: Node, canvas_id: int) -> void:
	if not is_instance_valid(editor) or not is_instance_valid(editor.editor_state.canvas) or editor.editor_state.canvas.get_instance_id() != canvas_id: return
	editor.editor_state.canvas.remove_meta("layout_pending")
	arrange(editor)

static func arrange(editor: Node) -> void:
	if not is_instance_valid(editor) or not is_instance_valid(editor.editor_state.canvas) or not is_instance_valid(editor.mount): return
	var overlay: Control = editor.mount.get_node_or_null("EditorOverlay")
	var dock: PanelContainer = editor.mount.get_node_or_null("EditorOverlay/EditorToolDock")
	var header: PanelContainer = editor.mount.get_node_or_null("EditorOverlay/EditorTopBar")
	if overlay == null or dock == null or header == null: return
	var document: Button = header.find_child("EditorDocumentName",true,false)
	var header_room: float = overlay.size.x + header.offset_right - header.offset_left
	var fixed_header_width: float = header.get_combined_minimum_size().x - document.get_combined_minimum_size().x
	document.custom_minimum_size.x = clampf(header_room-fixed_header_width,96,200)
	var heading: Control = dock.find_child("EditorDockHeading",true,false)
	var feedback_panel: PanelContainer = heading.get_parent()
	var canvas: EditorCanvas = editor.editor_state.canvas
	var move_start: Control = heading.get_node("MoveBlockedStart")
	move_start.visible = canvas.mode == "objects" and canvas.selected_object >= 0 and canvas.issue_marker != Vector2.INF
	var feedback: bool = editor.editor_state.canvas.navigation_override or editor.editor_state.hint_active or editor.editor_state.save_error != OK
	editor.editor_state.status.visible = feedback
	if not feedback: editor.editor_state.status.reset_size()
	heading.visible = feedback or editor.editor_state.loading.visible or move_start.visible
	feedback_panel.visible = heading.visible
	feedback_panel.offset_top = feedback_panel.offset_bottom - feedback_panel.get_combined_minimum_size().y
	var height: float = dock.get_combined_minimum_size().y
	dock.offset_top = -12-height
	var rail: Control = editor.mount.get_node_or_null("EditorOverlay/EditorRailPanel")
	if rail != null:
		var rail_room: float = dock.position.y-header.offset_bottom-16
		var rail_chrome: float = rail.get_theme_stylebox("panel").get_minimum_size().y+12
		var target_height: float = clampf(floorf((rail_room-rail_chrome)/3),48,62)
		for button: EditorButton in editor.editor_state.mode_buttons.values():
			button.custom_minimum_size.y = target_height
			button.compact = target_height < 68
			button.queue_redraw()
		rail.size = rail.get_combined_minimum_size()
		var middle: float = (header.offset_bottom+dock.position.y)*0.5
		rail.position.y = middle-rail.size.y*0.5
	var body: Control = dock.find_child("EditorDockBody",true,false)
	# Use the intended viewport width, never an overflowing container's size.
	var available: float = maxf(200,overlay.size.x-32-dock.get_theme_stylebox("panel").get_minimum_size().x)
	var shelf_title: Label = dock.find_child("EditorShelfTitle",true,false)
	var detail: Label = shelf_title.get_node("EditorShelfContext")
	var brush_toolbar: Control = editor.editor_state.surface_toolbar
	var detail_margin: float = 122.0
	if brush_toolbar.get_parent() == shelf_title:
		var brush_width: float = brush_toolbar.get_combined_minimum_size().x
		brush_toolbar.offset_left = -brush_width
		detail_margin = maxf(detail_margin,brush_width + 12)
	detail.offset_left = detail_margin
	detail.offset_right = -detail_margin
	detail.visible = available >= 2*detail_margin + 44
	if editor.editor_state.context.has_node("BridgeStyle"):
		for control: Control in editor.editor_state.context.get_children():
			if control is not EditorButton: continue
			control.clip_text = true
			var caption: String = GameText.message(control.caption)
			var caption_width: float = EditorStyle.FONT.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
			control.custom_minimum_size.x = maxf(66 if available < 1000 else 80,caption_width+10)
	var palette_width: float = editor.editor_state.context.get_combined_minimum_size().x if editor.editor_state.palette.visible else 0.0
	var map_tools: PanelContainer = overlay.get_node("ObjectMapTools")
	var row: Control = editor.editor_state.object_controls_panel.get_parent()
	if row != body:
		available = editor.run_editor_fit_area().size.x - map_tools.get_theme_stylebox("panel").get_minimum_size().x
	var fixed: float = 0
	var count: int = 0
	for child: Control in row.get_children():
		if not child.visible: continue
		count += 1
		if child not in [editor.editor_state.palette,editor.editor_state.object_controls_panel]: fixed += child.get_combined_minimum_size().x
	var room: float = available-fixed-maxi(0,count-1)*row.get_theme_constant("separation")
	if editor.editor_state.object_controls_panel.visible:
		var property_scroll: ScrollContainer = editor.editor_state.object_controls.get_parent()
		property_scroll.custom_minimum_size.x = minf(editor.editor_state.object_controls.get_combined_minimum_size().x,maxf(140,room-palette_width))
		editor.editor_state.object_controls.size_flags_horizontal = Control.SIZE_FILL
		room -= property_scroll.custom_minimum_size.x
	if editor.editor_state.palette.visible:
		var scroll: ScrollContainer = editor.editor_state.context.get_parent()
		scroll.custom_minimum_size.x = minf(palette_width,maxf(140,room))
		editor.editor_state.palette.size_flags_horizontal = Control.SIZE_FILL
	if row == body: editor.editor_state.object_browser.set_available_width(available)
	_place_object_tools(editor,map_tools)
	var brush_scroll: ScrollContainer = editor.editor_state.tools_panel.find_child("EditorMenuScroll",true,false)
	fit_menu_panel(overlay,editor.editor_state.tools_panel,brush_scroll,editor.editor_state.inspector)
	var map_scroll: ScrollContainer = editor.editor_state.map_panel.find_child("EditorMenuScroll",true,false)
	if map_scroll != null and map_scroll.get_child_count() > 0:
		fit_menu_panel(overlay,editor.editor_state.map_panel,map_scroll,map_scroll.get_child(0))
	update_document_name(editor)
	editor.editor_state.canvas.queue_redraw()

static func _place_object_tools(editor: Node, panel: PanelContainer) -> void:
	var canvas: EditorCanvas = editor.editor_state.canvas
	if not is_instance_valid(canvas) or not panel.is_inside_tree(): return
	var index: int = canvas.selected_object
	if canvas.mode != "objects" or index < 0 or index >= editor.editor_state.document.objects.size() or not panel.is_ancestor_of(editor.editor_state.object_controls_panel) or canvas.tool_picker_open or canvas.navigation_override or canvas.active_pointer != -99 or editor.editor_state.map_panel.visible:
		panel.hide()
		return
	var overlay: Control = panel.get_parent()
	var to_overlay: Transform2D = overlay.get_global_transform().affine_inverse() * canvas.get_global_transform()
	var canvas_area: Rect2 = editor.run_editor_fit_area()
	var area: Rect2 = to_overlay * canvas_area
	var zoom: float = canvas.scale_factor()
	var ruler: Rect2 = EditorCanvas.ScaleGuide.ruler_rect(canvas_area,EditorCanvas.ScaleGuide.interval_metres(zoom)*zoom)
	if ruler.has_area(): ruler = (to_overlay * ruler).grow(6)
	var feedback: Control = overlay.find_child("EditorShelfFeedback",true,false)
	if feedback.is_visible_in_tree():
		area.end.y = minf(area.end.y,feedback.get_global_rect().position.y-overlay.get_global_rect().position.y-6)
	var panel_size: Vector2 = panel.get_combined_minimum_size()
	if area.size.x < panel_size.x or area.size.y < panel_size.y:
		panel.hide()
		return
	var actions: bool = editor.editor_state.object_property == "actions"
	var points: PackedVector2Array = CreatorObjects.outline(editor.editor_state.document.objects[index])
	var bounds := Rect2(to_overlay * canvas.to_screen(points[0]),Vector2.ZERO)
	for point: Vector2 in points: bounds = bounds.expand(to_overlay * canvas.to_screen(point))
	if not actions and not area.intersects(bounds.grow(4)):
		panel.hide()
		return
	# Keep the pickup area clear for small props and size handles.
	var center: Vector2 = bounds.get_center()
	bounds = bounds.merge(Rect2(center-Vector2(22,22),Vector2(44,44))).grow(12)
	var positions: Array[Vector2] = [
		Vector2(center.x-panel_size.x*0.5,bounds.end.y),
		Vector2(center.x-panel_size.x*0.5,bounds.position.y-panel_size.y),
		Vector2(bounds.end.x,center.y-panel_size.y*0.5),
		Vector2(bounds.position.x-panel_size.x,center.y-panel_size.y*0.5)
	]
	if actions:
		var options: Control = overlay.find_child("ObjectSelectionOptions",true,false)
		var left: float = options.get_global_rect().end.x-overlay.get_global_rect().position.x-panel_size.x
		var bottom: float = area.end.y-panel_size.y
		positions = [
			Vector2(left,bottom),
			Vector2(maxf(left,bounds.end.x),bottom),
			Vector2(left,ruler.position.y-panel_size.y if ruler.has_area() else area.position.y),
			Vector2(bounds.position.x-panel_size.x,bottom)
		]
	var nearby_props := PackedVector2Array()
	if editor.editor_state.object_property.is_empty():
		for neighbor: int in range(editor.editor_state.document.objects.size()):
			if neighbor == index: continue
			var point: Array = editor.editor_state.document.objects[neighbor].position
			var anchor: Vector2 = to_overlay * canvas.to_screen(Vector2(point[0],point[1]))
			if area.has_point(anchor): nearby_props.append(anchor)
	var best: Vector2
	var overlap: float = INF
	var obscured_props: int = 0
	var ruler_overlap: float = INF
	for candidate: Vector2 in positions:
		var at: Vector2 = candidate.clamp(area.position,area.end-panel_size)
		var rect := Rect2(at,panel_size)
		var covered: float = rect.intersection(bounds).get_area()
		if covered > overlap: continue
		var obscured: int = 0
		for point: Vector2 in nearby_props:
			if rect.has_point(point): obscured += 1
		var ruler_covered: float = rect.intersection(ruler).get_area() if ruler.has_area() else 0.0
		if covered == overlap and (obscured > obscured_props or (obscured == obscured_props and ruler_covered >= ruler_overlap)): continue
		best = at
		overlap = covered
		obscured_props = obscured
		ruler_overlap = ruler_covered
		if is_zero_approx(overlap) and obscured_props == 0 and is_zero_approx(ruler_overlap): break
	panel.size = panel_size
	panel.position = best
	panel.show()

static func dismiss_layer(editor: Node) -> bool:
	# Dismiss one layer; do not also cancel the selection underneath it.
	for panel: Control in [editor.editor_state.tools_panel,editor.editor_state.map_panel]:
		if panel.visible:
			panel.hide()
			return true
	var overlay: Control = editor.mount.get_node_or_null("EditorOverlay")
	var bridge_picker: Control = overlay.find_child("BridgeStylePicker",true,false) if overlay != null else null
	if bridge_picker != null and bridge_picker.is_visible_in_tree():
		set_bridge_picker(editor,false)
		return true
	if overlay != null and bool(overlay.get_meta("object_picker_open",false)):
		set_picker(editor,false)
		return true
	if editor.editor_state.object_property != "":
		editor.editor_state.object_property = ""
		editor.run_build_editor_tools()
		return true
	return false

static func update_document_name(editor: Node) -> void:
	if not is_instance_valid(editor.mount): return
	var title: Label = editor.mount.find_child("TrackName",true,false)
	if title == null: return
	var name: String = str(editor.editor_state.document.get("name",""))
	var unnamed: bool = name.strip_edges().is_empty() or (name == "My circuit" and editor.editor_state.saved_snapshot.is_empty())
	title.text = GameText.message("New track") if unnamed else name
	title.get_parent().tooltip_text = title.text+" / "+GameText.message("Rename track")

static func _compact_controls(parent: Node) -> void:
	for control: Node in parent.get_children():
		if control.has_meta("bridge_style"): continue
		if control is EditorButton:
			control.compact = true
			control.custom_minimum_size.y = 56 if not control.caption.is_empty() else 48
			if control.glyph in EditorButton.ROAD_ACTIONS:
				control.custom_minimum_size = Vector2(maxf(control.custom_minimum_size.x,80),EditorStyle.SHELF_CARD_SIZE.y)
			if control.glyph.begins_with("terrain_"):
				control.custom_minimum_size.x = maxf(76,EditorStyle.FONT.get_string_size(GameText.message(control.caption),HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+20)
		elif control is OptionButton: control.custom_minimum_size.y = 56
		if control is Button: EditorStyle.dock_button(control,"tile" if control.button_pressed or control is OptionButton else "quiet",control.button_pressed)
		if control is Label: control.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if control is OptionButton: EditorStyle.popup(control.get_popup())
		_compact_controls(control)

static func _style_shelf_art(button: EditorButton) -> void:
	button.caption = ""
	button.clip_text = true
	button.tooltip_text = GameText.message(button.text)
	button.accessibility_name = button.tooltip_text
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = EditorStyle.SHELF_CARD_SIZE
	EditorStyle.dock_button(button,"shelf",button.button_pressed)

static func install_menu_panel(panel: PanelContainer, content: Control, _title: String) -> void:
	Strip.install(panel,content)

static func fit_menu_panel(overlay: Control, panel: PanelContainer, scroll: ScrollContainer, content: Control) -> void:
	if is_instance_valid(panel) and panel.has_meta("strip_source"):
		Strip.fit(overlay,panel)
		return
	if not is_instance_valid(panel) or not is_instance_valid(scroll): return
	var header: Control = overlay.get_node_or_null("EditorTopBar")
	var dock: Control = overlay.get_node_or_null("EditorToolDock")
	if header == null or dock == null: return
	var top: float = header.position.y+header.size.y+8
	var bottom: float = dock.position.y-8
	var chrome: float = panel.get_combined_minimum_size().y-scroll.get_combined_minimum_size().y
	scroll.custom_minimum_size.x = 288 if panel.name == "EditorTools" else 232
	scroll.custom_minimum_size.y = minf(content.get_combined_minimum_size().y,maxf(48,bottom-top-chrome))
	panel.position.y = top
	panel.size.y = panel.get_combined_minimum_size().y
