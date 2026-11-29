extends Node
## Menu shell and navigation state. Native feature composition loads on demand.

var garage_state = preload("res://core/garage_state.gd").new()
var modes = preload("res://core/competition_state.gd").new()
var navigation = preload("res://core/navigation_state.gd").new()
var race_state = preload("res://core/race_state.gd").new()
var editor_state = preload("res://editor/editor_state.gd").new()

var ObjectControls: Script:
	get: return _feature_resource("res://editor/object_properties.gd")
var GAME_SCENE: PackedScene:
	get: return _feature_resource("res://core/game.tscn")
const EntryScreen = preload("res://ui/entry_screen.gd")
const AccountController = preload("res://backend/account_controller.gd")
const ProductTelemetry = preload("res://backend/product_telemetry.gd")
const RaceLoading = preload("res://ui/race_loading.gd")
var PublicationPrompt: Script:
	get: return _feature_resource("res://ui/publication_dialog.gd")
const RACE_LOAD_DEADLINE_SECONDS: float = 45.0
const RACE_LOAD_DRAW_WAIT_MSEC: int = 2000
var race_loading: RaceLoading:
	get: return race_state.loading
	set(value): race_state.loading = value
var tutorial: Node
var _tutorial_existing_save: bool = false
var BUILTIN_IDS: Array[String] = BuiltinTracks.ids()
var screen: String:
	get: return navigation.screen
	set(value): navigation.screen = value
var menu_open_costs: Dictionary = {}
var root_ui: Control:
	set(value):
		root_ui = value
		if is_instance_valid(_editor_module): _editor_module.mount = value
		if _feature_resources.has("res://core/features/race.gd"): _feature_resources["res://core/features/race.gd"].mount = value
var menu_body: Control
var menu_body_slot: Control
var menu_body_backgrounds: Array[Control] = []
var outgoing_menu_page: Control
var menu_neighbors: Dictionary = {}
var _race_mode_bodies: Dictionary = {}
# A cold destination owns its column immediately. Its controls are mounted after
# the first moving frame. Keep the last painted page for same-frame retargets.
var _menu_arrival_request: Callable
var _menu_prepared_generation: int = -1
var _menu_page_build: bool = false
var _menu_departure: Dictionary = {}
# GDScript initialization runs on the main thread. Hold the compiled menu
# scripts across visits; each feature still creates its controller on demand.
const ENTRY_MENU_SCRIPTS := [
	"res://ui/garage_preloaded_studio.gd", "res://core/features/garage.gd",
	"res://core/features/rivalry.gd",
]
const MENU_SCRIPTS := ENTRY_MENU_SCRIPTS + [
	"res://editor/editor_memory.gd", "res://core/features/daily.gd",
	"res://core/features/challenges.gd", "res://core/features/tracks.gd",
	"res://core/features/settings.gd", "res://ui/own_profile_page.gd",
	"res://ui/store_page.gd",
]
var _menu_scripts: Array[Script] = []
const MENU_TAB_ORDER: Array[String] = ["tracks", "biome", "garage", "store", "profile", "settings"]
var _garage_parking: Control:
	get: return garage_state.parking
	set(value): garage_state.parking = value
var _retained_garage: Control:
	get: return garage_state.page
	set(value): garage_state.page = value
var _garage_preloader: Node:
	get: return garage_state.preloader
	set(value):
		garage_state.preloader = value
		if is_instance_valid(value): _configure_garage_preloader(value)
var _garage_picture_navigation: int = 0
var _retained_profile_car: Control
var race_profile_enabled: bool:
	get: return race_state.profile_enabled
	set(value): race_state.profile_enabled = value
var _rivalry_parking: Control
var _retained_rivalry_page: Control
var _retained_rivalry_scope: String = ""
var cosmetic_economy: Node
var appearance_sync: Node
var header_car_cache: Node
var achievements: Node
var race_ad_breaks: Node
var game_configuration: Node
var _ad_input_blocker: Control
var _ad_previous_focus: WeakRef
var achievement_notification: Control
var _achievement_finale: String = ""
var _reviewed_rivalry_summaries: Dictionary = {}
var _achievement_challenges: Dictionary = {}
var _suspended_menu: Dictionary = {}
var menu_neighbor_direction: int = 0
var returning_menu_neighbor: Dictionary = {}
const MENU_PAGE_GAP: float = 64.0
var menu_page_motion: Tween
var _preparing_rivalry_motion: Tween
var _menu_departure_motion: Tween
var race_mode_transition_rail: RaceModeRail
const RACE_MODE_PAGES: Array[String] = ["rivalry", "daily", "tracks", "challenges"]
var _race_mode_request: int = 0
var _rivalry_entry_pending: bool = false
var _rivalry_entry_progress: ProgressBar
var _daily_track_cache: Dictionary = {}
var _daily_track_cache_scope: String = ""
var rivalry_standings_view: Dictionary = {}
var menu_edge_motion: Tween
var menu_drag_offset: float = 0.0
var content: VBoxContainer:
	set(value):
		content = value
		if is_instance_valid(_editor_module): _editor_module.content = value
		if _feature_resources.has("res://core/features/garage.gd"): _feature_resources["res://core/features/garage.gd"].content = value
var menu_layer: CanvasLayer
var game: Node:
	get: return race_state.game
	set(value): race_state.game = value
var selected_track: NativeTrack:
	get: return navigation.selected_track
	set(value): navigation.selected_track = value
var library: TrackLibrary = TrackLibrary.new():
	set(value):
		library = value
		if is_instance_valid(_editor_module): _editor_module.storage = value
		if _feature_resources.has("res://core/features/race.gd"): _feature_resources["res://core/features/race.gd"].library = value
var document: Dictionary:
	get: return editor_state.document
	set(value): editor_state.document = value
var EDITOR_HISTORY: Script:
	get: return _feature_resource("res://editor/editor_history.gd")
var editor_session: RefCounted:
	get: return editor_state.session
	set(value): editor_state.session = value
var history: Array[Dictionary]:
	get: return editor_session.undo
	set(value): editor_session.undo = value
var redo_history: Array[Dictionary]:
	get: return editor_session.redo
	set(value): editor_session.redo = value
var canvas: Control:
	get: return editor_state.canvas
	set(value): editor_state.canvas = value
var editor_status: Label:
	get: return editor_state.status
	set(value): editor_state.status = value
var editor_guidance: String:
	get: return editor_state.guidance
	set(value): editor_state.guidance = value
var test_button: Button:
	get: return editor_state.test_button
	set(value): editor_state.test_button = value
var publish_button: Button:
	get: return editor_state.publish_button
	set(value): editor_state.publish_button = value
var share_button: Button:
	get: return editor_state.share_button
	set(value): editor_state.share_button = value
var capture_path: String = ""
var returning_to_editor: bool:
	get: return race_state.returning_to_editor
	set(value): race_state.returning_to_editor = value
var ui_touch_scale: float:
	get: return race_state.touch_scale
	set(value): race_state.touch_scale = value
var ui_left_handed: bool:
	get: return race_state.left_handed
	set(value): race_state.left_handed = value
var records: LocalRecords = LocalRecords.new():
	set(value):
		records = value
		if is_instance_valid(_editor_module): _editor_module.records = value
		if _feature_resources.has("res://core/features/race.gd"): _feature_resources["res://core/features/race.gd"].records = value
		if _feature_resources.has("res://core/features/garage.gd"): _feature_resources["res://core/features/garage.gd"].records = value
		if is_instance_valid(_garage_preloader): _garage_preloader.records = value
var editor_view: Dictionary:
	get: return editor_state.view
	set(value): editor_state.view = value
var editor_return_screen: String:
	get: return editor_state.return_screen
	set(value): editor_state.return_screen = value
var editor_return_draft_view: Dictionary:
	get: return editor_state.return_draft_view
	set(value): editor_state.return_draft_view = value
var editor_mode_buttons: Dictionary:
	get: return editor_state.mode_buttons
	set(value): editor_state.mode_buttons = value
var editor_tools_open: bool:
	get: return editor_state.tools_open
	set(value): editor_state.tools_open = value
var editor_tools_panel: PanelContainer:
	get: return editor_state.tools_panel
	set(value): editor_state.tools_panel = value
var editor_map_panel: PanelContainer:
	get: return editor_state.map_panel
	set(value): editor_state.map_panel = value
var editor_undo: Button:
	get: return editor_state.undo
	set(value): editor_state.undo = value
var editor_redo: Button:
	get: return editor_state.redo
	set(value): editor_state.redo = value
var editor_world: Control:
	get: return editor_state.world
	set(value): editor_state.world = value
var object_browser_state: Dictionary:
	get: return editor_state.object_browser_state
	set(value): editor_state.object_browser_state = value
var object_browser: Control:
	get: return editor_state.object_browser
	set(value): editor_state.object_browser = value
var object_population_panel: Control:
	get: return editor_state.object_population_panel
	set(value): editor_state.object_population_panel = value
var editor_palette: Control:
	get: return editor_state.palette
	set(value): editor_state.palette = value
var editor_context: HBoxContainer:
	get: return editor_state.context
	set(value): editor_state.context = value
var surface_toolbar: PanelContainer:
	get: return editor_state.surface_toolbar
	set(value): editor_state.surface_toolbar = value
var surface_actions: HBoxContainer:
	get: return editor_state.surface_actions
	set(value): editor_state.surface_actions = value
var editor_issue_button: Button:
	get: return editor_state.issue_button
	set(value): editor_state.issue_button = value
var editor_issues: Array[Dictionary]:
	get: return editor_state.issues
	set(value): editor_state.issues = value
var editor_geometry: String:
	get: return editor_state.geometry
	set(value): editor_state.geometry = value
var object_controls_panel: PanelContainer:
	get: return editor_state.object_controls_panel
	set(value): editor_state.object_controls_panel = value
var object_controls: Control:
	get: return editor_state.object_controls
	set(value): editor_state.object_controls = value
var editor_object_property: String:
	get: return editor_state.object_property
	set(value): editor_state.object_property = value
var _object_controls_target: String:
	get: return editor_state._object_controls_target
	set(value): editor_state._object_controls_target = value
var editor_inspector: VBoxContainer:
	get: return editor_state.inspector
	set(value): editor_state.inspector = value
var browser_state: Dictionary:
	get: return navigation.browser
	set(value): navigation.browser = value
var _discovery_provider: RefCounted
var discovery_provider: RefCounted:
	get:
		if _discovery_provider == null: _discovery_provider = load("res://ui/track_discovery_provider.gd").new()
		return _discovery_provider
	set(value): _discovery_provider = value
var track_catalog: TrackCatalog:
	set(value):
		track_catalog = value
		if _feature_resources.has("res://core/features/race.gd"): _feature_resources["res://core/features/race.gd"].track_catalog = value
		if _feature_resources.has("res://core/features/garage.gd"): _feature_resources["res://core/features/garage.gd"].track_catalog = value
var pending_menu_notice: String:
	get: return navigation.pending_notice
	set(value): navigation.pending_notice = value
var publication_notification: PanelContainer
var _publication_request_active: bool:
	get: return editor_state.publication_active
	set(value): editor_state.publication_active = value
var _publication_dialog: AcceptDialog:
	get: return editor_state.publication_dialog
	set(value): editor_state.publication_dialog = value
var _queued_track_link: String:
	get: return navigation.queued_track_link
	set(value): navigation.queued_track_link = value
var _track_link_generation: int = 0
var editor_preview_cancel: RefCounted:
	get: return editor_state.preview_cancel
	set(value): editor_state.preview_cancel = value
var editor_preview_thread: Thread:
	get: return editor_state.preview_thread
	set(value): editor_state.preview_thread = value
var editor_preview_document: Dictionary:
	get: return editor_state.preview_document
	set(value): editor_state.preview_document = value
var editor_raster_cache: Dictionary:
	get: return editor_state.raster_cache
	set(value): editor_state.raster_cache = value
var editor_compiled_cache: Array[Dictionary]:
	get: return editor_state.compiled_cache
	set(value): editor_state.compiled_cache = value
const EDITOR_COMPILED_BUDGET: int = 16 * 1024 * 1024
var editor_memory = preload("res://core/app_memory.gd").new()
var _editor_exiting: bool:
	get: return editor_state.exiting
	set(value): editor_state.exiting = value
var editor_commits:
	get: return editor_session.commits
	set(value): editor_session.commits = value
var editor_validation_document: Dictionary:
	get: return editor_session.validated
	set(value): editor_session.validated = value
var editor_validation_errors: Array[String]:
	get: return editor_session.errors
	set(value): editor_session.errors = value
var editor_workflow_presentation: Dictionary:
	get: return editor_session.workflow
	set(value): editor_session.workflow = value
var editor_writes: RefCounted:
	get: return editor_state.writes
	set(value): editor_state.writes = value
var editor_saved_snapshot: Dictionary:
	get: return editor_state.saved_snapshot
	set(value): editor_state.saved_snapshot = value
var editor_route_pieces: Array:
	get: return editor_state.route_pieces
	set(value): editor_state.route_pieces = value
var editor_route_fields: Dictionary:
	get: return editor_state.route_fields
	set(value): editor_state.route_fields = value
var editor_loading: PanelContainer:
	get: return editor_state.loading
	set(value): editor_state.loading = value
var editor_pending_road_bake: Dictionary:
	get: return editor_state.pending_road_bake
	set(value): editor_state.pending_road_bake = value
var editor_save_button: Button:
	get: return editor_state.save_button
	set(value): editor_state.save_button = value
var editor_save_error: Error:
	get: return editor_state.save_error
	set(value): editor_state.save_error = value
var editor_save_message: String:
	get: return editor_state.save_message
	set(value): editor_state.save_message = value
var editor_pending_tools: Dictionary:
	get: return editor_state.pending_tools
	set(value): editor_state.pending_tools = value
var editor_pending_id: String:
	get: return editor_state.pending_id
	set(value): editor_state.pending_id = value
var editor_gesture_history: Array[Dictionary]:
	get: return editor_session.gesture_undo
	set(value): editor_session.gesture_undo = value
var editor_gesture_redo: Array[Dictionary]:
	get: return editor_session.gesture_redo
	set(value): editor_session.gesture_redo = value
var editor_issue_cursor: int:
	get: return editor_state.issue_cursor
	set(value): editor_state.issue_cursor = value
var editor_hint_generation: int:
	get: return editor_state.hint_generation
	set(value): editor_state.hint_generation = value
var editor_hint_active: bool:
	get: return editor_state.hint_active
	set(value): editor_state.hint_active = value
var editor_wip_saved: String:
	get: return editor_state.wip_saved
	set(value): editor_state.wip_saved = value
var editor_wip_snapshot: Dictionary:
	get: return editor_state.wip_snapshot
	set(value): editor_state.wip_snapshot = value
var editor_wip_store: TrackLibrary:
	get: return editor_state.wip_store
	set(value): editor_state.wip_store = value
var editor_saved_store: TrackLibrary:
	get: return editor_state.saved_store
	set(value): editor_state.saved_store = value
var editor_wip_disk_hash: String:
	get: return editor_state.wip_disk_hash
	set(value): editor_state.wip_disk_hash = value
var editor_saved_disk_hash: String:
	get: return editor_state.saved_disk_hash
	set(value): editor_state.saved_disk_hash = value
var editor_retry_original: bool:
	get: return editor_state.retry_original
	set(value): editor_state.retry_original = value
var online: AccountController
var account_button: Button
var _account_setup_pending: bool = false
var startup_complete: bool = false
var _startup_continued: bool = false
var _entry_loaded_records := false
var _pending_menu_scripts: Array[String] = []
var profile_root: String
var guest_records: LocalRecords
var guest_library: TrackLibrary
const ProfileCoordinator = preload("res://core/profile_coordinator.gd")
var profiles: ProfileCoordinator
var active_profile: String:
	get: return profiles.current.scope if profiles != null else ""
var cloud: Node:
	set(value):
		cloud = value
		if is_instance_valid(_editor_module): _editor_module.cloud = value
		if _feature_resources.has("res://core/features/race.gd"): _feature_resources["res://core/features/race.gd"].cloud = value
		if is_instance_valid(_race_loader): _race_loader.cloud = value
		if _feature_resources.has("res://core/features/garage.gd"): _feature_resources["res://core/features/garage.gd"].cloud = value
var lifecycle: TrackLifecycle:
	set(value):
		lifecycle = value
		if is_instance_valid(_editor_module): _editor_module.publication = value
		if _feature_resources.has("res://core/features/race.gd"): _feature_resources["res://core/features/race.gd"].lifecycle = value
		if _feature_resources.has("res://core/features/garage.gd"): _feature_resources["res://core/features/garage.gd"].lifecycle = value
var test_library_snapshot: TrackLibrary:
	get: return editor_state.test_library
	set(value): editor_state.test_library = value
var test_scope_snapshot: String:
	get: return editor_state.test_scope
	set(value): editor_state.test_scope = value
var test_vehicle_snapshot: String:
	get: return editor_state.test_vehicle
	set(value): editor_state.test_vehicle = value
var cloud_root_override: String = ""
var cloud_ticket: Dictionary:
	get: return race_state.ticket
	set(value): race_state.ticket = value
var cloud_starting: bool:
	get: return race_state.starting
	set(value): race_state.starting = value
var _result_game_id: int:
	get: return race_state.result_game_id
	set(value): race_state.result_game_id = value
var _challenge_return_ui: Control
var _challenge_create_builder: Callable
var _challenge_return_screen: String = ""
var _navigation_generation: int:
	get: return navigation.generation
	set(value): navigation.generation = value
var rivalry: Node
var race_area_mode: String:
	get: return navigation.race_area
	set(value): navigation.race_area = value
var rivalry_section: String:
	get: return modes.rivalry_section
	set(value): modes.rivalry_section = value
var rivalry_track: int:
	get: return modes.rivalry_track
	set(value): modes.rivalry_track = value
var rivalry_ghost_choice: int:
	get: return modes.rivalry_ghost_choice
	set(value): modes.rivalry_ghost_choice = value
var rivalry_racing: bool:
	get: return modes.rivalry_racing
	set(value): modes.rivalry_racing = value
var rivalry_recording: Dictionary:
	get: return modes.rivalry_recording
	set(value): modes.rivalry_recording = value
var rivalry_result_pending: bool:
	get: return modes.rivalry_result_pending
	set(value): modes.rivalry_result_pending = value
var rivalry_race_details: Dictionary = {}
var rivalry_refresh_ticks: int = 0
var challenges: ChallengesClient
var challenge_racing: bool:
	get: return modes.challenge_racing
	set(value): modes.challenge_racing = value
var challenge_practice: bool:
	get: return modes.challenge_practice
	set(value): modes.challenge_practice = value
var challenge_recording: Dictionary:
	get: return modes.challenge_recording
	set(value): modes.challenge_recording = value
var challenge_result_view: bool:
	get: return modes.challenge_result_view
	set(value): modes.challenge_result_view = value
var challenge_browsing: bool = false
var challenge_seed: Dictionary = {}
var challenge_invitation: String = ""
var challenge_queued_invitation: String:
	get: return modes.challenge_queued_invitation
	set(value): modes.challenge_queued_invitation = value
var challenge_links: Node
var challenge_refresh_ticks: int = 0
var product_telemetry: Node
var client_quality: Node
var _telemetry_race_started: bool:
	get: return race_state.telemetry_started
	set(value): race_state.telemetry_started = value
var _telemetry_race_finished: bool:
	get: return race_state.telemetry_finished
	set(value): race_state.telemetry_finished = value
var selected_preparation: Node
var _publishing_slot_check_at: int = 0
var _publishing_slots_foreground: bool = true

func _notification(what: int) -> void:
	if what == NOTIFICATION_OS_MEMORY_WARNING:
		editor_state.trim_entry()
		_release_cached_race_modes(_race_mode_bodies)
		if not _suspended_menu.is_empty(): _release_cached_race_modes(_suspended_menu.race_modes)
		if ResourceLoader.has_cached("res://vehicle/effect_render_preparation.gd"): load("res://vehicle/effect_render_preparation.gd").trim_cache(self)
		if ResourceLoader.has_cached("res://vehicle/compact_detail.gd"): load("res://vehicle/compact_detail.gd").trim_front_cache()
		if is_instance_valid(_garage_preloader): _garage_preloader.evict()
		editor_memory.pressure_requested = true
		editor_memory.next_sample = 0
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:
		if is_instance_valid(canvas) and canvas.active_pointer != -99: canvas.cancel_gesture(false)
		_flush_editor_writes()
		_publishing_slots_foreground = false
		if race_ad_breaks != null:
			race_ad_breaks.observe_time(false)
			race_ad_breaks.flush_progress()
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN,NOTIFICATION_APPLICATION_RESUMED]:
		_publishing_slots_foreground = true
		if is_instance_valid(header_car_cache):
			header_car_cache.restore_selected()
			header_car_cache.resume_pending()
		if race_ad_breaks != null: race_ad_breaks.observe_time(false)
		_refresh_creation_slots(true)
		if appearance_sync != null and _background_work_allowed() and screen == "garage": appearance_sync.refresh_if_stale()

func _background_work_allowed() -> bool:
	if editor_state.entry_script != null and not editor_state.entry_script.done: return false
	if cloud_starting or is_instance_valid(race_loading) or is_instance_valid(_feature_loading): return false
	if not is_instance_valid(game): return true
	var session: RefCounted = game.get("track_session")
	return session != null and session.finished

func _wake_optional_work() -> void:
	if not is_inside_tree() or is_queued_for_deletion(): return
	if is_instance_valid(header_car_cache): header_car_cache.resume_pending()
	preload("res://backend/menu_snapshot_writer.gd").resume()
	if is_instance_valid(_garage_preloader): _garage_preloader.invalidate()
	# Results restore the race menu without _show_screen. Wake any achievement
	# receipt deferred during driving/loading as soon as its read is allowed.
	if achievements != null and _background_work_allowed(): achievements.resume_pending()

func _result_poll_allowed(area: String) -> bool:
	if not _background_work_allowed(): return false
	return (screen == "challenges" or challenge_result_view) if area == "challenges" else (screen == "rivalry" or rivalry_racing)

func _refresh_creation_slots(force: bool = false) -> void:
	if not _publishing_slots_foreground or screen not in ["create","drafts"] or is_instance_valid(game): return
	if not is_instance_valid(lifecycle) or lifecycle.cloud == null or not lifecycle.cloud.client.signed_in(): return
	var now: int = Time.get_ticks_msec()
	if not force and (not lifecycle.no_publishing_slots() or now < _publishing_slot_check_at): return
	# Studio awards can arrive while this page is open. Recheck on return and
	# at most once a minute while blocked; only explicit Publish sends a track.
	_publishing_slot_check_at = now+60000
	lifecycle.refresh_publishing_slots(true)

func _exit_tree() -> void:
	editor_state.release_entry_reads()
	_editor_exiting = true
	editor_state.drop_last_scene()
	_cancel_selected_preparation()
	_flush_editor_writes()
	if is_instance_valid(_challenge_return_ui): _challenge_return_ui.queue_free()
	_finish_preview_thread()

func _finish_preview_thread() -> void:
	editor_state.finish_preview()

