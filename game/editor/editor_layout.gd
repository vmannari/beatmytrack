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
	var heading := HBoxContainer.new()
	heading.name = "EditorDockHeading"
	heading.add_theme_constant_override("separation",14)
	column.add_child(heading)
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
	body.add_theme_constant_override("separation",8)
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tool_column.add_child(body)
	_install_object_identity(editor,body)
	var object_divider: VSeparator = EditorStyle.dock_divider()
	object_divider.name = "ObjectDockDivider"
	body.add_child(object_divider)
	editor.editor_state.object_controls_panel.reparent(body); _reset(editor.editor_state.object_controls_panel)
	editor.editor_state.object_controls_panel.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	var snap_slot := HBoxContainer.new()
	snap_slot.name = "ObjectDockSnap"
	snap_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	body.add_child(snap_slot)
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
	var spring := Control.new()
	spring.name = "ObjectDockSpring"
	spring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spring.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(spring)
	body.move_child(spring,palette.get_index())
	var tool_divider: VSeparator = EditorStyle.dock_divider()
	tool_divider.name = "DockToolDivider"
	body.add_child(tool_divider)
	var workflow := HBoxContainer.new()
	workflow.name = "ObjectWorkflow"
	workflow.add_theme_constant_override("separation",6)
	workflow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	body.add_child(workflow)
	editor.editor_state.object_controls.workflow = workflow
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
	editor.editor_state.object_browser.reparent(tool_column); _reset(editor.editor_state.object_browser)
	editor.editor_state.object_browser.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	editor.editor_state.object_browser.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor.editor_state.object_browser.close_requested.connect(set_picker.bind(editor,false))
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
	for panel: Control in [header,dock]: panel.minimum_size_changed.connect(arrange.bind(editor))
	overlay.resized.connect(arrange.bind(editor))
	set_picker(editor,false,false)
	arrange.call_deferred(editor)

static func _install_object_identity(editor: Node, body: HBoxContainer) -> void:
	var browse: Button = EditorStyle.button("",set_picker.bind(editor,true))
	browse.name = "EditorBrowseObjects"
	browse.custom_minimum_size = Vector2(224,58)
	browse.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	EditorStyle.dock_button(browse)
	body.add_child(browse)
	var title: Label = EditorStyle.dock_label("",21,EditorStyle.INK,EditorStyle.DOCK_TITLE)
	title.name = "ObjectDockName"
	var hint: Label = EditorStyle.dock_label("",14,EditorStyle.MUTED)
	hint.name = "ObjectDockHint"
	for label: Label in [title,hint]:
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		browse.add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		label.offset_left = 65; label.offset_right = -27
		label.offset_top = 5 if label == title else 29
		label.offset_bottom = 29 if label == title else 50
	var arrow := EditorButton.new()
	arrow.glyph = "next"
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.focus_mode = Control.FOCUS_NONE
	arrow.modulate = EditorStyle.MUTED
	EditorStyle.transparent_button(arrow)
	browse.add_child(arrow)
	arrow.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	arrow.offset_left = -28; arrow.offset_right = -6
	arrow.scale = Vector2(0.7,0.7)
	arrow.pivot_offset = Vector2(10,29)

