class_name ObjectBrowser
extends PanelContainer
const Properties = preload("res://editor/object_properties.gd")
const CARD_SIZE := EditorStyle.SHELF_CARD_SIZE
const Carousel = preload("res://ui/track_carousel.gd")
const MAX_VISIBLE_CARDS: int = 8
const CARD_GAP: int = 6
const SNAP_STEPS := [1.0,0.25,0.0]
const POPULATE_ACTION: int = 10

class FilterTab extends Button:
	func _has_point(point: Vector2) -> bool:
		return ObjectBrowser._filter_hit_rect(size).has_point(point)

class FilterSelector extends OptionButton:
	func _has_point(point: Vector2) -> bool:
		return ObjectBrowser._filter_hit_rect(size).has_point(point)

static func _filter_hit_rect(visual_size: Vector2) -> Rect2:
	# Borrow the shelf's top padding and space above the cards for a 48-unit target.
	return Rect2(Vector2(0,-4),Vector2(visual_size.x,maxf(48,visual_size.y)))

signal asset_chosen(kind: String)
signal mode_chosen(mode: String)
signal size_chosen(scale: float)
signal span_chosen(span: float)
signal container_color_chosen(color: String)
signal select_requested
signal populate_requested
signal close_requested
signal rotation_requested
signal rotation_chosen(angle: float)
signal snap_chosen(step: float)
var category: String = "All"
var biome: String = "pine"
var current: String = "tree"
var placement: String = "single"
var stamp_scale: float = 1.0
var stamp_span: float = 8.0
var stamp_container_color: String = ContainerPaint.DEFAULT
var recent: Array[String] = []
var tiles: HBoxContainer
var details: HBoxContainer
var options: Properties
var categories: OptionButton
var previous: Button
var next: Button
var snapping: OptionButton
var snap_slot: HBoxContainer
var carousel: Carousel
var input_blocked: Callable
var _available_width: float
var _tabs: HBoxContainer
var _heading: Label
var _filters: HBoxContainer
var _actions: HBoxContainer
var _current_title: Label
var _current_divider: VSeparator
var _tile_key: Array = []
var _category_key: Array = []
var stamp_rotation: float = 0.0
var snap_step: float = 1.0:
	set(value):
		snap_step = value
		if is_instance_valid(snapping): snapping.select(0 if value == 1.0 else 1 if value > 0 else 2)

