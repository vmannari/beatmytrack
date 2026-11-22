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
var page_size: int = 6
var _tile_key: Array = []
var _detail_key: Array = []
var _category_key: Array = []
var rotation_button: Button
var stamp_rotation: float = 0.0
var snap_step: float = 1.0:
	set(value):
		snap_step = value
		var control: OptionButton = find_child("ObjectSnap",true,false) as OptionButton
		if control != null: control.select(0 if value == 1.0 else 1 if value > 0 else 2)

func _ready() -> void:
	name = "ObjectBrowser"
	add_theme_stylebox_override("panel",EditorStyle.panel())
	var column := VBoxContainer.new()
	add_child(column)
	var top := HBoxContainer.new()
	top.name = "ObjectBrowserNavigation"
	column.add_theme_constant_override("separation",4)
	column.add_child(top)
	categories = OptionButton.new()
	categories.name = "ObjectCategory"
	categories.custom_minimum_size = Vector2(140,48)
	categories.fit_to_longest_item = false
	categories.tooltip_text = GameText.message("Objects")
	EditorStyle.apply(categories); EditorStyle.popup(categories.get_popup())
	top.add_child(categories)
	categories.item_selected.connect(func(index: int) -> void:
		category = str(categories.get_item_metadata(index)); page = 0; _tiles())
	var snapping := OptionButton.new()
	snapping.name = "ObjectSnap"
	snapping.fit_to_longest_item = false
	EditorStyle.apply(snapping); snapping.custom_minimum_size = Vector2(112,48)
	for label: String in ["Snap: 1 m","Snap: 0.25 m","Snap: off"]: snapping.add_item(label)
	snapping.select(0 if snap_step == 1.0 else 1 if snap_step > 0 else 2)
	snapping.item_selected.connect(func(index: int) -> void:
		snap_step = [1.0,0.25,0.0][index]; snap_chosen.emit(snap_step))
	top.add_child(snapping)
	var populate: Button = _button("Populate",func() -> void: populate_requested.emit())
	populate.name = "PopulateObjects"
	populate.custom_minimum_size = Vector2(100,48)
	top.add_child(populate)
	var paging := HBoxContainer.new()
	column.add_child(paging)
	previous=EditorButton.make("","back",func() -> void: page-=1; _tiles())
	previous.name="PreviousObjects"
	previous.tooltip_text="Previous objects"
	previous.custom_minimum_size=Vector2(48,72)
	paging.add_child(previous)
	tiles = _scroll_row(paging)
	tiles.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	tiles.alignment=BoxContainer.ALIGNMENT_BEGIN
	next=EditorButton.make("","next",func() -> void: page+=1; _tiles())
	next.name="NextObjects"
	next.tooltip_text="Next objects"
	next.custom_minimum_size=Vector2(48,72)
	paging.add_child(next)
	resized.connect(func() -> void:
		var count: int=maxi(1,int((size.x-98)/118))
		if count!=page_size:
			var first: int = page*page_size
			var entries: Array = CreatorCatalog.filtered(category,"",recent,biome)
			var family: Array = CreatorCatalog.family(current)
			var id: String = str(family[0]) if not family.is_empty() else current
			for i: int in range(first,mini(entries.size(),first+page_size)):
				if str(entries[i][0]) == id: first = i; break
			page_size=count; page=first/page_size; _tiles())
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			if not CreatorCatalog.available(current,biome):
				var allowed: Array = CreatorCatalog.filtered("All","",[],biome)
				if not allowed.is_empty(): choose(allowed[0][0])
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
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",6)
	scroll.add_child(row)
	return row

func _button(text: String, action: Callable) -> Button:
	var button: Button = EditorStyle.button(text,action)
	EditorStyle.card(button)
	return button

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
	refresh()

func _tiles() -> void:
	if tiles == null or not is_visible_in_tree(): return
	if category not in ["All","Recent"] and CreatorCatalog.filtered(category,"",[],biome).is_empty(): category = "All"; page = 0
	var category_key: Array = [biome,TranslationServer.get_locale()]
	if _category_key != category_key:
		_category_key = category_key
		categories.clear()
		for value: String in ["All","Recent"]+CreatorCatalog.CATEGORIES:
			if value not in ["All","Recent"] and CreatorCatalog.filtered(value,"",[],biome).is_empty(): continue
			categories.add_item(GameText.message(value))
			categories.set_item_metadata(categories.item_count-1,value)
	for index: int in range(categories.item_count):
		if categories.get_item_metadata(index) == category: categories.select(index)
	var entries: Array = CreatorCatalog.filtered(category,"",recent,biome)
	page = clampi(page,0,maxi(0,(entries.size()-1)/page_size))
	previous.visible=true; previous.disabled=page<=0
	next.visible=true; next.disabled=(page+1)*page_size>=entries.size()
	var key: Array = [biome,category if entries.is_empty() else "",stamp_container_color,current]
	for index: int in range(page*page_size,mini(entries.size(),(page+1)*page_size)): key.append(entries[index][0])
	if key == _tile_key:
		for tile: Node in tiles.get_children():
			if not tile is Button: continue
			var family: Array = CreatorCatalog.family(tile.name.trim_prefix("Asset_"))
			var chosen: bool = not family.is_empty() and (current == family[0] or current in family[3])
			if tile.button_pressed == chosen: continue
			tile.set_pressed_no_signal(chosen)
			EditorStyle.card(tile,chosen)
		return
	_tile_key = key
	_clear(tiles)
	for index: int in range(page*page_size,mini(entries.size(),(page+1)*page_size)):
		var asset: Array = entries[index]
		var chosen: bool = current == asset[0] or current in asset[3]
		var kind: String = current if chosen else str(asset[0])
		var title: String = CreatorCatalog.label(current) if chosen and current != asset[0] else str(asset[1])
		var tile: Button = ObjectThumbnail.make(kind,title,chosen,_activate_asset.bind(asset[0]),biome,stamp_container_color if asset[0] == "container" else "")
		tile.name = "Asset_"+str(asset[0]); tiles.add_child(tile)
	if entries.is_empty(): tiles.add_child(MenuStyle.label("No matching objects" if category!="Recent" else "Choose an object to add it here",16))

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
