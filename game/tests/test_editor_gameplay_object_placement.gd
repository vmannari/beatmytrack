extends "res://tests/test_editor_workflows_2026_11_17.gd"
## Native picker, placement, undo and persisted object data.

func workflow_reviews() -> void:
	out = ProjectSettings.globalize_path("res://../docs/evidence/editor-gameplay-objects-2026-11-18/"+RenderingServer.get_current_rendering_method())
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(960,540); root.content_scale_size = root.size
	await fixture()
	var initial: Array = app.document.objects.duplicate(true)
	for kind: String in ["jump_timber_ramp","foam_block","gravel_trap"]:
		check(CreatorCatalog.label(kind) == CreatorCatalog.family(kind)[1],kind+" uses one title in the picker and placement controls")
	await click_named("EditorObjects")
	for test: Array in [["jump_timber_ramp","Props",Vector2(-12,-18)], ["gravel_trap","Props",Vector2(12,18)], ["foam_block","Barriers",Vector2(9,-18)]]:
		if not app.object_browser.visible: await click_named("EditorBrowseObjects")
		await select_category(test[1])
		var node_name: String = "Asset_"+str(test[0])
		var tile: ObjectThumbnail = app.object_browser.tiles.get_node_or_null(node_name)
		while tile == null and not app.object_browser.next.disabled:
			await click_named("NextObjects")
			tile = app.object_browser.tiles.get_node_or_null(node_name)
		check(tile != null and root.get_visible_rect().encloses(tile.get_global_rect()),str(test[0])+" has a reachable compact editor card")
		if tile == null: return
		for frame: int in range(60):
			if tile._image.texture != null: break
			await frames(1)
		check(tile._image.texture != null,str(test[0])+" renders an actual model preview")
		await shot("picker-"+str(test[0]))
		await click_named(node_name)
		var button: Button = app.root_ui.find_child("EditorBrowseObjects",true,false)
		check(not app.object_browser.visible and app.canvas.mode == "place" and button.text.begins_with(CreatorCatalog.label(test[0])),str(test[0])+" starts placement with the correct name")
		var count: int = app.document.objects.size()
		tap(app.canvas,app.canvas.to_screen(test[2])); await settle()
		check(app.document.objects.size() == count+1,str(test[0])+" places once through the normal canvas action")
		if app.document.objects.size() != count+1: return
		var placed: Dictionary = app.document.objects[-1]
		var matches: bool = placed.kind == test[0] if test[0] != "jump_timber_ramp" else placed.kind == "jump" and JumpProfiles.id(placed) == "timber_ramp_v1"
		check(matches,str(test[0])+" persists the selected object identity")
	var placed_objects: Array = app.document.objects.duplicate(true)
	await shot("objects-placed")
	app._undo(); await settle()
	check(app.document.objects == placed_objects.slice(0,-1),"Undo removes exactly the last placement")
	app._redo(); await settle()
	check(app.document.objects == placed_objects and app.document.objects.slice(0,initial.size()) == initial,"Redo restores the exact object and leaves the original props intact")
	check(app.library.save_document(app.document) == OK and app.library.load_document(app.document.id).objects == placed_objects,"all added objects survive normal track file save and reload")

func select_category(category: String) -> void:
	var menu: OptionButton = app.object_browser.categories
	for index: int in range(menu.item_count):
		if menu.get_item_metadata(index) == category:
			menu.select(index); menu.item_selected.emit(index)
			await frames(5)
			return

func command_reviews() -> void:
	pass

func object_flow() -> void:
	pass