func _process(delta: float) -> void:
	if _editor_module == null and editor_state.preview_thread != null and not editor_state.preview_thread.is_alive() and editor_state.preview_cancel != null and editor_state.preview_cancel.cancelled():
		editor_state.finish_preview()
	if editor_state.entry_script != null and screen not in ["create","biome","drafts"] and not editor_state.entry_script.cancelled():
		editor_state.trim_entry()
	if editor_state.entry_script != null and editor_state.entry_script.done and (editor_state.entry_script.cancelled() or _editor_module != null) and not is_instance_valid(_feature_loading):
		editor_state.entry_script.queue_free()
		editor_state.entry_script = null
	if menu_page_motion != null and delta > 0.0:
		# A late frame must not advance across most of the viewport in one draw.
		menu_page_motion.set_speed_scale(minf(1.0, (1.0 / 30.0) / delta))
	if race_ad_breaks != null:
		race_ad_breaks.enabled = OS.is_debug_build() and bool(records.settings.get("development_show_ads",false))
		race_ad_breaks.observe_time(_ad_play_active())
	# Hidden editor/menu state cannot supply information the active race uses.
	# A real OS pressure signal remains actionable while driving.
	if _opening_editor:
		# The preview worker is foreground work while the loading screen owns input.
		if editor_memory.pressure_requested: editor_memory.tick(self)
		_editor_module.run_poll_editor_frame()
		if is_instance_valid(canvas) and canvas.visual_preview != null and not canvas.preparing:
			editor_state.release_entry_reads()
			_close_feature_loading()
		elif not editor_state.preview_busy() and is_instance_valid(canvas) and canvas.native_preview == null:
			_editor_module.run_return_from_editor()
			_notice("Track could not be prepared. Try again.")
		return
	if not _background_work_allowed():
		if editor_memory.pressure_requested: editor_memory.tick(self)
		return
	_poll_selected_preparation()
	var has_native_menu: bool = is_instance_valid(_retained_garage) or (is_instance_valid(_garage_preloader) and _garage_preloader.has_work())
	if editor_memory.pressure_requested or (menu_page_motion == null and (screen == "create" or has_native_menu)):
		editor_memory.tick(self)
	if _feature_resources.has("res://core/features/editor.gd"):
		_feature_resources["res://core/features/editor.gd"].run_poll_editor_frame()

func _queue_editor_preview() -> void:
	_feature_resource("res://core/features/editor.gd").run_queue_editor_preview()

# The first account view and its live HTTP controller stay in their original
# tree until navigation. Provider callbacks and the focused control survive.
func resume_entry(controller: AccountController, view: Control, page: String, continued: bool, loaded_records: LocalRecords, foreground: bool) -> void:
	online = controller
	root_ui = view
	screen = page
	_account_setup_pending = true
	_startup_continued = continued
	_publishing_slots_foreground = foreground
	if loaded_records != null:
		records = loaded_records
		_entry_loaded_records = true

func _ready() -> void:
	var from_entry := is_instance_valid(root_ui)
	race_state.work_policy_changed.connect(_wake_optional_work.call_deferred)
	preload("res://backend/menu_snapshot_writer.gd").shared().background_allowed = _background_work_allowed
	get_tree().node_added.connect(_popup_node_added)
	if not from_entry: GameLanguage.instance().configure(records.path.get_base_dir().path_join("language.json"))
	var direct: bool = false
	var capture_screen: String = "tracks"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--track=") or argument == "--demo": direct = true
		if argument.begins_with("--capture="): capture_path = argument.trim_prefix("--capture=")
		if argument.begins_with("--screen="): capture_screen = argument.trim_prefix("--screen=")
	if direct:
		game = GAME_SCENE.instantiate()
		add_child(game)
		return
	guest_records = records
	guest_library = library
	_tutorial_existing_save = FileAccess.file_exists(records.path) or FileAccess.file_exists(records.path+".bak")
	profile_root = records.path.get_base_dir()
	if not _entry_loaded_records: records.load_records()
	GameSoundtrack.instance().bind_records(records)
	GameSoundtrack.instance().apply_settings(records.settings)
	if from_entry and not online.client.signed_in(): GameSoundtrack.instance().show_menu()
	library.owner_name = "Guest"
	if online == null:
		online = AccountController.new()
		online.client.session_path = preload("res://persistence/profile_paths.gd").session_file(profile_root)
	if not online.is_inside_tree(): add_child(online)
	online.client.prepare_menu_services()
	online.client.resume_recovery.background_allowed = _background_work_allowed
	menu_layer = CanvasLayer.new()
	menu_layer.layer = 20
	add_child(menu_layer)
	var new_session: bool = from_entry or (capture_path.is_empty() and not online.client.has_saved_session() and not online.client.signed_in())
	if new_session and not from_entry:
		# The account controller owns these controls and can accept input while
		# the race, Garage and publishing services are being attached.
		online.start_session()
		_show_screen("account")
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			await get_tree().process_frame
	race_ad_breaks = load("res://platform/race_ad_breaks.gd").new()
	race_ad_breaks.client = online.client
	race_ad_breaks.storage_path = profile_root.path_join("ad_cadence.json")
	race_ad_breaks.blocking_changed.connect(_ad_blocking_changed)
	add_child(race_ad_breaks)
	cosmetic_economy = load("res://backend/cosmetic_economy.gd").new()
	cosmetic_economy.records = records
	cosmetic_economy.client = online.client
	cosmetic_economy.background_allowed = _background_work_allowed
	add_child(cosmetic_economy)
	appearance_sync = load("res://backend/appearance_sync.gd").new()
	appearance_sync.client = online.client
	appearance_sync.refresh_allowed = _background_work_allowed
	add_child(appearance_sync)
	appearance_sync.bind_records(records)
	appearance_sync.changed.connect(_garage_appearance_changed)
	header_car_cache = load("res://ui/header_car_appearance_cache.gd").new()
	header_car_cache.allowed = _header_car_work_allowed
	header_car_cache.read_allowed = _header_car_read_allowed
	header_car_cache.capture_allowed = _header_car_capture_allowed
	header_car_cache.capture_started.connect(_header_car_capture_started)
	header_car_cache.capture_finished.connect(_header_car_capture_finished)
	header_car_cache.changed.connect(_header_car_picture_ready)
	add_child(header_car_cache)
	header_car_cache.bind_records(records)
	achievements = load("res://backend/achievements_client.gd").new()
	achievements.client = online.client
	achievements.refresh_allowed = _background_work_allowed
	achievements.records = records
	achievements.directory = profile_root.path_join("achievement_cache")
	add_child(achievements)
	achievements.sync_identity()
	product_telemetry = ProductTelemetry.new()
	product_telemetry.client = online.client
	product_telemetry.enabled = bool(records.settings.get("optional_analytics",false))
	online.client.analytics_opt_in = product_telemetry.enabled
	product_telemetry.storage_path = profile_root.path_join("product_telemetry.json")
	product_telemetry.observations_due.connect(_telemetry_observe_activity)
	add_child(product_telemetry)
	game_configuration = load("res://backend/game_configuration.gd").new()
	game_configuration.client = online.client
	game_configuration.telemetry = product_telemetry
	product_telemetry.configuration = game_configuration
	game_configuration.storage_path = profile_root.path_join("game_configuration.json")
	online.client.game_configuration = game_configuration
	game_configuration.changed.connect(_remote_config_changed)
	game_configuration.rewarded_presented.connect(race_ad_breaks.rewarded_presented)
	add_child(game_configuration)
	race_ad_breaks.permission = game_configuration.permission
	online.account_removed.connect(_erase_removed_account)
	client_quality = load("res://backend/client_quality.gd").new()
	client_quality.telemetry = product_telemetry
	client_quality.app = self
	add_child(client_quality)
	cloud = load("res://backend/cloud_tracks.gd").new()
	cloud.changed.connect(_prime_free_race_comparisons)
	cloud.race_verified.connect(achievements.refresh_after_activity)
	cloud.client = online.client
	cloud.background_allowed = _background_work_allowed
	cloud.root_override = cloud_root_override
	add_child(cloud)
	cloud.load_cached()
	rivalry = load("res://backend/weekly_rivalry_client.gd").new()
	rivalry.client = online.client
	rivalry.result_poll_allowed = _result_poll_allowed.bind("rivalry")
	# Standings already carry the rivals' designs. Recheck a clean local garage
	# every five minutes here; pending edits still reconcile before a join.
	rivalry.appearance_sync = appearance_sync.refresh_if_stale.bind(5 * 60 * 1000)
	rivalry.appearance_provider = func(id: String) -> Dictionary:
		return {"vehicle_id":id,"livery":VehicleLivery.for_car(records.settings,id),"customisation":VehicleCustomisation.for_car(records.settings,id)}
	rivalry.cache_directory = cloud.cache_root().path_join("menu/rivalry")
	add_child(rivalry)
	rivalry.changed.connect(_rivalry_changed)
	preload("res://backend/world_ranking_client.gd").for_client(online.client).circuit_requested.connect(_open_world_circuit)
	challenges = ChallengesClient.new()
	challenges.client = online.client
	challenges.result_poll_allowed = _result_poll_allowed.bind("challenges")
	challenges.cloud = cloud
	add_child(challenges)
	challenges.changed.connect(_challenges_changed)
	challenge_links = load("res://platform/challenge_links.gd").new()
	add_child(challenge_links)
	challenge_links.invitation_received.connect(_receive_challenge)
	challenge_links.track_received.connect(_receive_track_link)
	challenge_links.results_share_failed.connect(_rivalry_share_failed)
	challenge_links.track_share_failed.connect(func(value: String) -> void: _notice("Couldn't open sharing. The track link was copied instead.\n"+value.get_slice("\n",value.get_slice_count("\n")-1)))
	var rivalry_timer := Timer.new()
	rivalry_timer.wait_time = 0.5
	rivalry_timer.autostart = true
	rivalry_timer.timeout.connect(func() -> void:
		if not _background_work_allowed(): return
		if challenges != null: challenges.poll_result()
		if screen == "challenges" and challenge_browsing and not is_instance_valid(game) and not challenges.busy:
			challenge_refresh_ticks += 1
			if challenge_refresh_ticks >= 60:
				challenge_refresh_ticks = 0
				challenges.refresh()
		if rivalry.busy or rivalry.model.sample or cloud_starting or is_instance_valid(race_loading): return
		if rivalry_result_pending: rivalry.poll_result()
		elif screen == "rivalry" and not is_instance_valid(game):
			rivalry_refresh_ticks += 1
			if rivalry_refresh_ticks >= 60:
				rivalry_refresh_ticks = 0
				rivalry.refresh())
	add_child(rivalry_timer)
	lifecycle = TrackLifecycle.new()
	lifecycle.cloud = cloud
	lifecycle.library = library
	lifecycle.records = records
	add_child(lifecycle)
	lifecycle.changed.connect(_lifecycle_changed)
	lifecycle.publication_accepted.connect(achievements.refresh_after_activity)
	var sync_timer := Timer.new()
	sync_timer.wait_time = 1.0
	sync_timer.autostart = true
	sync_timer.timeout.connect(func() -> void:
		_warm_next_menu_script()
		if not online.busy and _background_work_allowed():
			_refresh_creation_slots()
			cloud.flush_outbox()
			if not is_instance_valid(game): lifecycle.process_jobs())
	add_child(sync_timer)
	online.changed.connect(_account_changed)
	VehicleCatalog.selected = VehicleCatalog.valid_id(str(records.settings.get("selected_car", "compact")))
	ui_touch_scale = float(records.settings.get("touch_scale", 1.0))
	ui_left_handed = bool(records.settings.get("left_handed", false))
	var startup_fallback: NativeTrack = NativeTrack.read("res://resources/tracks/" + BUILTIN_IDS[0] + ".json")
	selected_track = startup_fallback
	publication_notification = load("res://ui/publication_notification.gd").new()
	publication_notification.app = self
	publication_notification.open_requested.connect(_view_publication_notification)
	publication_notification.dismissed.connect(_dismiss_publication_notification)
	publication_notification.share_requested.connect(func(item: Dictionary) -> void: _share_track_link(item.receipt))
	menu_layer.add_child(publication_notification)
	publication_notification.set_entries(lifecycle.publication_notifications())
	var achievement_layer := CanvasLayer.new()
	achievement_layer.name = "AchievementOverlayLayer"
	achievement_layer.layer = 30
	# Decorative awards must not count as a modal that blocks page swipes.
	achievement_layer.set_meta("menu_input_passthrough", true)
	add_child(achievement_layer)
	achievement_notification = load("res://ui/achievement_notification.gd").new()
	achievement_notification.app = self
	achievement_notification.service = achievements
	achievement_layer.add_child(achievement_notification)
	_remember_publication_news()
	# Restoring a saved account can wait on the service. A new Guest's
	# sign-in page is ready as soon as their local settings are available.
	if not new_session:
		_show_screen("restoring")
		if capture_path.is_empty(): await online.start_session()
	elif online.configured:
		# The provider may have completed while the services were attached.
		# Bind the current identity once all of its consumers are present.
		_account_changed()
	# Account restoration selects its own track through _select_player_storage.
	# Compile Guest's remembered creation only when Guest remains the owner.
	if active_profile.is_empty(): _restore_selected_track(startup_fallback)
	GameSoundtrack.instance().show_menu()
	_garage_preloader = preload("res://ui/garage_preloader.gd").new()
	add_child(_garage_preloader)
	_garage_preloader.request_entry_assets()
	if not new_session and capture_path.is_empty() and not online.profile_ready():
		_show_screen("account")
		if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw
	await _prepare_initial_menu()
	if screen == "restoring":
		if _startup_continued:
			if not game_configuration.settings.get("features.rivalry_entry",true): _show_screen("account")
			_open_rivalry()
		else: _show_screen(capture_screen if not capture_path.is_empty() else "rivalry" if online.profile_ready() else "account")
	startup_complete = true
	if DisplayServer.get_name() == "headless": _initial_menu_presented = true
	else: RenderingServer.frame_post_draw.connect(_initial_menu_drawn,CONNECT_ONE_SHOT)
	tutorial = load("res://tutorial/tutorial_controller.gd").new()
	tutorial.app = self
	add_child(tutorial)
	if capture_path.is_empty() and (_startup_continued or online.profile_ready()): tutorial.offer()
	_telemetry_observe("menu_ready",{},"ready")
	_prefetch_discovery()
	_prefetch_rivalry()
	print("APP_READY")
	if OS.is_debug_build() and FileAccess.file_exists("user://mobile_probe.json"):
		var probe: Node = load("res://diagnostics/mobile_race_probe.gd").new()
		add_child(probe)
	if OS.is_debug_build() and FileAccess.file_exists("user://control_probe.json"):
		add_child(load("res://diagnostics/mobile_control_probe.gd").new())
	if OS.is_debug_build() and FileAccess.file_exists("user://menu_probe.json"):
		add_child(load("res://diagnostics/mobile_menu_probe.gd").new())
	if not capture_path.is_empty(): _capture()

func _warm_next_menu_script() -> void:
	if not startup_complete or _pending_menu_scripts.is_empty(): return
	if not _publishing_slots_foreground or is_instance_valid(game) or not _background_work_allowed() or editor_memory.pressure_requested: return
	if screen not in _garage_preloader.IDLE_MENUS or menu_page_motion != null or not _garage_preloader.presentation_idle(750): return
	if is_instance_valid(_retained_garage) and _retained_garage.is_visible_in_tree():
		var view: Control = _retained_garage.showroom
		if is_instance_valid(view) and (view.get("preparing") == true or view.car_motion != null): return
	_menu_scripts.append(load(_pending_menu_scripts.pop_front()))

func _prepare_initial_menu() -> void:
	var native_menu: bool = capture_path.is_empty() and DisplayServer.get_name() != "headless"
	var warmed_from_account := false
	for path: String in MENU_SCRIPTS:
		# Once the player can enter Rivalry, finish optional pages between inputs.
		if native_menu and (_startup_continued or online.profile_ready()) and path not in ENTRY_MENU_SCRIPTS:
			_pending_menu_scripts.append(path)
			continue
		await get_tree().process_frame
		_menu_scripts.append(load(path))
		if not native_menu: continue
		match path:
			"res://ui/garage_preloaded_studio.gd":
				load("res://ui/garage_preview_cache.gd").prefetch_catalogue(get_tree())
				warmed_from_account = screen == "account"
				_garage_preloader.prepare_initial_studio()
			"res://core/features/rivalry.gd":
				if _startup_continued and not online.client.signed_in() and not rivalry.has_snapshot(): continue
				var owner := records
				var vehicle: String = rivalry.model.vehicle_id if rivalry.has_snapshot() else VehicleCatalog.selected
				var allowed := func() -> bool:
					return screen in ["restoring","account"] and records == owner and _publishing_slots_foreground and not editor_memory.pressure_requested and vehicle == (rivalry.model.vehicle_id if rivalry.has_snapshot() else VehicleCatalog.selected)
				await load("res://ui/weekly_rivalry_page.gd").prepare_menu_car(self, vehicle, allowed)
	while _garage_preloader.preparing_initial: await get_tree().process_frame
	# Completing sign-in or choosing Guest can interrupt account-screen
	# preparation. Prepare the current owner's studio before opening the tabs.
	if warmed_from_account and screen == "restoring" and (_startup_continued or online.profile_ready()):
		var studio: Control = _garage_preloader.studio
		if not is_instance_valid(studio) or not studio.prepared:
			await _garage_preloader.prepare_initial_studio()

