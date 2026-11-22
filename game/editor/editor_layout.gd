extends RefCounted
const Strip = preload("res://editor/editor_icon_strip.gd")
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
	dock.add_theme_stylebox_override("panel",EditorStyle.workspace_panel())
	overlay.add_child(dock)
	dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	dock.offset_left = 16; dock.offset_right = -16; dock.offset_bottom = -12
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",4)
	dock.add_child(column)
	var heading := HBoxContainer.new()
	heading.name = "EditorDockHeading"
	heading.add_theme_constant_override("separation",14)
	column.add_child(heading)
	var title := Label.new()
	title.name = "EditorDockTitle"
	title.add_theme_font_override("font",EditorStyle.FONT)
	title.add_theme_font_size_override("font_size",18)
	title.add_theme_color_override("font_color",EditorStyle.INK)
	heading.add_child(title)
	title.hide()
	editor.editor_state.status.reparent(heading); _reset(editor.editor_state.status)
	editor.editor_state.status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor.editor_state.status.custom_minimum_size = Vector2(0,22)
	editor.editor_state.status.autowrap_mode = TextServer.AUTOWRAP_OFF
	editor.editor_state.status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	editor.editor_state.status.clip_text = true
	editor.editor_state.status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	editor.editor_state.status.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	editor.editor_state.status.add_theme_color_override("font_color",EditorStyle.MUTED)
	var browse: Button = EditorStyle.button("Objects",func() -> void:
		set_picker(editor,not bool(overlay.get_meta("object_picker_open",false))))
	browse.name = "EditorBrowseObjects"
	browse.custom_minimum_size = Vector2(116,48)
	browse.clip_text = true
	browse.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	EditorStyle.quiet(browse)
	heading.add_child(browse)
	editor.editor_state.save_button.reparent(heading); _reset(editor.editor_state.save_button)
	var workspace := HBoxContainer.new()
	workspace.name = "EditorWorkspace"
	workspace.add_theme_constant_override("separation",12)
	column.add_child(workspace)
	for key: String in editor.editor_state.mode_buttons:
		var button: EditorButton = editor.editor_state.mode_buttons[key]
		button.glyph = {"road":"road","paint":"surfaces","objects":"objects"}[key]
		EditorStyle.card(button)
	var tool_column := VBoxContainer.new()
	tool_column.name = "EditorToolContent"
	tool_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tool_column.add_theme_constant_override("separation",4)
	workspace.add_child(tool_column)
	tool_column.resized.connect(arrange.bind(editor))
	var body := HBoxContainer.new()
	body.name = "EditorDockBody"
	body.add_theme_constant_override("separation",12)
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tool_column.add_child(body)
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
	install_menu_panel(editor.editor_state.tools_panel,editor.editor_state.inspector,"Surfaces")
	var map_scroll: ScrollContainer = editor.editor_state.map_panel.get_child(0)
	install_menu_panel(editor.editor_state.map_panel,map_scroll,"Track")
	editor.editor_state.inspector.minimum_size_changed.connect(func() -> void: arrange.call_deferred(editor))
	editor.editor_state.tools_panel.visibility_changed.connect(func() -> void:
		if editor.editor_state.tools_panel.visible: editor.editor_state.map_panel.hide()
		arrange.call_deferred(editor))
	editor.editor_state.map_panel.visibility_changed.connect(func() -> void:
		if editor.editor_state.map_panel.visible: editor.editor_state.tools_panel.hide()
		arrange.call_deferred(editor))
	editor.editor_state.surface_toolbar.reparent(body); _reset(editor.editor_state.surface_toolbar)
	editor.editor_state.surface_toolbar.size_flags_horizontal = Control.SIZE_FILL
	editor.editor_state.surface_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	editor.editor_state.surface_toolbar.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	editor.editor_state.object_controls_panel.reparent(body); _reset(editor.editor_state.object_controls_panel)
	editor.editor_state.object_controls_panel.size_flags_horizontal = Control.SIZE_FILL
	editor.editor_state.object_controls_panel.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	editor.editor_state.object_browser.reparent(tool_column); _reset(editor.editor_state.object_browser)
	editor.editor_state.object_browser.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	editor.editor_state.object_browser.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Loading is a compact status in the same dock, never a centre-screen card.
	editor.editor_state.loading.reparent(heading); _reset(editor.editor_state.loading)
	editor.editor_state.loading.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	for panel: Control in [header,dock]: panel.minimum_size_changed.connect(arrange.bind(editor))
	overlay.resized.connect(arrange.bind(editor))
	set_picker(editor,false,false)
	arrange.call_deferred(editor)

