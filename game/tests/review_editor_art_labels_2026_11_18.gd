extends "res://tests/test_editor_workflows_2026_11_17.gd"
## Focused native appearance review; disposable offline document/storage only.
func fixture() -> void:
	if is_instance_valid(app.canvas) and is_instance_valid(app.editor_world): await settle()
	app.canvas = null; app.editor_pending_tools.clear(); app.editor_view.clear()
	app.history.clear(); app.redo_history.clear(); app.editor_saved_snapshot.clear()
	var doc: Dictionary = TrackDocument.create_blank()
	doc.id = "art_labels_review"; doc["automatic_scenery"] = false
	app.document = doc
	await app._show_screen("create"); await settle(); await frames(8)
	app.canvas.fit(); await frames(4)
	out = ProjectSettings.globalize_path("res://../docs/evidence/editor-art-labels-2026-11-18/"+RenderingServer.get_current_rendering_method())
	DirAccess.make_dir_recursive_absolute(out)

func art_and_footer() -> void:
	if app.editor_status.size.y > 28:
		print("FEEDBACK_GEOMETRY ",{"size":app.editor_status.size,"minimum":app.editor_status.get_combined_minimum_size(),"visible":app.editor_status.is_visible_in_tree()})
	bounds()
	for key: String in ["road","paint","objects"]:
		var button: EditorButton = app.editor_mode_buttons[key]
		var expected: String = {"road":"road","paint":"surfaces","objects":"objects"}[key]
		check(button.glyph == expected and EditorButton.ILLUSTRATIONS.has(expected),"category uses original illustrated artwork: "+key)
		var texture: Texture2D = EditorButton.ILLUSTRATIONS[expected]
		check(texture.get_width() > 0 and texture.get_height() > 0,"category illustration is loaded: "+key)
		var caption: Label = button.find_child("ToolCaption",true,false)
		check(caption != null and not caption.is_visible_in_tree() and not button.tooltip_text.is_empty(),"icon-only category retains its tooltip: "+key)
	var heading: Control = app.root_ui.find_child("EditorDockHeading",true,false)
	check(not heading.visible and not app.editor_status.is_visible_in_tree(),"normal tools have no persistent instruction row")
	if not app.object_browser.visible:
		var dock: Control = app.root_ui.find_child("EditorToolDock",true,false)
		check(dock.size.y <= 136,"normal tools fit beneath the shared shelf header")

func workflow_reviews() -> void:
	for dimensions: Vector2i in [Vector2i(1280,720),Vector2i(960,432)]:
		root.size = dimensions; root.content_scale_size = dimensions
		await fixture(); art_and_footer()
		await shot("01-new-road-"+str(dimensions.x)+"x"+str(dimensions.y))
		var initial: Dictionary = app.document.duplicate(true)
		app.canvas.choose_piece("curve"); await frames(8); art_and_footer()
		await shot("02-road-preview-"+str(dimensions.x)+"x"+str(dimensions.y))
		await click_named("EditorObjects"); await frames(8); art_and_footer()
		await shot("03-library-"+str(dimensions.x)+"x"+str(dimensions.y))
		await click_named("EditorSurface"); await frames(8); art_and_footer()
		await shot("04-surfaces-"+str(dimensions.x)+"x"+str(dimensions.y))
		check(app.document == initial and app.history.is_empty(),"visual/tool changes do not author document content")
		await click_named("EditorMoveView"); await frames(6)
		check(app.canvas.navigation_override and app.editor_status.is_visible_in_tree(),"explicit camera mode retains its temporary feedback")
		await click_named("EditorMoveView"); await frames(6); art_and_footer()
		app.editor_save_error = ERR_FILE_CANT_WRITE
		app.editor_save_message = "Could not save: fixture failure"
		app._build_editor_tools(); await frames(6)
		check(app.editor_status.is_visible_in_tree() and app.editor_save_button.is_visible_in_tree(),"save failure retains its message and Retry action")
		check(app.editor_status.text == app.editor_save_message,"save failure is not replaced with general instructions")
		await shot("05-save-error-"+str(dimensions.x)+"x"+str(dimensions.y))
		app.editor_save_error = OK; app.editor_save_message = ""; app._build_editor_tools(); await frames(6)
		art_and_footer()

func command_reviews() -> void:
	pass

func object_flow() -> void:
	pass
