extends Control
## A temporary palette above the editor. Only choosing a card starts a preview.

signal piece_chosen(kind: String)

const Catalog = preload("res://editor/road_piece_catalog.gd")
const RADIUS: float = 100.0
const CARD_SIZE := Vector2(76,56)
const HALF_EXTENT := Vector2(138,128)

var _anchor: Vector2
var _center: Vector2
var _background_button: MouseButton = MOUSE_BUTTON_NONE

func open_at(anchor_point: Vector2, available: Rect2) -> void:
	_anchor = anchor_point
	var bounds: Rect2 = available.intersection(Rect2(Vector2.ZERO,size))
	if bounds.size.x < HALF_EXTENT.x*2 or bounds.size.y < HALF_EXTENT.y*2:
		bounds = Rect2(Vector2.ZERO,size)
	var inset: Vector2 = HALF_EXTENT.min(bounds.size*0.5)
	_center = _anchor.clamp(bounds.position+inset,bounds.end-inset)
	var choices: Array[Button] = []
	for index: int in range(Catalog.KINDS.size()):
		var kind: String = Catalog.KINDS[index]
		var button := EditorButton.make(Catalog.title(kind),kind,_choose.bind(kind))
		button.name = "RoadPicker_"+kind
		button.compact = true
		button.clip_text = true
		button.focus_mode = Control.FOCUS_ALL
		button.custom_minimum_size = CARD_SIZE
		add_child(button)
		var arm: Vector2 = Vector2.UP.rotated(TAU*index/Catalog.KINDS.size())*RADIUS
		button.size = CARD_SIZE
		button.position = _center+arm-CARD_SIZE*0.5
		choices.append(button)
	var close := EditorButton.make("","close",dismiss)
	close.name = "CloseRoadPicker"
	close.tooltip_text = GameText.message("Cancel")
	close.accessibility_name = close.tooltip_text
	close.focus_mode = Control.FOCUS_ALL
	close.custom_minimum_size = Vector2(48,48)
	add_child(close)
	close.size = close.custom_minimum_size
	close.position = _center-close.size*0.5
	choices.append(close)
	for index: int in range(choices.size()):
		var button: Button = choices[index]
		button.focus_next = button.get_path_to(choices[(index+1)%choices.size()])
		button.focus_previous = button.get_path_to(choices[posmod(index-1,choices.size())])
	get_viewport().gui_release_focus()
	queue_redraw()

func _draw() -> void:
	draw_circle(_center,RADIUS,Color(EditorStyle.SHELL,0.96),true,-1.0,true)
	draw_circle(_center,RADIUS,EditorStyle.EDGE,false,1.0,true)
	if _anchor.distance_to(_center) > 8:
		draw_line(_anchor,_center,Color(EditorStyle.ACCENT,0.72),1.5,true)
		draw_circle(_anchor,7,EditorStyle.ACCENT,false,2.0,true)

func _gui_input(event: InputEvent) -> void:
	# Background presses belong to the picker. Close on release so they
	# cannot also edit or pan the canvas behind it.
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		if event.pressed:
			_background_button = event.button_index
		elif _background_button == event.button_index:
			dismiss()
	accept_event()

func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		dismiss()
	elif is_visible_in_tree() and event.is_action_pressed("ui_focus_next") and get_viewport().gui_get_focus_owner() == null:
		get_child(0).grab_focus()
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]: dismiss()

func _choose(kind: String) -> void:
	dismiss()
	piece_chosen.emit(kind)

func dismiss() -> void:
	hide()
	queue_free()
