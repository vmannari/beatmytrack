extends Node
## The account form can handle input before the race and editor scripts load.
const Account = preload("res://backend/account_controller.gd")
const View = preload("res://ui/entry_screen.gd")
const Paths = preload("res://persistence/profile_paths.gd")
const APP_SCENE := "res://core/app.tscn"
# These are parts of the normal App. Warming them separately avoids compiling
# the whole application in the frame after the form first takes input.
const IDLE_MODULES := [
	"res://track/playground_data.gd", "res://editor/track_compiler.gd",
	"res://persistence/local_records.gd", "res://backend/cloud_tracks.gd",
	"res://backend/challenges_client.gd", "res://ui/garage_preloader.gd",
]

var app: Node
var online: Account
var root_ui: Control
var _layer: CanvasLayer
var _screen := "account"
var _continued := false
var _mount_pending := false
var _last_input := 0
var _foreground := true
var _records: RefCounted

func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument == "--demo" or argument.begins_with("--track=") or argument.begins_with("--capture="):
			_mount_app()
			return
	var session_file := Paths.session_file(Paths.RECORDS.get_base_dir())
	if Paths.has_session(session_file):
		_mount_app()
		return
	online = Account.new()
	online.entry_session_file = session_file
	GameLanguage.instance().configure(Paths.RECORDS.get_base_dir().path_join("language.json"))
	add_child(online)
	_layer = CanvasLayer.new()
	_layer.layer = 20
	add_child(_layer)
	get_tree().node_added.connect(_style_account_popup)
	online.start_session()
	root_ui = View.create_root(_layer)
	View.account(root_ui, online, _continue)
	online.changed.connect(_identity_changed)
	_last_input = Time.get_ticks_msec()
	if not FileAccess.file_exists(Paths.RECORDS) and not FileAccess.file_exists(Paths.RECORDS+".bak"):
		if DisplayServer.get_name() == "headless": GameSoundtrack.instance().show_menu()
		else: RenderingServer.frame_post_draw.connect(_start_guest_score, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	_prepare_when_idle()

func _start_guest_score() -> void:
	if is_inside_tree() and not is_queued_for_deletion() and app == null and not online.signed_in():
		GameSoundtrack.instance().show_menu()

func _style_account_popup(node: Node) -> void:
	if node is Window and _layer.is_ancestor_of(node):
		preload("res://ui/popup_style.gd").watch(node)

func _continue() -> void:
	if app != null:
		app._continue_from_account()
	elif _screen == "account":
		_continued = true
		_restore_then_mount()

func _identity_changed() -> void:
	if online.busy or not online.signed_in() or _screen != "account": return
	if online.profile_ready():
		_restore_then_mount()
	else:
		# Keep the same name/country form while the account services attach.
		_mount_after_draw()

func _restore_then_mount() -> void:
	_screen = "restoring"
	root_ui.hide()
	root_ui.queue_free()
	root_ui = View.create_root(_layer)
	View.restoring(root_ui)
	_mount_after_draw()

func _mount_after_draw() -> void:
	if _mount_pending: return
	_mount_pending = true
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		await get_tree().process_frame
	_mount_app()

func _prepare_when_idle() -> void:
	if DisplayServer.get_name() == "headless":
		_mount_app()
		return
	var warm: Array[Script] = []
	while not _mount_pending and app == null:
		await RenderingServer.frame_post_draw
		await get_tree().process_frame
		if _mount_pending or app != null or is_queued_for_deletion(): return
		if not _foreground or Time.get_ticks_msec() - _last_input < 650: continue
		if online.busy or get_viewport().gui_get_focus_owner() is LineEdit: continue
		if warm.size() == IDLE_MODULES.size():
			_mount_app()
			return
		var path: String = IDLE_MODULES[warm.size()]
		var script: Script = load(path)
		warm.append(script)
		if path == "res://persistence/local_records.gd" and not online.signed_in():
			_records = script.new()
			_records.load_records()
			var score := GameSoundtrack.instance()
			score.bind_records(_records)
			score.apply_settings(_records.settings)
			score.show_menu()

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.relative.is_zero_approx(): return
	if event is InputEventJoypadMotion and absf(event.axis_value) <= 0.2: return
	_last_input = Time.get_ticks_msec()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_foreground = false
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED]:
		_foreground = true
		_last_input = Time.get_ticks_msec()

func _mount_app() -> void:
	if app != null or is_queued_for_deletion(): return
	set_process_input(false)
	app = load(APP_SCENE).instantiate()
	if is_instance_valid(root_ui):
		online.changed.disconnect(_identity_changed)
		online.prepare_entry_client()
		app.resume_entry(online, root_ui, _screen, _continued, _records, _foreground)
		root_ui.tree_exited.connect(_release_entry_layer, CONNECT_ONE_SHOT)
	else:
		app.online = online
	add_child(app)

func _release_entry_layer() -> void:
	if is_inside_tree():
		get_tree().node_added.disconnect(_style_account_popup)
		_layer.queue_free()
