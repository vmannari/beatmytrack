extends RefCounted
## Live editor ownership. App exposes entry points used by navigation and racing.

var document: Dictionary = {}
var canvas: Control
var status: Label
var guidance: String = ""
var test_button: Button
var publish_button: Button
var share_button: Button
var view: Dictionary = {}
var return_screen: String = "biome"
var return_draft_view: Dictionary = {}
var mode_buttons: Dictionary = {}
var tools_open: bool = false
var tools_panel: PanelContainer
var map_panel: PanelContainer
var undo: Button
var redo: Button
var world: Control
var object_browser_state: Dictionary = {}
var object_browser: Control
var object_population_panel: Control
var palette: Control
var context: HBoxContainer
var surface_toolbar: PanelContainer
var surface_actions: HBoxContainer
var issue_button: Button
var issues: Array[Dictionary] = []
var geometry: String = ""
var object_controls_panel: PanelContainer
var object_controls: Control
var object_property: String = ""
var _object_controls_target: String = ""
var inspector: VBoxContainer
var preview_cancel: RefCounted
var preview_thread: Thread
var road_preview_due_ms: int = 0
var preview_document: Dictionary = {}
var raster_cache: Dictionary = {"enabled":true}
var compiled_cache: Array[Dictionary] = []
var writes = preload("res://editor/write_queue.gd").new()
var saved_snapshot: Dictionary = {}
var route_pieces: Array = []
var route_fields: Dictionary = {}
var loading: PanelContainer
var pending_road_bake: Dictionary = {}
var save_button: Button
var save_error: Error = OK
var save_message: String = ""
var pending_tools: Dictionary = {}
var pending_id: String = ""
var issue_cursor: int = -1
var hint_generation: int = 0
var hint_active: bool = false
var wip_saved: String = ""
var wip_snapshot: Dictionary = {}
var wip_store: TrackLibrary
var saved_store: TrackLibrary
var wip_disk_hash: String = ""
var saved_disk_hash: String = ""
var retry_original: bool = false

var session = preload("res://editor/editor_session.gd").new()

var test_library: TrackLibrary = null

var test_scope: String = ""

var test_vehicle: String = "compact"

var test_document: Dictionary = {}

var test_return_to_drafts: bool = false

var test_save_context: Dictionary = {}

var test_save_dialog: AcceptDialog = null

var publication_dialog: AcceptDialog = null

var publication_active: bool = false

var exiting: bool = false
var last_scene: Dictionary = {}
var entry_reads: Node
var entry_script: Node
var entry_theme: String

func release_entry_reads() -> void:
	if is_instance_valid(entry_reads): entry_reads.cancel()
	entry_reads = null
	entry_theme = ""

func trim_entry() -> void:
	drop_last_scene()
	release_entry_reads()
	if is_instance_valid(entry_script): entry_script.cancel()

func drop_last_scene() -> void:
	if not last_scene.is_empty():
		last_scene.visual.free()
		last_scene = {}

func take_last_scene(storage: TrackLibrary) -> Dictionary:
	if last_scene.is_empty(): return {}
	if last_scene.storage != storage or last_scene.document != document:
		drop_last_scene()
		return {}
	var scene := last_scene
	last_scene = {}
	return scene

func preview_busy() -> bool:
	return preview_thread != null or road_preview_due_ms != 0

func finish_preview() -> void:
	road_preview_due_ms = 0
	if preview_thread != null:
		if preview_cancel != null: preview_cancel.cancel()
		var discarded: NativeTrack = preview_thread.wait_to_finish()
		if discarded != null and (discarded.editor_entry_road_job != null or not discarded.editor_cover_packet.is_empty()):
			load("res://editor/road_preparation_job.gd").discard_entry(discarded)
		preview_thread = null
	preview_document = {}
