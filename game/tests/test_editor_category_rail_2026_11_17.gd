extends "res://tests/test_editor_workflows_2026_11_17.gd"
## Native review of the owner's restored category rail, with retained gestures.
func fixture() -> void:
	await super.fixture()
	out = ProjectSettings.globalize_path("res://../docs/evidence/editor-category-rail-2026-11-17/"+RenderingServer.get_current_rendering_method())
	DirAccess.make_dir_recursive_absolute(out)

func workflow_reviews() -> void:
	for dimensions: Vector2i in [Vector2i(1280,720),Vector2i(960,540),Vector2i(960,432)]:
		root.size = dimensions; root.content_scale_size = dimensions
		await fixture(); bounds(); await shot("01-road-"+str(dimensions.x)+"x"+str(dimensions.y))
		var rail: Control = app.root_ui.find_child("EditorRailPanel",true,false)
		var fit_area: Rect2 = app._editor_module.run_editor_fit_area()
		check(fit_area.position.x >= rail.get_global_rect().end.x+12,"Fit view leaves the restored category rail clear")
		await click_named("EditorSurface"); await frames(8); bounds()
		await shot("02-surfaces-"+str(dimensions.x)+"x"+str(dimensions.y))
		await click_named("EditorObjects"); await frames(8); bounds()
		await shot("03-library-"+str(dimensions.x)+"x"+str(dimensions.y))
		check(app.root_ui.find_child("EditorToolNavigation",true,false) == null,"bottom dock contains no duplicate categories")
		for button: EditorButton in app.editor_mode_buttons.values():
			var label: Label = button.find_child("ToolCaption",true,false)
			check(label != null and not label.is_visible_in_tree() and button.accessibility_name == GameText.message(button.text),"icon-only category retains its accessible name: "+button.text)
		app.object_browser.choose("crate"); await frames(8); bounds()
		var initial: Dictionary = app.document.duplicate(true)
		tap(app.canvas,app.canvas.to_screen(Vector2.ZERO)); await frames(8); bounds()
		check(app.canvas.selected_object == 0 and app.document == initial,"restored navigation preserves occupied-object reselection")
		await shot("04-selection-"+str(dimensions.x)+"x"+str(dimensions.y))
		await click_named("ObjectSelectMode"); await frames(5)
		check(app.object_browser.visible and app.canvas.selected_object == -1 and app.canvas.mode == "objects","X returns to browsing in a safe idle state")

func command_reviews() -> void:
	pass
