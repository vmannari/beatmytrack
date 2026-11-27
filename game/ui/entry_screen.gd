extends RefCounted
## Shared native views for launch and subsequent account visits.

static func create_root(layer: CanvasLayer) -> Control:
	var root := Control.new()
	root.clip_contents = true
	MenuStyle.fill(root)
	root.theme = MenuStyle.theme()
	layer.add_child(root)
	return root

static func account(root: Control, online: Node, proceed: Callable) -> void:
	var background := preload("res://ui/account_backdrop.gd").new()
	MenuStyle.fill(background)
	root.add_child(background)
	var margin := MarginContainer.new()
	MenuStyle.fill(margin)
	for side: String in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 32 if side in ["left", "right"] else 16)
	root.add_child(margin)
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(center)
	var panel := preload("res://ui/account_panel.gd").new()
	panel.account = online
	# Finish the guest button's input dispatch before replacing its menu tree.
	# Otherwise that same release can activate the newly created car picker.
	panel.continue_requested.connect(proceed,CONNECT_DEFERRED)
	center.add_child(panel)
	var fit_card := func() -> void:
		if not is_instance_valid(panel) or not panel.is_inside_tree(): return
		panel.fit_width()
	root.resized.connect(fit_card)
	fit_card.call_deferred()

static func restoring(root: Control) -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color("101a26")
	MenuStyle.fill(backdrop)
	root.add_child(backdrop)
	var center := CenterContainer.new()
	MenuStyle.fill(center)
	root.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 24)
	center.add_child(column)
	column.add_child(MenuBrand.new())
	var fact := MenuStyle.label("", 22)
	fact.name = "LoadingFact"
	fact.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fact.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(fact)
	GameText.bind(fact, preload("res://ui/loading_facts.gd").random_fact())
	var loading_root: Control = root
	var resize_fact := func() -> void:
		column.custom_minimum_size.x = minf(600.0, maxf(1.0, loading_root.size.x - 64.0))
	loading_root.resized.connect(resize_fact)
	resize_fact.call()
