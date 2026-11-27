extends Node
## Durable race-result service. File commits and retries outlive menu/catalog work.
signal changed
signal race_verified
const Client = preload("res://backend/backend_client.gd")
const INPUT_RECOVERY = preload("res://backend/pending_input_recovery.gd")
const RACE_COMPATIBILITY = preload("res://backend/race_compatibility.gd")
const MAX_FLUSH_JOBS: int = 16
var client: Node
var flushing: bool = false
var _flush_again: bool = false
var run_connection_failed: bool = false
var status: String = "No pending results."
var last_error: String = ""
var root_override: String = ""
var _recovered_outboxes: Dictionary = {}
var _pending_iterators: Dictionary = {}
var result_saves: Node
var _retry_deadlines: Dictionary = {}
var _write_deadlines: Dictionary = {}
var _flush_deadlines: Dictionary = {}
var profile_local_io_us: int = 0
var background_allowed: Callable
var _empty_outboxes: Dictionary = {}
var _migrated_outboxes: Dictionary = {}
var profile_flush_passes: int = 0

func _ready() -> void:
	_ensure_result_saves()

func _ensure_result_saves() -> void:
	if is_instance_valid(result_saves): return
	result_saves = preload("res://backend/result_save_queue.gd").new()
	result_saves.sink = queue_run_async
	add_child(result_saves)
	result_saves.changed.connect(changed.emit)
	result_saves.saved.connect(func(_id: String) -> void: flush_outbox())

func enqueue_completed(ticket_data: Dictionary, frames: Variant, publish: String = "", rewinds: Array = []) -> bool:
	_ensure_result_saves()
	var captured: Dictionary = ticket_data.duplicate()
	captured["_owner_id"] = str(ticket_data.get("_owner_id",client.player.get("id","")))
	captured["_origin"] = str(ticket_data.get("_origin",client.base_url()))
	if not captured.has("_wire_options") and client.has_method("race_submission_options"): captured._wire_options = client.race_submission_options()
	if not captured.has("_submit_key"): captured["_submit_key"] = client.new_operation_key()
	captured.erase("_publish_key")
	return result_saves.enqueue(captured,frames,publish,rewinds)

static func _pending_marker(path: String) -> String:
	return path.get_base_dir().get_base_dir().path_join("pending").path_join(path.get_file())

func _save_pending_job(path: String, job: Dictionary) -> bool:
	var active: bool = not job.has("done") and (not job.has("failure") or (job.get("retryable",false) and job.get("failure","") == "verifier_unavailable"))
	# Write the work marker first so a crash cannot strand a durable replay.
	if active and not _write(_pending_marker(path),{"job":path.get_file()}): return false
	if not _write(path,job): return false
	if active: _empty_outboxes.erase(path.get_base_dir())
	if not active and FileAccess.file_exists(_pending_marker(path)): DirAccess.remove_absolute(_pending_marker(path))
	return true