static func _refresh_object_identity(editor: Node, browse: Button, selected: bool, placing: bool) -> void:
	var canvas: EditorCanvas = editor.editor_state.canvas
	var group_count: int = canvas.object_indices().size() if selected else 0
	var object: Dictionary = editor.editor_state.document.objects[canvas.selected_object] if selected else {}
	var kind: String = str(object.kind) if selected else canvas.stamp_kind if placing else ""
	var biome: String = editor.editor_state.object_browser.biome
	if kind == "jump":
		var profile: String = JumpProfiles.id(object) if selected else canvas.stamp_jump_profile
		kind = CreatorCatalog.jump_asset(profile,biome)
	var color: String = str(object.get("color",ContainerPaint.DEFAULT)) if selected else canvas.stamp_container_color
	var title: Label = browse.get_node("ObjectDockName")
	var hint: Label = browse.get_node("ObjectDockHint")
	title.text = GameText.message("Browse objects" if kind.is_empty() else "Objects" if group_count > 1 else CreatorCatalog.label(kind))
	hint.text = GameText.message("Select on the track" if kind.is_empty() else "Selected" if selected else "Draw to place" if canvas.mode == "run" else "Tap to place")
	if group_count > 1: hint.text = GameText.message("%d selected") % group_count
	browse.tooltip_text = GameText.message("Browse objects")
	browse.accessibility_name = browse.tooltip_text if kind.is_empty() else browse.tooltip_text+" · "+title.text+" · "+hint.text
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
		var thumbnail: ObjectThumbnail = ObjectThumbnail.preview(kind,biome,key[2])
		EditorStyle.transparent_button(thumbnail)
		thumbnail.focus_mode = Control.FOCUS_NONE
		preview = thumbnail
	preview.name = "ObjectDockPreview"
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	browse.add_child(preview)
	preview.position = Vector2(5,4)
	preview.size = Vector2(57,50)

static func set_picker(editor: Node, opened: bool, rebuild: bool = true) -> void:
	if not is_instance_valid(editor.editor_state.canvas): return
	var overlay: Control = editor.mount.find_child("EditorOverlay",true,false)
	if overlay == null: return
	editor.editor_state.canvas.cancel_gesture(false)
	if opened:
		editor.editor_state.canvas.navigation_override = false
		editor.editor_state.tools_panel.hide()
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
	var dock: Control = editor.mount.find_child("EditorToolDock",true,false)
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
	editor.editor_state.canvas.tool_picker_open = opened
	arrange.call_deferred(editor)

static func selection_changed(editor: Node) -> void:
	if is_instance_valid(editor.editor_state.canvas) and editor.editor_state.canvas.mode == "objects" and editor.editor_state.canvas.selected_object >= 0:
		var overlay: Control = editor.mount.find_child("EditorOverlay",true,false)
		if overlay != null: overlay.set_meta("object_picker_open",false)
	editor.run_build_editor_tools()