func _show_screen(next: String) -> void:
	if next != "create": editor_state.release_entry_reads()
	if next not in ["biome","drafts","create"]:
		editor_state.trim_entry()
	_garage_picture_navigation += 1
	_cancel_unbuilt_menu_page()
	_feature_entry_generation += 1
	_close_feature_loading()
	_close_race_loading()
	var feature: String = "res://core/features/editor.gd" if next == "create" else ""
	if not feature.is_empty() and not _feature_resources.has(feature):
		if not await _prepare_feature_entry(feature, true): return
	if next == "rivalry" and rivalry_section == "overview" and not is_instance_valid(game) and _rivalry_needs_entry_data():
		_open_rivalry()
		return
	_wake_optional_work.call_deferred()
	if next != "tracks" and _discovery_provider != null: _discovery_provider.comparisons.cancel_speculation()
	if appearance_sync != null and (next == "garage" or appearance_sync._needs_recovery()): appearance_sync.refresh_if_stale()
	if achievements != null: achievements.resume_pending()
	if game_configuration != null:
		game_configuration.set_transport_allowed(not is_instance_valid(game) or (game.get("track_session") != null and bool(game.get("track_session").finished)))
		game_configuration.enter_menu()
	# Normalize before deciding whether the retained shell can be promoted.
	if next == "play": next = "tracks"
	# Rebuilding the editor or returning from practice keeps its original parent.
	if next == "create" and screen != "create":
		editor_return_screen = "drafts" if screen == "drafts" else "biome"
		editor_return_draft_view = {}
		if screen == "drafts" and is_instance_valid(root_ui):
			var browser: Node = root_ui.find_child("DraftBrowser",true,false)
			if browser != null:
				editor_return_draft_view = {"directory":library.directory,"query":browser.query,"page":browser.page,"selected_id":str(browser.selection.get("id",""))}
				if browser.get_parent() is ScrollContainer: editor_return_draft_view.scroll = browser.get_parent().scroll_vertical
	if not _suspended_menu.is_empty() and _suspended_menu.records != records: _discard_suspended_menu()
	if next not in ["settings","profile","account","restoring","tracks","rivalry","challenges","daily","biome","garage","store"]: _discard_suspended_menu()
	if screen == "create" and next != "create": _flush_editor_writes()
	if next != "challenge_create" and is_instance_valid(_challenge_return_ui):
		_challenge_return_ui.queue_free()
		_challenge_return_ui = null
	if screen == "rivalry" and is_instance_valid(content): _remember_rivalry_standings(content)
	_deactivate_race_page()
	_close_race_loading()
	if challenge_racing and challenge_result_view and next not in ["challenges","challenge_create"] and is_instance_valid(game):
		game.get_parent().remove_child(game)
		game.queue_free()
		game = null
		challenge_racing = false
		challenge_result_view = false
	if not is_instance_valid(game) and (startup_complete or next != "restoring"): GameSoundtrack.instance().show_menu()
	if rivalry_racing and rivalry_section in ["race_results", "result"] and next not in ["rivalry","challenge_create"] and is_instance_valid(game):
		game.get_parent().remove_child(game)
		game.queue_free()
		game = null
		rivalry_racing = false
	if next in ["tracks","rivalry","challenges","daily","biome","garage","store"] and _restore_suspended_menu(next): return
	if next in ["settings","profile"] and screen not in ["settings","profile"] and is_instance_valid(menu_body_slot): _suspend_menu()
	_navigation_generation += 1
	_cancel_rivalry_entry()
	var drag_offset: float = menu_body.position.x if is_instance_valid(menu_body) and not is_zero_approx(menu_drag_offset) else 0.0
	_stop_menu_page_motion()
	menu_neighbors.clear()
	_race_mode_bodies.clear()
	menu_neighbor_direction = 0
	var pages: Array[String] = ["tracks", "biome", "garage", "store"]
	var previous_page: String = "biome" if screen == "drafts" else "tracks" if screen in ["rivalry","challenges","daily"] else screen
	var next_page: String = "biome" if next == "drafts" else "tracks" if next in ["rivalry","challenges","daily"] else next
	var vertical_slide: bool = is_instance_valid(menu_body) and screen in RACE_MODE_PAGES and next in RACE_MODE_PAGES and screen != next
	var race_slide_height: float = menu_body_slot.size.y if vertical_slide else 0.0
	var rail_rect := Rect2()
	if vertical_slide:
		var old_rail: Control = menu_body.find_child("RaceModes",true,false)
		if old_rail != null: rail_rect = Rect2(old_rail.get_global_position()-menu_body_slot.get_global_position(),old_rail.size)
	var slide: bool = is_instance_valid(root_ui) and root_ui.is_visible_in_tree() and previous_page in pages and next_page in pages and previous_page != next_page
	slide = slide or vertical_slide
	var slide_direction: int = 1 if pages.find(next_page) > pages.find(previous_page) else -1
	if vertical_slide: slide_direction = signi(RACE_MODE_PAGES.find(next)-RACE_MODE_PAGES.find(screen))
	if drag_offset * slide_direction > 0.0: drag_offset = 0.0
	# A departing page does not need its preview. The single worker retires in
	# _process; a newly opened document supersedes its output without joining.
	if is_instance_valid(object_browser):
		object_browser_state={"category":object_browser.category,"current":object_browser.current,"placement":object_browser.placement,"stamp_scale":object_browser.stamp_scale,"stamp_span":object_browser.stamp_span}
	if is_instance_valid(canvas):
		if canvas.document.get("id","") == document.get("id",""): _stash_pending_tool()
		editor_view = load("res://editor/view_state.gd").capture(canvas,not editor_world._detail.enabled if is_instance_valid(editor_world) else false)
		if next in ["biome","drafts"] and is_instance_valid(editor_world) and not editor_state.preview_busy():
			editor_world.retain_current_scene(editor_state,library)
	screen = next
	if screen == "store": _telemetry_observe("store_opened",{},str(_navigation_generation))
	canvas = null
	editor_world = null
	object_browser = null
	editor_status = null
	test_button = null
	publish_button = null
	share_button = null
	if is_instance_valid(root_ui):
		if is_instance_valid(_retained_profile_car) and root_ui.is_ancestor_of(_retained_profile_car):
			_retained_profile_car.hide()
			_retained_profile_car.reparent(self,false)
		if slide:
			outgoing_menu_page = menu_body
			var departing_size: Vector2 = outgoing_menu_page.size
			outgoing_menu_page.set_anchors_preset(Control.PRESET_TOP_LEFT)
			outgoing_menu_page.size = departing_size
			outgoing_menu_page.position.x = drag_offset
			outgoing_menu_page.get_parent().remove_child(outgoing_menu_page)
			outgoing_menu_page.process_mode = Node.PROCESS_MODE_DISABLED
			_disable_outgoing_menu(outgoing_menu_page)
		if is_instance_valid(_retained_garage) and root_ui.is_ancestor_of(_retained_garage): _park_garage()
		_park_rivalry_page(root_ui)
		root_ui.get_parent().remove_child(root_ui)
		root_ui.queue_free()
	menu_body = null
	menu_body_slot = null
	menu_body_backgrounds = []
	root_ui = EntryScreen.create_root(menu_layer)
	if _menu_tab_index(screen) >= 0:
		var swipe := preload("res://ui/menu_page_swipe.gd").new()
		swipe.name = "MenuPageSwipe"
		swipe.menu = root_ui
		swipe.modal_root = self
		swipe.page_requested.connect(_swipe_menu_page)
		swipe.gesture_started.connect(_stop_menu_edge_motion)
		swipe.drag_changed.connect(_drag_menu_edge)
		swipe.drag_finished.connect(_settle_menu_edge)
		swipe.settle_requested.connect(func() -> void: _settle_menu_before_touch(swipe.settle_point))
		root_ui.add_child(swipe)
		swipe.set_process_input(screen not in ["settings", "profile", "challenge_create"])
	if screen == "restoring":
		account_button = null
		EntryScreen.restoring(root_ui)
		return
	if screen == "account":
		account_button = null
		_account()
		return
	if screen == "create":
		if not is_instance_valid(_feature_loading): _open_feature_loading()
		else: _block_feature_focus()
		_opening_editor = true
		_editor()
		return
	var background := MenuBackdrop.new()
	MenuStyle.fill(background)
	root_ui.add_child(background)
	var scenery: Array[Control] = []
	var margin := MarginContainer.new()
	MenuStyle.fill(margin)
	for side: String in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 20)
	if OS.has_feature("mobile"):
		var safe: Rect2i = DisplayServer.get_display_safe_area()
		var window: Vector2i = DisplayServer.window_get_size()
		var factor: float = get_viewport().get_visible_rect().size.y / maxf(1.0, window.y)
		margin.add_theme_constant_override("margin_left", maxi(24, ceili(safe.position.x * factor)))
		margin.add_theme_constant_override("margin_right", maxi(24, ceili((window.x - safe.end.x) * factor)))
		margin.add_theme_constant_override("margin_top", maxi(20, ceili(safe.position.y * factor)))
		margin.add_theme_constant_override("margin_bottom", maxi(20, ceili((window.y - safe.end.y) * factor)))
	root_ui.add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	margin.add_child(layout)
	var nav := HBoxContainer.new()
	nav.name = "MenuHeader"
	layout.add_child(nav)
	var menu_brand := MenuBrand.new()
	menu_brand.logo_scale = 0.84
	nav.add_child(menu_brand)
	var tabs := HBoxContainer.new()
	tabs.name = "MenuNavigation"
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_theme_constant_override("separation", 4)
	nav.add_child(tabs)
	for item: Array in [["tracks","RACE"],["create","CREATE"],["garage","GARAGE"],["store","STORE"]]:
		var id: String = item[0]
		var action: Callable = _navigate_menu_page.bind(id)
		match id:
			"create": action = _new_document
			"tracks": action = _open_race_area
			"garage": action = _open_garage_tab
		var button: Button = MenuStyle.tab(item[1], action, screen == id or (id == "tracks" and screen in ["rivalry","challenges","daily","challenge_create"]) or (id == "create" and screen in ["biome","drafts"]))
		button.name = "Tab_" + id
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		button.custom_minimum_size.y = 64
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(button)
	account_button = MenuStyle.button(online.player_name() if online.client.signed_in() else "Guest", _navigate_menu_page.bind("profile"))
	if online.client.signed_in(): GameText.user_text(account_button)
	account_button.name = "MenuAccount"
	account_button.tooltip_text = "Profile"
	account_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	account_button.custom_minimum_size = Vector2(240, 64)
	var profile_style: StyleBoxFlat = MenuStyle.box(MenuStyle.PANEL)
	profile_style.content_margin_left = 104
	profile_style.content_margin_right = 16
	if screen == "profile":
		profile_style.bg_color = Color(1, 1, 1, 0.07)
		account_button.add_theme_color_override("font_color", MenuStyle.ACCENT)
	account_button.add_theme_stylebox_override("normal", profile_style)
	for state: String in ["hover", "pressed", "disabled", "focus"]:
		var state_style: StyleBoxFlat = root_ui.theme.get_stylebox(state, "Button").duplicate() as StyleBoxFlat
		state_style.content_margin_left = 104
		state_style.content_margin_right = 16
		account_button.add_theme_stylebox_override(state, state_style)
	var car_picker := preload("res://ui/header_car_picker.gd").new()
	if header_car_cache != null:
		car_picker.request_pictures = header_car_cache.request_pictures
		header_car_cache.bind_records(records)
		header_car_cache.restore_selected()
	car_picker.records = records
	car_picker.vehicle_selected.connect(_select_header_vehicle)
	account_button.add_child(car_picker)
	car_picker.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	car_picker.offset_right = 100
	if is_instance_valid(_retained_profile_car) and _retained_profile_car.records != records:
		_retained_profile_car.free()
	if not is_instance_valid(_retained_profile_car):
		_retained_profile_car = preload("res://ui/profile_car.gd").new()
	var profile_car: Control = _retained_profile_car
	profile_car.name = "MenuProfileCar"
	profile_car.records = records
	_attach_profile_car(account_button)
	account_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Let the name contribute to the minimum width; expanding tabs yield space.
	account_button.clip_text = false
	nav.add_child(account_button)
	var settings: Button = MenuStyle.button("",_navigate_menu_page.bind("settings"))
	settings.icon = MenuIcon.texture("gear")
	settings.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	settings.tooltip_text = "Settings"
	if screen == "settings":
		var selected_style: StyleBoxFlat = MenuStyle.box(Color(1, 1, 1, 0.07))
		settings.add_theme_stylebox_override("normal", selected_style)
		settings.add_theme_color_override("icon_normal_color", MenuStyle.ACCENT)
	settings.name = "MenuSettings"
	settings.custom_minimum_size = Vector2(54,54)
	settings.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nav.add_child(settings)
	var menu_header: Node = preload("res://ui/garage_header.gd").new()
	menu_header.app = self
	nav.add_child(menu_header)
	layout.add_child(HSeparator.new())
	content = VBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if _menu_tab_index(screen) >= 0:
		menu_body_slot = Control.new()
		menu_body_slot.name = "MenuContentViewport"
		menu_body_slot.clip_contents = true
		menu_body_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
		layout.add_child(menu_body_slot)
		if is_instance_valid(outgoing_menu_page): menu_body_slot.add_child(outgoing_menu_page)
		menu_body = Control.new()
		menu_body.name = "MenuContentPage"
		menu_body.clip_contents = true
		MenuStyle.fill(menu_body)
		menu_body_slot.add_child(menu_body)
		var body_background := MenuBackdrop.new()
		menu_body.add_child(body_background)
		menu_body_backgrounds.append(body_background)
		for item: Control in scenery:
			item.reparent(menu_body, false)
			menu_body_backgrounds.append(item)
		MenuStyle.fill(content)
		menu_body.add_child(content)
		menu_body_slot.resized.connect(_layout_menu_body)
		_layout_menu_body()
	else:
		# Wide page content must not stretch the shared navigation off-screen.
		var page_slot := Control.new()
		page_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
		layout.add_child(page_slot)
		MenuStyle.fill(content)
		page_slot.add_child(content)
	_populate_menu_body(screen, content)
	var page_swipe: Node = root_ui.get_node_or_null("MenuPageSwipe")
	_remote_menu_notice()
	# _input visits children in reverse order: settle before the carousel hit-tests.
	if page_swipe != null: root_ui.move_child(page_swipe, root_ui.get_child_count() - 1)
	if vertical_slide: _slide_race_mode_page(slide_direction,rail_rect,race_slide_height)
	elif slide: _slide_menu_page(slide_direction, drag_offset)
	else: _prepare_menu_neighbors.call_deferred(_navigation_generation)

func _populate_menu_body(destination: String, column: VBoxContainer, preview: bool = false) -> void:
	match destination:
		"drafts": _drafts()
		"biome": _choose_biome(column, preview)
		"tracks": _tracks(column, preview)
		"daily": _track_of_day(column, preview)
		"rivalry": _rivalry(column)
		"challenges": _challenges(column)
		"garage": _garage(column)
		"settings": _settings()
		"store":
			var store = _feature_resource("res://ui/store_page.gd").new()
			store.page_preview = preview
			store.client = online.client
			if game_configuration != null: store.offer_order = game_configuration.settings.store_order.duplicate()
			store.sign_in_requested.connect(_open_account)
			_connect_store_telemetry(store)
			column.add_child(store)
		"profile":
			var profile = _feature_resource("res://ui/own_profile_page.gd").new()
			profile.app = self
			column.add_child(profile)
		"challenge_create":
			var build_form: Callable = _challenge_create_builder
			_challenge_create_builder = Callable()
			if build_form.is_valid(): build_form.call(column)
		_: _tracks(column, preview)

func _attach_profile_car(parent: Control) -> void:
	var view: Control = _retained_profile_car
	if view.get_parent() != null: view.reparent(parent,false)
	else: parent.add_child(view)
	# Resolve anchors against the destination button. While parked beneath App,
	# a Control resolves its anchors against the entire viewport instead.
	view.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	view.offset_left = 6
	view.offset_right = 94
	view.offset_top = -28
	view.offset_bottom = 28
	view.clip_contents = true
	view.show()
	view.refresh()
	if is_instance_valid(view.preview): MenuStyle.fill(view.preview)

func _layout_menu_body() -> void:
	if not is_instance_valid(menu_body_slot): return
	# Keep the established full-screen scenic framing, clipped below the header.
	var inset: Vector2 = menu_body_slot.get_global_position() - root_ui.get_global_position()
	var backgrounds: Array[Control] = menu_body_backgrounds.duplicate()
	for neighbor: Dictionary in menu_neighbors.values(): backgrounds.append_array(neighbor.backgrounds)
	for neighbor: Dictionary in _race_mode_bodies.values(): backgrounds.append_array(neighbor.backgrounds)
	for background: Control in backgrounds:
		background.set_anchors_preset(Control.PRESET_TOP_LEFT)
		background.position = -inset
		background.size = root_ui.size

func _suspend_menu() -> void:
	if not _suspended_menu.is_empty(): return
	_stop_menu_page_motion()
	_suspended_menu = {"root":root_ui,"body":menu_body,"slot":menu_body_slot,"backgrounds":menu_body_backgrounds,"neighbors":menu_neighbors.duplicate(),"race_modes":_race_mode_bodies,"content":content,"screen":screen,"records":records}
	root_ui.hide()
	root_ui.process_mode = Node.PROCESS_MODE_DISABLED
	_hide_outgoing_layers(root_ui)
	root_ui = null
	menu_body = null
	menu_body_slot = null
	menu_body_backgrounds = []
	menu_neighbors = {}
	_race_mode_bodies = {}
	content = null

func _discard_suspended_menu() -> void:
	if _suspended_menu.is_empty(): return
	var previous: Control = _suspended_menu.root
	if is_instance_valid(previous):
		if is_instance_valid(_retained_garage) and previous.is_ancestor_of(_retained_garage): _park_garage()
		_park_rivalry_page(previous)
		previous.queue_free()
	_suspended_menu = {}

func _restore_suspended_menu(destination: String) -> bool:
	if _suspended_menu.is_empty(): return false
	_navigation_generation += 1
	_cancel_rivalry_entry()
	_stop_menu_page_motion()
	if is_instance_valid(root_ui):
		if is_instance_valid(_retained_profile_car) and root_ui.is_ancestor_of(_retained_profile_car):
			_retained_profile_car.hide()
			_retained_profile_car.reparent(self,false)
		_park_rivalry_page(root_ui)
		root_ui.get_parent().remove_child(root_ui)
		root_ui.queue_free()
	root_ui = _suspended_menu.root
	menu_body = _suspended_menu.body
	menu_body_slot = _suspended_menu.slot
	menu_body_backgrounds = _suspended_menu.backgrounds
	menu_neighbors = _suspended_menu.neighbors
	_race_mode_bodies = _suspended_menu.race_modes
	content = _suspended_menu.content
	screen = _suspended_menu.screen
	_suspended_menu = {}
	root_ui.process_mode = Node.PROCESS_MODE_INHERIT
	root_ui.show()
	content.queue_sort()
	account_button = root_ui.find_child("MenuAccount",true,false)
	if is_instance_valid(account_button):
		account_button.text = online.player_name() if online.client.signed_in() else "Guest"
		if is_instance_valid(_retained_profile_car):
			_attach_profile_car(account_button)
	_layout_menu_body()
	_navigate_menu_page(destination)
	_activate_menu_page.call_deferred(_navigation_generation)
	_prepare_menu_neighbors.call_deferred(_navigation_generation)
	return true

func _disable_outgoing_menu(node: Node) -> void:
	_set_menu_preview_input(node,true)
	_hide_outgoing_layers(node)

func _hide_outgoing_layers(node: Node) -> void:
	if node is CanvasLayer: node.hide()
	for child: Node in node.get_children(): _hide_outgoing_layers(child)

func _stop_menu_page_motion() -> void:
	if _menu_page_build:
		_cancel_unbuilt_menu_page()
		return
	_preparing_rivalry_motion = null
	if _menu_departure_motion != null:
		_menu_departure_motion.kill()
		_menu_departure_motion = null
	_stop_menu_edge_motion()
	if menu_page_motion != null:
		menu_page_motion.kill()
		menu_page_motion = null
	if is_instance_valid(race_mode_transition_rail):
		race_mode_transition_rail.get_parent().remove_child(race_mode_transition_rail)
		race_mode_transition_rail.queue_free()
		race_mode_transition_rail = null
	if is_instance_valid(menu_body):
		var rail: Control = menu_body.find_child("RaceModes",true,false)
		if rail != null: rail.modulate.a = 1.0
	if is_instance_valid(outgoing_menu_page):
		if not returning_menu_neighbor.is_empty():
			outgoing_menu_page.hide()
			if returning_menu_neighbor.direction == 0 and returning_menu_neighbor.screen in RACE_MODE_PAGES:
				_race_mode_bodies[returning_menu_neighbor.screen] = returning_menu_neighbor
			else:
				menu_neighbors[int(returning_menu_neighbor.direction)] = returning_menu_neighbor
		else:
			if is_instance_valid(_retained_garage) and outgoing_menu_page.is_ancestor_of(_retained_garage): _park_garage()
			_park_rivalry_page(outgoing_menu_page)
			if outgoing_menu_page.get_parent() != null:
				outgoing_menu_page.get_parent().remove_child(outgoing_menu_page)
			outgoing_menu_page.queue_free()
		outgoing_menu_page = null
	returning_menu_neighbor = {}
	_menu_departure = {}
	if is_instance_valid(root_ui):
		if is_instance_valid(menu_body): menu_body.position = Vector2.ZERO
		var swipe: Node = root_ui.get_node_or_null("MenuPageSwipe")
		if swipe != null: swipe.set_process_input(screen not in ["settings", "profile", "challenge_create"])

func _slide_menu_page(direction: int, drag_offset: float = 0.0) -> void:
	if screen == "garage" and is_instance_valid(_retained_garage):
		_retained_garage.showroom.set_menu_departing(true)
	# A freshly built shell has not had its first container layout yet.
	var width: float = menu_body_slot.size.x
	if width <= 0.0:
		var margin: MarginContainer = menu_body_slot.get_parent().get_parent()
		width = get_viewport().get_visible_rect().size.x - margin.get_theme_constant("margin_left") - margin.get_theme_constant("margin_right")
	var gap: float = _menu_page_gap(drag_offset) if not _menu_page_build and not is_zero_approx(drag_offset) else MENU_PAGE_GAP
	if screen == "rivalry":
		var podium := content.find_child("WeeklyRivalryPage", true, false)
		if podium == null or not podium.ready_for_display():
			# Keep an unresolved neighbor outside the clip even when the old
			# page is offset by the resistance at the end of a swipe.
			gap = maxf(gap, absf(drag_offset) + 1.0)
	var distance: float = (width + gap) * direction
	menu_body.position.x = distance + drag_offset
	# A new press settles this tween before any content hit-test, so rapid swipes
	# remain responsive and the track carousel still owns its final rectangle.
	menu_page_motion = create_tween().set_parallel(true)
	menu_page_motion.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var duration: float = clampf(0.32 * (1.0 - absf(drag_offset) / absf(distance)), 0.18, 0.32)
	menu_page_motion.tween_property(menu_body, "position:x", 0.0, duration)
	menu_page_motion.tween_property(outgoing_menu_page, "position:x", -distance, duration)
	menu_page_motion.chain().tween_callback(_finish_menu_page_slide)
	_prepare_rivalry_page_motion()

func _slide_race_mode_page(direction: int, rail_rect: Rect2, height: float) -> void:
	# The rail stays anchored while the two real page bodies roll vertically.
	for body: Control in [menu_body,outgoing_menu_page]:
		var rail: Control = body.find_child("RaceModes",true,false)
		if rail != null: rail.modulate.a = 0.0
	if rail_rect.has_area():
		race_mode_transition_rail = RaceModeRail.new()
		race_mode_transition_rail.selected = "free" if screen == "tracks" else screen
		race_mode_transition_rail.mode_requested.connect(_request_race_mode)
		menu_body_slot.add_child(race_mode_transition_rail)
		race_mode_transition_rail.name = "RaceModeTransitionRail"
		race_mode_transition_rail.position = rail_rect.position
		race_mode_transition_rail.size = rail_rect.size
	# Capture the departing viewport before reparenting clears anchored sizes.
	var distance: float = (height+MENU_PAGE_GAP)*direction
	menu_body.position.y = distance + outgoing_menu_page.position.y
	var duration := clampf(0.32 * absf(menu_body.position.y / distance), 0.12, 0.32)
	menu_page_motion = create_tween().set_parallel(true)
	menu_page_motion.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	menu_page_motion.tween_property(menu_body,"position:y",0.0,duration)
	menu_page_motion.tween_property(outgoing_menu_page,"position:y",-distance,duration)
	menu_page_motion.chain().tween_callback(_finish_menu_page_slide)
	if screen == "rivalry":
		_prepare_rivalry_page_motion()
	else:
		# The swipe handler can see the press that created this rail. Protect that
		# dispatch while the animation runs from its first frame.
		_preparing_rivalry_motion = menu_page_motion
		_release_race_mode_press.call_deferred(menu_page_motion)

func _release_race_mode_press(motion: Tween) -> void:
	if motion == _preparing_rivalry_motion: _preparing_rivalry_motion = null

func _prepare_rivalry_page_motion() -> void:
	if screen != "rivalry": return
	_preparing_rivalry_motion = menu_page_motion
	if _rivalry_arrival_ready():
		_release_race_mode_press.call_deferred(menu_page_motion)
		return
	menu_page_motion.pause()
	# Start the departure immediately within the gutter. Keep the incoming
	# standings and podium offscreen until their own layout and draws finish.
	_start_menu_departure()
	get_tree().process_frame.connect(_start_prepared_race_mode.bind(_navigation_generation,menu_page_motion),CONNECT_ONE_SHOT)

func _start_menu_departure() -> void:
	var vertical: bool = not is_zero_approx(menu_body.position.y)
	var axis: NodePath = ^"position:y" if vertical else ^"position:x"
	var direction: float = signf(menu_body.position.y if vertical else menu_body.position.x)
	var start: float = outgoing_menu_page.position.y if vertical else outgoing_menu_page.position.x
	_menu_departure_motion = create_tween()
	# Keep moving through the gutter while the standings and podium finish.
	# The paired slide takes over from this exact position on their first draw.
	_menu_departure_motion.tween_property(outgoing_menu_page,axis,start - direction * MENU_PAGE_GAP,0.64)
	_menu_departure_motion.custom_step(1.0 / 60.0)

func _start_prepared_race_mode(generation: int, motion: Tween) -> void:
	if generation != _navigation_generation or motion != menu_page_motion: return
	if not _rivalry_arrival_ready():
		get_tree().process_frame.connect(_start_prepared_race_mode.bind(generation,motion),CONNECT_ONE_SHOT)
		return
	_preparing_rivalry_motion = null
	_resume_menu_arrival(motion)

func _rivalry_arrival_ready() -> bool:
	# A swipe preview can still contain the previous week's ready standings.
	# Its current visit must apply the membership response before it can enter.
	if not _menu_departure.is_empty() and _menu_prepared_generation != _navigation_generation: return false
	var page := content.find_child("WeeklyRivalryPage",true,false)
	return page != null and page.ready_for_display()

func _resume_menu_arrival(motion: Tween) -> void:
	if _menu_departure_motion != null:
		_menu_departure_motion.kill()
		_menu_departure_motion = null
	motion.play()

func _request_race_mode(mode: String) -> void:
	if mode == "rivalry": _open_rivalry()
	elif mode == "challenges": _open_challenges()
	elif mode == "free": _open_free_race()
	elif mode == "daily": _open_track_of_day()

func _open_track_of_day() -> void:
	_cancel_rivalry_entry()
	race_area_mode = "daily"
	_navigate_menu_page("daily")

func _track_of_day(parent: Control = null, preview: bool = false) -> void:
	_feature_resource("res://core/features/daily.gd").run_track_of_day(self ,parent, preview)

func _daily_cache_scope() -> String:
	return online.client.base_url()+"/"+(str(online.client.player.get("id","")) if online.client.signed_in() else "guest")

func _load_daily_limits(track: NativeTrack, vehicle: String, request: Dictionary) -> RefCounted:
	return await _feature_resource("res://core/features/race.gd").run_load_daily_limits(track, vehicle, request)

func _daily_results() -> void:
	_feature_resource("res://core/features/race_results.gd").run_daily_results(self)

func _retry_daily_race() -> void:
	await _feature_resource("res://core/features/race.gd").run_retry_daily_race()

func _keep_race_mode_rail_fixed(page: Control) -> void:
	if not is_instance_valid(race_mode_transition_rail) or (page != menu_body and not menu_body.is_ancestor_of(page)): return
	var rail: Control = page.find_child("RaceModes",true,false)
	if rail != null: rail.modulate.a = 0.0