static func _discover_pending(directory: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(directory): return result
	var access: DirAccess = DirAccess.open(directory)
	if access == null: return result
	# A manifest precedes the payload. Finish interrupted multi-file commits before
	# scanning jobs, using only the original operation/account/byte identity.
	for staged: String in access.get_files():
		if staged.ends_with(".stage.json"): _recover_staged(directory,staged)
	access.list_dir_begin()
	var filename: String = access.get_next()
	while not filename.is_empty():
		if filename.ends_with(".job.json"):
			var file := FileAccess.open(directory.path_join(filename),FileAccess.READ)
			if file != null and file.get_length() <= 8388608:
				var source: String = file.get_as_text()
				var value: Variant = JSON.parse_string(source)
				file.close()
				var repair: Dictionary = _input_failure_repair(directory,filename,value) if value is Dictionary else {}
				if not repair.is_empty(): result.append({"filename":filename,"expected_hash":source.sha256_text(),"repair":repair})
				elif not value is Dictionary or (not value.has("done") and (not value.has("failure") or (value.get("retryable",false) and value.get("failure","") == "verifier_unavailable"))): result.append({"filename":filename})
			else: result.append({"filename":filename})
		filename = access.get_next()
	access.list_dir_end()
	return result

static func _input_failure_repair(directory: String, filename: String, job: Dictionary) -> Dictionary:
	# Repair only known local encoder failures, never a server rejection.
	# This scan already runs on an owned I/O worker; keep large JSON off the UI.
	if job.get("failure") not in ["INVALID_REPLAY","REPLAY_RECOVERY_REQUIRED"] or job.has("run_id") or job.has("done") or job.get("dismissed",false): return {}
	if job.get("submission_schema") != "bmt-trajectory-v1" or not job.get("ticket") is String or not job.get("key") is String: return {}
	var name: String = str(job.ticket).sha256_text()
	if filename != name+".job.json" or job.get("replay") != name+".replay.json": return {}
	var recording: Dictionary = _load_replay(directory.path_join(str(job.replay)),str(job.get("replay_hash","")))
	var packet: Dictionary
	if job.get("failure") == "REPLAY_RECOVERY_REQUIRED":
		var options: Variant = job.get("wire_options")
		if recording.get("schema") != "bmt-local-trajectory-v1" or not options is Dictionary or options.size() != 3 or not Client._whole(options.get("result"),1,1) or not Client._whole(options.get("path"),0,1) or not options.get("incidents") is bool: return {}
		var count: int = preload("res://race/input_record.gd").count(recording)
		if not recording.get("claimed_lap_ticks") is Array or not recording.get("rewinds",[]) is Array: return {}
		if not recording.get("race_proof") is Dictionary or not recording.get("ghost",{}) is Dictionary: return {}
		if not Client._rounded_lap_mismatch(count,recording.get("rewinds",[]),recording.claimed_lap_ticks): return {}
		packet = Client._pack_trajectory(count,recording.get("race_proof",{}),recording.get("rewinds",[]),recording.get("ghost",{}),options.incidents,int(options.path) == 1)
	else:
		packet = INPUT_RECOVERY.replay(recording)
	if packet.is_empty(): return {}
	var restored: Dictionary = job.duplicate(true)
	for key: String in ["failure","rejection_status","retryable","retry_at","retry_server_at","retry_streak"]: restored.erase(key)
	restored.retry_delay = 0
	restored.submission_schema = packet.schema
	return restored

func _recover_pending(directory: String) -> bool:
	if _recovered_outboxes.has(directory): return true
	var origin: String = str(client.base_url())
	var owner: String = str(client.player.get("id",""))
	var thread := Thread.new()
	if thread.start(_discover_pending.bind(directory)) != OK: return false
	while thread.is_alive(): await get_tree().process_frame
	var plans: Array[Dictionary] = thread.wait_to_finish()
	if not _background_allowed(): return false
	var count: int = 0
	for plan: Dictionary in plans:
		if origin != client.base_url() or owner != str(client.player.get("id","")): return false
		if not _background_allowed(): return false
		var filename: String = str(plan.filename)
		var path: String = directory.path_join(filename)
		if plan.has("repair"):
			# Publish on the owning main thread only if no user action changed
			# this journal while the worker validated its recorded inputs.
			if FileAccess.get_sha256(path) != str(plan.expected_hash): continue
			if not _save_pending_job(path,plan.repair): return false
		elif not _write(_pending_marker(path),{"job":filename}): return false
		count += 1
		if count % MAX_FLUSH_JOBS == 0: await get_tree().process_frame
	_recovered_outboxes[directory] = true
	return true

func _pending_jobs(directory: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var pending: String = directory.get_base_dir().path_join("pending")
	if not DirAccess.dir_exists_absolute(pending):
		_empty_outboxes[directory] = true
		return result
	var fresh_scan := not _pending_iterators.has(pending)
	if fresh_scan:
		var opened := DirAccess.open(pending)
		if opened == null: return result
		if opened.list_dir_begin() != OK: return result
		_pending_iterators[pending] = opened
	var access: DirAccess = _pending_iterators[pending]
	var filename: String = ""
	var inspected: int = 0
	while inspected < MAX_FLUSH_JOBS:
		filename = access.get_next()
		if filename.is_empty(): break
		if filename.ends_with(".job.json"):
			inspected += 1
			var job: Dictionary = _read_upload_job(directory.path_join(filename))
			if not job.is_empty():
				if job.has("done") or (job.has("failure") and not job.get("retryable",false)): DirAccess.remove_absolute(pending.path_join(filename))
				else: result.append(job)
	if filename.is_empty():
		access.list_dir_end()
		_pending_iterators.erase(pending)
		if fresh_scan and inspected == 0: _empty_outboxes[directory] = true
	return result

func _read_upload_job(path: String) -> Dictionary:
	var job: Dictionary = _read(path)
	var ticket_id: String = str(job.get("ticket",""))
	if job.has("_read_error") or ticket_id.is_empty() or path.get_file() != ticket_id.sha256_text()+".job.json" or not job.get("key") is String or (job.has("replay") and str(job.replay) != ticket_id.sha256_text()+".replay.json"):
		status = "An upload needs recovery; its files were preserved."
		return {}
	job["_path"] = path
	return job

func upload_job(ticket_id: String) -> Dictionary:
	var path: String = outbox_path().get_base_dir().path_join("runs").path_join(ticket_id.sha256_text()+".job.json")
	return _read_upload_job(path) if FileAccess.file_exists(path) else {}

static func _history_names(directory: String, page: int) -> PackedStringArray:
	var files: PackedStringArray = DirAccess.get_files_at(directory) if DirAccess.dir_exists_absolute(directory) else PackedStringArray()
	var jobs := PackedStringArray()
	for filename: String in files:
		if filename.ends_with(".job.json"): jobs.append(filename)
	jobs.sort()
	return jobs.slice(page*100,mini(jobs.size(),(page+1)*100))

func upload_history(page: int = 0) -> Array[Dictionary]:
	var directory: String = outbox_path().get_base_dir().path_join("runs")
	var thread := Thread.new()
	var result: Array[Dictionary] = []
	if thread.start(_history_names.bind(directory,maxi(0,page))) != OK: return result
	while thread.is_alive(): await get_tree().process_frame
	var files: PackedStringArray = thread.wait_to_finish()
	var count: int = 0
	for filename: String in files:
		var job: Dictionary = _read_upload_job(directory.path_join(filename))
		if not job.is_empty(): result.append(job)
		count += 1
		if count % MAX_FLUSH_JOBS == 0: await get_tree().process_frame
	return result

func cache_root() -> String:
	return (root_override if not root_override.is_empty() else "user://cloud").path_join(str(client.base_url()).sha256_text())

func _read(path: String) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	var result: Dictionary = _read_file(path)
	profile_local_io_us += Time.get_ticks_usec() - started
	return result

static func _read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var file := FileAccess.open(path,FileAccess.READ)
	if file == null or file.get_length() > 8388608: return {"_read_error":true}
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK: return {"_read_error":true}
	var value: Variant = json.data
	return value if value is Dictionary else {"_read_error":true}

func _write(path: String, value: Dictionary) -> bool:
	var started: int = Time.get_ticks_usec()
	var result: bool = _write_file(path,value)
	profile_local_io_us += Time.get_ticks_usec() - started
	return result

static func _write_file(path: String, value: Dictionary) -> bool:
	path = ProjectSettings.globalize_path(path).simplify_path()
	var encoded: String = JSON.stringify(value)
	if encoded.to_utf8_buffer().size() > 8388608: return false
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file == null: return false
	file.store_string(encoded)
	file.flush()
	var ok: bool = file.get_error() == OK
	file.close()
	return ok and DirAccess.rename_absolute(path+".tmp",path) == OK

func outbox_path() -> String:
	return cache_root().path_join("players").path_join(str(client.player.get("id","")).sha256_text()).path_join("outbox.json")

static func _save_pending_job_files(path: String, job: Dictionary) -> bool:
	if not _write_file(_pending_marker(path),{"job":path.get_file()}): return false
	return _write_file(path,job)

static func _recover_staged(directory: String, filename: String) -> bool:
	var stage_path: String = directory.path_join(filename)
	var stage: Dictionary = _read_file(stage_path)
	if stage.get("schema") != "bmt-result-commit-v1" or not stage.get("job") is Dictionary: return false
	var job: Dictionary = stage.job
	var name: String = str(job.get("ticket","")).sha256_text()
	if filename != name+".stage.json" or job.get("replay") != name+".replay.json" or str(stage.get("owner","")).sha256_text() != directory.get_base_dir().get_file(): return false
	if str(job.get("key","")).is_empty(): return false
	var payload: String = directory.path_join(str(job.replay))
	var expected: String = str(job.get("replay_hash",""))
	if not _replay_integrity(payload,expected):
		if not _replay_integrity(payload+".tmp",expected) or DirAccess.rename_absolute(payload+".tmp",payload) != OK: return false
	var path: String = directory.path_join(name+".job.json")
	var current: Dictionary = _read_file(path)
	if current.has("_read_error"): return false
	if not current.is_empty():
		if current.get("key") != job.key or current.get("replay_hash") != expected: return false
		# Never replace an accepted reply, completion, or retry state with staging.
		DirAccess.remove_absolute(stage_path)
		return true
	if not _save_pending_job_files(path,job): return false
	DirAccess.remove_absolute(stage_path)
	return true

static func _queue_run_io(ticket_data: Dictionary, frames: Variant, _publish_version: String, rewinds: Array, root_path: String, owner: String, queued_server_at: int = 0, fault: String = "") -> bool:
	if frames.is_empty() or frames.size() > 216000:
		return false
	var directory: String = root_path.path_join("players").path_join(owner.sha256_text()).path_join("runs")
	var name: String = str(ticket_data.ticket_id).sha256_text()
	var path: String = directory.path_join(name+".job.json")
	var existing: Dictionary = _read_file(path)
	if existing.has("_read_error"): return false
	# New trajectory journals retain the actual proof and input count, not unused
	# control arrays. Existing journals keep their original bytes/hash/retry body.
	var packet: RefCounted = ticket_data.get("_evidence")
	var canonical: bool = bool(ticket_data.get("_wire_options",{}).get("canonical",false)) and (existing.is_empty() or existing.get("local_recording_schema") == "bmt-packed-input-v1")
	if packet != null and not canonical: packet.seal_rows()
	var proof: Dictionary = packet.proof if packet != null else ticket_data.get("_race_proof",{})
	var ghost: Dictionary = packet.ghost if packet != null else ticket_data.get("_race_ghost",{})
	if not canonical and packet != null and packet.ghost_source != null: ghost = packet.ghost_source.recording("race")
	var native_trajectory: bool = not proof.is_empty() and (existing.is_empty() or existing.get("local_recording_schema") == "bmt-local-trajectory-v1")
	var recording: Dictionary
	if canonical:
		var wire: Dictionary = ticket_data.get("_wire_options",{}) if existing.is_empty() else existing.get("wire_options",{})
		if wire.get("tiered",false):
			if packet != null and packet.ghost_source != null: ghost = packet.ghost_source.recording("race")
			recording = Client._pack_ranked(frames,rewinds,proof,ghost)
		else:
			recording = preload("res://race/input_record.gd").wire(frames,rewinds)
		if recording.is_empty(): return false
	elif native_trajectory:
		recording = {"schema":"bmt-local-trajectory-v1","input_count":frames.size(),"rewinds":rewinds}
	else:
		var inputs: Array = preload("res://race/input_record.gd").legacy(frames)
		if inputs.is_empty(): return false
		recording = {"frames":inputs,"rewinds":rewinds}
	if not canonical and not proof.is_empty(): recording.race_proof = proof
	if not canonical and not ghost.is_empty(): recording.ghost = ghost
	if not canonical and int(ticket_data.get("_wire_options",{}).get("result",0)) == 1 and ticket_data.get("_claimed_lap_ticks") is Array:
		recording.claimed_lap_ticks = ticket_data._claimed_lap_ticks
	var replay_hash: String = JSON.stringify(recording).sha256_text()
	if existing.has("_read_error"):
		return false
	if not existing.is_empty():
		if str(existing.get("replay_hash","")) != replay_hash: return false
		if existing.has("run_id"): return true
		return _replay_integrity(directory.path_join(name+".replay.json"),replay_hash)
	var stage_path: String = directory.path_join(name+".stage.json")
	var staged: Dictionary = _read_file(stage_path)
	if staged.has("_read_error"): return false
	var job: Dictionary = {"ticket":ticket_data.ticket_id,"replay":name+".replay.json","replay_hash":replay_hash,"key":ticket_data.get("_submit_key",Client.new_idempotency_key()),"publish":"","queued_server_at":queued_server_at,"submission_schema":"bmt-trajectory-v1"}
	if canonical:
		job.local_recording_schema = recording.schema
		job.submission_schema = recording.schema
	elif native_trajectory: job.local_recording_schema = "bmt-local-trajectory-v1"
	if ticket_data.get("_wire_options") is Dictionary: job.wire_options = ticket_data._wire_options.duplicate(true)
	if not staged.is_empty():
		if staged.get("owner") != owner or not staged.get("job") is Dictionary or staged.job.get("replay_hash") != replay_hash: return false
		job = staged.job
	else:
		var metadata: Dictionary = ticket_data.duplicate()
		for key: String in ["_evidence","_race_proof","_race_ghost","_race_ghost_source"]: metadata.erase(key)
		if not _write_file(stage_path,{"schema":"bmt-result-commit-v1","owner":owner,"origin":ticket_data.get("_origin",""),"ticket":metadata,"job":job}): return false
	if fault in ["manifest","no_space"]: return false
	if not _write_file(directory.path_join(name+".replay.json"),recording): return false
	if fault == "payload": return false
	if not _write_file(_pending_marker(path),{"job":path.get_file()}): return false
	if fault == "marker": return false
	if not _write_file(path,job): return false
	if fault == "job": return false
	DirAccess.remove_absolute(stage_path)
	return true

func _submission_ticket(ticket_data: Dictionary) -> Dictionary:
	var pinned: Dictionary = ticket_data.duplicate()
	if not pinned.has("_wire_options") and client.has_method("race_submission_options"): pinned._wire_options = client.race_submission_options()
	var options: Dictionary = pinned.get("_wire_options",{}).duplicate()
	var purpose: String = str(pinned.get("manifest",{}).get("purpose","race"))
	if purpose == "creator_test":
		options.erase("canonical")
	elif int(pinned.get("canonical_race_inputs_version",0)) == 1:
		options.canonical = true
	if purpose != "race" or int(pinned.get("tiered_race_verification_version",int(options.get("tiered",false)))) != 1:
		options.erase("tiered")
	elif options.get("canonical",false): options.tiered = true
	if purpose == "daily_laps": options.erase("result")
	pinned._wire_options = options
	return pinned

func queue_run_async(ticket_data: Dictionary, frames: Variant, publish_version: String = "", rewinds: Array = []) -> bool:
	var owner: String = str(ticket_data.get("_owner_id",client.player.get("id","")))
	var origin: String = str(ticket_data.get("_origin",client.base_url()))
	if ticket_data.is_empty() or owner.is_empty() or origin.is_empty(): return false
	var root_path: String = (root_override if not root_override.is_empty() else "user://cloud").path_join(origin.sha256_text())
	var saved: Variant = await client._background(_queue_run_io.bind(_submission_ticket(ticket_data),frames,publish_version,rewinds,root_path,owner,client.server_now() if client.has_method("server_now") else 0))
	if saved == true:
		_empty_outboxes.erase(root_path.path_join("players").path_join(owner.sha256_text()).path_join("runs"))
		changed.emit()
	else: last_error = "The race could not be saved. Free storage and retry."
	return saved == true

static func _load_replay(path: String, expected_hash: String) -> Dictionary:
	var file := FileAccess.open(path,FileAccess.READ)
	if file == null or file.get_length() > 8388608: return {}
	var source: String = file.get_as_text()
	if source.sha256_text() != expected_hash: return {}
	var result: Variant = JSON.parse_string(source)
	if result is Dictionary and result.get("schema") == "bmt-packed-input-v1":
		# Godot reads JSON numbers as floats. Restore integer fields before the
		# strict wire encoder sends this durable packet for the first time or on retry.
		if not Client._whole(result.get("frame_count"),1,216000): return {}
		result.frame_count = int(result.frame_count)
		if result.has("race_proof"):
			if not result.race_proof is Dictionary or not Client._whole(result.race_proof.get("count"),2,36012): return {}
			result.race_proof.count = int(result.race_proof.count)
		if not result.get("rewinds",[]) is Array or result.get("rewinds",[]).size() > 3: return {}
		for event: Variant in result.get("rewinds",[]):
			if not event is Dictionary: return {}
			for key: String in ["input_offset","from_tick","to_tick"]:
				if not Client._whole(event.get(key),0,216000): return {}
				event[key] = int(event[key])
	return result if result is Dictionary else {}

static func _replay_integrity(path: String, expected_hash: String) -> bool:
	var file := FileAccess.open(path,FileAccess.READ)
	return file != null and file.get_length() <= 8388608 and file.get_as_text().sha256_text() == expected_hash

func _save_job(path: String, job: Dictionary) -> void:
	if not _save_pending_job(path,job): status = "Upload state could not be saved · retry is safe"

func _migrate_outbox() -> bool:
	var path: String = outbox_path()
	if _migrated_outboxes.has(path): return true
	var legacy: Dictionary = _read(path)
	if legacy.has("_read_error"):
		status = "Previous uploads need recovery; the original file was preserved."
		return false
	if not legacy.get("jobs",[]) is Array:
		status = "Previous uploads need recovery; the original file was preserved."
		return false
	for value: Variant in legacy.get("jobs",[]):
		if not value is Dictionary or not value.get("ticket") is String or not value.get("key") is String:
			status = "Previous uploads need recovery; the original file was preserved."
			return false
	for old: Dictionary in legacy.get("jobs",[]):
		var name: String = str(old.ticket).sha256_text()
		var directory: String = path.get_base_dir().path_join("runs")
		var target: String = directory.path_join(name+".job.json")
		if FileAccess.file_exists(target): continue
		var job: Dictionary = old.duplicate(true)
		if job.has("frames"):
			job.replay_hash = JSON.stringify({"frames":job.frames,"rewinds":job.get("rewinds",[])}).sha256_text()
			job.replay = name+".replay.json"
			if not _write(directory.path_join(job.replay),{"frames":job.frames,"rewinds":job.get("rewinds",[])}): return false
			job.erase("frames")
			job.erase("rewinds")
		if not _save_pending_job(target,job): return false
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(path+".migrated"): return false
		if DirAccess.rename_absolute(path,path+".migrated") != OK: return false
	_migrated_outboxes[path] = true
	return true

func dismiss_upload(ticket_id: String) -> bool:
	var job: Dictionary = upload_job(ticket_id)
	if job.is_empty() or not (job.has("done") or job.has("failure")): return false
	job.dismissed = true
	_save_job(str(job._path),job)
	var saved: bool = bool(_read(str(job._path)).get("dismissed",false))
	if saved: _retire_replay(job)
	return saved

func _retire_replay(job: Dictionary) -> void:
	# The ticket digest determines the only removable file, never a saved path.
	var path: String = outbox_path().get_base_dir().path_join("runs").path_join(str(job.ticket).sha256_text()+".replay.json")
	if FileAccess.file_exists(path): DirAccess.remove_absolute(path)

func _job_ready(job: Dictionary) -> bool:
	var id: String = str(job.ticket)
	if not job.has("failure") and job.has("run_id") and client.has_method("recent_run"):
		var recent: Dictionary = client.recent_run(id)
		if Client.valid_run(recent) and str(recent.run_id) == str(job.run_id) and recent.status in ["verified","skipped","rejected","failed"]: return true
	if client.has_method("run_wait_pending") and client.run_wait_pending(id): return false
	if not _retry_deadlines.has(id):
		# Ignore legacy phone-wall-clock deadlines. New saved waits are bounded;
		# corrected server time can shorten them after a restart.
		var wait_seconds: int = clampi(int(job.get("retry_delay",0)),0,3600)
		var epoch: int = int(job.get("retry_server_at",0))
		if epoch > 0 and client.server_now() > 0: wait_seconds = clampi(epoch-client.server_now(),0,wait_seconds)
		_retry_deadlines[id] = Time.get_ticks_msec()+wait_seconds*1000
	return Time.get_ticks_msec() >= int(_retry_deadlines[id])

func _delay_job(job: Dictionary, seconds: int, failed: bool = false) -> void:
	var streak: int = int(job.get("retry_streak",0))+1 if failed else 0
	job.retry_streak = mini(streak,6)
	var bound: int = maxi(seconds,mini(600,15*int(pow(2,mini(streak,5))))) if failed else seconds
	var jitter: int = int(Crypto.new().generate_random_bytes(1)[0])%maxi(1,bound/3+1)
	job.retry_delay = maxi(seconds,mini(600,bound+jitter))
	job.retry_server_at = client.server_now()+int(job.retry_delay) if client.server_now() > 0 else 0
	job.erase("retry_at")
	_retry_deadlines[str(job.ticket)] = Time.get_ticks_msec()+int(job.retry_delay)*1000

func retry_upload(ticket_id: String) -> bool:
	var owner: String = str(client.player.get("id",""))
	var origin: String = str(client.base_url())
	var job: Dictionary = upload_job(ticket_id)
	if job.is_empty(): return false
	if job.has("run_id"):
		if not job.has("retry_key"):
			job.retry_key = client.new_operation_key()
			if not _save_pending_job(str(job._path),job): return false
		var response: Dictionary = await client.request_api("/runs/"+str(job.run_id)+"/retry",HTTPClient.METHOD_POST,{},str(job.retry_key),true)
		if str(client.player.get("id","")) != owner or client.base_url() != origin or not response.ok: return false
		job.erase("retry_key")
	elif job.get("failure","") not in ["INVALID_RESPONSE","TRANSPORT_UNSUPPORTED","REQUEST_START_FAILED"]:
		return false # Do not change expired or invalid operation identities.
	job.erase("failure")
	job.erase("retryable")
	job.retry_delay = 0
	_retry_deadlines[ticket_id] = 0
	return _save_pending_job(str(job._path),job)

func _submit_saved(job: Dictionary, path: String) -> Dictionary:
	if not _background_allowed(): return _deferred_background()
	var origin: String = str(client.base_url())
	var owner: String = str(client.player.get("id",""))
	# A pre-update job may have been accepted with an older wire envelope.
	# Recover its ticket first; changing its retry body would break idempotency.
	var looked_up: bool = not job.has("submission_schema") or str(job.submission_schema) in ["bmt-replay-v1","bmt-replay-v2"]
	if looked_up:
		var recovered: Dictionary = await _lookup_submission(str(job.ticket))
		if origin != client.base_url() or owner != str(client.player.get("id","")): return {"ok":false,"status":0,"error":"ACCOUNT_CHANGED","data":{}}
		if not recovered.ok: return recovered
		if recovered.data.run != null: return {"ok":true,"status":200,"data":recovered.data.run,"error":""}
	if not _background_allowed(): return _deferred_background()
	var preparation: int = Time.get_ticks_usec()
	var loaded: Variant = await client._background(_load_replay.bind(path.get_base_dir().path_join(str(job.get("replay",""))),str(job.get("replay_hash",""))))
	if origin != client.base_url() or owner != str(client.player.get("id","")): return {"ok":false,"status":0,"error":"ACCOUNT_CHANGED","data":{}}
	if not _background_allowed(): return _deferred_background()
	if not loaded is Dictionary:
		return {"ok":false,"status":422,"error":"REPLAY_RECOVERY_REQUIRED","data":{}}
	var input_count: int = preload("res://race/input_record.gd").count(loaded)
	var canonical: bool = loaded.get("schema") == "bmt-packed-input-v1"
	if not canonical and input_count <= 0: return {"ok":false,"status":422,"error":"REPLAY_RECOVERY_REQUIRED","data":{}}
	var packet: Dictionary = loaded if canonical else {}
	if not canonical and loaded.has("race_proof"):
		var options: Variant = job.get("wire_options",client.race_submission_options())
		if not options is Dictionary or options.size() not in [2,3] or not Client._whole(options.get("path"),0,1) or not options.get("incidents") is bool or (options.size() == 3 and not options.has("result")) or (options.has("result") and not Client._whole(options.result,1,1)):
			return {"ok":false,"status":422,"error":"REPLAY_RECOVERY_REQUIRED","data":{}}
		if not job.has("wire_options"): job.wire_options = options.duplicate(true)
		if not bool(client._capabilities.get("trajectory_verification",false)) or (int(options.path) == 1 and int(client._capabilities.get("race_path_wire_version",0)) < 1):
			await client.request_api("/bootstrap")
			if origin != client.base_url() or owner != str(client.player.get("id","")): return {"ok":false,"status":0,"error":"ACCOUNT_CHANGED","data":{}}
			if not _background_allowed(): return _deferred_background()
			if not bool(client._capabilities.get("trajectory_verification",false)) or (int(options.path) == 1 and int(client._capabilities.get("race_path_wire_version",0)) < 1):
				return {"ok":false,"status":503,"error":"SUBMISSION_SERVER_UPDATE_REQUIRED","data":{}}
		if int(options.get("result",0)) == 1 and int(client._capabilities.get("non_improving_runs_version",0)) != 1:
			return {"ok":false,"status":503,"error":"SUBMISSION_SERVER_UPDATE_REQUIRED","data":{}}
		var claims: Array = loaded.get("claimed_lap_ticks",[]) if int(options.get("result",0)) == 1 else []
		if Client._rounded_lap_mismatch(input_count,loaded.get("rewinds",[]),claims): claims = []
		var encoded: Variant = await client._background(Client._pack_trajectory.bind(input_count,loaded.race_proof,loaded.get("rewinds",[]),loaded.get("ghost",{}),options.incidents,int(options.path) == 1,claims))
		if origin != client.base_url() or owner != str(client.player.get("id","")): return {"ok":false,"status":0,"error":"ACCOUNT_CHANGED","data":{}}
		if not _background_allowed(): return _deferred_background()
		if not encoded is Dictionary or encoded.is_empty(): return {"ok":false,"status":422,"error":"REPLAY_RECOVERY_REQUIRED","data":{}}
		packet = encoded
	if not canonical and not loaded.has("race_proof"):
		if not looked_up:
			if not _background_allowed(): return _deferred_background()
			var recovered: Dictionary = await _lookup_submission(str(job.ticket))
			if origin != client.base_url() or owner != str(client.player.get("id","")): return {"ok":false,"status":0,"error":"ACCOUNT_CHANGED","data":{}}
			if not recovered.ok: return recovered
			if recovered.data.run != null: return {"ok":true,"status":200,"data":recovered.data.run,"error":""}
		var encoded: Variant = await client._background(INPUT_RECOVERY.replay.bind(loaded))
		if origin != client.base_url() or owner != str(client.player.get("id","")): return {"ok":false,"status":0,"error":"ACCOUNT_CHANGED","data":{}}
		if not _background_allowed(): return _deferred_background()
		if not encoded is Dictionary or encoded.is_empty(): return {"ok":false,"status":422,"error":"REPLAY_RECOVERY_REQUIRED","data":{}}
		packet = encoded
	job.submission_schema = packet.schema if not packet.is_empty() else "bmt-trajectory-v1"
	if not _save_pending_job(path,job): return {"ok":false,"status":0,"error":"REPLAY_RECOVERY_REQUIRED","data":{}}
	var queued: Variant = job.get("queued_server_at",0)
	if client.has_method("note_upload_age"): client.note_upload_age(str(job.key),int(queued) if Client._whole(queued,1000000000,9999999999) else 0)
	if client.has_method("note_request_preparation"): client.note_request_preparation(str(job.key),Time.get_ticks_usec()-preparation)
	var response: Dictionary
	if not packet.is_empty():
		# The normalized wire packet owns what remains necessary. Release the
		# larger decoded proof before serialization/network waits overlap a save.
		loaded = {}
		response = await client.request_api("/runs",HTTPClient.METHOD_POST,{"ticket_id":str(job.ticket),"replay":packet},str(job.key),true)
	else: response = await client.submit_run(str(job.ticket),loaded.frames,str(job.key),loaded.get("rewinds",[]),loaded.get("race_proof",{}),loaded.get("ghost",{}))
	if origin != client.base_url() or owner != str(client.player.get("id","")): return {"ok":false,"status":0,"error":"ACCOUNT_CHANGED","data":{}}
	# An original in-flight envelope can win after the first lookup. Its accepted
	# ticket, rather than a replacement key/body, resolves that idempotency race.
	if int(response.get("status",0)) == 409 and int(client._capabilities.get("submission_recovery_version",0)) >= 1:
		var recovered: Dictionary = await _lookup_submission(str(job.ticket))
		if origin != client.base_url() or owner != str(client.player.get("id","")): return {"ok":false,"status":0,"error":"ACCOUNT_CHANGED","data":{}}
		if recovered.ok and recovered.data.run != null: return {"ok":true,"status":200,"data":recovered.data.run,"error":""}
	return response

func _lookup_submission(ticket_id: String) -> Dictionary:
	if int(client._capabilities.get("submission_recovery_version",0)) < 1:
		return {"ok":false,"status":0,"error":"SUBMISSION_SERVER_UPDATE_REQUIRED","data":{}}
	var endpoint: String = "/run-tickets/"+ticket_id.uri_encode()+"/submission"
	if client.has_method("run_read_path"): endpoint = client.run_read_path(endpoint)
	var response: Dictionary = await client.request_api(endpoint,HTTPClient.METHOD_GET,{},"",true)
	if response.ok and not Client.valid_response(endpoint,HTTPClient.METHOD_GET,response.get("data")):
		return {"ok":false,"status":502,"error":"INVALID_RESPONSE","data":{}}
	return response

func invalidate_outbox() -> void:
	# An account/profile transition can expose work from an earlier process.
	# Local queue writes invalidate immediately; idle timer ticks do not.
	var path: String = outbox_path()
	var directory: String = path.get_base_dir().path_join("runs")
	_empty_outboxes.erase(directory)
	_migrated_outboxes.erase(path)
	_recovered_outboxes.erase(directory)

func _background_allowed() -> bool:
	return not background_allowed.is_valid() or bool(background_allowed.call())

func _deferred_background() -> Dictionary:
	return {"ok":false,"status":0,"error":"BACKGROUND_DEFERRED","data":{}}

func flush_outbox() -> void:
	if flushing:
		_flush_again = true
		return
	if not client.signed_in(): return
	if not _background_allowed(): return
	if _empty_outboxes.has(outbox_path().get_base_dir().path_join("runs")): return
	flushing = true
	profile_flush_passes += 1
	await _flush_jobs()
	flushing = false
	changed.emit()
	if _flush_again:
		_flush_again = false
		flush_outbox.call_deferred()

func _wait_for_upload(run_id: String, ticket_id: String, owner: String, origin: String) -> void:
	if str(client.player.get("id","")) != owner or client.base_url() != origin: return
	if not _background_allowed(): return
	var response: Dictionary = await client.wait_for_run(run_id,ticket_id)
	if not is_inside_tree() or str(client.player.get("id","")) != owner or client.base_url() != origin: return
	if response.ok and response.data.status in ["verified","skipped","rejected","failed"]:
		_retry_deadlines[ticket_id] = 0
		await flush_outbox()

func _flush_jobs() -> void:
	if not _migrate_outbox(): return
	var owner: String = str(client.player.get("id",""))
	var origin: String = str(client.base_url())
	var request_scope: String = origin+"/"+owner
	if Time.get_ticks_msec() < int(_flush_deadlines.get(request_scope,0)): return
	var directory: String = outbox_path().get_base_dir().path_join("runs")
	if not await _recover_pending(directory) or str(client.player.get("id","")) != owner or client.base_url() != origin: return
	if not _background_allowed(): return
	var jobs: Array[Dictionary] = _pending_jobs(directory)
	if jobs.is_empty(): return
	var polled: Dictionary = {}
	var ids := PackedStringArray()
	for job: Dictionary in jobs:
		if not job.has("run_id") or job.has("failure") or not _job_ready(job): continue
		var recent: Dictionary = client.recent_run(str(job.ticket)) if client.has_method("recent_run") else {}
		if Client.valid_run(recent) and str(recent.run_id) == str(job.run_id) and recent.status in ["verified","skipped","rejected","failed"]:
			polled[str(job.run_id)] = recent
		else: ids.append("ids="+str(job.run_id).uri_encode())
	var batch: Dictionary = {}
	if not ids.is_empty() and bool(client._capabilities.get("batch_run_status",false)):
		var batch_path: String = "/runs/status?"+"&".join(ids)
		if client.has_method("run_read_path"): batch_path = client.run_read_path(batch_path)
		batch = await client.request_api(batch_path,HTTPClient.METHOD_GET,{},"",true)
		if str(client.player.get("id","")) != owner or client.base_url() != origin: return
		if int(batch.get("status",0)) == 429:
			_pause_flush(request_scope,batch)
			return
		if batch.ok and batch.data.get("items") is Array:
			for item: Variant in batch.data.items:
				if Client.valid_run(item): polled[str(item.run_id)] = item
	var checked: bool = false
	var unavailable: bool = false
	for job: Dictionary in jobs:
		var path: String = str(job._path)
		job.erase("_path")
		if str(client.player.get("id","")) != owner or client.base_url() != origin: break
		if not _background_allowed(): break
		if job.has("done") or not _job_ready(job): continue
		if job.has("failure"):
			if job.get("failure","") != "verifier_unavailable" or not job.get("retryable",false): continue
			if not _reserve_background_write(request_scope): continue
			if not job.has("retry_key"):
				job.retry_key = client.new_operation_key()
				_save_job(path,job)
			var retried: Dictionary = await client.request_api("/runs/"+str(job.run_id)+"/retry",HTTPClient.METHOD_POST,{},str(job.retry_key),true)
			if str(client.player.get("id","")) != owner or client.base_url() != origin: break
			if not retried.ok:
				_delay_job(job,maxi(30,int(retried.get("retry_after",0))),true)
				if str(retried.get("error","")) in ["CONTRACT_UNSUPPORTED","INVALID_REPLAY"]: job.retryable = false
				_save_job(path,job)
				if int(retried.get("status",0)) == 429:
					_pause_flush(request_scope,retried)
					return
				continue
			job.erase("failure")
			job.erase("retry_key")
			_save_job(path,job)
		var response: Dictionary = {}
		if not job.has("run_id"):
			if not _reserve_background_write(request_scope): continue
			response = await _submit_saved(job,path)
			if response.get("error") == "BACKGROUND_DEFERRED": break
			checked = true
			if str(client.player.get("id","")) != owner or client.base_url() != origin: break
			if response.ok and not Client.valid_run(response.get("data")): response = {"ok":false,"status":502,"error":"INVALID_RESPONSE","data":{}}
			if not response.ok:
				unavailable = unavailable or int(response.get("status",0)) >= 500 or response.get("error") == "NETWORK_ERROR"
				_delay_job(job,maxi(15,int(response.get("retry_after",0))),true)
				if int(response.get("status",0)) in [400,403,404,409,410,413,422]:
					job.failure = str(response.error)
					job.rejection_status = int(response.status)
				if job.get("failure") == "RANKED_INPUTS_REQUIRED":
					status = _upload_failure_message(str(job.failure))
				else:
					status = "Score upload pending: "+str(response.get("error","Unavailable"))
				_save_job(path,job)
				if int(response.get("status",0)) == 429:
					_pause_flush(request_scope,response)
					return
				continue
			job.run_id = response.data.run_id
			_save_job(path,job)
			if client.has_method("wait_for_run") and response.data.status in ["queued","verifying"]:
				_wait_for_upload.call_deferred(str(job.run_id),str(job.ticket),owner,origin)
		if not _background_allowed(): break
		if polled.has(str(job.run_id)): response = {"ok":true,"status":200,"data":polled[str(job.run_id)]}
		elif not batch.is_empty() and not batch.ok: response = batch
		elif response.is_empty():
			var run_path: String = "/runs/"+str(job.run_id)
			if client.has_method("run_read_path"): run_path = client.run_read_path(run_path)
			response = await client.request_api(run_path,HTTPClient.METHOD_GET,{},"",true)
		checked = true
		if str(client.player.get("id","")) != owner or client.base_url() != origin: break
		if not response.ok and int(response.get("status",0)) == 404:
			if not _reserve_background_write(request_scope):
				_delay_job(job,5)
				_save_job(path,job)
				continue
			# Reconcile the original ticket/key/content. Never mint a replacement attempt.
			var recovered: Dictionary = await _submit_saved(job,path)
			if recovered.get("error") == "BACKGROUND_DEFERRED": break
			if str(client.player.get("id","")) != owner or client.base_url() != origin: break
			if recovered.ok and Client.valid_run(recovered.get("data")):
				if str(recovered.data.run_id) == str(job.run_id): job.missing_checks = int(job.get("missing_checks",0))+1
				else: job.missing_checks = 0
				job.run_id = recovered.data.run_id
				response = recovered
				if int(job.get("missing_checks",0)) >= 3:
					job.failure = "RESTORE_RECOVERY_REQUIRED"
			else:
				response = recovered
				if int(recovered.get("status",0)) in [403,404,409,410,422]: job.failure = str(recovered.error)
		if response.ok and not Client.valid_run(response.get("data")): response = {"ok":false,"status":502,"error":"INVALID_RESPONSE","data":{}}
		if not response.ok:
			unavailable = unavailable or int(response.get("status",0)) >= 500 or response.get("error") == "NETWORK_ERROR"
			_delay_job(job,maxi(15,int(response.get("retry_after",0))),true)
			_save_job(path,job)
			if int(response.get("status",0)) == 429:
				_pause_flush(request_scope,response)
				return
			continue
		if response.data.status in ["verified","skipped"]:
			if not str(job.get("publish","")).is_empty():
				# Preserve the recorded race and obsolete metadata; accepted race
				# retries cannot create a publication as an implicit side effect.
				job.publication_requires_explicit_request = true
			job.done = true
			status = "Race completed" if response.data.status == "skipped" else "Race verified"
		elif response.data.status in ["rejected","failed"]:
			job.failure = str(response.data.get("failure_code","verification_failed"))
			job.retryable = bool(response.data.get("retryable",false))
			_delay_job(job,30,true)
			status = _upload_failure_message(str(job.failure))
		else:
			_delay_job(job,1 if int(response.data.get("poll_after_ms",2500)) <= 1000 else 3)
			status = "Race uploaded ? awaiting server verification"
		_save_job(path,job)
		if job.get("done",false) and _read(path).get("done",false):
			_retire_replay(job)
			race_verified.emit()
	if checked: run_connection_failed = unavailable

func _reserve_background_write(request_scope: String) -> bool:
	if not _background_allowed(): return false
	if Time.get_ticks_msec() < int(_write_deadlines.get(request_scope,0)): return false
	# Result uploads cost four units. Leave room in the shared account budget
	# for actual race starts, resume operations and player actions.
	_write_deadlines[request_scope] = Time.get_ticks_msec()+5000
	return true

func _pause_flush(request_scope: String, response: Dictionary) -> void:
	# A rate limit applies to the account, so stop the whole batch rather than
	# sending every remaining saved job into the same exhausted budget.
	_flush_deadlines[request_scope] = Time.get_ticks_msec()+maxi(60,int(response.get("retry_after",0)))*1000


func _upload_failure_message(code: String) -> String:
	match code:
		"RANKED_INPUTS_REQUIRED": return "This recording predates ranked input verification. Race again with the updated game."
		"RANKED_TRAJECTORY_REQUIRED": return "This recording is missing the race trajectory. Race again with the updated game."
		"invalid_replay": return "Server replay could not verify this finish. Update/restart the game and race again."
		"verifier_unavailable": return "Verification unavailable · retry later"
		"build_mismatch": return "Verification requires the original game build"
		"Run ticket expired": return "Race ticket expired"
		_: return "Race verification failed"
