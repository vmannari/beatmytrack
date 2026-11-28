extends HBoxContainer
## Road-style, nonmodal object controls. The map stays available while editing.
signal edited(property: String, value: Variant)
signal editing_changed(property: String)
signal fit_requested
signal command_requested(command: String)
signal adjustment_previewed(property: String, value: float)
signal adjustment_ended

var state: Dictionary = {}
var selected: bool = false
var editing: String = ""
var field: SpinBox
var _revision: int = 0
var _slider_dragging: bool = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _slider_dragging:
		_slider_dragging = false
		editing_changed.emit(editing)

func show_state(values: Dictionary, is_selected: bool, property: String) -> void:
	_revision += 1
	state = values
	selected = is_selected
	editing = property
	field = null
	_slider_dragging = false
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	alignment = BoxContainer.ALIGNMENT_BEGIN
	add_theme_constant_override("separation",6)
	if not selected and state.get("mode","objects") == "objects": return
	if editing == "actions": _actions()
	elif editing in ["scale","rotation","span"]: _adjustment()
	else: _overview()

func _action(caption: String, glyph: String, action: Callable, node_name: String, chosen: bool = false, parent: Control = null) -> EditorButton:
	var revision: int = _revision
	var button: EditorButton = EditorButton.make(caption,glyph,func() -> void:
		if revision == _revision: action.call(),chosen)
	button.name = node_name
	var caption_width: float = EditorStyle.FONT.get_string_size(GameText.message(caption),HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
	button.custom_minimum_size = Vector2(48 if caption.is_empty() else maxf(60,caption_width+20),48)
	button.focus_mode = Control.FOCUS_ALL
	button.compact = true
	button.accessibility_name = GameText.message(caption)
	EditorStyle.dock_button(button,"tab" if chosen else "quiet",chosen)
	var row: Control = self if parent == null else parent
	row.add_child(button)
	return button

func _edit(property: String, value: Variant) -> void:
	if property == "scale" and is_equal_approx(float(state.get(property,1.0)),float(value)): return
	if property != "mode" and state.get(property) == value: return
	edited.emit(property,value)

func _overview() -> void:
	var kind: String = str(state.kind)
	var family: Array = CreatorCatalog.family(str(state.get("display_kind",kind)))
	if not selected and not family.is_empty() and family[3].size() > 1:
		var variant := OptionButton.new()
		variant.name = "ObjectVariant"
		variant.custom_minimum_size = Vector2(110,52)
		EditorStyle.dock_button(variant)
		EditorStyle.popup(variant.get_popup())
		for choice: String in family[3]: variant.add_item(CreatorCatalog.label(choice))
		variant.select(maxi(0,family[3].find(kind)))
		var revision: int = _revision
		variant.item_selected.connect(func(index: int) -> void:
			if revision == _revision: _edit("kind",family[3][index]))
		add_child(variant)
	_properties()
	if not selected and kind in CreatorCatalog.LINES:
		var placement := OptionButton.new()
		placement.name = "ObjectPlacement"
		placement.custom_minimum_size = Vector2(108,52)
		placement.tooltip_text = GameText.message("Place")
		EditorStyle.dock_button(placement)
		EditorStyle.popup(placement.get_popup())
		for pair: Array in [["single","Single","place_single"],["line","Line","place_line"],["curve","Curve","place_curve"],["road edge","Road edge","place_edge"]]:
			placement.add_item(GameText.message(pair[1]))
			if state.get("placement","single") == pair[0]: placement.select(placement.item_count-1)
		var revision: int = _revision
		placement.item_selected.connect(func(index: int) -> void:
			if revision == _revision: _edit("placement",["single","line","curve","road edge"][index]))
		add_child(placement)
	if selected or kind == "container":
		var more: Button = _action("","more",editing_changed.emit.bind("actions"),"ObjectOptions")
		more.tooltip_text = GameText.message("More")
		more.accessibility_name = more.tooltip_text

func _properties() -> void:
	var kind: String = str(state.kind)
	var width: bool = kind == "speed_bump"
	var sizes: bool = not bool(state.get("multiple",false)) and (width or kind not in (["tyre_wall","tyre_stack"] if selected else CreatorCatalog.LINES))
	var rotates: bool = selected or state.get("placement","single") == "single"
	if not sizes and not rotates: return
	var well := PanelContainer.new()
	var surface := StyleBoxFlat.new()
	surface.bg_color = EditorStyle.DOCK_TILE
	surface.set_corner_radius_all(6)
	well.add_theme_stylebox_override("panel",surface)
	add_child(well)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation",0)
	well.add_child(tabs)
	if sizes:
		_property("Width" if width else "Size","span" if width else "scale","ObjectWidth" if width else "ObjectSizeControl",tabs)
	if rotates: _property("Rotate","rotation","ObjectOrientation",tabs)

func _property(caption: String, property: String, node_name: String, tabs: HBoxContainer) -> void:
	var action: Callable = _finish if editing == property else editing_changed.emit.bind(property)
	var button: Button = _action(caption,"",action,node_name,editing == property,tabs)
	button.tooltip_text = GameText.message(caption)
	button.accessibility_name = button.tooltip_text

func _actions() -> void:
	var grid := GridContainer.new()
	grid.name = "ObjectActions"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation",4)
	grid.add_theme_constant_override("v_separation",2)
	add_child(grid)
	var multiple: bool = bool(state.get("multiple",false))
	if selected:
		if not multiple: _action("Add more","",_edit.bind("mode","place"),"ObjectPlaceMode",false,grid)
		_action("Copy","",command_requested.emit.bind("copy"),"CopyObject",false,grid)
		_action("Multi-select","",command_requested.emit.bind("multi"),"MultiSelectObjects",bool(state.get("multi_select",false)),grid)
		if state.get("can_cycle",false): _action("Next object","",command_requested.emit.bind("next"),"NextObject",false,grid)
		if state.kind == "speed_bump" and not multiple:
			_action("Fit road","",fit_requested.emit,"FitRoadWidth",false,grid)
	if state.kind == "container" and not multiple:
		var revision: int = _revision
		grid.add_child(ContainerColorButton.make(str(state.get("color",ContainerPaint.DEFAULT)),func(value: String) -> void:
			if revision == _revision: _edit("color",value)))
	if selected:
		var remove: EditorButton = _action("Delete","",command_requested.emit.bind("delete"),"RemoveObject",false,grid)
		remove.modulate = Color("f1b6b0")
	for child: Control in grid.get_children(): child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close: Button = _close()
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

func _close() -> Button:
	var close: Button = _action("","close",_finish,"ObjectControlsBack")
	close.tooltip_text = GameText.message("Close")
	close.accessibility_name = close.tooltip_text
	return close

func _adjustment() -> void:
	var property: String = editing
	var rotating: bool = property == "rotation"
	var scaling: bool = property == "scale"
	var title: String = GameText.message("Rotate" if rotating else "Size" if scaling else "Width")
	var minimum: float = 0.0 if rotating else 0.5 if scaling else SpeedBumpEdit.MIN_SPAN
	var maximum: float = 360.0 if rotating else (1.5 if state.kind in CreatorCatalog.DECORATIVE else 3.0) if scaling else SpeedBumpEdit.MAX_SPAN
	var value: float = float(state.get(property,1.0))
	var revision: int = _revision
	_properties()
	var exact := HBoxContainer.new()
	exact.custom_minimum_size.x = 82
	var readout: Button = EditorStyle.button(_display_value(property,value),func() -> void:
		if revision != _revision: return
		var number: LineEdit = field.get_line_edit()
		for child: Control in exact.get_children(): child.visible = child == field
		number.grab_focus()
		number.select_all())
	readout.name = "ObjectExactValue"
	readout.tooltip_text = title
	readout.accessibility_name = title+" · "+readout.text
	readout.custom_minimum_size.y = 48
	readout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	EditorStyle.dock_button(readout,"quiet")
	exact.add_child(readout)
	field = _precision_field(property,value,minimum,maximum)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.hide()
	exact.add_child(field)

	var slider := HSlider.new()
	slider.name = "ObjectAdjustmentSlider"
	slider.accessibility_name = title
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = 0.01
	slider.value = value
	slider.custom_minimum_size = Vector2(132,48)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var rail := StyleBoxFlat.new()
	rail.bg_color = Color("304b54")
	rail.set_corner_radius_all(4)
	rail.content_margin_top = 3
	rail.content_margin_bottom = 3
	var fill: StyleBoxFlat = rail.duplicate()
	fill.bg_color = EditorStyle.ACCENT
	slider.add_theme_stylebox_override("slider",rail)
	slider.add_theme_stylebox_override("grabber_area",fill)
	slider.add_theme_stylebox_override("grabber_area_highlight",fill)
	add_child(slider)
	add_child(exact)
	if selected: _close()

	slider.drag_started.connect(func() -> void:
		if revision != _revision: return
		_slider_dragging = true
		_preview_slider.call_deferred(revision,property,slider))
	slider.value_changed.connect(func(number: float) -> void:
		if revision != _revision: return
		var target: float = _slider_value(property,number)
		readout.text = _display_value(property,target)
		readout.accessibility_name = title+" · "+readout.text
		if _slider_dragging: adjustment_previewed.emit(property,target)
		else: _apply_slider.call_deferred(revision,property,number))
	slider.drag_ended.connect(func(_changed: bool) -> void:
		if revision != _revision: return
		_slider_dragging = false
		_apply_slider(revision,property,slider.value)
		adjustment_ended.emit())

func _apply_slider(revision: int, property: String, value: float) -> void:
	if revision != _revision or _slider_dragging: return
	_edit(property,_slider_value(property,value))

func _preview_slider(revision: int, property: String, slider: HSlider) -> void:
	if revision == _revision and _slider_dragging:
		adjustment_previewed.emit(property,_slider_value(property,slider.value))

func _slider_value(property: String, value: float) -> float:
	return fposmod(value,360.0) if property == "rotation" else value

func _display_value(property: String, value: float) -> String:
	if property == "rotation": return preload("res://editor/object_rotation.gd").angle_text(value)
	return GameText.message("%.2f×") % value if property == "scale" else GameText.message("%.2f m") % value

func _precision_field(property: String, value: float, minimum: float, maximum: float) -> SpinBox:
	var number := SpinBox.new()
	number.name = "RotationAngle" if property == "rotation" else "SpeedBumpWidth" if property == "span" else "ObjectSize"
	number.min_value = minimum
	number.max_value = maximum
	number.step = 0.01
	number.value = value
	number.suffix = "°" if property == "rotation" else "m" if property == "span" else "×"
	number.custom_minimum_size = Vector2(82,48)
	EditorStyle.apply(number.get_line_edit())
	var revision: int = _revision
	number.value_changed.connect(func(amount: float) -> void:
		if revision == _revision: _edit(property,fposmod(amount,360.0) if property == "rotation" else amount))
	return number

func _finish() -> void:
	if is_instance_valid(field): field.apply()
	editing_changed.emit("")