func _ready() -> void:
	name = "ObjectBrowser"
	add_theme_stylebox_override("panel",EditorStyle.panel())
	var column := VBoxContainer.new()
	add_child(column)
	var toolbar := HBoxContainer.new()
	toolbar.name = "ObjectBrowserNavigation"
	toolbar.add_theme_constant_override("separation",6)
	column.add_theme_constant_override("separation",4)
	column.add_child(toolbar)
	_heading = EditorStyle.shelf_title(GameText.message("Objects"))
	_heading.name = "ObjectLibraryTitle"
	toolbar.add_child(_heading)
	_filters = HBoxContainer.new()
	_filters.name = "ObjectBrowserFilters"
	_filters.alignment = BoxContainer.ALIGNMENT_CENTER
	_filters.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_filters.add_theme_constant_override("separation",6)
	toolbar.add_child(_filters)
	_tabs = HBoxContainer.new()
	_tabs.name = "ObjectCategoryTabs"
	_tabs.add_theme_constant_override("separation",2)
	_filters.add_child(_tabs)
	categories = FilterSelector.new()
	categories.name = "ObjectCategory"
	categories.custom_minimum_size = Vector2(124,EditorStyle.SHELF_HEADER_HEIGHT)
	categories.fit_to_longest_item = false
	categories.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	categories.tooltip_text = GameText.message("Objects")
	categories.clip_text = true
	EditorStyle.shelf_header_button(categories,"tile"); EditorStyle.popup(categories.get_popup())
	_filters.add_child(categories)
	categories.item_selected.connect(func(index: int) -> void:
		show_category(str(categories.get_item_metadata(index))))
	categories.hide()
	_current_divider = EditorStyle.dock_divider()
	_current_divider.custom_minimum_size.y = 18
	_filters.add_child(_current_divider)
	_current_title = EditorStyle.dock_label("",14,EditorStyle.MUTED)
	_current_title.name = "ObjectCurrentAsset"
	_current_title.custom_minimum_size.x = 120
	_current_title.clip_text = true
	_current_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_filters.add_child(_current_title)
	_actions = HBoxContainer.new()
	_actions.add_theme_constant_override("separation",6)
	toolbar.add_child(_actions)
	snap_slot = HBoxContainer.new()
	snap_slot.hide()
	add_child(snap_slot)
	snapping = OptionButton.new()
	snapping.name = "ObjectSnap"
	snapping.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	snapping.fit_to_longest_item = false
	snapping.clip_text = true
	EditorStyle.dock_button(snapping); EditorStyle.popup(snapping.get_popup())
	for label: String in ["Snap: 1 m","Snap: 0.25 m","Snap: off"]:
		snapping.add_item(GameText.message(label))
		snapping.custom_minimum_size.x = maxf(snapping.custom_minimum_size.x,EditorStyle.FONT.get_string_size(GameText.message(label),HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+40)
	snapping.custom_minimum_size.y = 48
	snapping.select(0 if snap_step == 1.0 else 1 if snap_step > 0 else 2)
	snapping.item_selected.connect(_choose_snap)
	snap_slot.add_child(snapping)
	var options_button := MenuButton.new()
	options_button.name = "ObjectLibraryOptions"
	options_button.text = "⋯"
	options_button.tooltip_text = GameText.message("Options")
	options_button.accessibility_name = options_button.tooltip_text
	options_button.custom_minimum_size = Vector2(48,EditorStyle.SHELF_HEADER_HEIGHT)
	options_button.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	EditorStyle.shelf_header_button(options_button)
	options_button.add_theme_font_size_override("font_size",20)
	_actions.add_child(options_button)
	var choices: PopupMenu = options_button.get_popup()
	EditorStyle.popup(choices)
	for index: int in range(snapping.item_count):
		choices.add_radio_check_item(snapping.get_item_text(index),index)
	choices.add_separator()
	choices.add_item(GameText.message("Populate"),POPULATE_ACTION)
	choices.about_to_popup.connect(func() -> void:
		for index: int in range(snapping.item_count): choices.set_item_checked(index,index == snapping.selected))
	choices.id_pressed.connect(func(id: int) -> void:
		if id == POPULATE_ACTION: populate_requested.emit()
		else: _choose_snap(id))
	var close: Button = _icon_button("close","Close",func() -> void: close_requested.emit())
	close.name = "CloseObjectLibrary"
	EditorStyle.shelf_header_button(close)
	_actions.add_child(close)
	column.add_child(EditorStyle.shelf_divider())
	var paging := HBoxContainer.new()
	paging.add_theme_constant_override("separation",CARD_GAP)
	paging.alignment = BoxContainer.ALIGNMENT_CENTER
	paging.custom_minimum_size.y = CARD_SIZE.y
	column.add_child(paging)
	previous = _icon_button("carousel_previous","Previous objects",func() -> void: carousel.settle_cards(-1))
	previous.name = "PreviousObjects"
	paging.add_child(previous)
	carousel = Carousel.new()
	carousel.name = "ObjectCarousel"
	carousel.snap_stride = int(CARD_SIZE.x) + CARD_GAP
	carousel.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	carousel.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	carousel.follow_focus = true
	carousel.custom_minimum_size.y = CARD_SIZE.y
	carousel.input_exclusion = func(_event: InputEvent) -> bool:
		return choices.visible or categories.get_popup().visible or (input_blocked.is_valid() and input_blocked.call())
	paging.add_child(carousel)
	var content := CenterContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	carousel.add_child(content)
	tiles = HBoxContainer.new()
	tiles.add_theme_constant_override("separation",CARD_GAP)
	content.add_child(tiles)
	next = _icon_button("carousel_next","Next objects",func() -> void: carousel.settle_cards(1))
	next.name = "NextObjects"
	paging.add_child(next)
	carousel.get_h_scroll_bar().value_changed.connect(func(_value: float) -> void: _sync_arrows())
	carousel.get_h_scroll_bar().changed.connect(_sync_arrows)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			if not CreatorCatalog.available(current,biome):
				var allowed: Array = CreatorCatalog.filtered("All","",[],biome)
				if not allowed.is_empty(): current = allowed[0][0]
			_tiles()
		else:
			carousel.cancel_gesture()
			choices.hide())
	options = Properties.new()
	options.name = "ObjectControls"
	options.hide()
	add_child(options)
	details = options
	refresh()

