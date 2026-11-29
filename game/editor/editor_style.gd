class_name EditorStyle
extends RefCounted
const FONT: Font = preload("res://assets/fonts/Barlow-Regular.ttf")
const INK := Color("e8eef0")
const MUTED := Color("a1afb5")
const ACCENT := Color("18c8d7")
const SHELL := Color("121d22")
const TILE := Color("1c2b32")
const HOVER := Color("263a43")
const EDGE := Color("354851")
const DOCK_TITLE: Font = preload("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
const DOCK_BASE := Color("131d25")
const DOCK_TILE := Color("1e2b36")
const DOCK_LINE := Color("334451")
const DOCK_ACTIVE := Color("8ddbd1")
const SHELF_CARD_SIZE := Vector2(80,76)
const SHELF_HEADER_HEIGHT: float = 36.0

static func dock_panel() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = DOCK_BASE
	style.border_color = DOCK_LINE
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.shadow_color = Color(0.025,0.04,0.05,0.38)
	style.shadow_size = 8
	style.shadow_offset = Vector2(0,3)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style

static var _dock_styles: Dictionary = {}

static func dock_button(control: Button, role: String = "tile", selected: bool = false) -> void:
	control.begin_bulk_theme_override()
	control.add_theme_font_override("font",FONT)
	control.add_theme_font_size_override("font_size",16)
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var primary: bool = role == "primary"
	var tile: bool = role in ["tile","shelf","danger"]
	var ink: Color = DOCK_BASE if primary else Color("f1aaa2") if role == "danger" else INK
	var key := [role,selected,control.toggle_mode,control is ColorPickerButton]
	var styles: Dictionary = _dock_styles.get(key,{})
	for state: String in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
		if styles.has(state):
			control.add_theme_stylebox_override(state,styles[state])
			continue
		var highlighted: bool = state in ["hover","pressed","hover_pressed"]
		var active: bool = selected or (control.toggle_mode and state in ["pressed","hover_pressed"])
		var style: StyleBoxFlat = box(active,highlighted)
		style.bg_color = Color("d9e6eb") if primary else DOCK_TILE if tile else Color.TRANSPARENT
		style.border_color = DOCK_LINE if tile else Color.TRANSPARENT
		if role == "danger": style.border_color = Color("6a494c")
		style.set_border_width_all(1)
		style.set_corner_radius_all(6)
		style.content_margin_left = 10
		style.content_margin_right = 10
		if control is ColorPickerButton and state != "focus":
			style.content_margin_top = 5
			style.content_margin_bottom = 25
		if role == "tab":
			style.content_margin_top = 4
			style.content_margin_bottom = 4
		if highlighted: style.bg_color = Color("f1f7f9") if primary else Color("2c3d49")
		if active:
			style.bg_color = Color("244049")
			style.border_color = DOCK_ACTIVE
			style.border_width_bottom = 2
		if active and role in ["tab","shelf"]:
			style.border_width_left = 0; style.border_width_right = 0; style.border_width_top = 0
			style.corner_radius_bottom_left = 0
			style.corner_radius_bottom_right = 0
			style.border_color = ACCENT
			if role == "tab": style.bg_color = DOCK_TILE if state in ["hover","hover_pressed"] else Color.TRANSPARENT
		if state == "disabled":
			style.bg_color = Color(style.bg_color,style.bg_color.a*0.45)
			style.border_color = Color(style.border_color,style.border_color.a*0.35)
		if state == "focus":
			style.bg_color = Color.TRANSPARENT
			style.border_color = INK
			style.set_border_width_all(2)
		control.add_theme_stylebox_override(state,style)
		styles[state] = style
	_dock_styles[key] = styles
	for state: String in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color","font_focus_color"]:
		if control is EditorButton and state == "font_focus_color": continue
		control.add_theme_color_override(state,Color.TRANSPARENT if control is EditorButton else ink)
	control.add_theme_color_override("font_disabled_color",Color.TRANSPARENT if control is EditorButton else MUTED)
	control.add_theme_color_override("font_placeholder_color",MUTED)
	control.end_bulk_theme_override()

static func dock_label(text: String, size: int, color: Color = INK, font: Font = FONT) -> Label:
	var label := Label.new()
	label.text = text
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font",font)
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",color)
	return label

static func shelf_title(text: String) -> Label:
	var label: Label = dock_label(text,17)
	label.custom_minimum_size.y = SHELF_HEADER_HEIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label

static func shelf_header_button(button: Button, role: String = "quiet") -> void:
	dock_button(button,role)
	button.custom_minimum_size.y = SHELF_HEADER_HEIGHT
	for state: String in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
		var chrome: StyleBox = button.get_theme_stylebox(state).duplicate()
		chrome.content_margin_top = 2
		chrome.content_margin_bottom = 2
		button.add_theme_stylebox_override(state,chrome)

static func shelf_divider() -> HSeparator:
	var divider := HSeparator.new()
	var line := StyleBoxLine.new()
	line.color = DOCK_LINE
	divider.add_theme_stylebox_override("separator",line)
	divider.add_theme_constant_override("separation",1)
	return divider

static func dock_value(button: Button, title: String) -> void:
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.accessibility_name = title+" "+button.text
	button.tooltip_text = title
	dock_button(button)
	for state: String in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
		var style: StyleBoxFlat = button.get_theme_stylebox(state).duplicate()
		style.content_margin_top = 20
		style.content_margin_bottom = 4
		button.add_theme_stylebox_override(state,style)
	button.add_theme_font_size_override("font_size",18)
	var label: Label = dock_label(title,13,MUTED)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	label.offset_top = 5
	label.offset_bottom = 21

static func dock_divider() -> VSeparator:
	var line := VSeparator.new()
	var style := StyleBoxFlat.new()
	style.bg_color = DOCK_LINE
	style.content_margin_left = 0.5
	style.content_margin_right = 0.5
	line.add_theme_stylebox_override("separator",style)
	line.add_theme_constant_override("separation",9)
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.custom_minimum_size.y = 32
	return line

static func box(selected: bool = false, hover: bool = false, radius: int = 6) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = HOVER if hover else TILE
	result.border_color = ACCENT if selected else EDGE
	result.set_border_width_all(2 if selected else 1)
	result.set_corner_radius_all(radius)
	result.set_content_margin_all(8)
	return result

static func apply(control: Control, selected: bool = false) -> void:
	control.begin_bulk_theme_override()
	control.add_theme_font_override("font",FONT)
	control.add_theme_font_size_override("font_size",16)
	for state: String in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
		var active: bool = selected or (control is BaseButton and control.toggle_mode and state in ["pressed","hover_pressed"])
		var style: StyleBoxFlat = box(active,state in ["hover","pressed","hover_pressed"])
		if control is ColorPickerButton and state != "focus":
			var inset: float = maxf(8,(maxf(control.custom_minimum_size.x,control.size.x)-26)*0.5)
			style.content_margin_left = inset; style.content_margin_right = inset
			style.content_margin_top = 5; style.content_margin_bottom = 25
		if state == "disabled": style.border_color = Color(EDGE,0.45)
		if state == "focus":
			style.bg_color = Color.TRANSPARENT
			style.border_color = INK
		control.add_theme_stylebox_override(state,style)
	for state: String in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color"]: control.add_theme_color_override(state,INK)
	control.add_theme_color_override("font_disabled_color",MUTED)
	control.add_theme_color_override("font_placeholder_color",MUTED)
	if control is EditorButton:
		for state: String in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color","font_disabled_color"]:
			control.add_theme_color_override(state,Color.TRANSPARENT)
	control.end_bulk_theme_override()

static func button(text: String, action: Callable, selected: bool = false) -> Button:
	var result := Button.new()
	result.text=text
	result.toggle_mode = selected
	result.button_pressed = selected
	result.custom_minimum_size=Vector2(66,48)
	result.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	apply(result,selected)
	result.pressed.connect(action)
	return result


static func transparent_button(control: Control) -> void:
	for state: String in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
		control.add_theme_stylebox_override(state,StyleBoxEmpty.new())

static func panel() -> StyleBoxFlat:
	var result: StyleBoxFlat = box(false,false,8)
	result.bg_color = SHELL
	return result

static func workspace_panel() -> StyleBoxFlat:
	var result: StyleBoxFlat = panel()
	result.content_margin_top = 4
	result.content_margin_bottom = 4
	return result

static func quiet(control: Control, selected: bool = false) -> void:
	apply(control,selected)
	for state: String in ["normal","disabled"]:
		if selected: continue
		var style: StyleBoxFlat = control.get_theme_stylebox(state).duplicate()
		style.bg_color = Color.TRANSPARENT
		style.border_color = Color.TRANSPARENT
		control.add_theme_stylebox_override(state,style)

static func integrated(control: Control, selected: bool = false) -> void:
	card(control,selected)

static func card(control: Control, selected: bool = false) -> void:
	apply(control,selected)

static func popup(popup_menu: PopupMenu) -> void:
	popup_menu.set_meta("menu_popup_custom",true)
	popup_menu.add_theme_stylebox_override("panel",panel())
	popup_menu.add_theme_stylebox_override("hover",box(true,true))
	popup_menu.add_theme_font_override("font",FONT)
	popup_menu.add_theme_font_size_override("font_size",16)
	popup_menu.add_theme_color_override("font_color",INK)
	popup_menu.add_theme_color_override("font_hover_color",INK)
	popup_menu.add_theme_color_override("font_disabled_color",MUTED)
	popup_menu.add_theme_constant_override("v_separation",30)

static func menu_tree(parent: Node) -> void:
	for control: Node in parent.get_children():
		if control is BaseButton:
			card(control,control.button_pressed)
			control.custom_minimum_size.y = maxf(48,control.custom_minimum_size.y)
			if control is OptionButton: popup(control.get_popup())
		elif control is LineEdit: apply(control)
		elif control is Label:
			control.add_theme_font_override("font",FONT)
			control.add_theme_font_size_override("font_size",16)
			control.add_theme_color_override("font_color",INK)
		menu_tree(control)
