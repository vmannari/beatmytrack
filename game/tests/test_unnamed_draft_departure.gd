extends SceneTree
## UDR01: unnamed autosaves can survive departure without a named original.
var checks: int = 0
var failures: int = 0
var departures: int = 0

class Editor extends "res://core/features/editor.gd":
	var fail_save: bool = false
	func run_save_draft(_background: bool = false) -> Error:
		if fail_save:
			storage.last_error = "Injected full disk"
			return ERR_FILE_CANT_WRITE
		return storage.save_wip(editor_state.document)

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok: failures += 1; printerr("FAIL: ",message)

func _initialize() -> void: run.call_deferred()

func run() -> void:
	root.size = Vector2i(960,540)
	root.gui_embed_subwindows = true
	var editor := Editor.new()
	editor.editor_state = preload("res://editor/editor_state.gd").new()
	editor.storage = TrackLibrary.new("user://unnamed-departure-tests/"+TrackLibrary.unique_id())
	editor.editor_state.document = TrackDocument.create_default()
	editor.editor_state.document.id = "unnamed"
	editor.editor_state.document.name = "My circuit"
	editor.mount = Control.new()
	root.add_child(editor); root.add_child(editor.mount)
	check(editor.storage.save_wip(editor.editor_state.document) == OK,"initial autosave exists")
	var leave: Callable = func() -> void: departures += 1
	editor.run_confirm_editor_departure(leave)
	var dialog: ConfirmationDialog = editor.mount.find_child("SaveChangesDialog",true,false)
	check(dialog.get_ok_button().disabled,"unnamed draft does not require a name to keep autosave")
	var explanation: Label = dialog.find_child("AutosaveExplanation",true,false)
	check(explanation.text.contains("entire draft"),"deletion explains the loss of the complete unnamed draft")
	await process_frame; await process_frame
	var field: LineEdit = dialog.find_child("SaveDraftName",true,false)
	check(explanation.get_global_rect().end.y <= field.get_global_rect().position.y,"explanation and name field do not overlap")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("res://../docs/evidence/unnamed-test-draft-2026-11-29/departure.png") == OK,"capture departure dialog")
	dialog.custom_action.emit(&"keep")
	check(departures == 1,"keep autosave permits departure")
	var entries: Array[Dictionary] = editor.storage.editable_entries()
	check(entries.size() == 1 and entries[0].document == editor.editor_state.document,"unnamed draft remains discoverable and exact after departure")
	check(editor.storage.load_document("unnamed").is_empty(),"keep does not require or create a named original")
	await process_frame
	editor.fail_save = true
	editor.run_confirm_editor_departure(leave)
	dialog = editor.mount.find_child("SaveChangesDialog",true,false)
	dialog.custom_action.emit(&"keep")
	check(departures == 1,"failed autosave prevents departure")
	check(not editor.storage.load_wip("unnamed").is_empty(),"failed save preserves previous recovery")
	await process_frame
	editor.run_confirm_editor_departure(Callable(),false)
	dialog = editor.mount.find_child("SaveChangesDialog",true,false)
	var keep_hidden: bool = false
	for button: Node in dialog.find_children("*","Button",true,false):
		if button.text == "Keep autosave": keep_hidden = not button.visible
	check(keep_hidden,"explicit naming keeps its naming-only flow")
	editor.mount.queue_free(); editor.queue_free()
	await process_frame
	print("UNNAMED_DRAFT_DEPARTURE: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
