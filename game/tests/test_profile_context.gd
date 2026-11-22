extends SceneTree
const Profiles = preload("res://core/profile_coordinator.gd")
var checks: int = 0
var failures: int = 0
class FailedLibrary extends TrackLibrary:
	func save_wip(_document: Dictionary) -> Error: return ERR_CANT_CREATE

func _initialize() -> void: run.call_deferred()
func check(value: bool, label: String) -> void:
	checks += 1
	if not value: failures += 1; printerr("FAIL: ",label)

func begin_save(records: LocalRecords, progress: Dictionary) -> void:
	progress.error = await records.save_records_async()
	progress.done = true

func run() -> void:
	var directory: String = "user://profile_context_"+TrackLibrary.unique_id()
	var guest := LocalRecords.new(directory.path_join("records.json"))
	var tracks := TrackLibrary.new(directory.path_join("tracks"))
	var profiles := Profiles.new(directory,guest,tracks)
	var outgoing: RefCounted = profiles.current
	var observed: Array = []
	var observe: Callable = func() -> void: observed.append(profiles.current)
	profiles.changing.connect(observe)
	profiles.select("http://one.invalid","alice","Alice",{}, {})
	var alice: RefCounted = profiles.current
	check(observed == [outgoing],"outgoing bindings remain active during invalidation")
	check(outgoing.records == guest and outgoing.library == tracks,"captured Guest owns its original storage")
	check(alice.player_id == "alice" and alice.generation == 1,"selected context identifies owner and epoch")
	var document: Dictionary = TrackDocument.create_default()
	document.id = "alice_draft"
	alice.records.settings["music_volume"] = 0.37
	var progress: Dictionary = {"done":false,"error":OK}
	begin_save(alice.records,progress)
	profiles.select("http://one.invalid","bob","Bob",document,{})
	alice.records.flush_save()
	while not progress.done: await process_frame
	check(progress.error == OK,"outgoing asynchronous save completes after profile rebinding")
	var restored := LocalRecords.new(alice.records.path)
	restored.load_records()
	check(is_equal_approx(float(restored.settings.get("music_volume",-1)),0.37) and not is_equal_approx(float(profiles.current.records.settings.get("music_volume",-1)),0.37),"pending preference write finishes under original account")
	check(not alice.library.load_wip(document.id).is_empty(),"outgoing draft is saved to its captured owner")
	check(profiles.current.library.load_wip(document.id).is_empty(),"new account cannot read outgoing draft")
	var bob: RefCounted = profiles.current
	profiles.select("http://one.invalid","bob","Renamed Bob",{}, {})
	check(profiles.current == bob and profiles.current.library.owner_name == "Renamed Bob","rename retains context and epoch")
	profiles.select("http://two.invalid","bob","Bob",{}, {})
	check(profiles.current.scope != bob.scope and not bob.matches("http://two.invalid","bob"),"origin separates identical player IDs")
	profiles.select("http://two.invalid","","Guest",{}, {})
	check(profiles.current.records == guest and profiles.current.library == tracks,"Guest reuses original storage")
	check(alice.records != profiles.current.records and alice.player_id == "alice","captured in-flight ownership survives later switches")
	profiles.changing.disconnect(observe)
	var recovery := Profiles.new(directory.path_join("recovery"),guest,FailedLibrary.new(directory.path_join("failed")))
	var recovered: Array = []
	var receive: Callable = func(_context: RefCounted, draft: Dictionary, _notice: String) -> void: recovered.append(draft)
	recovery.selected.connect(receive)
	recovery.select("http://one.invalid","alice","Alice",document,{})
	check(recovery.recovery.get("") == document,"failed outgoing draft remains recoverable for its owner")
	recovery.select("http://one.invalid","","Guest",{}, {})
	check(recovered.back() == document and recovered.back() != {},"returning owner receives its exact recovery document")
	recovery.selected.disconnect(receive)
	print("PROFILE_CONTEXT: %d checks, %d failures" % [checks,failures])
	quit(0 if failures == 0 else 1)
