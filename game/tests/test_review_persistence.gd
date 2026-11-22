extends SceneTree

const Outbox = preload("res://backend/run_outbox.gd")
var failures := 0
var checks := 0

class Client extends Node:
	var player := {"id":"owner"}
	var _capabilities := {"submission_recovery_version":1}
	var submissions: Array[String] = []
	func base_url() -> String: return "https://fixture.invalid"
	func signed_in() -> bool: return true
	func server_now() -> int: return 0
	func _background(work: Callable) -> Variant: return work.call()
	func request_api(path: String, _method: int, body: Dictionary, _key: String, _auth: bool) -> Dictionary:
		if path.ends_with("/submission"): return {"ok":true,"status":200,"data":{"run":null}}
		if path == "/runs":
			submissions.append(body.ticket_id)
			return {"ok":true,"status":202,"data":{"run_id":"accepted","status":"queued"}}
		return {"ok":false,"status":503,"data":{},"error":"Unavailable"}

func _initialize() -> void: run.call_deferred()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func retry_after_batch(count: int) -> void:
	var client := Client.new()
	var box := Outbox.new()
	root.add_child(client)
	root.add_child(box)
	box.client = client
	box.root_override = "user://"+TrackLibrary.unique_id()
	var directory: String = box.outbox_path().get_base_dir().path_join("runs")
	for index in count:
		var ticket := "ticket%d" % index
		var filename := ticket.sha256_text()
		var replay := filename+".replay.json"
		var record := {"frames":[[0,255,0]]}
		check(box._write(directory.path_join(replay),record),"seed replay")
		check(box._save_pending_job(directory.path_join(filename+".job.json"), {"ticket":ticket,"key":ticket,
			"replay":replay,"replay_hash":FileAccess.get_sha256(directory.path_join(replay)),"retry_delay":3600}),"seed job")
	for pass_index in 4: await box.flush_outbox()
	check(client.submissions.is_empty(),"all jobs initially in backoff")
	box._retry_deadlines["ticket0"] = 0
	for pass_index in 4: await box.flush_outbox()
	check(client.submissions == ["ticket0"],"retry submits after a %d job scan" % count)
	box.free()
	client.free()

func check_save(wip: bool) -> void:
	var library := TrackLibrary.new("user://"+TrackLibrary.unique_id())
	var doc := library.import_document("res://resources/storm_tracks/storm_freight.json")
	doc["id"] = "test_draft"
	var write := library.save_wip if wip else library.save_document
	var read := library.load_wip if wip else library.load_document
	var target := (library.directory.path_join("wip") if wip else library.directory).path_join("test_draft.json")
	check(write.call(doc) == OK and library.mark_tested(doc) == OK,"seed tested draft")
	var edit := doc.duplicate(true)
	edit["name"] = "Changed name"
	check(DirAccess.make_dir_absolute(target+".tmp") == OK,"block temporary draft write")
	check(write.call(edit) != OK and library.is_tested(read.call(doc.id)),"failed save preserves original test")
	check(DirAccess.remove_absolute(target+".tmp") == OK,"unblock storage")
	# Restore the exact post-rename/pre-retirement crash state using the real writer.
	var marker := library._test_intent(doc.id,wip)
	check(library._atomic_write(edit,target,library._record_test_intent.bind(marker,TrackLibrary.draft_fingerprint(edit))) == OK,"commit interrupted edit")
	library = TrackLibrary.new(library.directory)
	check(not library.is_tested(doc),"reopening rejects the old receipt after commit")
	check((library.save_wip(doc) if wip else library.save_document(doc)) == OK,"undo saved")
	check(not library.is_tested(doc),"undo cannot resurrect a test")
	check(library.mark_tested(doc) == OK and library.is_tested(doc),"new successful test works")

func run() -> void:
	for count: int in [15,16,17,32]: await retry_after_batch(count)
	check_save(true)
	check_save(false)
	print("REVIEW_PERSISTENCE: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