func _open_free_race() -> void:
	_cancel_rivalry_entry()
	race_area_mode = "free"
	_navigate_menu_page("tracks")

func _stop_menu_edge_motion() -> void:
	if menu_edge_motion != null:
		menu_edge_motion.kill()
		menu_edge_motion = null
	if is_instance_valid(menu_body):
		menu_body.position.x = 0.0
		_set_menu_preview_input(menu_body, false)
	menu_drag_offset = 0.0
	menu_neighbor_direction = 0
	for neighbor: Dictionary in menu_neighbors.values():
		if is_instance_valid(neighbor.body): neighbor.body.hide()

func _drag_menu_edge(distance: float) -> void:
	if not is_instance_valid(menu_body): return
	# The page owns this horizontal gesture until it settles. No button on its
	# moving content may accept a parallel platform input and rebuild the page.
	_set_menu_preview_input(menu_body, true)
	var direction: int = 1 if distance < 0.0 else -1
	menu_neighbor_direction = direction
	# A neighbor is also an entry route. Do not expose its unresolved cards under
	# the finger while the initial membership request is still in flight.
	if not menu_neighbors.has(direction) or (menu_neighbors[direction].screen == "rivalry" and _rivalry_needs_entry_data()):
		if menu_neighbors.has(direction): _prefetch_rivalry()
		for neighbor: Dictionary in menu_neighbors.values(): neighbor.body.hide()
		menu_body.position.x = signf(distance)*64.0*(1.0-exp(-absf(distance)/160.0))
		menu_drag_offset = 0.0
		return
	for neighbor_direction: int in menu_neighbors:
		menu_neighbors[neighbor_direction].body.visible = neighbor_direction == direction
	if (screen in ["tracks", "rivalry", "challenges", "daily"] and distance > 0.0) or (screen == "store" and distance < 0.0):
		# Match the track carousel's bounded resistance, followed by its spring return.
		menu_body.position.x = signf(distance) * 64.0 * (1.0 - exp(-absf(distance) / 160.0))
		menu_drag_offset = 0.0
	else:
		var width: float = menu_body_slot.size.x
		menu_drag_offset = clampf(distance, -width, width)
		menu_body.position.x = menu_drag_offset
		if menu_neighbors.has(direction):
			menu_neighbors[direction].body.position.x = (width + _menu_page_gap(menu_drag_offset)) * direction + menu_drag_offset

func _menu_page_gap(distance: float) -> float:
	# A growing gutter leaves the next page visible even on the first small pull.
	return minf(MENU_PAGE_GAP, absf(distance) * 0.5)

