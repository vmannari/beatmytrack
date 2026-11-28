extends VBoxContainer
## A side-by-side comparison using the same bridge geometry as the course.

signal style_chosen(style: String)
signal close_requested

const STYLES: Dictionary = preload("res://editor/road_piece_catalog.gd").BRIDGE_STYLES
var cards: HBoxContainer

func _build_cards() -> void:
	var atlas: Texture2D = load("res://assets/editor/bridge_styles.png")
	add_theme_constant_override("separation",4)
	var header := HBoxContainer.new()
	add_child(header)
	var title: Label = EditorStyle.shelf_title(GameText.message("Bridge style"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close := EditorButton.make("","close",func() -> void: close_requested.emit())
	close.name = "CloseBridgeStyles"
	close.custom_minimum_size = Vector2(48,EditorStyle.SHELF_HEADER_HEIGHT)
	close.tooltip_text = GameText.message("Close")
	close.accessibility_name = close.tooltip_text
	close.focus_mode = Control.FOCUS_ALL
	EditorStyle.shelf_header_button(close)
	header.add_child(close)
	add_child(EditorStyle.shelf_divider())
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	cards = HBoxContainer.new()
	cards.name = "BridgeStyleCards"
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override("separation",6)
	scroll.add_child(cards)
	var row_height: float = atlas.get_height()/float(STYLES.size())
	var row: int = 0
	for style: String in STYLES:
		var caption: String = GameText.message(STYLES[style])
		var card: Button = EditorStyle.button("",_choose.bind(style))
		card.name = "BridgeStyle_"+style
		card.accessibility_name = caption
		card.tooltip_text = caption
		card.toggle_mode = true
		card.custom_minimum_size = Vector2(104,EditorStyle.SHELF_CARD_SIZE.y)
		cards.add_child(card)
		var region := AtlasTexture.new()
		region.atlas = atlas
		region.region = Rect2(0,row*row_height,atlas.get_width(),row_height)
		region.filter_clip = true
		var image := TextureRect.new()
		image.texture = region
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		card.add_child(image)
		image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		image.offset_left = 8; image.offset_right = -8
		image.offset_top = 3; image.offset_bottom = -20
		var label: Label = EditorStyle.dock_label(caption,13)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		card.add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		label.offset_left = 4; label.offset_right = -4
		label.offset_top = -20; label.offset_bottom = -3
		row += 1

func show_selection(style: String) -> void:
	if cards == null: _build_cards()
	for card: Button in cards.get_children():
		var selected: bool = card.name == "BridgeStyle_"+style
		card.set_pressed_no_signal(selected)
		EditorStyle.dock_button(card,"shelf",selected)
	show()

func _choose(style: String) -> void:
	style_chosen.emit(style)