func _choose_snap(index: int) -> void:
	snap_step = SNAP_STEPS[index]
	snap_chosen.emit(snap_step)

func _icon_button(glyph: String, label: String, action: Callable) -> Button:
	var button := EditorButton.make("",glyph,action)
	button.tooltip_text = GameText.message(label)
	button.accessibility_name = button.tooltip_text
	button.custom_minimum_size = Vector2(48,48)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_ALL
	EditorStyle.dock_button(button,"quiet")
	return button

func set_available_width(width: float) -> void:
	if not is_visible_in_tree(): return
	var actions_width: float = _actions.get_combined_minimum_size().x
	var label_width: float = _current_title.custom_minimum_size.x + _current_divider.get_combined_minimum_size().x + 12
	var compact_filters: float = categories.get_combined_minimum_size().x + label_width
	_heading.custom_minimum_size.x = clampf(width-actions_width-compact_filters-12,0,actions_width)
	_tabs.visible = _tabs.get_combined_minimum_size().x + label_width <= width-2*actions_width-12
	categories.visible = not _tabs.visible
	_available_width = width
	_fit_carousel(tiles.get_combined_minimum_size().x)

func _fit_carousel(content_width: float) -> void:
	var maximum: float = carousel.snap_stride * MAX_VISIBLE_CARDS - CARD_GAP
	var arrow_room: float = 2 * (48 + CARD_GAP)
	var overflows: bool = content_width > minf(maximum,_available_width)
	var room: float = _available_width - (arrow_room if overflows else 0.0)
	carousel.custom_minimum_size.x = maxf(CARD_SIZE.x,minf(content_width,minf(maximum,room)))
	previous.visible = overflows
	next.visible = overflows
	_sync_arrows()

func _sync_arrows() -> void:
	var scroll: HScrollBar = carousel.get_h_scroll_bar()
	previous.disabled = scroll.value <= scroll.min_value
	next.disabled = scroll.value >= scroll.max_value - scroll.page - 0.5
	previous.self_modulate.a = 0.0 if previous.disabled else 1.0
	next.self_modulate.a = 0.0 if next.disabled else 1.0

func _reset_scroll() -> void:
	carousel.cancel_gesture()
	carousel.scroll_horizontal = 0

func show_category(value: String) -> void:
	if value != category:
		category = value
		_reset_scroll()
	_tiles()

func set_stamp_rotation(value: float) -> void:
	stamp_rotation = value

func _clear(row: Node) -> void:
	for child: Node in row.get_children():
		row.remove_child(child); child.queue_free()

func choose(kind: String) -> void:
	if not CreatorCatalog.available(kind,biome): return
	current = kind
	var asset: Array = CreatorCatalog.family(kind)
	if not asset.is_empty():
		recent.erase(asset[0]); recent.push_front(asset[0]); recent.resize(mini(12,recent.size()))
	asset_chosen.emit(kind)
	reveal_current()