func _settle_menu_edge() -> void:
	if not is_instance_valid(menu_body): return
	if is_zero_approx(menu_body.position.x):
		_set_menu_preview_input(menu_body, false)
		return
	if menu_edge_motion != null: menu_edge_motion.kill()
	menu_edge_motion = create_tween().set_parallel(true)
	var edge: bool = is_zero_approx(menu_drag_offset)
	if edge:
		menu_edge_motion.tween_property(menu_body, "position:x", 0.0, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		# One progress value keeps both pages and their gutter together. Smootherstep
		# has zero velocity and acceleration at each end, avoiding a release kick.
		var duration: float = 0.42 + 0.10 * minf(1.0, absf(menu_drag_offset) / menu_body_slot.size.x)
		var neighbor: Control = menu_neighbors[menu_neighbor_direction].body if menu_neighbors.has(menu_neighbor_direction) else null
		var neighbor_start: float = neighbor.position.x if is_instance_valid(neighbor) else 0.0
		menu_edge_motion.tween_method(_return_menu_drag.bind(menu_body.position.x, neighbor, neighbor_start, menu_body_slot.size.x * menu_neighbor_direction), 0.0, 1.0, duration)
	menu_edge_motion.chain().tween_callback(func() -> void:
		menu_edge_motion = null
		_set_menu_preview_input(menu_body, false)
		menu_drag_offset = 0.0
		menu_neighbor_direction = 0
		for neighbor: Dictionary in menu_neighbors.values(): neighbor.body.hide())

func _return_menu_drag(progress: float, start: float, neighbor: Control, neighbor_start: float, neighbor_end: float) -> void:
	var blend: float = progress * progress * progress * (progress * (progress * 6.0 - 15.0) + 10.0)
	if is_instance_valid(menu_body): menu_body.position.x = lerpf(start, 0.0, blend)
	if is_instance_valid(neighbor): neighbor.position.x = lerpf(neighbor_start, neighbor_end, blend)

func _prepare_menu_neighbors(generation: int) -> void:
	# A signal callback drops safely with its owner; a suspended method cannot
	# resume after app teardown. Race loading also cancels unnecessary page work.
	if generation != _navigation_generation or not is_inside_tree(): return
	var callback: Callable = _prepare_menu_neighbors_frame.bind(generation)
	if not get_tree().process_frame.is_connected(callback):
		get_tree().process_frame.connect(callback,CONNECT_ONE_SHOT)

func _prepare_menu_neighbors_frame(generation: int) -> void:
	if cloud_starting or is_instance_valid(game) or not root_ui.visible: return
	if generation != _navigation_generation or not is_instance_valid(menu_body_slot): return
	if menu_page_motion != null: return
	var swipe: Node = root_ui.get_node_or_null("MenuPageSwipe")
	if swipe == null: return
	if swipe.pointer != -1:
		_prepare_menu_neighbors.call_deferred(generation)
		return
	var pages: Array[String] = ["tracks", "biome", "garage", "store"]
	var current: String = "biome" if screen == "drafts" else "tracks" if screen in ["rivalry","challenges","daily"] else screen
	var index: int = pages.find(current)
	if index < 0: return
	# Publish at most one real swipe neighbor per frame. Only retained Garage
	# pages participate; entering a cold Garage uses the
	# normal menu transition, without a separate restoring/loading screen.
	for destination: int in range(pages.size()):
		var direction: int = destination - index
		if direction == 0: continue
		if menu_neighbors.has(direction): continue
		var next: String = pages[destination]
		# Preparing an offscreen neighbor must not construct the native Garage.
		# Its first visible entry uses the ordinary cover; subsequent visits reuse it.
		if next == "garage" and (not is_instance_valid(_retained_garage) or _retained_garage.records != records): continue
		if next == "tracks" and race_area_mode == "rivalry": next = "rivalry"
		elif next == "tracks" and race_area_mode == "challenges": next = "challenges"
		elif next == "tracks" and race_area_mode == "daily": next = "daily"
		var neighbor: Dictionary = _race_mode_bodies.get(next, {})
		if neighbor.is_empty():
			neighbor = _new_menu_body(next, direction)
			_populate_menu_body(next, neighbor.content, true)
		else:
			_race_mode_bodies.erase(next)
			neighbor.body.position = Vector2(menu_body_slot.size.x * direction, 0.0)
		_set_menu_preview_input(neighbor.body, true)
		menu_neighbors[direction] = neighbor
		_layout_menu_body()
		_prepare_menu_neighbors.call_deferred(generation)
		break
	_hide_warmed_menu_neighbors.call_deferred(generation)

func _new_menu_body(destination: String, direction: int) -> Dictionary:
	var body := Control.new()
	body.name = "AdjacentMenuPage"
	MenuStyle.fill(body)
	body.clip_contents = true
	body.process_mode = Node.PROCESS_MODE_DISABLED
	menu_body_slot.add_child(body)
	body.position.x = menu_body_slot.size.x * direction
	var backgrounds: Array[Control] = []
	var background := MenuBackdrop.new()
	body.add_child(background)
	backgrounds.append(background)
	var column := VBoxContainer.new()
	MenuStyle.fill(column)
	body.add_child(column)
	return {"body":body, "content":column, "backgrounds":backgrounds, "screen":destination}

func _menu_tab_index(destination: String) -> int:
	if destination in RACE_MODE_PAGES: return 0
	if destination == "challenge_create" and not is_instance_valid(_challenge_return_ui): return 0
	if destination == "drafts": return 1
	return MENU_TAB_ORDER.find(destination)

func _hide_warmed_menu_neighbors(generation: int) -> void:
	if generation != _navigation_generation or not is_inside_tree(): return
	var callback: Callable = _hide_warmed_menu_neighbors_frame.bind(generation)
	if not get_tree().process_frame.is_connected(callback):
		get_tree().process_frame.connect(callback,CONNECT_ONE_SHOT)

func _hide_warmed_menu_neighbors_frame(generation: int) -> void:
	if generation != _navigation_generation: return
	var swipe: Node = root_ui.get_node_or_null("MenuPageSwipe")
	if swipe != null and swipe.pointer != -1: return
	for neighbor: Dictionary in menu_neighbors.values(): neighbor.body.hide()

func _set_menu_preview_input(node: Node, disabled: bool) -> void:
	var control := node as Control
	if control == null: return
	# The pinned engine propagates these overrides natively. Keep descendant
	# mouse/focus preferences intact instead of rewriting hundreds of controls.
	control.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if disabled else Control.MOUSE_BEHAVIOR_INHERITED
	control.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if disabled else Control.FOCUS_BEHAVIOR_INHERITED
	if disabled and not control.has_meta("page_mouse_filter"):
		var garage: Control = control.find_child("GaragePage",true,false) as Control
		if garage != null and is_instance_valid(garage._preview_service): garage._preview_service.suspend_previews()
		control.set_meta("page_mouse_filter",control.mouse_filter)
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	elif not disabled and control.has_meta("page_mouse_filter"):
		control.mouse_filter = control.get_meta("page_mouse_filter")
		control.remove_meta("page_mouse_filter")

func _commit_menu_neighbor(direction: int) -> void:
	if menu_neighbors[direction].screen == "rivalry" and _rivalry_needs_entry_data():
		_stop_menu_edge_motion()
		_open_rivalry()
		return
	_enter_menu_body(menu_neighbors[direction], direction, false)

func _enter_menu_body(neighbor: Dictionary, direction: int, cold: bool) -> void:
	if is_instance_valid(_garage_preloader): _garage_preloader.pause_studio_warmup()
	var previous: String = screen
	if screen == "rivalry": _remember_rivalry_standings(content)
	if neighbor.screen == "rivalry": _reset_rivalry_entry_view()
	var vertical: bool = screen in RACE_MODE_PAGES and neighbor.screen in RACE_MODE_PAGES
	var rail_rect := Rect2()
	if vertical:
		var rail := menu_body.find_child("RaceModes", true, false) as Control
		if rail != null: rail_rect = Rect2(rail.global_position - menu_body.global_position, rail.size)
	var offset: float = menu_body.position.x
	var vertical_offset: float = menu_body.position.y if vertical else 0.0
	_stop_menu_page_motion()
	if menu_neighbors.has(direction):
		var replaced_page: Dictionary = menu_neighbors[direction]
		var replaced: Control = replaced_page.body
		menu_neighbors.erase(direction)
		if replaced != neighbor.body and replaced_page.screen in ["tracks","daily","challenges"]:
			replaced.hide()
			_race_mode_bodies[replaced_page.screen] = replaced_page
		elif replaced != neighbor.body:
			if is_instance_valid(_retained_garage) and replaced.is_ancestor_of(_retained_garage): _park_garage()
			_park_rivalry_page(replaced)
			replaced.hide()
			replaced.queue_free()
	# Keep the prepared page and the header alive. Commitment only changes ownership
	# and animates the remaining distance; no page construction runs under the finger.
	outgoing_menu_page = menu_body
	if previous == "garage" and is_instance_valid(_retained_garage):
		_retained_garage.showroom.set_menu_departing(true)
	outgoing_menu_page.position.x = offset
	outgoing_menu_page.position.y = vertical_offset
	outgoing_menu_page.process_mode = Node.PROCESS_MODE_DISABLED
	_set_menu_preview_input(outgoing_menu_page, true)
	var departure := {"body":menu_body,"content":content,"backgrounds":menu_body_backgrounds,"screen":screen,"direction":-direction}
	if (vertical and screen != "rivalry") or (direction != 0 and screen not in ["settings", "profile", "drafts", "challenge_create"]):
		returning_menu_neighbor = departure
	_menu_departure = departure
	_menu_page_build = cold
	_deactivate_race_page()
	menu_body = neighbor.body
	menu_body.position = Vector2.ZERO
	if neighbor.screen == "garage" and is_instance_valid(_retained_garage):
		_retained_garage.showroom.set_menu_departing(true)
	menu_body.show()
	menu_body.process_mode = Node.PROCESS_MODE_INHERIT
	_set_menu_preview_input(menu_body, false)
	content = neighbor.content
	menu_body_backgrounds = neighbor.backgrounds
	var remaining: Dictionary = {}
	for old_direction: int in menu_neighbors:
		remaining[old_direction - direction] = menu_neighbors[old_direction]
	menu_neighbors = remaining
	_navigation_generation += 1
	_cancel_rivalry_entry()
	if rivalry_racing and rivalry_section in ["race_results", "result"] and neighbor.screen != "rivalry" and is_instance_valid(game):
		game.get_parent().remove_child(game)
		game.queue_free()
		game = null
		rivalry_racing = false
	if challenge_racing and challenge_result_view and neighbor.screen != "challenges" and is_instance_valid(game):
		_clear_challenge_game()
		challenge_result_view = false
	screen = neighbor.screen
	if screen == "store": _telemetry_observe("store_opened",{},str(_navigation_generation))
	if screen == "biome" and document.is_empty():
		document = TrackDocument.create_blank()
		document.id = TrackLibrary.unique_id()
		_stamp_creator()
		history.clear()
		redo_history.clear()
	root_ui.find_child("GarageHeaderWallet",true,false).refresh_selection()
	var browser: Control = menu_body.find_child("TrackBrowser", true, false)
	if browser != null:
		browser_state = browser.state
	var swipe := root_ui.get_node_or_null("MenuPageSwipe")
	if swipe != null: swipe.set_process_input(screen not in ["settings", "profile", "challenge_create"])
	if vertical:
		_slide_race_mode_page(signi(RACE_MODE_PAGES.find(screen) - RACE_MODE_PAGES.find(previous)), rail_rect, menu_body_slot.size.y)
	else:
		var slide_direction: int = signi(direction) if direction != 0 else (1 if screen in ["drafts", "challenge_create"] else -1)
		_slide_menu_page(slide_direction, offset)
	if cold and screen != "rivalry":
		# Show the departing page in motion even if the first frame has a large
		# delta. Keep the empty destination behind the gutter until it is built.
		menu_page_motion.pause()
		menu_page_motion.custom_step(1.0 / 60.0)
	_layout_menu_body()
	_queue_menu_arrival(_navigation_generation, records, cold)

func _queue_menu_arrival(generation: int, owner: LocalRecords, cold: bool) -> void:
	_menu_arrival_request = _prepare_arriving_menu.bind(generation, owner, cold)
	var frame: Signal = get_tree().process_frame if DisplayServer.get_name() == "headless" else RenderingServer.frame_post_draw
	if not frame.is_connected(_menu_arrival_frame):
		frame.connect(_menu_arrival_frame, CONNECT_ONE_SHOT)

func _menu_arrival_frame() -> void:
	# Several input events may precede one draw. Run only the latest request,
	# outside the rendering callback, with its original owner and generation.
	var request := _menu_arrival_request
	_menu_arrival_request = Callable()
	request.call_deferred()

func _prepare_arriving_menu(generation: int, owner: LocalRecords, cold: bool) -> void:
	if generation != _navigation_generation or not is_inside_tree() or is_queued_for_deletion(): return
	if owner != records or not root_ui.is_visible_in_tree() or is_instance_valid(race_loading) or cloud_starting:
		_cancel_unbuilt_menu_page()
		return
	_menu_prepared_generation = generation
	_menu_page_build = false
	if cold:
		_populate_menu_body(screen, content)
		if generation != _navigation_generation: return
		_keep_race_mode_rail_fixed(menu_body)
		if screen != "rivalry" and menu_page_motion != null:
			_resume_menu_arrival(menu_page_motion)
	else:
		_refresh_cached_menu_page(screen, content)
	var browser := content.find_child("TrackBrowser", true, false)
	if browser != null and browser.page_preview: browser.activate_page(selected_track)
	if appearance_sync != null and (screen == "garage" or appearance_sync._needs_recovery()): appearance_sync.refresh_if_stale()
	if achievements != null: achievements.resume_pending()
	if cold and game_configuration != null:
		game_configuration.enter_menu()
		_remote_menu_notice()
	if screen == "rivalry" and not rivalry.model.sample and online.client.signed_in(): rivalry.refresh(false)
	if screen == "challenges" and challenge_browsing and not challenges.busy: challenges.refresh()

func _cancel_unbuilt_menu_page(retarget_vertical: bool = false) -> void:
	if not _menu_page_build and not retarget_vertical: return
	# While the incoming race page is behind the gutter, the previous body
	# still owns every visible control. Retarget from its actual position.
	var origin := _menu_departure
	var offset_y: float = origin.body.position.y if retarget_vertical else 0.0
	var keep_arrival: bool = retarget_vertical and not _menu_page_build and screen != "rivalry"
	if screen == "challenge_create": _challenge_create_builder = Callable()
	_menu_page_build = false
	_menu_departure = {}
	_navigation_generation += 1
	returning_menu_neighbor = origin
	_stop_menu_page_motion()
	menu_neighbors.erase(origin.direction)
	_race_mode_bodies.erase(origin.screen)
	var shifted: Dictionary = {}
	for direction: int in menu_neighbors:
		shifted[direction - int(origin.direction)] = menu_neighbors[direction]
	menu_neighbors = shifted
	menu_body.hide()
	if keep_arrival:
		menu_body.process_mode = Node.PROCESS_MODE_DISABLED
		_set_menu_preview_input(menu_body, true)
		_deactivate_race_page()
		_race_mode_bodies[screen] = {"body":menu_body,"content":content,"backgrounds":menu_body_backgrounds,"screen":screen}
	else:
		_park_rivalry_page(menu_body)
		menu_body.queue_free()
	menu_body = origin.body
	menu_body.position = Vector2(0.0, offset_y)
	menu_body.process_mode = Node.PROCESS_MODE_INHERIT
	menu_body.show()
	_set_menu_preview_input(menu_body, false)
	content = origin.content
	menu_body_backgrounds = origin.backgrounds
	screen = origin.screen
	if screen == "garage" and is_instance_valid(_retained_garage):
		_retained_garage.showroom.set_menu_departing(false)
	var rail := menu_body.find_child("RaceModes", true, false) as Control
	if rail != null: rail.modulate.a = 1.0
	root_ui.find_child("GarageHeaderWallet",true,false).refresh_selection()
	var swipe := root_ui.get_node_or_null("MenuPageSwipe")
	if swipe != null: swipe.set_process_input(screen not in ["settings", "profile", "challenge_create"])
	var browser := content.find_child("TrackBrowser", true, false)
	if browser != null:
		browser_state = browser.state
	_activate_menu_page.call_deferred(_navigation_generation)
	_prepare_menu_neighbors.call_deferred(_navigation_generation)

func _deactivate_race_page() -> void:
	if not is_instance_valid(content): return
	if screen == "tracks":
		var tracks := content.find_child("TrackBrowser", true, false)
		if tracks != null: tracks.deactivate_page()
	elif screen == "daily":
		var daily := content.find_child("TrackOfDayPage", true, false)
		if daily != null: daily.deactivate()

func _refresh_cached_menu_page(destination: String, column: VBoxContainer) -> void:
	if game_configuration != null and column == content and destination == screen:
		game_configuration.enter_menu()
		_remote_menu_notice()
	if destination == "store":
		var store: Node = column.find_child("StorePage",true,false)
		if store != null: store.activate()
	elif destination == "rivalry":
		_rivalry(column)
	elif destination == "challenges":
		_challenges(column)
	elif destination == "daily":
		var daily: Node = column.find_child("TrackOfDayPage",true,false)
		if daily != null: daily.activate()
	elif destination == "garage":
		var garage: Control = column.find_child("GaragePage",true,false) as Control
		if garage != null:
			garage.refresh_selection()
			garage.circuit_title = track_title(selected_track).to_upper()
		var circuit: MenuFeature = column.find_child("GarageCircuit",true,false)
		if circuit != null:
			var title: String = track_title(selected_track).to_upper()
			if circuit.heading != title:
				circuit.heading = title
				circuit.tooltip_text = title+". "+circuit.description
				circuit.queue_redraw()
	elif destination == "biome" and str(column.get_meta("biome_theme","")) != str(document.get("theme",TrackDocument.THEMES[0])):
		_update_creation_biome(column,str(document.get("theme",TrackDocument.THEMES[0])))

func _open_garage_tab() -> void:
	_navigate_menu_page("garage")

func _navigate_menu_page(next: String) -> void:
	_garage_picture_navigation += 1
	if menu_page_motion != null and screen == next: return
	if menu_page_motion != null and next in RACE_MODE_PAGES and screen in RACE_MODE_PAGES and _menu_departure.get("screen", "") in RACE_MODE_PAGES:
		if absf(menu_body.position.y) >= menu_body_slot.size.y:
			_cancel_unbuilt_menu_page(true)
			if screen == next:
				if not is_zero_approx(menu_body.position.y):
					menu_page_motion = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
					menu_page_motion.tween_property(menu_body,"position:y",0.0,0.12)
					menu_page_motion.tween_callback(_finish_menu_page_slide)
				return
		elif next == _menu_departure.screen and not _menu_page_build:
			# Both pages are on screen. Reverse from their displayed positions.
			var arrival := _menu_departure
			var visible_offset: float = menu_body.position.y
			returning_menu_neighbor = arrival
			_stop_menu_page_motion()
			_race_mode_bodies.erase(next)
			menu_body.position.y = visible_offset
			_enter_menu_body(arrival, 0, false)
			return
	elif _menu_page_build:
		if screen == next: return
		_cancel_unbuilt_menu_page()
	# Explicit refreshes still use _show_screen. User navigation promotes the same
	# already warmed controls as swipes, avoiding shell/layout rebuilding on taps.
	if next == "rivalry":
		if _rivalry_needs_entry_data():
			_open_rivalry()
			return
		_reset_rivalry_entry_view()
	if menu_page_motion != null: _finish_menu_page_slide()
	if is_instance_valid(_challenge_return_ui) or not is_instance_valid(menu_body) or not menu_body.is_inside_tree() or not root_ui.is_ancestor_of(menu_body):
		_show_screen(next)
		return
	if next == screen and is_instance_valid(menu_body):
		_refresh_cached_menu_page(next,content)
		_set_menu_preview_input(menu_body,false)
		return
	for direction: int in menu_neighbors:
		if menu_neighbors[direction].screen == next:
			_commit_menu_neighbor(direction)
			return
	if _menu_tab_index(next) >= 0 and _menu_tab_index(screen) >= 0 and _suspended_menu.is_empty() and root_ui.is_visible_in_tree() and not is_instance_valid(race_loading) and not cloud_starting:
		var direction: int = _menu_tab_index(next) - _menu_tab_index(screen)
		var cached: Dictionary = _race_mode_bodies.get(next, {})
		if cached.is_empty():
			_enter_menu_body(_new_menu_body(next, direction), direction, true)
		else:
			_race_mode_bodies.erase(next)
			_enter_menu_body(cached, direction, false)
	else:
		_show_screen(next)

func _finish_menu_page_slide() -> void:
	if _menu_page_build: return
	_stop_menu_page_motion()
	if screen == "garage" and is_instance_valid(_retained_garage):
		_retained_garage.showroom.set_menu_departing(false)
	_activate_menu_page.call_deferred(_navigation_generation)
	_prepare_menu_neighbors.call_deferred(_navigation_generation)

func _settle_menu_before_touch(point: Vector2 = Vector2.INF) -> void:
	if is_instance_valid(race_mode_transition_rail) and race_mode_transition_rail.get_global_rect().has_point(point): return
	if menu_page_motion != null and _preparing_rivalry_motion == null: _finish_menu_page_slide()
	if menu_edge_motion != null: _stop_menu_edge_motion()

func _activate_menu_page(generation: int) -> void:
	if generation != _navigation_generation or not is_instance_valid(menu_body): return
	var swipe: Node = root_ui.get_node_or_null("MenuPageSwipe")
	if generation == _menu_prepared_generation:
		if screen == "rivalry": _maybe_rivalry_summary.call_deferred()
		return
	if menu_page_motion != null or (swipe != null and swipe.pointer != -1):
		await get_tree().process_frame
		if is_inside_tree(): _activate_menu_page.call_deferred(generation)
		return
	var browser: Control = menu_body.find_child("TrackBrowser", true, false)
	if browser != null and browser.page_preview:
		browser.activate_page(selected_track)
	if screen == "biome":
		_feature_resource("res://core/features/creator.gd").prepare_editor_entry(self,str(content.get_meta("biome_theme","pine")))
	if screen == "rivalry" and not cloud_starting and not is_instance_valid(race_loading) and not rivalry.model.sample and online.client.signed_in(): rivalry.refresh(false)
	if screen == "rivalry": _maybe_rivalry_summary.call_deferred()
	if screen == "challenges" and challenge_browsing: challenges.refresh()
	if screen == "daily":
		var daily: Node = menu_body.find_child("TrackOfDayPage",true,false)
		if daily != null: daily.activate()
	if screen == "store":
		var store: Node = menu_body.find_child("StorePage",true,false)
		if store != null: store.activate()

func _account_changed() -> void:
	_daily_track_cache.clear()
	_daily_track_cache_scope = ""
	if is_instance_valid(publication_notification):
		var empty_publications: Array[Dictionary] = []
		publication_notification.set_entries(empty_publications)
	if product_telemetry != null:
		product_telemetry.update_identity()
		if startup_complete: _telemetry_observe("menu_ready",{},"ready")
	var previous_profile: String = active_profile
	_select_player_storage()
	if cloud != null and previous_profile != active_profile: cloud.invalidate_outbox()
	if cosmetic_economy != null:
		cosmetic_economy.bind_records(records)
		cosmetic_economy.refresh()
	if appearance_sync != null:
		appearance_sync.bind_records(records)
		appearance_sync.refresh()
	if header_car_cache != null: header_car_cache.bind_records(records)
	if achievements != null:
		achievements.records = records
		achievements.sync_identity()
		achievements.refresh()
	if online.client.signed_in() and not bool(online.client.player.get("analytics_enabled",true)) and bool(records.settings.get("optional_analytics",false)):
		records.settings.optional_analytics = false
		records.save_records()
	_apply_privacy_choice(bool(records.settings.get("optional_analytics",false)))
	if not challenge_invitation.is_empty() and not is_instance_valid(game):
		_open_challenges(true)
		challenges.open(challenge_invitation)
	if lifecycle != null:
		lifecycle.library = library
		lifecycle.records = records
		if is_instance_valid(publication_notification): publication_notification.set_entries(lifecycle.publication_notifications())
		_remember_publication_news()
	if is_instance_valid(account_button):
		account_button.text = online.player_name() if online.client.signed_in() else "Guest"
		account_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED if online.client.signed_in() else Node.AUTO_TRANSLATE_MODE_INHERIT
	var completed_sign_in: bool = screen == "account" and _account_setup_pending and not online.busy and online.profile_ready()
	if previous_profile != active_profile and startup_complete and not is_instance_valid(game) and is_instance_valid(root_ui):
		_rebuild_profile_menu("rivalry" if completed_sign_in else "account" if not online.client.signed_in() else "drafts" if screen == "create" else screen)
	elif completed_sign_in:
		if startup_complete: _show_screen("rivalry")
		else: _show_screen("restoring")
	if completed_sign_in and tutorial != null: tutorial.offer()
	_prefetch_discovery()
	_prefetch_rivalry()

func _prefetch_discovery() -> void:
	if cloud == null or is_instance_valid(game) or not cloud.paged_discovery_available(): return
	# Prime the visible page during sign-in/startup, before Free Race is opened.
	# The adapter coalesces this with menu activation and retains its scoped cache.
	cloud.query_discovery(browser_state,records.settings.get("favorites",[]),records.settings.get("raced_tracks",[]))
	_prime_free_race_comparisons()

func _prime_free_race_comparisons() -> void:
	if cloud == null or is_instance_valid(game) or not online.client.signed_in(): return
	if screen != "tracks":
		if _discovery_provider != null: _discovery_provider.comparisons.cancel_speculation()
		return
	if screen == "tracks" and startup_complete: return # Visible carousel owns its warming window.
	var scope: String = online.client.base_url()+"/"+str(online.client.player.get("id",""))+"/"+str(online.client.test_drivers_available())
	discovery_provider.configure_cache(cloud.cache_root().path_join("menu/"+scope.sha256_text()+".json"),scope)
	var entries: Array = []
	if selected_track != null and selected_track.metadata.has("cloud_version"):
		entries.append({"version_id":selected_track.metadata.cloud_version})
	for entry: Dictionary in cloud.entries.slice(0,6): entries.append(entry)
	discovery_provider.prime_comparisons(online.client,entries,VehicleCatalog.selected)

func _configure_result_comparisons() -> void:
	var scope: String = online.client.base_url()+"/"+str(online.client.player.get("id",""))+"/"+str(online.client.test_drivers_available())
	discovery_provider.configure_cache(cloud.cache_root().path_join("menu/"+scope.sha256_text()+".json"),scope)
	discovery_provider.comparisons.configure(online.client,discovery_provider.snapshot_cache.path+".comparisons.json",scope)

func _select_player_storage() -> void:
	if profiles == null:
		profiles = ProfileCoordinator.new(profile_root,guest_records,guest_library)
		profiles.changing.connect(_profile_changing)
		profiles.selected.connect(_profile_selected)
	var identity: String = str(online.client.player.get("id", "")) if online.client.signed_in() else ""
	var binding: Dictionary = cloud._read(library.directory.path_join(".backend").path_join(str(document.get("id",""))+".json")) if cloud != null and not document.is_empty() else {}
	profiles.select(online.client.base_url(),identity,online.player_name() if not identity.is_empty() else "Guest",document,binding)

func _profile_changing() -> void:
	editor_state.trim_entry()
	_cancel_unbuilt_menu_page()
	_release_cached_race_modes(_race_mode_bodies)
	_flush_editor_writes()
	_navigation_generation += 1
	_finish_preview_thread()

func _release_cached_race_modes(pages: Dictionary) -> void:
	for page: Dictionary in pages.values(): page.body.queue_free()
	pages.clear()

func _profile_selected(context: ProfileCoordinator.Context, recovered_document: Dictionary, notice: String) -> void:
	if challenges != null:
		challenges.reset()
		challenge_seed = {}
		challenge_result_view = false
	if rivalry != null:
		rivalry.test_population = false
		rivalry.reset()
		rivalry_result_pending = false
	records = context.records
	library = context.library
	GameSoundtrack.instance().bind_records(records)
	GameSoundtrack.instance().apply_settings(records.settings)
	document = recovered_document
	history.clear()
	redo_history.clear()
	editor_view.clear()
	object_browser_state.clear()
	browser_state.clear()
	track_catalog = null
	discovery_provider = null
	if is_instance_valid(_race_loader): _race_loader.discovery_provider = discovery_provider
	if not is_instance_valid(game): test_document_snapshot = {}
	test_return_to_drafts = false
	returning_to_editor = false
	pending_menu_notice = notice
	_restore_selected_track()
	VehicleCatalog.selected = VehicleCatalog.valid_id(str(records.settings.get("selected_car", "compact")))
	ui_touch_scale = float(records.settings.get("touch_scale", 1.0))
	ui_left_handed = bool(records.settings.get("left_handed", false))

func _restore_selected_track(fallback: NativeTrack = null) -> void:
	selected_track = fallback if fallback != null else NativeTrack.read("res://resources/tracks/" + BUILTIN_IDS[0] + ".json")
	var last: String = str(records.settings.get("last_track", ""))
	if last in BUILTIN_IDS:
		selected_track = NativeTrack.read("res://resources/tracks/" + last + ".json")
	elif last.begins_with("creator_"):
		var saved: Dictionary = library.load_document(last.trim_prefix("creator_"))
		if not saved.is_empty():
			var track: NativeTrack = load("res://editor/track_compiler.gd").compile(saved)
			if track != null: selected_track = track
	elif last.begins_with("cloud_"): _restore_cloud_selection(last)

func _stamp_creator() -> void:
	if not document.is_empty(): document["creator"] = library.owner_name

func _restore_cloud_selection(identity: String) -> void:
	if cloud == null: return
	var catalog := TrackCatalog.new(library)
	cloud.add_to_catalog(catalog,null,[identity])
	for entry: Dictionary in catalog.entries:
		if entry.id == identity or "cloud_"+str(entry.version_id) == identity:
			selected_track = cloud.presentation_track(entry)
			records.settings.last_track = entry.id
			return

func _open_account() -> void:
	_show_screen("account")
	online.refresh_options()

func _account() -> void:
	_account_setup_pending = not online.profile_ready()
	EntryScreen.account(root_ui, online, _continue_from_account)

func _continue_from_account() -> void:
	if screen != "account": return
	if not startup_complete:
		# An immediate Guest action still opens a fully prepared first menu.
		_startup_continued = true
		_show_screen("restoring")
		return
	_open_rivalry()
	if tutorial != null: tutorial.offer()

func _heading(eyebrow: String, title: String, parent: VBoxContainer = null) -> void:
	if parent == null: parent = content
	parent.add_child(MenuStyle.label(eyebrow, 15, true))
	parent.add_child(MenuStyle.label(title, 32))

func _feature(parent: HBoxContainer, title: String, description: String, action: Callable) -> void:
	var feature := MenuFeature.new()
	feature.heading = title
	feature.description = description
	feature.pressed.connect(action)
	parent.add_child(feature)

func _open_library(section: String) -> void:
	browser_state.section = "all" if section == "random" else section
	browser_state.page = 0
	if section == "random": browser_state.random_on_open = true
	_show_screen("tracks")

func _ensure_track_catalog() -> void:
	_feature_resource("res://core/features/tracks.gd").run_ensure_track_catalog(self)

func _tracks(parent: VBoxContainer = null, preview: bool = false) -> void:
	_feature_resource("res://core/features/tracks.gd").run_tracks(self ,parent, preview)

func _menu_track_selected(track: NativeTrack) -> void:
	selected_track = track
	if screen == "tracks":
		var properties: Dictionary = _telemetry_track_properties(track)
		properties.mode = "free"
		properties.car_id = VehicleCatalog.selected
		properties.erase("ticket_id")
		_telemetry_observe("track_selected",properties)
	if screen == "garage" and is_instance_valid(content): _refresh_cached_menu_page("garage",content)
	for neighbor: Dictionary in menu_neighbors.values():
		if neighbor.screen == "garage": _refresh_cached_menu_page("garage",neighbor.content)

func _selection_controller() -> Node:
	return _feature_resource("res://core/features/selected_track.gd")

func _prepare_selected_track(track: NativeTrack, browser: Control) -> void:
	_selection_controller().prepare_track(track,browser)

func _prepare_selected_event(kind: String, page: Control, entry: Dictionary, source: Dictionary = {}) -> void:
	_selection_controller().prepare_event(kind,page,entry,source)

func _selected_event_track(entry: Dictionary) -> NativeTrack:
	# Selecting presentation must not initialize the background compiler.
	return load("res://race/selected_event.gd").track_for(self,entry)

func _poll_selected_preparation() -> void:
	if selected_preparation != null: selected_preparation.poll()

func _cancel_selected_preparation() -> void:
	if selected_preparation != null: selected_preparation.cancel()

func _await_selected_preparation(track: NativeTrack, loading_id: int, scope: String, navigation: int, starting_screen: String, vehicle: String, selection: NativeTrack) -> bool:
	if selected_preparation == null: return not _race_preparation_changed(loading_id,scope,navigation,starting_screen,vehicle,selection)
	return await selected_preparation.await_ready(track,loading_id,scope,navigation,starting_screen,vehicle,selection)

func _open_race_area() -> void:
	if race_area_mode == "rivalry": _open_rivalry()
	elif race_area_mode == "challenges": _open_challenges()
	elif race_area_mode == "daily": _open_track_of_day()
	else: _navigate_menu_page("tracks")

func _open_challenges(browse: bool = false) -> void:
	_cancel_rivalry_entry()
	challenge_browsing = browse
	race_area_mode = "challenges"
	_navigate_menu_page("challenges")
	if browse and not challenges.busy: challenges.refresh()

func _browse_challenges() -> void:
	challenge_browsing = true
	if challenges.folder not in ["discover","friends","received"]:
		challenges.select_folder("discover")
		return
	_challenges()
	if not challenges.busy: challenges.refresh()

func _challenges_changed() -> void:
	if achievements != null and not challenges.busy:
		var completed: Array = challenges.items.duplicate()
		if not challenges.selected.is_empty(): completed.append(challenges.selected)
		var activity: bool = false
		for item: Dictionary in completed:
			if item.get("state") != "complete" or not item.get("joined",false): continue
			var key: String = achievements.scope+"/"+str(item.get("id",item.get("code","")))
			if _achievement_challenges.has(key): continue
			if _achievement_challenges.size() >= 128: _achievement_challenges.erase(_achievement_challenges.keys()[0])
			_achievement_challenges[key] = true
			activity = true
		if activity: achievements.refresh_after_activity()
	if not challenges.selected.is_empty():
		var identity: String = str(challenges.selected.get("id",""))
		_telemetry_observe("challenge_opened",{"challenge_id":identity,"reason":"open"},identity)
	if screen == "challenges" and not _menu_page_build and is_instance_valid(content) and (not is_instance_valid(game) or challenge_result_view): _challenges()

func _challenges(parent: VBoxContainer = null) -> void:
	await _feature_resource("res://core/features/challenges.gd").run_challenges(self ,parent)

func _clear_challenge_game() -> void:
	if is_instance_valid(game):
		game.get_parent().remove_child(game)
		game.queue_free()
		game = null
	challenge_racing = false
	challenge_practice = false

func _receive_challenge(value: String) -> void:
	challenge_invitation = ChallengesClient.code_from(value)
	if challenge_invitation.is_empty(): return
	_track_link_generation += 1
	if not startup_complete:
		await get_tree().process_frame
		_receive_challenge.call_deferred(value)
		return
	if is_instance_valid(game):
		_queued_track_link = ""
		challenge_queued_invitation = challenge_invitation
		return
	_open_challenges(true)
	challenges.open(challenge_invitation)

func _receive_track_link(value: String) -> void:
	var version: String = preload("res://platform/track_links.gd").version_from(value)
	if version.is_empty(): return
	_track_link_generation += 1
	var generation: int = _track_link_generation
	_queued_track_link = value
	if not startup_complete:
		await get_tree().process_frame
		if _queued_track_link == value: _receive_track_link.call_deferred(value)
		return
	if is_instance_valid(game):
		challenge_queued_invitation = ""
		return
	_queued_track_link = ""
	var owner_scope: String = lifecycle.scope()
	var navigation: int = _navigation_generation
	# Resolve only through our configured service, never the incoming URL's host.
	var response: Dictionary = await online.client.request_api("/track-versions/"+version)
	if generation != _track_link_generation or owner_scope != lifecycle.scope() or navigation != _navigation_generation: return
	if is_instance_valid(game):
		_queued_track_link = value
		return
	if not response.get("ok",false) or not response.get("data") is Dictionary:
		_notice("This track link could not be opened. Connect and try again.")
		return
	var entry: Dictionary = response.data
	if not cloud._valid_entry(entry) or str(entry.get("version_id","")) != version or entry.get("state") != "published" or (is_instance_valid(online.client.safety) and not online.client.safety.allows(entry)):
		_notice("This track is no longer available.")
		return
	if not cloud.remember_publication(entry):
		_notice("Could not save the track link on this device. Check available storage and try again.")
		return
	_open_published_track(entry)

func _share_track_link(metadata: Dictionary) -> void:
	var link: String = preload("res://platform/track_links.gd").share_url(metadata,online.client.base_url())
	if link.is_empty(): return
	var title: String = str(metadata.get("name",metadata.get("track_name","Track")))
	if challenge_links.share_track(title+"\n"+link): return
	_notice("Track link copied.\n"+link)

func _challenge_code_dialog() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "Open challenge"
	dialog.ok_button_text = "Open"
	var field := LineEdit.new()
	field.name = "ChallengeCode"
	field.placeholder_text = "Challenge code or invitation link"
	field.custom_minimum_size = Vector2(460,52)
	field.max_length = 2048
	dialog.add_child(field)
	_own_dialog(dialog)
	dialog.confirmed.connect(func() -> void:
		challenge_invitation = ChallengesClient.code_from(field.text)
		challenges.open(field.text))
	dialog.popup_centered(Vector2i(500,150))
	preload("res://ui/keyboard_dialog.gd").attach(dialog, field)
	field.grab_focus()

func _share_challenge(invitation: Dictionary = {}) -> void:
	var value: Dictionary = challenges.selected if invitation.is_empty() else invitation
	if value.is_empty(): return
	_telemetry_observe("share_clicked",{"challenge_id":str(value.get("id","")),"reason":"share"})
	var time: String = GameText.message("%.3f s") % (float(value.target_ms)/1000.0) if value.get("target_ms") != null else "Join my group challenge"
	var text: String = GameText.message("%s · %s · 5 laps · %s\n%s\nCode: %s") % [str(value.entry.name),time,VehicleCatalog.title(str(value.vehicle_id)),str(value.share_url),str(value.code)]
	if ChallengesClient.is_series(value):
		var names: PackedStringArray = []
		for stage: Dictionary in value.get("stages",[]): names.append(str(stage.entry.name))
		var limit: Variant = value.stages[0].attempt_limit
		var tries: String = "Unlimited tries" if limit == null else str(int(limit))+" tries each"
		text = ("3×3" if value.get("mode") == "3x3" else "Custom challenge")+" · "+str(value.stages.size())+" tracks · "+tries+" · Lowest total time wins\n"+" / ".join(names)+"\n"+str(value.share_url)+"\nCode: "+str(value.code)
	if challenge_links.share(text): return
	var dialog := AcceptDialog.new()
	dialog.title = "Challenge invitation copied"
	dialog.dialog_text = text
	_own_dialog(dialog)
	dialog.popup_centered(Vector2i(560,240))

func _cancel_challenge_dialog() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "Cancel challenge?"
	dialog.dialog_text = "Participants will no longer be able to submit challenge times."
	dialog.ok_button_text = "Cancel challenge"
	_own_dialog(dialog)
	dialog.confirmed.connect(func() -> void: challenges.cancel())
	dialog.popup_centered()

func _create_challenge_dialog(version: String = "", vehicle: String = "", ticket_id: String = "", duration_seconds: int = 604800, finished: Dictionary = {}, attempt_limit: int = 0, configuration: Dictionary = {}, results_only: bool = false) -> void:
	_feature_resource("res://core/features/challenges.gd").run_create_challenge_dialog(self ,version, vehicle, ticket_id, duration_seconds, finished, attempt_limit, configuration, results_only)

func _race_created_challenge(code: String, scope: String) -> void:
	await _feature_resource("res://core/features/challenges.gd").run_race_created_challenge(self ,code, scope)

func _show_challenge_ready() -> void:
	_feature_resource("res://core/features/challenges.gd").run_show_challenge_ready(self)

func _close_challenge_create() -> void:
	_feature_resource("res://core/features/challenges.gd").run_close_challenge_create(self)

func _challenge_finished_context(track: NativeTrack, total: float, laps: int, ticket_id: String, vehicle: String) -> Dictionary:
	return _feature_resource("res://core/features/challenges.gd").run_challenge_finished_context(self ,track, total, laps, ticket_id, vehicle)

func _race_for_challenge(metadata: Dictionary, vehicle: String, duration_seconds: int = 604800, attempt_limit: int = 0, configuration: Dictionary = {}) -> void:
	await _feature_resource("res://core/features/challenges.gd").run_race_for_challenge(self ,metadata, vehicle, duration_seconds, attempt_limit, configuration)

func _start_challenge_race() -> void:
	await _feature_resource("res://core/features/challenges.gd").run_start_challenge_race(self)

func _challenge_selection_current(owner_scope: String, navigation: int, code: String, stage_index: int) -> bool:
	return _feature_resource("res://core/features/challenges.gd").run_challenge_selection_current(self ,owner_scope, navigation, code, stage_index)

func _abort_challenge_start(loading_id: int = 0) -> void:
	cloud_starting = false
	if loading_id != 0: _close_race_loading(loading_id)
	if screen == "challenges" and is_instance_valid(content): _challenges()

func _reset_rivalry_entry_view() -> void:
	if rivalry_racing and rivalry_section in ["race_results","result"] and is_instance_valid(game):
		game.get_parent().remove_child(game)
		game.queue_free()
		game = null
		rivalry_racing = false
	rivalry_section = "overview"

func _open_world_circuit() -> void:
	if is_instance_valid(game) or cloud_starting: return
	if online != null and not preload("res://backend/world_ranking_client.gd").circuit_open(online.client):
		_notice("The weekly Circuit has not opened. Check World Ranking for the launch date.")
		return
	var circuit_car: String = "compact"
	if online != null and preload("res://backend/world_ranking_client.gd").multi_supported(online.client):
		var ranking_adapter: Node = preload("res://backend/world_ranking_client.gd").for_client(online.client)
		circuit_car = ranking_adapter.circuit_vehicle if not ranking_adapter.circuit_vehicle.is_empty() else VehicleCatalog.selected
	rivalry.set_circuit_mode(true,circuit_car)
	rivalry_section = "overview"
	_open_rivalry()

func _open_rivalry() -> void:
	if game_configuration != null and not game_configuration.settings.get("features.rivalry_entry",true) and not rivalry_racing:
		_notice("Weekly Rivalry entry is temporarily unavailable.")
		return
	if _rivalry_entry_pending: return
	_race_mode_request += 1
	var request: int = _race_mode_request
	var navigation: int = _navigation_generation
	if not rivalry.model.sample: rivalry.refresh(false)
	var original: String = rivalry.scope()
	if online.client.signed_in() and not rivalry.has_snapshot() and rivalry.busy:
		_rivalry_entry_pending = true
		_update_rivalry_entry_button()
		while rivalry.busy and request == _race_mode_request and navigation == _navigation_generation and original == rivalry.scope():
			await get_tree().process_frame
	if request != _race_mode_request: return
	_rivalry_entry_pending = false
	_update_rivalry_entry_button()
	if navigation != _navigation_generation or original != rivalry.scope(): return
	race_area_mode = "rivalry"
	_navigate_menu_page("rivalry")

func _prefetch_rivalry() -> void:
	if rivalry == null or rivalry.model.sample or not online.client.signed_in() or is_instance_valid(game): return
	if rivalry.has_snapshot(): return
	rivalry.refresh(false)

func _rivalry_needs_entry_data() -> bool:
	return rivalry != null and not rivalry.model.sample and online.client.signed_in() and not rivalry.has_snapshot() and (rivalry.busy or rivalry.error.is_empty())

func _cancel_rivalry_entry() -> void:
	_race_mode_request += 1
	_rivalry_entry_pending = false
	_update_rivalry_entry_button()

func _update_rivalry_entry_button() -> void:
	var parent: Control = race_mode_transition_rail if is_instance_valid(race_mode_transition_rail) else menu_body
	var button: Button = parent.find_child("Mode_trophy",true,false) if is_instance_valid(parent) else null
	if button != null:
		button.disabled = _rivalry_entry_pending
		button.icon = MenuIcon.texture("clock") if _rivalry_entry_pending else preload("res://ui/race_mode_icons.gd").texture("trophy")
	elif is_instance_valid(root_ui):
		button = root_ui.find_child("Tab_tracks",true,false)
	if is_instance_valid(_rivalry_entry_progress):
		_rivalry_entry_progress.queue_free()
		_rivalry_entry_progress = null
	if not _rivalry_entry_pending or button == null: return
	# First membership can depend on the network. Acknowledge both rail and
	# top-tab entry on the control the player can see while it resolves.
	_rivalry_entry_progress = ProgressBar.new()
	_rivalry_entry_progress.name = "RivalryEntryProgress"
	_rivalry_entry_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rivalry_entry_progress.show_percentage = false
	_rivalry_entry_progress.indeterminate = true
	_rivalry_entry_progress.add_theme_stylebox_override("background",StyleBoxEmpty.new())
	_rivalry_entry_progress.add_theme_stylebox_override("fill",MenuStyle.box(MenuStyle.ACCENT,0))
	button.add_child(_rivalry_entry_progress)
	_rivalry_entry_progress.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_rivalry_entry_progress.offset_left = 8
	_rivalry_entry_progress.offset_right = -8
	_rivalry_entry_progress.offset_top = -4

func _rivalry_changed() -> void:
	if achievements != null and rivalry.model.completed and not rivalry.model.sample and not rivalry.busy and not rivalry.cached_snapshot:
		var finale: String = rivalry.snapshot_scope+"/"+rivalry.model.group_id
		if finale != _achievement_finale:
			_achievement_finale = finale
			achievements.refresh_after_activity()
	if rivalry.result_ticket.is_empty() or rivalry.result_state in ["verified","skipped","failed","rejected","expired"]: rivalry_result_pending = false
	if screen == "rivalry" and not _menu_page_build and is_instance_valid(content) and (not is_instance_valid(game) or rivalry_section == "result"):
		_rivalry()
	# Swipe previews must follow the same membership state as the visible page.
	for neighbor: Dictionary in menu_neighbors.values():
		if neighbor.screen == "rivalry": _rivalry(neighbor.content)
	if returning_menu_neighbor.get("screen","") == "rivalry" and is_instance_valid(returning_menu_neighbor.get("content")):
		_rivalry(returning_menu_neighbor.content)

func _park_rivalry_page(branch: Node) -> void:
	if not is_instance_valid(_retained_rivalry_page) or not branch.is_ancestor_of(_retained_rivalry_page): return
	if not is_instance_valid(_rivalry_parking):
		_rivalry_parking = VBoxContainer.new()
		_rivalry_parking.name = "RetainedRivalry"
		_rivalry_parking.process_mode = Node.PROCESS_MODE_DISABLED
		_rivalry_parking.hide()
		menu_layer.add_child(_rivalry_parking)
		_set_menu_preview_input(_rivalry_parking,true)
	# Keep one actual page, including the three one-shot car viewports. It stays
	# visible in its departing body until that body's slide has completed.
	_retained_rivalry_page.reparent(_rivalry_parking,false)
	for viewport: SubViewport in _retained_rivalry_page.find_children("*","SubViewport",true,false):
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _rivalry(parent: VBoxContainer = null) -> void:
	_feature_resource("res://core/features/rivalry.gd").run_rivalry(self ,parent)

func _rivalry_summary_key() -> String:
	if rivalry != null and rivalry.model.empty_completed_week(): return ""
	if rivalry == null or screen != "rivalry" or rivalry_section != "overview" or is_instance_valid(game): return ""
	if not is_instance_valid(root_ui) or not root_ui.is_visible_in_tree(): return ""
	if rivalry.model.sample or not rivalry.model.completed or rivalry.cached_snapshot or rivalry.model.tracks.size() != 5: return ""
	if rivalry.snapshot_scope != rivalry.scope() or rivalry.model.group_id.is_empty(): return ""
	return JSON.stringify([rivalry.scope(),rivalry.model.group_id,rivalry.model.week,rivalry.model.vehicle_id,rivalry.circuit_mode])

func _maybe_rivalry_summary() -> void:
	var key: String = _rivalry_summary_key()
	if key.is_empty() or _reviewed_rivalry_summaries.has(key) or rivalry.busy or cloud_starting: return
	if menu_page_motion != null or is_instance_valid(race_loading): return
	var payload: String = rivalry.model.finale_share_text()
	var existing: Window = root_ui.get_node_or_null("RivalrySummaryDialog") as Window
	if existing != null:
		if existing.receipt_key == key and existing.payload == payload: return
		existing.hide()
		root_ui.remove_child(existing)
		existing.queue_free()
	for child: Node in root_ui.get_children():
		if child is Window and child.visible:
			if not child.visibility_changed.is_connected(_maybe_rivalry_summary): child.visibility_changed.connect(_maybe_rivalry_summary,CONNECT_ONE_SHOT | CONNECT_DEFERRED)
			return
	var dialog = load("res://ui/rivalry_summary_dialog.gd").new()
	dialog.summary = rivalry.model.finale_summary()
	dialog.summary.personal_bests = rivalry.model.personal_best_slots.size()
	var opponent: Dictionary = {}
	for driver: Dictionary in rivalry.model.standing():
		if driver.id != WeeklyRivalry.SELF:
			opponent = driver
			break
	dialog.summary.opponent_points = opponent.get("points")
	dialog.summary.lead = int(dialog.summary.points)-int(opponent.get("points",0))
	var own: Dictionary = WeeklyRivalry.self_row(rivalry.model.standing())
	dialog.player_name = online.player_name() if online.client.signed_in() else str(own.get("name",GameText.message("You")))
	if dialog.player_name.is_empty(): dialog.player_name = str(own.get("name",GameText.message("You")))
	dialog.vehicle_id = rivalry.model.vehicle_id
	dialog.livery = VehicleLivery.for_car(records.settings,rivalry.model.vehicle_id)
	dialog.customisation = VehicleCustomisation.for_car(records.settings,rivalry.model.vehicle_id)
	dialog.condition = VehicleCondition.read(records,rivalry.model.vehicle_id)
	dialog.week = rivalry.model.week
	dialog.circuit = rivalry.circuit_mode
	dialog.receipt_key = key
	dialog.payload = payload
	var owner_id: int = root_ui.get_instance_id()
	dialog.context_current = func() -> bool: return is_instance_valid(root_ui) and root_ui.get_instance_id() == owner_id and _rivalry_summary_key() == key
	dialog.continue_available = func() -> bool: return dialog.context_current.call() and not rivalry.busy and not cloud_starting
	var reviewed: Callable = func() -> void:
		if is_instance_valid(root_ui) and root_ui.get_instance_id() == owner_id and _rivalry_summary_key() == key and rivalry.model.finale_share_text() == payload: _reviewed_rivalry_summaries[key] = true
	dialog.confirmed.connect(reviewed)
	dialog.canceled.connect(reviewed)
	dialog.continue_requested.connect(func() -> void:
		if not dialog.context_current.call() or rivalry.busy or cloud_starting or rivalry.model.finale_share_text() != payload: return
		reviewed.call()
		dialog.hide()
		dialog.queue_free()
		rivalry.continue_week())
	_own_dialog(dialog)
	dialog.present()

func _share_rivalry_results() -> void:
	if rivalry.busy or rivalry.cached_snapshot or not rivalry.model.completed: return
	if not rivalry.model.sample and rivalry.snapshot_scope != rivalry.scope(): return
	var text: String = rivalry.model.finale_share_text()
	if text.is_empty(): return
	if root_ui.get_node_or_null("RivalryShareDialog") != null: return
	var dialog = load("res://ui/rivalry_share_dialog.gd").new()
	dialog.model = rivalry.model
	dialog.native_sharing = challenge_links.can_share_results()
	dialog.player_name = online.player_name() if online.client.signed_in() else ""
	dialog.livery = VehicleLivery.for_car(records.settings,rivalry.model.vehicle_id)
	dialog.customisation = VehicleCustomisation.for_car(records.settings,rivalry.model.vehicle_id)
	dialog.condition = VehicleCondition.read(records,rivalry.model.vehicle_id)
	if not dialog.native_sharing: DisplayServer.clipboard_set(text)
	var context: Dictionary = {"scope":rivalry.scope(),"group":rivalry.model.group_id,"week":rivalry.model.week,"text":text,"screen":screen}
	dialog.share_requested.connect(_share_rivalry_card.bind(weakref(dialog),context))
	dialog.save_requested.connect(_save_rivalry_card.bind(weakref(dialog),context))
	_own_dialog(dialog)
	var bounds: Vector2 = root_ui.get_viewport().get_visible_rect().size
	dialog.popup_centered(Vector2i(minf(1120,bounds.x-48),minf(620,bounds.y-48)))
	if dialog.native_sharing: _share_rivalry_card.call_deferred(weakref(dialog),context)

func _rivalry_card_valid(dialog: AcceptDialog, context: Dictionary) -> bool:
	return is_instance_valid(dialog) and not dialog.is_queued_for_deletion() and dialog.visible \
		and screen == context.screen and rivalry.scope() == context.scope and not rivalry.cached_snapshot \
		and (rivalry.model.sample or rivalry.snapshot_scope == context.scope) \
		and rivalry.model.completed and rivalry.model.group_id == context.group and rivalry.model.week == context.week \
		and rivalry.model.finale_share_text() == context.text

func _share_rivalry_card(dialog_ref: WeakRef, context: Dictionary) -> void:
	var dialog: AcceptDialog = dialog_ref.get_ref() as AcceptDialog
	if not _rivalry_card_valid(dialog,context) or dialog.sharing: return
	dialog.set_sharing(true,"Preparing image…")
	dialog.request_id = ""
	var png: PackedByteArray = await _prepare_rivalry_card(dialog_ref,context)
	dialog = dialog_ref.get_ref() as AcceptDialog
	if not _rivalry_card_valid(dialog,context):
		if is_instance_valid(dialog): dialog.set_sharing(false,"Results changed. Close and share again.")
		return
	if png.is_empty():
		dialog.set_sharing(false,"Couldn't prepare the image. Try again.")
		return
	dialog.request_id = TrackLibrary.unique_id()
	dialog.set_sharing(false,"Ready to share")
	var opened: bool = challenge_links.share_results(dialog.request_id,png,str(context.text))
	if not opened: dialog.set_sharing(false,"Couldn't open sharing. Try again.")

func _prepare_rivalry_card(dialog_ref: WeakRef, context: Dictionary) -> PackedByteArray:
	var dialog: AcceptDialog = dialog_ref.get_ref() as AcceptDialog
	if not _rivalry_card_valid(dialog,context): return PackedByteArray()
	if not dialog.prepared_png.is_empty(): return dialog.prepared_png
	var values: Dictionary = dialog.image_values()
	values.owner = dialog_ref
	var renderer: Callable = dialog.image_renderer
	var png: PackedByteArray
	if renderer.is_valid(): png = await renderer.call(root_ui,values)
	else: png = await load("res://ui/rivalry_share_image.gd").render(root_ui,values)
	dialog = dialog_ref.get_ref() as AcceptDialog
	if not _rivalry_card_valid(dialog,context): return PackedByteArray()
	dialog.prepared_png = png
	return png

func _rivalry_share_failed(request_id: String, message: String) -> void:
	var dialog: AcceptDialog = root_ui.get_node_or_null("RivalryShareDialog") as AcceptDialog
	if is_instance_valid(dialog) and dialog.request_id == request_id: dialog.set_sharing(false,message)

func _save_rivalry_card(dialog_ref: WeakRef, context: Dictionary) -> void:
	var dialog: AcceptDialog = dialog_ref.get_ref() as AcceptDialog
	if not _rivalry_card_valid(dialog,context) or dialog.sharing: return
	dialog.set_sharing(true,"Preparing image…")
	var png: PackedByteArray = await _prepare_rivalry_card(dialog_ref,context)
	dialog = dialog_ref.get_ref() as AcceptDialog
	if not _rivalry_card_valid(dialog,context):
		if is_instance_valid(dialog): dialog.set_sharing(false,"Results changed. Close and share again.")
		return
	if png.is_empty():
		dialog.set_sharing(false,"Couldn't prepare the image. Try again.")
		return
	var picker := FileDialog.new()
	picker.title = "Save results card"
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	picker.use_native_dialog = true
	picker.theme = MenuStyle.theme()
	picker.filters = PackedStringArray(["*.png ; PNG image"])
	picker.current_file = GameText.message("Beat my track - Rivalry - Week %02d.png") % int(context.week)
	dialog.add_child(picker)
	picker.file_selected.connect(func(path: String) -> void:
		if _rivalry_card_valid(dialog,context):
			var file := FileAccess.open(path,FileAccess.WRITE)
			if file != null:
				file.store_buffer(png)
				file.flush()
				var error: Error = file.get_error()
				file.close()
				dialog.set_sharing(false,"Image saved" if error == OK else "Couldn't save the image. Try again.")
			else: dialog.set_sharing(false,"Couldn't save the image. Try again.")
		picker.queue_free())
	picker.canceled.connect(func() -> void:
		if is_instance_valid(dialog): dialog.set_sharing(false,"Results copied")
		picker.queue_free())
	picker.popup_centered_ratio(0.8)

func _remember_rivalry_standings(parent: Control) -> void:
	if not is_instance_valid(parent): return
	var page: Control = parent.find_child("WeeklyRivalryPage",true,false)
	if page == null or not page.standings_ready or not is_instance_valid(page.standings_scroll): return
	rivalry_standings_view = {"key":page.standings_identity,"offset":page.standings_scroll.scroll_vertical}

func _prepare_rivalry_track_preview(page: Control, index: int) -> void:
	await _feature_resource("res://core/features/rivalry.gd").run_prepare_rivalry_track_preview(self ,page, index)

func _rivalry_ghost(index: int, choice: int, wait_for_recording: bool = false) -> Dictionary:
	return await _feature_resource("res://core/features/rivalry.gd").run_rivalry_ghost(self ,index, choice, wait_for_recording)

func _start_rivalry_race(index: int, choice: int) -> void:
	await _feature_resource("res://core/features/rivalry.gd").run_start_rivalry_race(self ,index, choice)

func _ensure_garage_parking() -> void:
	garage_state.ensure_parking(menu_layer,_set_menu_preview_input)

func _park_garage() -> void:
	garage_state.suspend(menu_layer,_set_menu_preview_input)

func _garage_residency() -> Dictionary:
	return garage_state.residency()

func _trim_hidden_garage() -> void:
	if is_instance_valid(_garage_preloader): _garage_preloader.evict()
	if not is_instance_valid(_retained_garage) or _retained_garage.is_visible_in_tree(): return
	_discard_suspended_menu()
	garage_state.dispose_hidden()
	for direction: int in menu_neighbors.keys():
		if menu_neighbors[direction].screen!="garage": continue
		var body: Control=menu_neighbors[direction].body
		menu_neighbors.erase(direction)
		body.get_parent().remove_child(body)
		body.queue_free()

func _rebuild_profile_menu(destination: String) -> void:
	# Garage owns its account fence in _garage, like the other menu pages.
	if destination == "garage":
		_show_screen(destination)
		return
	_show_screen("restoring")
	var generation: int = _navigation_generation
	var owner_records: LocalRecords = records
	if is_instance_valid(_retained_garage) and _retained_garage.records != records:
		_retained_garage.get_parent().remove_child(_retained_garage)
		_retained_garage.queue_free()
		_retained_garage = null
	if not is_inside_tree() or generation != _navigation_generation or owner_records != records or is_instance_valid(game): return
	_show_screen(destination)

func _garage_appearance_changed() -> void:
	if is_instance_valid(_garage_preloader): _garage_preloader.invalidate()
	_refresh_account_car()
	if is_instance_valid(_retained_garage) and _retained_garage.records == records:
		_retained_garage.refresh_cosmetics()

func _prepare_garage_pictures() -> bool:
	# Explicit callers can request a complete snapshot. Startup/navigation
	# never await this optional work; visible missing views use car ghosts.
	var generation: int=_navigation_generation
	var owner_records: LocalRecords=records
	var current: Callable=func() -> bool: return is_inside_tree() and generation==_navigation_generation and records==owner_records
	return await _garage_preloader.prepare_pictures(current)

var _header_capture_navigation: int = -1

func _header_car_read_allowed() -> bool:
	# Existing pictures need only a bounded PNG read and texture upload. Do not
	# wait for foreground, account restoration or unrelated menu data. Android
	# can suspend frame processing; restore_selected also runs before showing UI.
	return not is_instance_valid(game) and not is_instance_valid(race_loading) and not is_instance_valid(_feature_loading)

func _header_car_work_allowed() -> bool:
	return startup_complete and _publishing_slots_foreground and not is_instance_valid(game) and _background_work_allowed() and screen != "restoring"

func _header_car_capture_allowed(_vehicle: String) -> bool:
	if not _header_car_work_allowed() or not _initial_menu_presented or editor_memory.pressure_requested: return false
	if is_instance_valid(header_car_cache) and header_car_cache.capture_active() and _header_capture_navigation != _navigation_generation: return false
	if menu_page_motion != null: return false
	if not is_instance_valid(_garage_preloader) or not _garage_preloader.presentation_idle(100 if screen == "garage" else -1): return false
	if is_instance_valid(_garage_preloader.picture_service) and _garage_preloader.picture_service.renderer != null: return false
	# A prepared workshop has stopped drawing while it waits for transfer.
	if is_instance_valid(_garage_preloader.studio) and not _garage_preloader.studio.prepared: return false
	if screen in ["account","tracks","rivalry","challenges","settings","profile"]:
		return not is_instance_valid(_retained_garage) or not _retained_garage.is_visible_in_tree()
	# Paint and parts commit exact saved looks. Refresh their shared picture in
	# the current workshop once the gesture ends, without waiting for navigation.
	if screen == "garage" and is_instance_valid(_retained_garage):
		var page: Control = _retained_garage
		return page.section in ["cars","customise","tuning"] and not page.showroom.preparing and (page._menu_motion == null or not page._menu_motion.is_running())
	return false

func _header_car_capture_started(_vehicle: String) -> void:
	_header_capture_navigation = _navigation_generation

func _header_car_capture_finished() -> void:
	_header_capture_navigation = -1

func _header_car_picture_ready(vehicle: String) -> void:
	if not is_instance_valid(account_button): return
	var header: Control = account_button.get_node_or_null("MenuProfileCar")
	if header != null and header.records == header_car_cache.records and vehicle == VehicleCatalog.selected: header.refresh()
	var picker: Control = account_button.get_node_or_null("MenuCarPicker")
	if picker != null and picker.records == header_car_cache.records: picker.refresh_picture(vehicle)
	if vehicle == VehicleCatalog.selected and records == header_car_cache.records and is_instance_valid(content):
		var profile: Node = content.find_child("OwnProfilePage",true,false)
		if profile != null: profile.refresh_car()

func _refresh_account_car() -> void:
	if not is_instance_valid(account_button): return
	var preview: Control = account_button.get_node_or_null("MenuProfileCar")
	if preview != null: preview.refresh()
	if is_instance_valid(content):
		var profile: Node = content.find_child("OwnProfilePage",true,false)
		if profile != null: profile.refresh_car()

func _garage(parent: Control = null) -> void:
	if is_instance_valid(_garage_preloader) and not is_instance_valid(_retained_garage):
		_garage_preloader.request_entry_assets()
	_feature_resource("res://core/features/garage.gd").run_garage(parent)

func _start_garage_free_drive() -> void:
	await _feature_resource("res://core/features/garage.gd").run_start_garage_free_drive()

func _leave_garage_free_drive() -> void:
	_feature_resource("res://core/features/garage.gd").run_leave_garage_free_drive()

func _race_news_story(story: Dictionary) -> void:
	await _feature_resource("res://core/features/garage.gd").run_race_news_story(story)

func _news_race_changed(loading_id: int, scope: String, navigation: int, vehicle: String, selection: NativeTrack) -> bool:
	return _feature_resource("res://core/features/garage.gd").run_news_race_changed(loading_id, scope, navigation, vehicle, selection)

func _settings() -> void:
	_feature_resource("res://core/features/settings.gd").run_settings(self)

func _apply_privacy_choice(enabled: bool) -> void:
	if product_telemetry == null: return
	online.client.analytics_opt_in = enabled
	product_telemetry.set_enabled(enabled)
	if online.client.signed_in() and online.client.deletion_supported() and bool(online.client.player.get("analytics_enabled",true)) != enabled:
		var result: Dictionary = await online.client.request_api("/privacy/preferences",HTTPClient.METHOD_POST,{"analytics_enabled":enabled},"",true)
		if result.ok:
			online.client.player.analytics_enabled = enabled
			product_telemetry.update_identity()
		elif not enabled: _notice("Sharing is off on this device. The server preference could not be saved; retry when connected.")

func _erase_removed_account(origin: String, player_id: String) -> void:
	product_telemetry.erase_account(origin,player_id)
	if achievements != null and not achievements.erase_account(origin,player_id):
		_notice("Account removed. Achievement cache could not be erased; check storage.")
	if cosmetic_economy != null and not cosmetic_economy.erase_account(origin,player_id):
		_notice("Account removed. Coin recovery files could not be erased; check writable storage.")
	if not online.client.session_path.is_empty():
		var safety_path: String = online.client.session_path.get_base_dir().path_join("community/"+(origin+"/"+player_id).sha256_text()+".json")
		for path: String in [safety_path,safety_path+".tmp"]:
			if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	var paths: Array[String] = [
		(root_cloud_path(origin)).path_join("players").path_join(player_id.sha256_text()),
		online.client.resume_recovery._directory(player_id,origin),
		library.directory.path_join(".workflow").path_join((origin+"/"+player_id).sha256_text())]
	# Let pending replay/file preparations settle before a separate menu IO task
	# removes their old scope. No scene tree or canonical step enters that task.
	while not online.client._encoding_threads.is_empty(): await get_tree().process_frame
	var cleaned: Variant = await online.client._background(preload("res://backend/privacy_local.gd").erase_roots.bind(paths))
	if cleaned != true and is_inside_tree(): _notice("Account removed. Some local recovery files could not be erased; check writable storage.")

func root_cloud_path(origin: String) -> String:
	return (cloud.root_override if not cloud.root_override.is_empty() else "user://cloud").path_join(origin.sha256_text())

func _customize_controls() -> void:
	_feature_resource("res://core/features/settings.gd").run_customize_controls(self)

func _swipe_menu_page(direction: int) -> void:
	var pages: Array[String] = ["tracks", "biome", "garage", "store"]
	var current: String = "biome" if screen == "drafts" else "tracks" if screen in ["rivalry","challenges","daily"] else screen
	var index: int = pages.find(current)
	if index < 0: return
	var destination: int = index + direction
	if destination < 0 or destination >= pages.size(): return
	if menu_neighbors.has(direction):
		_navigate_menu_page(menu_neighbors[direction].screen)
		return
	# Revisit the current creation choices without replacing an in-progress draft.
	if pages[destination] == "biome" and document.is_empty(): _new_document()
	elif pages[destination] == "tracks": _open_race_area()
	elif pages[destination] == "garage": _open_garage_tab()
	else: _navigate_menu_page(pages[destination])

func _new_document() -> void:
	_feature_resource("res://core/features/creator.gd").run_new_document(self)

func _start_new_document() -> void:
	_feature_resource("res://core/features/creator.gd").run_start_new_document(self)

func _editor() -> void:
	_feature_resource("res://core/features/editor.gd").run_editor()

func _editor_fit_area() -> Rect2:
	# A queued fit may outlive the departing page by one deferred callback.
	if not is_instance_valid(canvas): return Rect2()
	return _feature_resource("res://core/features/editor.gd").run_editor_fit_area()

func _apply_editor_safe_area(overlay: Control) -> void:
	_feature_resource("res://core/features/editor.gd").run_apply_editor_safe_area(overlay)

func _editor_hint(message: String) -> void:
	_feature_resource("res://core/features/editor.gd").run_editor_hint(message)

func _update_editor_save_state() -> void:
	_feature_resource("res://core/features/editor.gd").run_update_editor_save_state()

func _stash_pending_tool() -> void:
	_feature_resource("res://core/features/editor.gd").run_stash_pending_tool()

func _has_pending_editor_work() -> bool:
	return _feature_resource("res://core/features/editor.gd").run_has_pending_editor_work()

func _discard_editor_previews() -> void:
	_feature_resource("res://core/features/editor.gd").run_discard_editor_previews()

func _editor_category(value: String) -> void:
	_feature_resource("res://core/features/editor.gd").run_editor_category(value)

func _build_editor_tools() -> void:
	_feature_resource("res://core/features/editor.gd").run_build_editor_tools()

func _change_piece(key: String, delta: float) -> void:
	_feature_resource("res://core/features/editor.gd").run_change_piece(key, delta)

func _practice_start(track: NativeTrack) -> Vector2:
	return _feature_resource("res://core/features/editor.gd").run_practice_start(track)

func _update_editor_issues() -> void:
	_feature_resource("res://core/features/editor.gd").run_update_editor_issues()

func _focus_issue() -> void:
	_feature_resource("res://core/features/editor.gd").run_focus_issue()

func _commit_selection() -> void:
	_feature_resource("res://core/features/editor.gd").run_commit_selection()

func _delete_selection() -> void:
	_feature_resource("res://core/features/editor.gd").run_delete_selection()

func _rotate_object() -> void:
	_feature_resource("res://core/features/editor.gd").run_rotate_object()

func _edit_object_control(property: String, value: Variant) -> void:
	_feature_resource("res://core/features/editor.gd").run_edit_object_control(property, value)

func _set_object_rotation(value: float) -> void:
	_feature_resource("res://core/features/editor.gd").run_set_object_rotation(value)

func _object_rotation_dialog() -> void:
	_feature_resource("res://core/features/editor.gd").run_object_rotation_dialog()

func _scale_object(delta: float) -> void:
	_feature_resource("res://core/features/editor.gd").run_scale_object(delta)

func _resize_speed_bump(delta: float) -> void:
	_feature_resource("res://core/features/editor.gd").run_resize_speed_bump(delta)

func _duplicate_object() -> void:
	_feature_resource("res://core/features/editor.gd").run_duplicate_object()

func _remember() -> void:
	_feature_resource("res://core/features/editor.gd").run_remember()

func _set_document_value(key: String, value: Variant) -> void:
	_feature_resource("res://core/features/editor.gd").run_set_document_value(key, value)

func _undo() -> void:
	_feature_resource("res://core/features/editor.gd").run_undo()

func _redo() -> void:
	_feature_resource("res://core/features/editor.gd").run_redo()

func _apply_editor_writes() -> void:
	if not _feature_resources.has("res://core/features/editor.gd") and editor_writes.completed.is_empty(): return
	_feature_resource("res://core/features/editor.gd").run_apply_editor_writes()

func _apply_editor_commits() -> void:
	if not _feature_resources.has("res://core/features/editor.gd"): return
	_feature_resource("res://core/features/editor.gd").run_apply_editor_commits()

func _flush_editor_writes() -> void:
	if not _feature_resources.has("res://core/features/editor.gd") and editor_writes.pending.is_empty() and editor_writes.thread == null and editor_writes.completed.is_empty(): return
	_feature_resource("res://core/features/editor.gd").run_flush_editor_writes()

func _save_draft(background_preview: bool = false) -> Error:
	return _feature_resource("res://core/features/editor.gd").run_save_draft(background_preview)

func _test_document() -> void:
	await _feature_resource("res://core/features/editor.gd").run_test_document()

func _share_dialog() -> void:
	_feature_resource("res://core/features/editor.gd").run_share_dialog()

func _export_file() -> void:
	_feature_resource("res://core/features/editor.gd").run_export_file()

func _import_dialog() -> void:
	_feature_resource("res://core/features/editor.gd").run_import_dialog()

func _accept_import(imported: Dictionary) -> void:
	_feature_resource("res://core/features/editor.gd").run_accept_import(imported)

func _notice(message: String) -> void:
	var dialog := preload("res://ui/fault_dialog.gd").new()
	dialog.dialog_text = message
	_own_dialog(dialog)
	dialog.popup_message()

func _popup_node_added(node: Node) -> void:
	if node is Window and is_ancestor_of(node):
		preload("res://ui/popup_style.gd").watch(node)

func _own_dialog(dialog: AcceptDialog) -> void:
	# Practice suspends the retained editor. Its owned windows must still take
	# input without enabling the editor underneath the active race.
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	root_ui.add_child(dialog)
	preload("res://ui/popup_style.gd").watch(dialog)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	if dialog is FileDialog:
		dialog.file_selected.connect(func(_path: String) -> void: dialog.queue_free())

var test_return_to_drafts: bool:
	get: return editor_state.test_return_to_drafts
	set(value): editor_state.test_return_to_drafts = value
var test_document_snapshot: Dictionary:
	get: return editor_state.test_document
	set(value): editor_state.test_document = value
var _practice_editor_context: Dictionary:
	get: return race_state.practice_editor
	set(value): race_state.practice_editor = value
var _race_menu_processing: Dictionary = {}

func _race_menu_visible(value: bool) -> void:
	_wake_optional_work.call_deferred()
	if not is_instance_valid(root_ui): return
	var identity: int = root_ui.get_instance_id()
	if not value:
		if _race_menu_processing.get("root",0) != identity:
			_race_menu_processing = {"root":identity,"mode":root_ui.process_mode}
		root_ui.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		if _race_menu_processing.get("root",0) == identity: root_ui.process_mode = _race_menu_processing.mode
		_race_menu_processing.clear()
	root_ui.visible = value
var _draft_test_save_context: Dictionary:
	get: return editor_state.test_save_context
	set(value): editor_state.test_save_context = value
var _draft_test_save_dialog: AcceptDialog:
	get: return editor_state.test_save_dialog
	set(value): editor_state.test_save_dialog = value

func _open_race_loading(track: NativeTrack = null, practice: bool = false, elimination: bool = false) -> RaceLoading:
	return _loading_controller().run_open_race_loading(track, practice, elimination)

func _present_race_loading(batch_submitted: bool = false) -> bool:
	return await _loading_controller().run_present_race_loading(batch_submitted)

func _race_loading_matches(expected_id: int) -> bool:
	return _loading_controller().run_race_loading_matches(expected_id)

func _race_preparation_changed(expected_id: int, scope: String, navigation: int, starting_screen: String, vehicle: String, selection: NativeTrack) -> bool:
	return _loading_controller().run_race_preparation_changed(expected_id, scope, navigation, starting_screen, vehicle, selection)

func _race_loading_timed_out(expected_id: int) -> void:
	_loading_controller().run_race_loading_timed_out(expected_id)

func _close_race_loading(expected_id: int = 0) -> void:
	if not is_instance_valid(race_loading): return
	_loading_controller().run_close_race_loading(expected_id)

func _prepare_metadata_race(track: NativeTrack, from_editor: bool, offline_only: bool, issued: Dictionary, daily_request: Dictionary = {}, prepared_loading: RaceLoading = null) -> void:
	await _feature_resource("res://core/features/race.gd").run_prepare_metadata_race(track, from_editor, offline_only, issued, daily_request, prepared_loading)

func _start_race_road_job(track: NativeTrack) -> RefCounted:
	return _feature_resource("res://core/features/race.gd").run_start_race_road_job(track)

func _start_race(track: NativeTrack, from_editor: bool, offline_only: bool = false, rivalry_issued: Dictionary = {}, prepared_loading: RaceLoading = null, daily_request: Dictionary = {}) -> void:
	if not _feature_resources.has("res://core/features/race.gd") or not _feature_resources.has("res://core/game.tscn"):
		if not _loading_controller().can_start(track,from_editor,prepared_loading): return
		var shell_loading: bool = not is_instance_valid(prepared_loading)
		prepared_loading = prepared_loading if is_instance_valid(prepared_loading) else _open_race_loading(track,from_editor,not daily_request.is_empty())
		var loading_id: int = prepared_loading.get_instance_id()
		var scope: String = lifecycle.scope()
		var navigation: int = _navigation_generation
		var starting_screen: String = screen
		var vehicle: String = VehicleCatalog.selected
		var selection: NativeTrack = selected_track
		var current: Callable = func() -> bool: return is_inside_tree() and not is_queued_for_deletion() and not _race_preparation_changed(loading_id,scope,navigation,starting_screen,vehicle,selection)
		cloud_starting = true
		await _present_race_loading()
		if not from_editor and current.call() and not track.metadata.get("metadata_only",false):
			load("res://race/bundled_race_world.gd").prefetch(track,prepared_loading)
		var can_prepare_cpu: bool = offline_only or (track.metadata.has("cloud_version") and online != null and online.client != null and online.client.signed_in())
		if can_prepare_cpu and not from_editor and daily_request.is_empty() and rivalry_issued.is_empty() and not track.metadata.get("metadata_only",false) and current.call():
			var bundle = load("res://race/bundled_race_world.gd")
			if (selected_preparation == null or not selected_preparation.is_preparing()) and (not track.metadata.get("creator_document",{}).get("pieces",[]).is_empty() or bundle.available(track,bundle.renderer_for_track(track))):
				var early: RefCounted = load("res://race/cold_race_preparation.gd").new()
				if early.begin(track,prepared_loading,current):
					prepared_loading.cold_preparation = early
		for path: String in ["res://core/features/race.gd","res://core/game.tscn"]:
			if not current.call(): return
			if await _await_feature_resource(path,current) == null:
				if current.call():
					_close_race_loading(loading_id)
					_notice("Track could not be prepared. Try again.")
				return
		if not current.call(): return
		# A new cold entry has two bounded stages. Resource loading previously ran
		# before the cover/deadline; keep the full existing race-preparation budget
		# after it completes. A caller's existing ticket/download cover retains its
		# original deadline, so resource work cannot renew that admission window.
		if shell_loading: prepared_loading.get_node("RaceLoadingDeadline").start(RACE_LOAD_DEADLINE_SECONDS)
		cloud_starting = false
	await _feature_resource("res://core/features/race.gd").run_start_race(track, from_editor, offline_only, rivalry_issued, prepared_loading, daily_request)

func _race_installation_current(loading_id: int, scope: String, navigation: int, starting_screen: String, vehicle: String, selection: NativeTrack) -> bool:
	return _feature_resource("res://core/features/race.gd").run_race_installation_current(loading_id, scope, navigation, starting_screen, vehicle, selection)

func _discard_preparing_game(prepared_game: Node) -> void:
	_feature_resource("res://core/features/race.gd").run_discard_preparing_game(prepared_game)

func _prepare_night_lighting(loading_id: int, prepared_game: Node) -> Dictionary:
	return await _feature_resource("res://core/features/race.gd").run_prepare_night_lighting(loading_id, prepared_game)

func _edit_here(position: Vector2) -> void:
	_feature_resource("res://core/features/race.gd").run_edit_here(position)

func _leave_race() -> void:
	_feature_resource("res://core/features/race.gd").run_leave_race()

func _resume_practice_editor() -> bool:
	return _feature_resource("res://core/features/race.gd").run_resume_practice_editor()

func _results() -> void:
	_feature_resource("res://core/features/race_results.gd").run_results(self)

func _ad_play_active() -> bool:
	if not startup_complete or not _publishing_slots_foreground or cloud_starting or screen in ["create","drafts"] or returning_to_editor: return false
	return not is_instance_valid(game) or (not bool(game.get("paused")) and not bool(game.get("attempt_practice")))

func _try_race_ad(finished_game: int, panel: Control) -> void:
	await _feature_resource("res://core/features/race_results.gd").run_try_race_ad(self ,finished_game, panel)

func _remote_config_changed() -> void:
	if game_configuration != null and game_configuration.negotiated and race_ad_breaks != null:
		race_ad_breaks.set_policy(game_configuration.settings)

func _remote_menu_notice() -> void:
	if game_configuration == null or not is_instance_valid(content): return
	var previous: Node = content.get_node_or_null("RemoteGameNotice")
	if previous != null:
		content.remove_child(previous)
		previous.queue_free()
	var message: String = str(game_configuration.settings.get("notice.message",""))
	var expiry: int = int(game_configuration.settings.get("notice.expires_at",0))
	if expiry > 0 and (online.client.server_now() <= 0 or online.client.server_now() >= expiry): message = ""
	if not message.is_empty() and screen not in ["create","restoring"]:
		var notice: Label = MenuStyle.label(message,16)
		notice.name = "RemoteGameNotice"
		notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(notice)
		content.move_child(notice,0)
	if screen not in ["create","restoring"]: game_configuration.menu_applied(screen)

func _ad_blocking_changed(value: bool) -> void:
	if is_instance_valid(_ad_input_blocker):
		_ad_input_blocker.queue_free()
		_ad_input_blocker = null
	if not value and _ad_previous_focus != null:
		var previous: Control = _ad_previous_focus.get_ref() as Control
		if is_instance_valid(previous) and previous.is_visible_in_tree(): previous.grab_focus()
		_ad_previous_focus = null
	if value and is_instance_valid(menu_layer):
		var previous: Control = get_viewport().gui_get_focus_owner()
		_ad_previous_focus = weakref(previous) if previous != null else null
		_ad_input_blocker = Control.new()
		_ad_input_blocker.name = "AdInputBlocker"
		_ad_input_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
		_ad_input_blocker.focus_mode = Control.FOCUS_ALL
		menu_layer.add_child(_ad_input_blocker)
		MenuStyle.fill(_ad_input_blocker)
		_ad_input_blocker.grab_focus()

func _save_result_upload(completed_game: Node, ticket_data: Dictionary, frames: Variant, publish_version: String, rewinds: Array) -> void:
	_feature_resource("res://core/features/race.gd").run_save_result_upload(completed_game, ticket_data, frames, publish_version, rewinds)

func _results_continue(results: Control, parent: Control) -> void:
	_feature_resource("res://core/features/race_results.gd").run_results_continue(self ,results, parent)

func _next_result_race(recommendation: Dictionary) -> void:
	_feature_resource("res://core/features/race_results.gd").run_next_result_race(self ,recommendation)

func _result_capacity_available() -> bool:
	return _feature_resource("res://core/features/race.gd").run_result_capacity_available()

func _retry_race(offline_only: bool = false) -> void:
	await _feature_resource("res://core/features/race.gd").run_retry_race(offline_only)

func _prepare_race_rating(track: NativeTrack) -> void:
	_feature_resource("res://core/features/race.gd").run_prepare_race_rating(track)

static func track_title(track: NativeTrack) -> String:
	return str(track.metadata.get("title", track.metadata.get("name", track.identity.replace("_"," ").to_upper())))

func _capture() -> void:
	await get_tree().process_frame
	for child: Node in content.get_children():
		if child is Control and child.get_script() != null and child.get_script().resource_path == "res://ui/track_browser.gd":
			while child.loading: await get_tree().process_frame
	if screen == "tracks":
		var browser: Control = root_ui.find_child("TrackBrowser",true,false)
		while browser != null and browser.loading: await get_tree().process_frame
		for preview: Node in root_ui.find_children("*","TrackShowroom",true,false):
			while not preview.ready_for_display: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var error: Error = get_viewport().get_texture().get_image().save_png(capture_path)
	if error == OK: print("CAPTURE_SAVED: " + capture_path)
	get_tree().quit(0 if error == OK else 1)


func _editor_help() -> void:
	_feature_resource("res://core/features/editor.gd").run_editor_help()

func _input(event: InputEvent) -> void:
	# Tab is a GUI navigation key and never reaches unhandled_key_input.
	if event is InputEventKey and event.pressed and (event.physical_keycode == KEY_TAB or event.keycode == KEY_TAB):
		if is_instance_valid(editor_map_panel) and editor_map_panel.visible: return
		_unhandled_key_input(event)

func _unhandled_key_input(event: InputEvent) -> void:
	if screen != "create" or is_instance_valid(game) or is_instance_valid(_feature_loading): return
	_feature_resource("res://core/features/editor.gd").run_unhandled_key_input(event)

func _save_track_explicit() -> void:
	_feature_resource("res://core/features/editor.gd").run_save_track_explicit()

func _save_track_now() -> bool:
	return _feature_resource("res://core/features/editor.gd").run_save_track_now()

func _editor_has_unsaved_changes() -> bool:
	return _feature_resource("res://core/features/editor.gd").run_editor_has_unsaved_changes()

func _request_editor_exit() -> void:
	_feature_resource("res://core/features/editor.gd").run_request_editor_exit()

func _confirm_editor_departure(after: Callable, allow_discard: bool = true) -> void:
	_feature_resource("res://core/features/editor.gd").run_confirm_editor_departure(after, allow_discard)

var draft_return_screen: String:
	get: return navigation.draft_return
	set(value): navigation.draft_return = value

func _open_drafts() -> void:
	if screen != "create" and not is_instance_valid(canvas):
		draft_return_screen = "biome"
		_navigate_menu_page("drafts")
		return
	if not _feature_resources.has("res://core/features/editor.gd") and not await _prepare_feature_entry("res://core/features/editor.gd"): return
	_feature_resource("res://core/features/editor.gd").run_open_drafts()

func _drafts() -> void:
	_feature_resource("res://core/features/creator.gd").run_drafts(self)

func _fork_track_draft(source: Dictionary) -> void:
	if not _feature_resources.has("res://core/features/editor.gd") and not await _prepare_feature_entry("res://core/features/editor.gd"): return
	_feature_resource("res://core/features/editor.gd").run_fork_track_draft(source)

func _test_saved_draft(id: String) -> void:
	if not _feature_resources.has("res://core/features/editor.gd") and not await _prepare_feature_entry("res://core/features/editor.gd"): return
	await _feature_resource("res://core/features/editor.gd").run_test_saved_draft(id)

func _complete_draft_test() -> void:
	_feature_resource("res://core/features/editor.gd").run_complete_draft_test()

func _draft_test_save_is_current(context: Dictionary) -> bool:
	return _feature_resource("res://core/features/editor.gd").run_draft_test_save_is_current(context)

func _retry_draft_test_save(context: Dictionary) -> void:
	_feature_resource("res://core/features/editor.gd").run_retry_draft_test_save(context)

func _show_draft_test_save_recovery() -> void:
	_feature_resource("res://core/features/editor.gd").run_show_draft_test_save_recovery()

func _return_from_draft_test_save(context: Dictionary) -> void:
	_feature_resource("res://core/features/editor.gd").run_return_from_draft_test_save(context)

func _clear_draft_test_save_recovery() -> void:
	_feature_resource("res://core/features/editor.gd").run_clear_draft_test_save_recovery()

func _publish_saved_draft(id: String) -> void:
	if not _feature_resources.has("res://core/features/editor.gd") and not await _prepare_feature_entry("res://core/features/editor.gd"): return
	_feature_resource("res://core/features/editor.gd").run_publish_saved_draft(id)

func _open_published_track(receipt: Dictionary) -> void:
	if not _feature_resources.has("res://core/features/editor.gd") and not await _prepare_feature_entry("res://core/features/editor.gd"): return
	_feature_resource("res://core/features/editor.gd").run_open_published_track(receipt)

func _lifecycle_changed() -> void:
	if is_instance_valid(publication_notification): publication_notification.set_entries(lifecycle.publication_notifications())
	_remember_publication_news()
	if records != null and cloud != null: cloud.migrate_record_identities(records)
	if is_instance_valid(publish_button) and not document.is_empty():
		publish_button.disabled = not lifecycle.ready_to_publish(document)
		publish_button.tooltip_text = lifecycle.caption(document)
		if is_instance_valid(editor_status): editor_status.text = lifecycle.caption(document)

func _remember_publication_news() -> void:
	if online != null and is_instance_valid(online.client.news) and lifecycle != null:
		online.client.news.remember_publications(lifecycle.publication_receipts())

func _acknowledge_publication_dialog(source: Dictionary, owner_scope: String) -> void:
	if lifecycle.scope() != owner_scope: return
	var job: Dictionary = lifecycle.status_for(source)
	if job.get("state") in ["finishing","published"]:
		lifecycle.acknowledge_publication(str(job.get("receipt",{}).get("version_id","")),owner_scope)

func _dismiss_publication_notification(item: Dictionary) -> void:
	if not lifecycle.acknowledge_publication(str(item.version_id),str(item.scope)) and lifecycle.scope() == item.scope:
		_notice(lifecycle.last_error)

func _view_publication_notification(item: Dictionary) -> void:
	_feature_resource("res://core/features/editor.gd").run_view_publication_notification(item)

func _confirm_delete_draft(id: String, title: String) -> void:
	if not _feature_resources.has("res://core/features/editor.gd") and not await _prepare_feature_entry("res://core/features/editor.gd"): return
	_feature_resource("res://core/features/editor.gd").run_confirm_delete_draft(id, title)

func _load_saved_document(id: String) -> void:
	if not _feature_resources.has("res://core/features/editor.gd") and not await _prepare_feature_entry("res://core/features/editor.gd",false,id): return
	_feature_resource("res://core/features/editor.gd").run_load_saved_document(id)

func _compile_editor_preview(source: Dictionary, cancelled: Callable = Callable()) -> NativeTrack:
	if _editor_module == null: _feature_resource("res://core/features/editor.gd")
	return _editor_module.run_compile_editor_preview(source,cancelled)

func _compile_editor_preview_uncached(source: Dictionary, cancelled: Callable = Callable()) -> NativeTrack:
	if _editor_module == null: _feature_resource("res://core/features/editor.gd")
	return _editor_module.run_compile_editor_preview_uncached(source,cancelled)

func _compile_editor_with_masks(source: Dictionary, cancelled: Callable = Callable()) -> NativeTrack:
	if _editor_module == null: _feature_resource("res://core/features/editor.gd")
	return _editor_module.run_compile_editor_with_masks(source,cancelled)

func _choose_object(kind: String) -> void:
	_feature_resource("res://core/features/editor.gd").run_choose_object(kind)

func _open_object_population() -> void:
	_feature_resource("res://core/features/editor.gd").run_open_object_population()

func _close_object_population(applied: bool) -> void:
	_feature_resource("res://core/features/editor.gd").run_close_object_population(applied)

func _object_placement(value: String) -> void:
	_feature_resource("res://core/features/editor.gd").run_object_placement(value)

const CREATION_BIOME_DESCRIPTIONS: Dictionary = {
	"pine":"Sunlit grass and asphalt make a versatile setting for your track. Add trees, buildings and other objects to make it your own.",
	"desert":"Build across sunlit sand with compacted sand roads and drifting grains. Add rocks or ancient stone structures to shape the scene.",
	"night_city":"Dark asphalt and concrete set the scene after dusk. Light your track with street lamps and add industrial objects to make it your own.",
	"winter":"Snowy ground and icy roads make for slippery racing. Add snow-covered trees and winter objects to build your frozen circuit.",
	"storm":"Rain falls over wet roads under a dark sky. Reduced road grip makes every corner more demanding."
}

func _choose_biome(parent: VBoxContainer = null, preview: bool = false) -> void:
	_feature_resource("res://core/features/creator.gd").run_choose_biome(self ,parent, preview)

func _size_creation_biome_description(description: Label) -> void:
	_feature_resource("res://core/features/creator.gd").run_size_creation_biome_description(self ,description)

func _preview_creation_biome(biome: String) -> void:
	_feature_resource("res://core/features/creator.gd").run_preview_creation_biome(self ,biome)

func _update_creation_biome(parent: VBoxContainer, biome: String) -> void:
	_feature_resource("res://core/features/creator.gd").run_update_creation_biome(self ,parent, biome)

func _select_creation_biome(biome: String) -> void:
	_feature_resource("res://core/features/creator.gd").run_select_creation_biome(self ,biome)

func _notify_creation_slots(id: String) -> void:
	await _feature_resource("res://core/features/creator.gd").run_notify_creation_slots(self ,id)

func _rename_track() -> void:
	_feature_resource("res://core/features/editor.gd").run_rename_track()

func _telemetry_observe(name: String, properties: Dictionary = {}, once_key: String = "") -> void:
	if name in ["race_attempt","race_started","race_finished","race_abandoned","race_retried"] and (returning_to_editor or (is_instance_valid(game) and bool(game.get("attempt_practice")))): return
	if product_telemetry != null: product_telemetry.observe(name,properties,once_key)

func _connect_store_telemetry(store: Node) -> void:
	store.purchase_requested.connect(func(product_id: String) -> void:
		if screen == "store" and store.is_visible_in_tree():
			_telemetry_observe("purchase_requested",{"product_id":product_id}))

func _telemetry_track_properties(track: NativeTrack, reason: String = "") -> Dictionary:
	if track == null or str(track.metadata.get("cloud_version","")).length() != 36:
		return {"reason":reason} if not reason.is_empty() else {}
	var value: Dictionary = {"car_id":str(game.get("vehicle_id")) if is_instance_valid(game) else VehicleCatalog.selected,"mode":"creator" if returning_to_editor else "challenge" if challenge_racing or challenge_practice else "rivalry" if rivalry_racing else "free"}
	if track != null:
		var version: String = str(track.metadata.get("cloud_version",""))
		if version.length() == 36: value.track_version_id = version
		value.biome = str(track.metadata.get("theme","pine"))
	var ticket: String = str(cloud_ticket.get("ticket_id",""))
	if ticket.length() == 36: value.ticket_id = ticket
	if not reason.is_empty(): value.reason = reason
	return value

func _telemetry_begin_attempt(track: NativeTrack) -> void:
	if game_configuration != null: game_configuration.set_transport_allowed(false)
	_telemetry_race_started = false
	_telemetry_race_finished = false
	if product_telemetry != null: product_telemetry.set_transport_allowed(false)
	if client_quality != null:
		client_quality.start_race(track,cloud_ticket,not returning_to_editor and is_instance_valid(game) and not bool(game.get("attempt_practice")))
	_telemetry_observe("race_attempt",_telemetry_track_properties(track))

func _telemetry_observe_activity() -> void:
	if product_telemetry == null: return
	var racing: bool = is_instance_valid(game) and not _telemetry_race_finished
	if game_configuration != null: game_configuration.set_transport_allowed(not racing and not cloud_starting and not is_instance_valid(race_loading))
	product_telemetry.set_transport_allowed(not racing and not cloud_starting and not is_instance_valid(race_loading))
	if racing:
		# A coarse observer reads presentation state once/second. No simulation hook.
		var simulation: RefCounted = game.get("sim")
		if not _telemetry_race_started and simulation != null and simulation.state.tick > 0:
			_telemetry_race_started = true
			_telemetry_observe("race_started",_telemetry_track_properties(game.get("native_track")))
		return
	if not is_instance_valid(root_ui) or not root_ui.visible or not is_instance_valid(content): return
	# Settled current content only; prepared neighbours and outgoing pages do not
	# establish an offer even when their render commands are warmed offscreen.
	if is_instance_valid(menu_body) and absf(menu_body.position.x) > 1.0: return
	if screen == "garage":
		var garage: Control = content.find_child("GaragePage",true,false) as Control
		if garage != null:
			for exposure: Dictionary in garage.telemetry_exposures():
				_telemetry_observe("car_exposed",exposure,str(_navigation_generation)+"/garage/"+str(exposure.car_id))
		return
	if screen == "store":
		var store: Node = content.find_child("StorePage",true,false)
		if store != null:
			if game_configuration != null and not store.telemetry_exposures().is_empty(): game_configuration.menu_applied("store",true)
			for product: String in store.telemetry_exposures():
				_telemetry_observe("offer_exposed",{"product_id":product},str(_navigation_generation)+"/"+product)
		return
	if screen != "tracks": return
	var browser: Control = content.find_child("TrackBrowser",true,false) as Control
	if browser == null: return
	for exposure: Dictionary in browser.telemetry_exposures():
		var properties: Dictionary = {"track_version_id":str(exposure.entry.get("version_id","")),"car_id":VehicleCatalog.selected,"biome":str(exposure.entry.get("theme","")),"mode":"free","position":int(exposure.position)}
		_telemetry_observe("track_exposed",properties,str(_navigation_generation)+"/"+str(properties.track_version_id)+"/"+str(properties.car_id))

func _select_header_vehicle(index: int) -> void:
	if index < 0 or index >= VehicleCatalog.IDS.size() or VehicleCatalog.IDS[index] == VehicleCatalog.selected: return
	var return_to_rivalry: bool = screen == "rivalry" and rivalry_section == "detail"
	if return_to_rivalry: rivalry_section = "overview"
	_select_vehicle(index)
	if return_to_rivalry: _rivalry()
	if is_instance_valid(_retained_garage) and _retained_garage.records == records and _retained_garage.is_visible_in_tree():
		_retained_garage.refresh_selection()
	if not is_instance_valid(content): return
	var daily_page: Node = content.find_child("TrackOfDayPage",true,false)
	if daily_page != null: daily_page.activate()
	var browser: Control = content.find_child("TrackBrowser",true,false) as Control
	if browser != null:
		browser._show_detail()
		browser._warm_visible_comparisons(maxi(0,int(browser.gallery.scroll_horizontal/browser.tile_stride)-1))

func _select_vehicle(index: int) -> void:
	var chosen: String = VehicleCatalog.IDS[clampi(index,0,VehicleCatalog.IDS.size()-1)]
	_telemetry_observe("car_selected",{"car_id":chosen})
	records.settings.selected_car = chosen
	var saved: Error = records.save_records()
	VehicleCatalog.selected = chosen
	if is_instance_valid(header_car_cache): header_car_cache.restore_selected()
	_refresh_account_car()
	_prefetch_rivalry()
	_prime_free_race_comparisons()
	if saved != OK: _notice("Car selected for this session. Could not save preference: " + error_string(saved))


# Feature scripts are loaded on first use, never during shell parsing.
var _feature_resources: Dictionary = {}
var feature_load_ms: Dictionary = {}
var _editor_module: Node
func _feature_resource(path: String) -> Object:
	if not _feature_resources.has(path):
		var began: int = Time.get_ticks_usec()
		var script: Resource
		if path == "res://core/features/editor.gd" and editor_state.entry_script != null and editor_state.entry_script.done:
			script = editor_state.entry_script.result
			editor_state.entry_script.queue_free()
			editor_state.entry_script = null
		_install_feature_resource(path,script if script != null else load(path))
		feature_load_ms[path] = (Time.get_ticks_usec()-began)/1000.0
	return _feature_resources.get(path)

func _install_feature_resource(path: String, resource: Resource) -> Object:
	if resource == null: return null
	if _feature_resources.has(path): return _feature_resources[path]
	if path.begins_with("res://core/features/"):
		var controller: Node = resource.new()
		controller.name = "AppFeature_"+path.get_file().get_basename()
		if path == "res://core/features/selected_track.gd":
			controller.app = self
			selected_preparation = controller
		if path == "res://core/features/editor.gd":
			controller.editor_state = editor_state
			controller.navigation = navigation
			controller.race_state = race_state
			controller.mount = root_ui
			controller.content = content
			controller.records = records
			controller.client = online.client if online != null else null
			controller.cloud = cloud
			controller.start_practice = _start_race
			controller.leave_race = _leave_race
			controller.own_dialog = _own_dialog
			controller.telemetry = _telemetry_observe
			controller.creation_slots = _notify_creation_slots
			controller.new_document = _new_document
			controller.menu_navigation_requested.connect(_navigate_menu_page)
			controller.storage = library
			controller.publication = lifecycle
			controller.notice_requested.connect(_notice)
			controller.navigation_requested.connect(_show_screen)

		if path == "res://core/features/race.gd":
			controller.editor_state = editor_state
			controller.race_state = race_state
			controller.navigation = navigation
			controller.modes = modes
			controller.mount = root_ui
			controller.client = online.client if online != null else null
			controller.game_scene = func() -> PackedScene: return GAME_SCENE
			controller.can_start = func(track: NativeTrack, from_editor: bool, loading: RaceLoading) -> bool: return _loading_controller().can_start(track,from_editor,loading)
			controller.begin_daily = func(track: NativeTrack, vehicle: String, request: Dictionary, loading: Node) -> RefCounted: return load("res://race/daily_start_preparation.gd").begin(self,track,vehicle,request,loading)
			controller.profile_owner = func() -> RefCounted: return profiles.current if profiles != null else null
			controller.cloud = cloud
			controller.lifecycle = lifecycle
			controller.library = library
			controller.records = records
			controller.rivalry = rivalry
			controller.challenges = challenges
			controller.tutorial = tutorial
			controller.product_telemetry = product_telemetry
			controller.client_quality = client_quality
			controller.race_ad_breaks = race_ad_breaks
			controller.track_catalog = track_catalog
			controller.actions.await_selected_preparation = _await_selected_preparation
			controller.actions.challenges = _challenges
			controller.actions.clear_draft_test_save_recovery = _clear_draft_test_save_recovery
			controller.actions.close_race_loading = _close_race_loading
			controller.actions.complete_draft_test = _complete_draft_test
			controller.actions.daily_cache_scope = _daily_cache_scope
			controller.actions.draft_test_save_is_current = _draft_test_save_is_current
			controller.actions.ensure_track_catalog = _ensure_track_catalog
			controller.actions.leave_garage_free_drive = _leave_garage_free_drive
			controller.actions.lifecycle_changed = _lifecycle_changed
			controller.actions.notice = _notice
			controller.actions.open_race_loading = _open_race_loading
			controller.actions.own_dialog = _own_dialog
			controller.actions.present_race_loading = _present_race_loading
			controller.actions.race_loading_matches = _race_loading_matches
			controller.actions.race_menu_visible = _race_menu_visible
			controller.actions.race_preparation_changed = _race_preparation_changed
			controller.actions.receive_challenge = _receive_challenge
			controller.actions.receive_track_link = _receive_track_link
			controller.actions.results = _results
			controller.actions.rivalry = _rivalry
			controller.actions.rivalry_ghost = _rivalry_ghost
			controller.actions.show_draft_test_save_recovery = _show_draft_test_save_recovery
			controller.actions.show_screen = _show_screen
			controller.actions.stop_menu_page_motion = _stop_menu_page_motion
			controller.actions.telemetry_begin_attempt = _telemetry_begin_attempt
			controller.actions.telemetry_observe = _telemetry_observe
			controller.actions.telemetry_track_properties = _telemetry_track_properties
			controller.actions.update_editor_issues = _update_editor_issues

		if path == "res://core/features/garage.gd":
			controller.garage_state = garage_state
			controller.navigation = navigation
			controller.race_state = race_state
			controller.modes = modes
			controller.client = online.client if online != null else null
			controller.track_title = track_title
			controller.preview_allowed = func() -> bool: return _publishing_slots_foreground and _background_work_allowed() and not header_car_cache.capture_active() and menu_page_motion == null
			controller.opening_allowed = func() -> bool: return screen == "garage" and menu_page_motion == null and _publishing_slots_foreground and _background_work_allowed() and not editor_memory.pressure_requested
			controller.records = records
			controller.cloud = cloud
			controller.lifecycle = lifecycle
			controller.header_car_cache = header_car_cache
			controller.achievements = achievements
			controller.cosmetic_economy = cosmetic_economy
			controller.product_telemetry = product_telemetry
			controller.content = content
			controller.track_catalog = track_catalog
			controller.actions.close_race_loading = _close_race_loading
			controller.actions.discard_preparing_game = _discard_preparing_game
			controller.actions.ensure_track_catalog = _ensure_track_catalog
			controller.actions.leave_race = _leave_race
			controller.actions.notice = _notice
			controller.actions.open_account = _open_account
			controller.actions.open_library = _open_library
			controller.actions.open_race_loading = _open_race_loading
			controller.actions.present_race_loading = _present_race_loading
			controller.actions.race_installation_current = _race_installation_current
			controller.actions.race_menu_visible = _race_menu_visible
			controller.actions.race_preparation_changed = _race_preparation_changed
			controller.actions.receive_challenge = _receive_challenge
			controller.actions.receive_track_link = _receive_track_link
			controller.actions.select_vehicle = _select_vehicle
			controller.actions.share_track_link = _share_track_link
			controller.actions.start_race = _start_race
			controller.actions.stop_menu_page_motion = _stop_menu_page_motion
		_feature_resources[path] = controller
		add_child(controller)
	else: _feature_resources[path] = resource
	if path == "res://core/features/editor.gd": _editor_module = _feature_resources[path]
	if path in ["res://core/features/editor.gd","res://core/features/race.gd","res://core/features/garage.gd"] and editor_memory.has_method("activate"):
		editor_memory.activate()
	return _feature_resources[path]

var _feature_loading: CanvasLayer
var _opening_editor := false
var _feature_entry_generation: int = 0
var _feature_load_pending: int = 0
var _feature_focus_owner: WeakRef
var _feature_focus_root: WeakRef
var _feature_focus_behavior: int = Control.FOCUS_BEHAVIOR_INHERITED

func _await_feature_resource(path: String,current: Callable, prepare_editor: bool = false, draft_id: String = "") -> Object:
	if not current.call(): return null
	if _feature_resources.has(path): return _feature_resources[path]
	# Keep installation on the scene thread and draw before any synchronous
	# fallback. A creator-page read may already own shared script dependencies.
	var paths: Array[String] = []
	if path in ["res://core/features/editor.gd","res://core/features/race.gd","res://core/features/garage.gd"] and editor_memory._policy == null:
		paths.append("res://editor/editor_memory.gd")
	paths.append(path)
	_feature_load_pending += 1
	var resource: Object
	var source: Dictionary
	var preview_started := false
	for requested: String in paths:
		await _present_race_loading()
		if current.call() and requested == paths[0] and path == "res://core/features/editor.gd" and (prepare_editor or not draft_id.is_empty()):
			source = document
			if not draft_id.is_empty():
				source = library.load_wip(draft_id.trim_prefix("wip:")) if draft_id.begins_with("wip:") else library.load_document(draft_id)
				if not source.is_empty() and library.is_published(str(source.id)): source = {}
			if not source.is_empty(): load("res://editor/entry_textures.gd").start(editor_state,str(source.theme),self)
		# A dedicated thread parses the creator's script graph without installing
		# controls. Keep presenting the cover until its dependencies are available.
		while current.call() and editor_state.entry_script != null and not editor_state.entry_script.done:
			var stage: Node = editor_state.entry_script
			stage.opening = true
			if not preview_started and not source.is_empty() and stage.compiler != null:
				var roads_ready: bool = source.get("pieces",[]).is_empty() or stage.road_geometry != null
				if roads_ready and not (source.theme == "desert" and editor_state.view.get("detailed_scenery",false)):
					stage.compiler.start_entry(editor_state,source,library.owner_name,self)
					preview_started = true
			await get_tree().process_frame
		if not current.call():
			if editor_state.entry_script != null: editor_state.entry_script.opening = false
			if preview_started and editor_state.preview_cancel != null and editor_state.preview_document.get("id") == source.get("id"):
				editor_state.preview_cancel.cancel()
			_feature_load_pending -= 1
			return null
		if requested == "res://core/features/editor.gd" and not source.is_empty() and not preview_started:
			load("res://editor/preview_compiler.gd").start_entry(editor_state,source,library.owner_name,self)
		resource = _feature_resource(requested)
		if resource == null: break
	_feature_load_pending -= 1
	return resource

func _prepare_feature_entry(path: String, keep_cover: bool = false, draft_id: String = "") -> bool:
	_feature_entry_generation += 1
	var generation: int = _feature_entry_generation
	var navigation: int = _navigation_generation
	var owner: LocalRecords = records
	var storage: TrackLibrary = library
	var starting_screen: String = screen
	var document_id: String = str(document.get("id",""))
	var starting_game_id: int = game.get_instance_id() if is_instance_valid(game) else 0
	_close_feature_loading()
	_open_feature_loading()
	var cover: CanvasLayer = _feature_loading
	var cover_id: int = cover.get_instance_id()
	var current: Callable = func() -> bool:
		return is_inside_tree() and not is_queued_for_deletion() and generation == _feature_entry_generation and navigation == _navigation_generation and owner == records and storage == library and starting_screen == screen and document_id == str(document.get("id","")) and is_instance_valid(_feature_loading) and _feature_loading.get_instance_id() == cover_id and (game.get_instance_id() if is_instance_valid(game) else 0) == starting_game_id and not is_instance_valid(race_loading)
	# The resource loader presents the cover before its first synchronous load.
	var resource: Object = await _await_feature_resource(path,current,keep_cover,draft_id)
	var valid: bool = current.call()
	if is_instance_valid(cover) and _feature_loading == cover and (not keep_cover or not valid or resource == null):
		_close_feature_loading()
	if valid and resource == null: _notice("Something went wrong")
	return valid and resource != null

func _block_feature_focus() -> void:
	if not is_instance_valid(root_ui): return
	_feature_focus_root = weakref(root_ui)
	_feature_focus_behavior = root_ui.focus_behavior_recursive
	var focused: Control = get_viewport().gui_get_focus_owner()
	_feature_focus_owner = weakref(focused) if focused != null and root_ui.is_ancestor_of(focused) else null
	root_ui.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED

func _open_feature_loading() -> void:
	_block_feature_focus()
	_feature_loading = preload("res://ui/feature_loading.gd").new()
	_feature_loading.cancelled.connect(func() -> void:
		_feature_entry_generation += 1
		if _opening_editor: _editor_module.run_return_from_editor()
		else: _close_feature_loading())
	add_child(_feature_loading)

func _close_feature_loading() -> void:
	_opening_editor = false
	if not is_instance_valid(_feature_loading): return
	remove_child(_feature_loading)
	_feature_loading.queue_free()
	_feature_loading = null
	var previous_root: Control = _feature_focus_root.get_ref() if _feature_focus_root != null else null
	if is_instance_valid(previous_root): previous_root.focus_behavior_recursive = _feature_focus_behavior
	var focused: Control = _feature_focus_owner.get_ref() if _feature_focus_owner != null else null
	if is_instance_valid(focused) and is_instance_valid(root_ui) and root_ui.is_ancestor_of(focused) and focused.is_visible_in_tree(): focused.grab_focus()
	_feature_focus_owner = null
	_feature_focus_root = null
	_wake_optional_work.call_deferred()

var _initial_menu_presented: bool = false
func _initial_menu_drawn() -> void:
	_initial_menu_presented = true

var _race_loader: Node
func _loading_controller() -> Node:
	if is_instance_valid(_race_loader): return _race_loader
	_race_loader = load("res://core/race_loading_flow.gd").new()
	_race_loader.name = "RaceLoadingController"
	_race_loader.navigation = navigation
	_race_loader.race_state = race_state
	_race_loader.client = online.client if online != null else null
	_race_loader.cloud = cloud
	_race_loader.tutorial = tutorial
	_race_loader.lifecycle = lifecycle
	_race_loader.product_telemetry = product_telemetry
	_race_loader.discovery_provider = discovery_provider
	_race_loader.track_title = track_title
	_race_loader.stop_menu_motion = _stop_menu_page_motion
	_race_loader.notice = _notice
	_race_loader.show_screen = _show_screen
	_race_loader.discard_game = _discard_preparing_game
	_race_loader.menu_visible = _race_menu_visible
	add_child(_race_loader)
	return _race_loader

func _configure_garage_preloader(loader: Node) -> void:
	loader.garage_state = garage_state
	loader.race_state = race_state
	loader.navigation = navigation
	loader.records = records
	loader.header_cache = header_car_cache
	loader.achievements = achievements
	loader.foreground = _publishing_slots_foreground
	loader.profile_scope = func() -> String: return active_profile
	loader.startup_ready = func() -> bool: return startup_complete
	loader.menu_presented = func() -> bool: return _initial_menu_presented
	loader.menu_content_size = func() -> Vector2: return menu_body_slot.size if is_instance_valid(menu_body_slot) else Vector2.ZERO
	loader.background_allowed = _background_work_allowed
	loader.foreground_allowed = func() -> bool: return _publishing_slots_foreground
	loader.pressure_requested = func() -> bool: return editor_memory.pressure_requested
	loader.motion_running = func() -> bool: return menu_page_motion != null or is_instance_valid(outgoing_menu_page)
	loader.identity_busy = func() -> bool: return online != null and online.busy
