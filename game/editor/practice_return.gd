extends RefCounted

static func resume(editor: RefCounted, race: RefCounted, navigation: RefCounted, mount: Control, library: TrackLibrary, lifecycle: TrackLifecycle, actions: RefCounted) -> bool:
	if not is_instance_valid(mount) or not is_instance_valid(editor.canvas) or not is_instance_valid(editor.world): return false
	if mount.get_instance_id() != race.practice_editor.root or navigation.generation != race.practice_editor.navigation or navigation.screen != "create": return false
	if library != editor.test_library or (lifecycle != null and lifecycle.scope() != editor.test_scope) or VehicleCatalog.selected != editor.test_vehicle: return false
	if editor.document != editor.test_document or editor.canvas.document != editor.document: return false
	actions.close_race_loading.call()
	mount.process_mode = race.practice_editor.mode
	actions.race_menu_visible.call(true)
	load("res://track/native_track_visual.gd").reserve_editor_sections()
	GameSoundtrack.instance().show_menu()
	actions.update_editor_issues.call()
	actions.lifecycle_changed.call()
	return true
