class_name ObjectBrowser
extends PanelContainer
const Properties = preload("res://editor/object_properties.gd")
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
var page: int = 0
var previous: Button
var next: Button
var snapping: OptionButton
var snap_slot: HBoxContainer
var page_size: int = 6
var _card_width: float = ObjectThumbnail.CARD_SIZE.x
var _tabs: HBoxContainer
var _range: Label
var _toolbar: HBoxContainer
var _tile_scroll: ScrollContainer
var _tile_key: Array = []
var _detail_key: Array = []
var _category_key: Array = []
var rotation_button: Button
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
	_toolbar = HBoxContainer.new()
	_toolbar.name = "ObjectBrowserNavigation"
	_toolbar.add_theme_constant_override("separation",6)
	column.add_theme_constant_override("separation",5)
	column.add_child(_toolbar)
	var title := VBoxContainer.new()
	title.alignment = BoxContainer.ALIGNMENT_CENTER
	title.custom_minimum_size.x = 90
	title.add_theme_constant_override("separation",0)
	_toolbar.add_child(title)
	title.add_child(EditorStyle.dock_label(GameText.message("Objects"),23,EditorStyle.INK,EditorStyle.DOCK_TITLE))
	_range = EditorStyle.dock_label("",13,EditorStyle.MUTED)
	_range.name = "ObjectPageRange"
	title.add_child(_range)
	_toolbar.add_child(EditorStyle.dock_divider())
	_tabs = HBoxContainer.new()
	_tabs.name = "ObjectCategoryTabs"
	_tabs.add_theme_constant_override("separation",2)
	_toolbar.add_child(_tabs)
	categories = OptionButton.new()
	categories.name = "ObjectCategory"
	categories.custom_minimum_size = Vector2(124,48)
	categories.fit_to_longest_item = false
	categories.tooltip_text = GameText.message("Objects")
	categories.clip_text = true
	EditorStyle.dock_button(categories); EditorStyle.popup(categories.get_popup())
	_toolbar.add_child(categories)
	categories.item_selected.connect(func(index: int) -> void:
		_change_category(str(categories.get_item_metadata(index))))
	categories.hide()
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toolbar.add_child(spacer)
	snap_slot = HBoxContainer.new()
	_toolbar.add_child(snap_slot)
	snapping = OptionButton.new()
	snapping.name = "ObjectSnap"
	snapping.fit_to_longest_item = false
	snapping.clip_text = true
	EditorStyle.dock_button(snapping); EditorStyle.popup(snapping.get_popup())
	for label: String in ["Snap: 1 m","Snap: 0.25 m","Snap: off"]:
		snapping.add_item(GameText.message(label))
		snapping.custom_minimum_size.x = maxf(snapping.custom_minimum_size.x,EditorStyle.FONT.get_string_size(GameText.message(label),HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+40)
	snapping.custom_minimum_size.y = 48
	snapping.select(0 if snap_step == 1.0 else 1 if snap_step > 0 else 2)
	snapping.item_selected.connect(func(index: int) -> void:
		snap_step = [1.0,0.25,0.0][index]; snap_chosen.emit(snap_step))
	snap_slot.add_child(snapping)
	var populate: Button = EditorStyle.button(GameText.message("Populate"),func() -> void: populate_requested.emit())
	populate.name = "PopulateObjects"
	EditorStyle.dock_button(populate)
	_toolbar.add_child(populate)
	var close: Button = _icon_button("close","Close",func() -> void: close_requested.emit())
	close.name = "CloseObjectLibrary"
	_toolbar.add_child(close)
	var paging := HBoxContainer.new()
	paging.add_theme_constant_override("separation",6)
	column.add_child(paging)
	previous = _icon_button("back","Previous objects",func() -> void: page-=1; _tiles())
	previous.name = "PreviousObjects"
	paging.add_child(previous)
	tiles = _scroll_row(paging)
	tiles.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	tiles.alignment=BoxContainer.ALIGNMENT_BEGIN
	next = _icon_button("next","Next objects",func() -> void: page+=1; _tiles())
	next.name = "NextObjects"
	paging.add_child(next)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			if not CreatorCatalog.available(current,biome):
				var allowed: Array = CreatorCatalog.filtered("All","",[],biome)
				if not allowed.is_empty(): current = allowed[0][0]
			_tiles())
	options = Properties.new()
	options.name = "ObjectControls"
	options.hide()
	add_child(options)
	details = options
	refresh()