static func refresh(editor: Node, category: String) -> void:
	var dock: Control = editor.mount.find_child("EditorToolDock",true,false)
	if dock == null: return
	var overlay: Control = editor.mount.find_child("EditorOverlay",true,false)
	var objects: bool = category == "objects"
	if not objects: overlay.set_meta("object_picker_open",false)
	var picker: bool = objects and bool(overlay.get_meta("object_picker_open",false))
	var bridge_picker: Control = dock.find_child("BridgeStylePicker",true,false)
	var bridge_button: Button = editor.editor_state.context.find_child("BridgeStyle",false,false)
	var bridge_open: bool = category == "road" and bridge_picker.visible and bridge_button != null
	if not bridge_open: bridge_picker.hide()
	var canvas: EditorCanvas = editor.editor_state.canvas
	canvas.tool_picker_open = picker or bridge_open
	var selected: bool = canvas.mode == "objects" and canvas.selected_object >= 0 and canvas.selected_object < editor.editor_state.document.objects.size()
	var placing: bool = canvas.mode in ["place","run"]
	var adjusting: bool = objects and editor.editor_state.object_property != ""
	var active: bool = objects and not picker and (selected or placing)
	var body: Control = dock.find_child("EditorDockBody",true,false)
	var browse: Button = body.get_node("EditorBrowseObjects")
	var workflow: HBoxContainer = body.get_node("ObjectWorkflow")
	var snap_slot: HBoxContainer = body.get_node("ObjectDockSnap")
	var browser: ObjectBrowser = editor.editor_state.object_browser
	var snap_parent: Control = snap_slot if active and not adjusting else browser.snap_slot
	if browser.snapping.get_parent() != snap_parent: browser.snapping.reparent(snap_parent)
	snap_slot.visible = snap_parent == snap_slot
	browser.visible = picker
	body.visible = not picker and not bridge_open
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL if objects and not adjusting else Control.SIZE_SHRINK_CENTER
	body.get_node("ObjectDockSpring").visible = objects and not adjusting
	browse.visible = objects and not picker and not adjusting
	if browse.visible: _refresh_object_identity(editor,browse,selected,placing)
	body.get_node("ObjectDockDivider").visible = browse.visible and active
	workflow.visible = active and not adjusting and workflow.get_child_count() > 0
	editor.editor_state.object_controls_panel.visible = active
	editor.editor_state.palette.visible = not objects or (active and selected and not adjusting)
	editor.editor_state.surface_toolbar.visible = category == "paint"
	body.get_node("DockToolDivider").visible = category == "paint" or (workflow.visible and selected)
	var object_menu_anchor: Control
	if objects:
		for button: EditorButton in editor.editor_state.context.get_children():
			if button.get_meta("workflow_secondary",false):
				button.reparent(editor.editor_state.inspector)
				continue
			button.custom_minimum_size = Vector2(66,52)
			button.compact = true
			button.focus_mode = Control.FOCUS_ALL
			EditorStyle.dock_button(button,"danger" if button.glyph == "trash" else "quiet")
		if active and selected and not adjusting:
			object_menu_anchor = editor.editor_state.context.find_child("ObjectOptions",false,false)
	else:
		_compact_controls(editor.editor_state.palette)
		_compact_controls(editor.editor_state.surface_toolbar)
	EditorStyle.menu_tree(editor.editor_state.inspector)
	var commands: ScrollContainer = editor.editor_state.map_panel.find_child("EditorMenuScroll",true,false)
	if commands != null and commands.get_child_count() > 0 and not editor.editor_state.map_panel.has_meta("strip_source"): EditorStyle.menu_tree(commands.get_child(0))
	if object_menu_anchor == null and editor.editor_state.tools_panel.has_meta("object_menu_anchor"):
		editor.editor_state.tools_panel.remove_meta("object_menu_anchor")
		if objects: editor.editor_state.tools_panel.hide()
	if object_menu_anchor != null: editor.editor_state.tools_panel.set_meta("object_menu_anchor",object_menu_anchor)
	Strip.refresh(editor.editor_state.tools_panel)
	Strip.refresh(editor.editor_state.map_panel)
	for key: String in editor.editor_state.mode_buttons:
		EditorStyle.card(editor.editor_state.mode_buttons[key],key == category)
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
	if editor.editor_state.context.has_node("BridgeStyle"):
		for control: Control in editor.editor_state.context.get_children():
			if control is not EditorButton: continue
			control.clip_text = true
			var caption: String = GameText.message(control.caption)
			var caption_width: float = EditorStyle.FONT.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
			control.custom_minimum_size.x = maxf(66 if available < 1000 else 80,caption_width+10)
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
	editor.editor_state.object_browser.set_available_width(available)
	var brush_scroll: ScrollContainer = editor.editor_state.tools_panel.find_child("EditorMenuScroll",true,false)
	fit_menu_panel(overlay,editor.editor_state.tools_panel,brush_scroll,editor.editor_state.inspector)
	var map_scroll: ScrollContainer = editor.editor_state.map_panel.find_child("EditorMenuScroll",true,false)
	if map_scroll != null and map_scroll.get_child_count() > 0:
		fit_menu_panel(overlay,editor.editor_state.map_panel,map_scroll,map_scroll.get_child(0))
	update_document_name(editor)
	editor.editor_state.canvas.queue_redraw()

static func dismiss_layer(editor: Node) -> bool:
	# Dismiss one layer; do not also cancel the selection underneath it.
	for panel: Control in [editor.editor_state.tools_panel,editor.editor_state.map_panel]:
		if panel.visible:
			panel.hide()
			return true
	var overlay: Control = editor.mount.find_child("EditorOverlay",true,false)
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
				control.custom_minimum_size = Vector2(maxf(control.custom_minimum_size.x,80),68)
			if control.glyph.begins_with("terrain_"):
				control.custom_minimum_size.x = maxf(76,EditorStyle.FONT.get_string_size(GameText.message(control.caption),HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+20)
		elif control is OptionButton: control.custom_minimum_size.y = 56
		if control is Button: EditorStyle.dock_button(control,"tile" if control.button_pressed or control is OptionButton else "quiet",control.button_pressed)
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
