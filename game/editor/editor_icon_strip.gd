extends RefCounted
## Thin presentation of existing commands. Authoring callbacks stay on the source controls.

class Action extends EditorButton:
	var source: BaseButton
	var strip: PanelContainer
	var choices: PopupMenu
	var _state: Array = []

	func _ready() -> void:
		super._ready()
		pressed.connect(_activate)
		_sync()

	func _process(_delta: float) -> void:
		_sync()

	func _sync() -> void:
		if not is_instance_valid(source):
			disabled = true
			return
		var active: bool = bool(source.get_meta("strip_selected",source.button_pressed))
		var label: String = GameText.message((source as Button).text)
		if not source.tooltip_text.is_empty() and source.tooltip_text != (source as Button).text: label += "\n"+GameText.message(source.tooltip_text)
		if source is OptionButton:
			label = GameText.message("Shape" if source.name == "BrushShape" else "Surfaces")+": "+source.get_item_text(source.selected)
			if source.name == "BrushShape": glyph = "brush_square" if source.selected == 1 else "brush_round"
		var state: Array = [active,source.disabled,label,glyph]
		if state == _state: return
		_state = state
		disabled = source.disabled
		tooltip_text = GameText.message(label)
		accessibility_name = tooltip_text
		if horizontal: EditorStyle.dock_button(self,"quiet",active)
		else: EditorStyle.quiet(self,active)
		queue_redraw()

	func _activate() -> void:
		if not is_instance_valid(source) or source.disabled: return
		if source is OptionButton:
			_open_choices(source)
			return
		if source is CheckButton or source.name == "EditorRaceLighting":
			source.button_pressed = not source.button_pressed
		if strip.name == "EditorMap" and not source is CheckButton and source.name != "EditorRaceLighting": strip.hide()
		if horizontal: strip.hide()
		source.pressed.emit()

	func _open_choices(option: OptionButton) -> void:
		if choices == null:
			choices = PopupMenu.new()
			choices.name = "StripChoices"
			choices.set_meta("menu_popup_custom",true)
			add_child(choices)
			choices.id_pressed.connect(_choose)
		choices.clear()
		for index: int in range(option.item_count):
			choices.add_radio_check_item(option.get_item_text(index),index)
			choices.set_item_checked(index,index == option.selected)
			choices.set_item_disabled(index,option.is_item_disabled(index))
		EditorStyle.popup(choices)
		var extent: Vector2i = Vector2i(choices.get_contents_minimum_size())
		var bounds: Rect2 = get_viewport_rect()
		var anchor: Vector2 = get_global_rect().position
		if not choices.is_embedded():
			bounds = get_viewport().get_screen_transform()*get_viewport_rect()
			anchor = get_screen_position()
		var at: Vector2 = anchor-Vector2(extent.x+8,0)
		at.x = clampf(at.x,bounds.position.x+8,maxf(bounds.position.x+8,bounds.end.x-extent.x-8))
		at.y = clampf(at.y,bounds.position.y+8,maxf(bounds.position.y+8,bounds.end.y-extent.y-8))
		choices.popup(Rect2i(Vector2i(at),extent))

	func _choose(index: int) -> void:
		if not is_instance_valid(source) or not source is OptionButton: return
		choices.hide()
		(source as OptionButton).select(index)
		(source as OptionButton).item_selected.emit(index)

static func install(panel: PanelContainer, content: Control) -> void:
	var model: Control = content.get_child(0) if content is ScrollContainer else content
	content.hide()
	content.name = "EditorMenuSource"
	panel.set_meta("strip_source",model)
	var column := VBoxContainer.new()
	column.name = "IconStrip"
	column.add_theme_constant_override("separation",0)
	panel.add_child(column)
	var close: Button = EditorButton.make("","close",panel.hide)
	close.name = "Close"+str(panel.name)
	close.tooltip_text = GameText.message("Close")
	close.accessibility_name = close.tooltip_text
	close.custom_minimum_size = Vector2(48,48)
	EditorStyle.quiet(close)
	column.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.name = "EditorMenuScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	column.add_child(scroll)
	var actions := VBoxContainer.new()
	actions.name = "StripActions"
	actions.add_theme_constant_override("separation",0)
	scroll.add_child(actions)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -80; panel.offset_right = -16
	panel.offset_top = 76; panel.offset_bottom = 76
	refresh(panel)