func _scroll_row(parent: Node) -> HBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = ObjectThumbnail.CARD_SIZE.y
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	_tile_scroll = scroll
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",6)
	scroll.add_child(row)
	return row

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
	var fixed: float = 0.0
	for control: Control in _toolbar.get_children():
		if control != _tabs and control != categories: fixed += control.get_combined_minimum_size().x
	fixed += (_toolbar.get_child_count()-2)*_toolbar.get_theme_constant("separation")
	_tabs.visible = fixed + _tabs.get_combined_minimum_size().x <= width
	categories.visible = not _tabs.visible
	var shelf: float = width-108.0 # Two 48 px page controls and the gaps alongside them.
	var count: int = maxi(1,floori((shelf+6)/(ObjectThumbnail.CARD_SIZE.x+6)))
	var card_width: float = floorf((shelf+6)/count)-6
	card_width = clampf(card_width,ObjectThumbnail.CARD_SIZE.x,160)
	if count != page_size:
		var first: int = page*page_size
		var entries: Array = CreatorCatalog.filtered(category,"",recent,biome)
		var family: Array = CreatorCatalog.family(current)
		var id: String = str(family[0]) if not family.is_empty() else current
		for index: int in range(first,mini(entries.size(),first+page_size)):
			if str(entries[index][0]) == id:
				first = index
				break
		page = first/count
		page_size = count
		_card_width = card_width
		_tiles()
	elif _card_width != card_width:
		_card_width = card_width
		for tile: Control in tiles.get_children():
			if tile is ObjectThumbnail: tile.custom_minimum_size.x = _card_width

func _change_category(value: String) -> void:
	if value != category:
		category = value
		page = 0
	_tiles()

func set_stamp_rotation(value: float) -> void:
	stamp_rotation = value
	if is_instance_valid(rotation_button): rotation_button.text = preload("res://editor/object_rotation.gd").angle_text(value)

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
	if category not in ["All","Recent"] and CreatorCatalog.filtered(category,"",[],biome).is_empty(): category = "All"; page = 0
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
			var tab: Button = EditorStyle.button(caption,_change_category.bind(value))
			tab.name = "Category_"+value
			tab.custom_minimum_size.x = 48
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
	page = clampi(page,0,maxi(0,(entries.size()-1)/page_size))
	previous.visible=true; previous.disabled=page<=0
	next.visible=true; next.disabled=(page+1)*page_size>=entries.size()
	var start: int = page*page_size
	var end: int = mini(entries.size(),start+page_size)
	_range.text = "%d–%d / %d" % [start+1,end,entries.size()] if end > start else "0"
	var key: Array = [biome,category if entries.is_empty() else "",stamp_container_color,current,TranslationServer.get_locale()]
	for index: int in range(start,end): key.append(entries[index][0])
	if key == _tile_key:
		for tile: Node in tiles.get_children():
			if not tile is Button: continue
			var family: Array = CreatorCatalog.family(tile.name.trim_prefix("Asset_"))
			var chosen: bool = not family.is_empty() and (current == family[0] or current in family[3])
			if tile.button_pressed == chosen: continue
			tile.set_pressed_no_signal(chosen)
			EditorStyle.dock_button(tile,"tile",chosen)
		return
	_tile_key = key
	_clear(tiles)
	_tile_scroll.scroll_horizontal = 0
	for index: int in range(start,end):
		var asset: Array = entries[index]
		var chosen: bool = current == asset[0] or current in asset[3]
		var kind: String = current if chosen else str(asset[0])
		var title: String = CreatorCatalog.label(current) if chosen and current != asset[0] else str(asset[1])
		var tile: Button = ObjectThumbnail.make(kind,title,chosen,_activate_asset.bind(asset[0]),biome,stamp_container_color if asset[0] == "container" else "")
		tile.custom_minimum_size = Vector2(_card_width,ObjectThumbnail.CARD_SIZE.y)
		EditorStyle.dock_button(tile,"tile",chosen)
		tile.name = "Asset_"+str(asset[0]); tiles.add_child(tile)
	if entries.is_empty():
		var empty: Label = EditorStyle.dock_label(GameText.message("No matching objects" if category!="Recent" else "Choose an object to add it here"),16,EditorStyle.MUTED)
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty.custom_minimum_size.y = ObjectThumbnail.CARD_SIZE.y
		tiles.add_child(empty)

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
		entries = CreatorCatalog.filtered(category,"",recent,biome)
		for i: int in range(entries.size()):
			if str(entries[i][0]) == id: index = i; break
	if index >= 0: page = index/maxi(1,page_size)
	refresh()

func _activate_asset(kind: String) -> void:
	if not CreatorCatalog.available(kind,biome): return
	if CreatorCatalog.JUMP_ASSETS.has(kind):
		choose(kind)
		return
	var family: Array = CreatorCatalog.family(kind)
	# A highlighted card can be the default while the canvas is in selection
	# mode. Every card tap must activate placement; keep a chosen family variant.
	choose(current if not family.is_empty() and current in family[3] else kind)
