extends SceneTree
## Keep this probe free of static game types so it observes the autoload alone.
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		printerr(label)
		failures += 1

func run() -> void:
	var audio: Node = root.get_node("AudioWorld")
	audio.show_menu()
	audio._process(0.016)
	for path: String in ["vehicle/vehicle_simulation", "race/track_session", "editor/track_compiler",
			"persistence/local_records", "soundtrack/driving_score_progress", "soundtrack/score_pace_reference", "ui/touch_controls"]:
		check(not ResourceLoader.has_cached("res://"+path+".gd"), "Menu audio loaded "+path)
	var controls: Control = load("res://ui/touch_controls.gd").new()
	root.add_child(controls)
	var button := Button.new()
	root.add_child(button)
	check(audio._button_allowed(button), "Menu button should play interface audio")
	button.reparent(controls)
	check(not audio._button_allowed(button), "Driving controls should stay silent")
	var state: RefCounted = load("res://vehicle/vehicle_state.gd").new()
	audio.begin_race(controls, "pine", state)
	check(audio.progress != null and audio.personal_reference != null and audio.rival_reference != null,
			"First race should initialize scoring and pace references")
	audio.leave_race(controls)
	check(audio.mode == "menu", "Leaving the race should restore menu audio")
	controls.queue_free()
	print("MENU_AUDIO_DEPENDENCIES: ", checks, " checks, ", failures, " failures")
	audio.queue_free()
	for frame: int in range(8): await process_frame
	quit(1 if failures else 0)