static func refresh(panel: PanelContainer) -> void:
	if not panel.has_meta("strip_source"): return
	var actions: VBoxContainer = panel.find_child("StripActions",true,false)
	if actions == null: return
	var labelled: bool = panel.has_meta("object_menu_anchor")
	var close: Control = panel.find_child("Close"+str(panel.name),true,false)
	close.visible = not labelled
	panel.add_theme_stylebox_override("panel",EditorStyle.dock_panel() if labelled else EditorStyle.panel())
	for child: Node in actions.get_children(): actions.remove_child(child); child.queue_free()
	var sources: Array[BaseButton] = []
	_collect(panel.get_meta("strip_source"),sources)
	var icons: Dictionary = {"NewTrack":"plus","LoadTrack":"load","SaveTrack":"save","PublishTrack":"publish","ShareTrack":"share","EditorHelp":"help","EditorDetailedScenery":"scenery","EditorRaceLighting":"biome","ClearTrack":"trash","BrushProtectRoad":"protect","BrushMaterial":"surface","BrushShape":"brush_round","BrushRemovePoint":"undo","BrushCancel":"cancel_preview","CopyObject":"copy","MultiSelectObjects":"multi_select","NextObject":"cycle_objects"}
	for source: BaseButton in sources:
		# Camera and Save already have prominent header actions.
		if source.name in ["SaveTrack","BrushPaint","BrushPan"]: continue
		if not icons.has(str(source.name)): continue
		var button := Action.new()
		button.name = "Strip_"+str(source.name)
		button.glyph = icons[str(source.name)]
		button.source = source; button.strip = panel
		if labelled:
			button.caption = (source as Button).text
			button.horizontal = true
			button.focus_mode = Control.FOCUS_ALL
			var caption_width: float = EditorStyle.FONT.get_string_size(GameText.message(button.caption),HORIZONTAL_ALIGNMENT_LEFT,-1,18).x
			button.custom_minimum_size = Vector2(maxf(160,caption_width+56),48)
		else: button.custom_minimum_size = Vector2(48,48)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		actions.add_child(button)

static func fit(overlay: Control, panel: PanelContainer) -> void:
	if not panel.has_meta("strip_source"): return
	var header: Control = overlay.get_node_or_null("EditorTopBar")
	var dock: Control = overlay.get_node_or_null("EditorToolDock")
	var scroll: ScrollContainer = panel.find_child("EditorMenuScroll",true,false)
	if header == null or dock == null or scroll == null: return
	var top: float = header.position.y+header.size.y+8
	var anchor: Control = panel.get_meta("object_menu_anchor") if panel.has_meta("object_menu_anchor") else null
	if is_instance_valid(anchor):
		var content_min: Vector2 = scroll.get_child(0).get_combined_minimum_size()
		var chrome: Vector2 = panel.get_theme_stylebox("panel").get_minimum_size()
		scroll.custom_minimum_size = Vector2(content_min.x,minf(content_min.y,maxf(48,dock.position.y-8-top-chrome.y)))
		panel.size = panel.get_combined_minimum_size()
		var center: float = anchor.get_global_rect().get_center().x-overlay.get_global_rect().position.x
		panel.position = Vector2(clampf(center-panel.size.x*0.5,dock.position.x,dock.position.x+dock.size.x-panel.size.x),dock.position.y-panel.size.y-8)
		return
	var room: float = maxf(48,dock.position.y-8-top-64)
	scroll.custom_minimum_size = Vector2(48,minf(scroll.get_child(0).get_combined_minimum_size().y,room))
	panel.position.y = top
	panel.size = Vector2(64,panel.get_combined_minimum_size().y)

static func _collect(node: Node, result: Array[BaseButton]) -> void:
	for child: Node in node.get_children():
		if child is BaseButton: result.append(child)
		else: _collect(child,result)
