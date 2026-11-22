extends "res://tests/test_editor_workflows_2026_11_17.gd"
## Focused native review of the newly disclosed, labelled choices.
func fixture() -> void:
	await super.fixture()
	out = ProjectSettings.globalize_path("res://../docs/evidence/editor-workflows-2026-11-17/menus-"+RenderingServer.get_current_rendering_method())
	DirAccess.make_dir_recursive_absolute(out)

func review_choice(name: String, minimum_items: int, label: String) -> void:
	var choice: OptionButton = app.root_ui.find_child(name,true,false)
	check(choice != null and choice.is_visible_in_tree() and choice.item_count >= minimum_items,"labelled choices available: "+name)
	if choice == null: return
	choice.show_popup(); await frames(5)
	var popup: PopupMenu = choice.get_popup()
	var popup_rect := Rect2(Vector2(popup.position),Vector2(popup.size))
	check(popup.visible and root.get_visible_rect().encloses(popup_rect),"choice popup stays inside landscape: "+name+" "+str(popup_rect)+" in "+str(root.get_visible_rect()))
	check(popup.get_theme_color("font_color").a == 1,"choice labels remain opaque: "+name)
	for index: int in range(popup.item_count): check(not popup.get_item_text(index).is_empty(),"choice has a label: "+name)
	await shot(label+"-"+str(root.size.y)); popup.hide(); await frames(3)

func workflow_reviews() -> void:
	for dimensions: Vector2i in [Vector2i(960,540),Vector2i(960,432)]:
		root.size = dimensions; root.content_scale_size = dimensions
		await fixture(); app._editor_category("objects"); await frames(6)
		await review_choice("ObjectCategory",4,"01-library-categories")
		app.object_browser.choose("barrier"); await frames(6)
		await review_choice("ObjectPlacement",4,"02-object-placement")
		app.object_browser.choose("rock"); await frames(6)
		await review_choice("ObjectVariant",2,"03-object-variants")
		app._editor_category("paint"); await frames(6)
		await review_choice("SurfacePlacementModes",3,"04-paint-modes")
		app._editor_module.run_choose_paint_mode("area"); await frames(6)
		await review_choice("AreaMaterial",7,"05-area-materials")

func command_reviews() -> void:
	pass

func object_flow() -> void:
	pass