func _tiles() -> void:
	if tiles == null or not is_visible_in_tree(): return
	if category not in ["All","Recent"] and CreatorCatalog.filtered(category,"",[],biome).is_empty():
		category = "All"
		_reset_scroll()
	var category_key: Array = [biome,TranslationServer.get_locale()]
	if _category_key != category_key:
		_category_key = category_key
		categories.clear()
		_clear(_tabs)
		for value: String in ["All","Recent"]+CreatorCatalog.CATEGORIES:
			if value not in ["All","Recent"] and CreatorCatalog.filtered(value,"",[],biome).is_empty(): continue
			var caption: String = GameText.message(value)
			categories.add_item(caption)
			categories.set_item_metadata(categories.item_count-1,value)
			var tab := FilterTab.new()
			tab.text = caption
			tab.pressed.connect(show_category.bind(value))
			tab.name = "Category_"+value
			tab.custom_minimum_size = Vector2(48,EditorStyle.SHELF_HEADER_HEIGHT)
			tab.toggle_mode = true
			tab.set_meta("category",value)
			_tabs.add_child(tab)
	for index: int in range(categories.item_count):
		if categories.get_item_metadata(index) == category: categories.select(index)
	for tab: Button in _tabs.get_children():
		var active: bool = tab.get_meta("category") == category
		tab.set_pressed_no_signal(active)
		EditorStyle.dock_button(tab,"tab",active)
	var entries: Array = CreatorCatalog.filtered(category,"",recent,biome)
	var chosen_title: String = ""
	for asset: Array in entries:
		if current != asset[0] and current not in asset[3]: continue
		chosen_title = GameText.message(_asset_title(asset))
		break
	_current_title.text = chosen_title
	_current_title.visible = not chosen_title.is_empty()
	_current_divider.visible = _current_title.visible
	var key: Array = [biome,category if entries.is_empty() else "",stamp_container_color,current,TranslationServer.get_locale()]
	for asset: Array in entries: key.append(asset[0])
	if key == _tile_key:
		for tile: Node in tiles.get_children():
			if not tile is Button: continue
			var family: Array = CreatorCatalog.family(tile.name.trim_prefix("Asset_"))
			var chosen: bool = not family.is_empty() and (current == family[0] or current in family[3])
			if tile.button_pressed == chosen: continue
			tile.set_pressed_no_signal(chosen)
			EditorStyle.dock_button(tile,"shelf",chosen)
		return
	_tile_key = key
	_clear(tiles)
	for asset: Array in entries:
		var chosen: bool = current == asset[0] or current in asset[3]
		var kind: String = current if chosen else str(asset[0])
		var color: String = stamp_container_color if asset[0] == "container" else ""
		var tile: Button = ObjectThumbnail.make(kind,_asset_title(asset),chosen,_activate_asset.bind(asset[0]),biome,color,false)
		tile.custom_minimum_size = CARD_SIZE
		EditorStyle.dock_button(tile,"shelf",chosen)
		tile.name = "Asset_"+str(asset[0]); tiles.add_child(tile)
	if entries.is_empty():
		var empty: Label = EditorStyle.dock_label(GameText.message("No matching objects" if category!="Recent" else "Choose an object to add it here"),16,EditorStyle.MUTED)
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty.custom_minimum_size.y = CARD_SIZE.y
		tiles.add_child(empty)
	_fit_carousel(tiles.get_combined_minimum_size().x)

func _asset_title(asset: Array) -> String:
	if current != asset[0] and current in asset[3]: return CreatorCatalog.label(current)
	return str(asset[1])

func refresh() -> void:
	if not is_instance_valid(tiles): return
	_tiles()

func reveal_current() -> void:
	var family: Array = CreatorCatalog.family(current)
	var id: String = str(family[0]) if not family.is_empty() else current
	var entries: Array = CreatorCatalog.filtered(category,"",recent,biome)
	var index: int = -1
	for i: int in range(entries.size()):
		if str(entries[i][0]) == id: index = i; break
	if index < 0:
		category = "All"
		_reset_scroll()
	refresh()
	reveal_asset.call_deferred(id)

func reveal_asset(kind: String) -> void:
	var tile: Control = tiles.get_node_or_null("Asset_"+kind)
	if tile != null and is_visible_in_tree(): carousel.ensure_control_visible(tile)

func _activate_asset(kind: String) -> void:
	if not CreatorCatalog.available(kind,biome): return
	if CreatorCatalog.JUMP_ASSETS.has(kind):
		choose(kind)
		return
	var family: Array = CreatorCatalog.family(kind)
	# A highlighted card can be the default while the canvas is in selection
	# mode. Every card tap must activate placement; keep a chosen family variant.
	choose(current if not family.is_empty() and current in family[3] else kind)
