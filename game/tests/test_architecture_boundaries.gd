extends SceneTree
## Menu navigation must release scenes mounted by a feature controller.
var checks: int = 0
var failures: int = 0
func _initialize() -> void: run.call_deferred()
func check(value: bool, label: String) -> void:
	checks += 1
	if not value: failures += 1; printerr("FAIL: ",label)
func run() -> void:
	var folder: String = "user://architecture_boundaries_"+TrackLibrary.unique_id()
	DirAccess.make_dir_recursive_absolute(folder)
	var app: Node = load("res://core/app.tscn").instantiate()
	app.records = LocalRecords.new(folder.path_join("records.json"))
	app.library = TrackLibrary.new(folder.path_join("tracks"))
	app._publishing_slots_foreground = false
	root.add_child(app)
	while not app.startup_complete: await process_frame
	app._publishing_slots_foreground = false
	check(not app._garage_preloader._pictures_allowed(),"application foreground policy gates optional picture work")
	var controller: Node = app._feature_resource("res://core/features/race.gd")
	for mode: String in ["challenge","rivalry"]:
		var scene := Node.new()
		controller.add_child(scene)
		app.game = scene
		app.challenge_racing = mode == "challenge"
		app.challenge_result_view = mode == "challenge"
		app.rivalry_racing = mode == "rivalry"
		app.rivalry_section = "result"
		app._show_screen("account")
		check(app.game == null and scene.get_parent() == null,"navigation detaches "+mode+" scene from its actual owner before returning")
		check(scene.is_queued_for_deletion(),mode+" scene is scheduled for disposal")
		await process_frame
	app.free()
	print("ARCHITECTURE_BOUNDARIES: %d checks, %d failures" % [checks,failures])
	quit(0 if failures == 0 else 1)