static func set_picker(editor: Node, opened: bool, rebuild: bool = true) -> void:
	if not is_instance_valid(editor.editor_state.canvas): return
	var overlay: Control = editor.mount.find_child("EditorOverlay",true,false)
	if overlay == null: return
	editor.editor_state.canvas.cancel_gesture(false)
	if opened: editor.editor_state.canvas.navigation_override = false
	overlay.set_meta("object_picker_open",opened)
	if opened: editor.editor_state.object_browser.reveal_current()
	if rebuild: editor.run_build_editor_tools()

static func selection_changed(editor: Node) -> void:
	if is_instance_valid(editor.editor_state.canvas) and editor.editor_state.canvas.mode == "objects" and editor.editor_state.canvas.selected_object >= 0:
		var overlay: Control = editor.mount.find_child("EditorOverlay",true,false)
		if overlay != null: overlay.set_meta("object_picker_open",false)
	editor.run_build_editor_tools()

static func refresh(editor: Node, category: String) -> void:
	var dock: Control = editor.mount.find_child("EditorToolDock",true,false)
	if dock == null: return
	var overlay: Control = editor.mount.find_child("EditorOverlay",true,false)
	var picker: bool = category == "objects" and bool(overlay.get_meta("object_picker_open",false))
	editor.editor_state.object_browser.visible = picker
	var selected: bool = editor.editor_state.canvas.mode == "objects" and editor.editor_state.canvas.selected_object >= 0
	var placing: bool = editor.editor_state.canvas.mode in ["place","run"]
	editor.editor_state.object_controls_panel.visible = category == "objects" and not picker and (selected or placing)
	editor.editor_state.palette.visible = category != "objects" or (not picker and editor.editor_state.canvas.selected_object >= 0)
	editor.editor_state.surface_toolbar.visible = category == "paint"
	var browse: Button = dock.find_child("EditorBrowseObjects",true,false)
	var adjusting: bool = category == "objects" and editor.editor_state.object_property != ""
	browse.visible = category == "objects" and not adjusting
	if adjusting: editor.editor_state.palette.hide()
	browse.text = GameText.message("Close") if picker else GameText.message("Objects")+" ▾"
	browse.custom_minimum_size.x = 64 if picker else 116
	if category == "objects" and not picker:
		var kind: String = str(editor.editor_state.document.objects[editor.editor_state.canvas.selected_object].kind) if selected else editor.editor_state.canvas.stamp_kind
		var label: String = CreatorCatalog.label(kind)
		if kind == "jump":
			var profile: String = JumpProfiles.id(editor.editor_state.document.objects[editor.editor_state.canvas.selected_object]) if selected else editor.editor_state.canvas.stamp_jump_profile
			label = JumpProfiles.label(profile if not profile.is_empty() else JumpProfiles.default_for(str(editor.editor_state.document.theme)))
		browse.text = GameText.message(label)+" ▾" if selected or placing else GameText.message("Objects")+" +"
		browse.tooltip_text = GameText.message("Objects")
	var body: Control = dock.find_child("EditorDockBody",true,false)
	var browse_parent: Control = editor.editor_state.object_browser.find_child("ObjectBrowserNavigation",true,false) if picker else body
	if browse.get_parent() != browse_parent:
		browse.reparent(browse_parent)
		browse_parent.move_child(browse,browse_parent.get_child_count()-1)
	body.visible = not picker
	var title: Label = dock.find_child("EditorDockTitle",true,false)
	if title.get_parent() != body:
		title.reparent(body); _reset(title)
		title.custom_minimum_size.x = 108
		title.clip_text = true
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title.add_theme_font_size_override("font_size",16)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.move_child(title,0)
	title.hide() # The asset/library button identifies the object once.
	title.text = GameText.message({"road":"Road","paint":"Surfaces","objects":"Objects"}[category])
	if category == "objects" and not picker:
		var kind: String = str(editor.editor_state.document.objects[editor.editor_state.canvas.selected_object].kind) if selected else editor.editor_state.canvas.stamp_kind
		title.text = GameText.message(CreatorCatalog.label(kind))
		if selected and editor.editor_state.canvas.object_indices().size() > 1: title.text = GameText.message("Objects")
	if category == "objects":
		if browse.get_parent() == body: body.move_child(browse,0)
		editor.editor_state.object_controls_panel.get_parent().move_child(editor.editor_state.object_controls_panel,1)
		for button: Button in editor.editor_state.context.get_children():
			if button.text == "Palette": button.hide()
			elif button.get_meta("workflow_secondary",false): button.reparent(editor.editor_state.inspector)
			else:
				button.custom_minimum_size = Vector2(64 if not button.caption.is_empty() else 48,56)
				(button as EditorButton).compact = true
				EditorStyle.card(button)
	elif category == "paint":
		for button: Button in editor.editor_state.context.get_children():
			button.custom_minimum_size = Vector2(maxf(76,EditorStyle.FONT.get_string_size(GameText.message(button.text),HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+20),56)
			EditorStyle.card(button,button.button_pressed)
			if button is OptionButton: EditorStyle.popup(button.get_popup())
	_compact_controls(editor.editor_state.object_controls_panel)
	_compact_controls(editor.editor_state.surface_toolbar)
	if category == "road": _compact_controls(editor.editor_state.palette)
	EditorStyle.menu_tree(editor.editor_state.inspector)
	var commands: ScrollContainer = editor.editor_state.map_panel.find_child("EditorMenuScroll",true,false)
	if commands != null and commands.get_child_count() > 0 and not editor.editor_state.map_panel.has_meta("strip_source"): EditorStyle.menu_tree(commands.get_child(0))
	Strip.refresh(editor.editor_state.tools_panel)
	Strip.refresh(editor.editor_state.map_panel)
	for key: String in editor.editor_state.mode_buttons:
		EditorStyle.card(editor.editor_state.mode_buttons[key],key == category)
	EditorStyle.popup((editor.editor_state.object_browser.find_child("ObjectSnap",true,false) as OptionButton).get_popup())
	editor.editor_state.status.tooltip_text = editor.editor_state.status.text
	arrange.call_deferred(editor)

static func arrange(editor: Node) -> void:
	if not is_instance_valid(editor) or not is_instance_valid(editor.editor_state.canvas) or not is_instance_valid(editor.mount): return
	var overlay: Control = editor.mount.find_child("EditorOverlay",true,false)
	var dock: PanelContainer = editor.mount.find_child("EditorToolDock",true,false)
	var header: PanelContainer = editor.mount.find_child("EditorTopBar",true,false)
	if overlay == null or dock == null or header == null: return
	var document: Button = header.find_child("EditorDocumentName",true,false)
	var header_room: float = overlay.size.x + header.offset_right - header.offset_left
	var fixed_header_width: float = header.get_combined_minimum_size().x - document.get_combined_minimum_size().x
	document.custom_minimum_size.x = clampf(header_room-fixed_header_width,96,200)
	var heading: Control = dock.find_child("EditorDockHeading",true,false)
	var feedback: bool = editor.editor_state.canvas.navigation_override or editor.editor_state.hint_active or editor.editor_state.save_error != OK
	editor.editor_state.status.visible = feedback
	if not feedback: editor.editor_state.status.reset_size()
	heading.visible = feedback or editor.editor_state.loading.visible
	var height: float = dock.get_combined_minimum_size().y
	dock.offset_top = -12-height
	var rail: Control = editor.mount.find_child("EditorRailPanel",true,false)
	if rail != null:
		var rail_room: float = dock.position.y-header.offset_bottom-16
		var rail_chrome: float = rail.get_theme_stylebox("panel").get_minimum_size().y+12
		var target_height: float = clampf(floorf((rail_room-rail_chrome)/3),48,76)
		for button: EditorButton in editor.editor_state.mode_buttons.values():
			button.custom_minimum_size.y = target_height
			button.compact = target_height < 68
			button.queue_redraw()
		rail.size.y = rail.get_combined_minimum_size().y
		var middle: float = (header.offset_bottom+dock.position.y)*0.5
		rail.position.y = middle-rail.size.y*0.5
	var body: Control = dock.find_child("EditorDockBody",true,false)
	# Use the intended viewport width, never an overflowing container's size.
	var available: float = maxf(200,overlay.size.x-32-dock.get_theme_stylebox("panel").get_minimum_size().x)
	var palette_width: float = editor.editor_state.context.get_combined_minimum_size().x if editor.editor_state.palette.visible else 0.0
	var fixed: float = 0
	var count: int = 0
	for child: Control in body.get_children():
		if not child.visible: continue
		count += 1
		if child not in [editor.editor_state.palette,editor.editor_state.object_controls_panel]: fixed += child.get_combined_minimum_size().x
	var room: float = available-fixed-maxi(0,count-1)*body.get_theme_constant("separation")
	if editor.editor_state.object_controls_panel.visible:
		var property_scroll: ScrollContainer = editor.editor_state.object_controls.get_parent()
		property_scroll.custom_minimum_size.x = minf(editor.editor_state.object_controls.get_combined_minimum_size().x,maxf(140,room-palette_width))
		editor.editor_state.object_controls.size_flags_horizontal = Control.SIZE_FILL
		room -= property_scroll.custom_minimum_size.x
	if editor.editor_state.palette.visible:
		var scroll: ScrollContainer = editor.editor_state.context.get_parent()
		scroll.custom_minimum_size.x = minf(palette_width,maxf(140,room))
		editor.editor_state.palette.size_flags_horizontal = Control.SIZE_FILL
	var navigation: HBoxContainer = editor.editor_state.object_browser.find_child("ObjectBrowserNavigation",true,false)
	navigation.alignment = BoxContainer.ALIGNMENT_CENTER
	editor.editor_state.object_browser.tiles.alignment = BoxContainer.ALIGNMENT_CENTER
	var brush_scroll: ScrollContainer = editor.editor_state.tools_panel.find_child("EditorMenuScroll",true,false)
	fit_menu_panel(overlay,editor.editor_state.tools_panel,brush_scroll,editor.editor_state.inspector)
	var map_scroll: ScrollContainer = editor.editor_state.map_panel.find_child("EditorMenuScroll",true,false)
	if map_scroll != null and map_scroll.get_child_count() > 0:
		fit_menu_panel(overlay,editor.editor_state.map_panel,map_scroll,map_scroll.get_child(0))
	update_document_name(editor)
	# Keep the same dock width and alignment across tools and selections.
	body.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	editor.editor_state.canvas.queue_redraw()

static func dismiss_layer(editor: Node) -> bool:
	# Dismiss one layer; do not also cancel the selection underneath it.
	for panel: Control in [editor.editor_state.tools_panel,editor.editor_state.map_panel]:
		if panel.visible:
			panel.hide()
			return true
	var overlay: Control = editor.mount.find_child("EditorOverlay",true,false)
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
		if control is EditorButton:
			control.compact = true
			control.custom_minimum_size.y = 56 if not control.caption.is_empty() else 48
			if control.glyph.begins_with("terrain_"):
				control.custom_minimum_size.x = maxf(76,EditorStyle.FONT.get_string_size(GameText.message(control.caption),HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+20)
		elif control is OptionButton: control.custom_minimum_size.y = 56
		if control is BaseButton: EditorStyle.card(control,control.button_pressed)
		if control is Label: control.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if control is OptionButton: EditorStyle.popup(control.get_popup())
		_compact_controls(control)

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
