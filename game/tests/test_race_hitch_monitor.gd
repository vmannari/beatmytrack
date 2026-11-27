extends SceneTree
## Real callbacks and deliberately delayed disposable persistence, no player IO.
const Monitor = preload("res://diagnostics/race_hitch_monitor.gd")
var checks: int = 0
var failures: int = 0
var output: String

class SlowRecords extends LocalRecords:
	var delay_ms: int = 0
	func save_vehicle_conditions(value: Dictionary, _background: bool = false) -> Error:
		if delay_ms > 0:
			OS.delay_msec(delay_ms)
			delay_ms = 0
		settings.vehicle_conditions = value.duplicate(true)
		return OK

class LateCallback extends Node:
	var delay_ms: int = 0
	func _process(_delta: float) -> void:
		if delay_ms > 0:
			var wait_ms: int = delay_ms
			delay_ms = 0
			OS.delay_msec(wait_ms)

func _initialize() -> void: call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: " + message)

func settle_frames(count: int = 5) -> void:
	for index: int in range(count): await process_frame

func run() -> void:
	output = ProjectSettings.globalize_path("res://../build/race-hitch-tests/%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(output)
	var game: Node = load("res://core/game.tscn").instantiate()
	var records := SlowRecords.new()
	records.path = output.path_join("disposable-records.json")
	game.preference_records = records
	game.initial_track = NativeTrack.read("res://resources/tracks/ellipse.json")
	game.production_mode = true
	# Register the probe before the bounded inventory is collected at race startup.
	var bridge_probe := MeshInstance3D.new()
	bridge_probe.name = "DiagnosticBridge"
	bridge_probe.mesh = BoxMesh.new()
	bridge_probe.add_to_group("race_bridge_rendering")
	bridge_probe.hide()
	game.get_node("World").add_child(bridge_probe)
	root.add_child(game)
	var monitor: Node = game.hitch_diagnostics
	monitor.persist_enabled = false
	monitor.log_path = output.path_join("race-callbacks.json")
	check(monitor != null and game.profile_enabled, "automatic capture needs no debug marker, login or server")
	game.countdown_ticks = 0
	game.paused = false
	await settle_frames()
	monitor.events.clear(); monitor.history.clear()
	await settle_frames()
	var late := LateCallback.new()
	late.process_priority = 100
	root.add_child(late)
	late.delay_ms = 1100
	await settle_frames()
	check(not monitor.events.is_empty(), "a late sibling callback outside Game is captured")
	var callback_events: Array = monitor.events.filter(func(event: Dictionary) -> bool: return event.frame.callbacks_ms >= 1000)
	check(not callback_events.is_empty(), "injected late callback is identified among renderer stalls")
	if not callback_events.is_empty():
		var row: Dictionary = callback_events[0].frame
		check(row.frame_ms >= 1000 and row.callbacks_ms >= 1000, "one-second wall-clock stall remains visible despite capped engine delta")
		check(row.stages_ms.process_total < 100, "external stall is distinguished from Game presentation")
		check(callback_events[0].before.size() > 0 and callback_events[0].after.size() > 0, "surrounding frames retained")
	monitor.events.clear()
	game.car_weathering.dirt_amount = 0.15
	records.delay_ms = 180
	game.condition_save_elapsed = 5.0
	await settle_frames()
	check(not monitor.events.is_empty(), "real five-second condition save stall captured")
	var save_events: Array = monitor.events.filter(func(event: Dictionary) -> bool: return event.frame.stages_ms.condition >= 170)
	check(not save_events.is_empty(), "injected save is identified among subsequent renderer stalls")
	if not save_events.is_empty():
		var row: Dictionary = save_events[0].frame
		check(row.stages_ms.condition >= 170 and row.stages_ms.process_total >= 170, "save duration is attributable without including network wait")
		check(row.condition_save_count > 0, "periodic save count recorded")
	check(Monitor._write_snapshot(output.path_join("observed-save.json"), monitor.snapshot()) == OK, "actual injected save evidence retained separately from synthetic stress")
	check(monitor.header.track_hash == game.native_track.content_hash and monitor.header.car == game.vehicle_id, "exact local track and car context recorded")
	check(not monitor.header.has("ticket") and not monitor.header.has("account") and not monitor.header.has("condition"), "diagnostics contain no credential, account or cosmetic snapshot")
	monitor.events.clear()
	game.paused = true
	await settle_frames()
	late.delay_ms = 180
	await settle_frames()
	check(monitor.events.is_empty(), "pause time does not masquerade as a racing freeze")
	game.paused = false
	await settle_frames()
	monitor._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	late.delay_ms = 180
	await settle_frames()
	monitor._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await settle_frames()
	check(monitor.events.is_empty(), "focus loss and resume do not create false hitches")
	monitor.set_process(false)
	monitor.console_enabled = false
	monitor.events.clear(); monitor.history.clear()
	for index: int in range(100):
		monitor.observe({"frame_ms": 100.0 + index, "tick": index, "countdown_ticks": 0}, true)
	check(monitor.events.size() == Monitor.MAX_EVENTS and monitor.history.size() == Monitor.HISTORY_FRAMES and monitor.dropped_events == 92, "events and frame history have hard bounds")
	check(monitor.events.all(func(event: Dictionary) -> bool: return event.frame.frame_ms >= 192), "full buffer retains worst hitches")
	for index: int in range(40): monitor.observe({"frame_ms": 8.0, "tick": 100 + index}, false)
	check(monitor.events.all(func(event: Dictionary) -> bool: return event.after.size() == Monitor.AFTER_FRAMES), "post-event capture has a hard bound")
	var payload: Dictionary = monitor.snapshot()
	monitor.events.clear()
	check(payload.events.size() == Monitor.MAX_EVENTS, "writer snapshot is detached from live event state")
	check(Monitor._write_snapshot(monitor.log_path, payload) == OK, "atomic local JSON capture written")
	var readback: Variant = JSON.parse_string(FileAccess.get_file_as_string(monitor.log_path))
	check(readback is Dictionary and readback.events.size() == Monitor.MAX_EVENTS and not FileAccess.file_exists(monitor.log_path + ".tmp"), "persisted log round-trips with no unfinished temporary")
	var unrelated := FileAccess.open(output.path_join("unrelated.txt"), FileAccess.WRITE)
	unrelated.store_string("keep"); unrelated.close()
	for index: int in range(12):
		check(Monitor._write_snapshot(output.path_join("race-retention-%02d.json" % index), payload) == OK, "bounded retention write %d" % index)
	var log_count: int = 0
	for filename: String in DirAccess.get_files_at(output):
		if filename.begins_with("race-") and filename.ends_with(".json"): log_count += 1
	check(log_count == Monitor.MAX_FILES and FileAccess.file_exists(output.path_join("unrelated.txt")), "rotation keeps eight diagnostic files and preserves other files")
	monitor.events = payload.events
	monitor.persist_enabled = true
	monitor.flush_async()
	var deadline: int = Time.get_ticks_msec() + 5000
	while monitor._thread != null and Time.get_ticks_msec() < deadline:
		monitor._reap_writer()
		await process_frame
	check(monitor._thread == null and monitor._saved_revision == monitor._revision, "asynchronous persistence completes without blocking a racing callback")
	game.set_physics_process(false)
	var state_before: Dictionary = RewindHistory.properties(game.sim.state)
	monitor.events.clear()
	monitor._previous_frame_us = 8000
	monitor._last_usec = Time.get_ticks_usec() - 60000
	monitor._process(0.0)
	check(monitor.events.size() == 1, "an isolated 60 ms driving frame is retained")
	monitor._last_usec = Time.get_ticks_usec() - 60000
	monitor._process(0.0)
	check(monitor.events.size() == 1, "a steady 60 ms cadence does not create an event per frame")
	game._process(0.0)
	game.sand_dust.tyre_emitters[0].emitting = true
	game.sand_dust.spray_emitters[1].emitting = true
	monitor._render_next_usec = 0
	monitor._sample_render_context(Time.get_ticks_usec())
	monitor._last_usec = 0
	monitor._process(0.0)
	check(monitor.latest.effects.tyre_emitters_active_mask == 1 and monitor.latest.effects.spray_emitters_active_mask == 2, "individual cloud and spray activation is identifiable")
	check(monitor.header.render_items.size() > 0 and monitor.header.render_items.size() <= monitor.MAX_RENDER_ITEMS and monitor.latest.previous_render_context.candidate_ids.size() <= monitor.MAX_RENDER_ITEMS, "render inventory and frustum candidates stay bounded")
	check(monitor.header.render_items.all(func(item: Dictionary) -> bool: return item.shader_rids.size() <= 4 and item.shader_sources.size() <= 4), "shader identity and original source descriptions retain the four-role bound")
	check(monitor.latest.night_preparation.contexts == 0 and not monitor.latest.night_preparation.drawn, "capture reports when Night lighting contexts have not been prepared")
	check(monitor.latest.previous_render_context.sampling_ms >= 0 and monitor.latest.previous_render_context.width > 0 and monitor.latest.motion.jump_height == game.sim.state.jump_height, "render context and jump state are observed")
	bridge_probe.global_position = game.camera.global_transform * Vector3(0, 0, -10)
	bridge_probe.show()
	monitor._render_next_usec = Time.get_ticks_usec() + 200000
	monitor._pre_draw()
	var first_bridge: Dictionary = monitor._bridge_context
	check(first_bridge.candidate_ids.size() == 1 and first_bridge.first_candidate_ids.size() == 1, "first bridge candidate is sampled immediately before drawing")
	monitor._pre_draw()
	check(monitor._bridge_context.sample_wall_ms >= first_bridge.sample_wall_ms and monitor._bridge_context.first_candidate_ids.is_empty(), "bridge sampling refreshes inside the 200 ms world-sampling window")
	monitor._process(0.0)
	check(monitor.latest.previous_bridge_context == monitor._bridge_context and monitor.latest.bridge_preparation.meshes == 0, "bridge context and covered preparation markers accompany the measured interval")
	check(monitor.latest.completed_laps == game.track_session.completed_laps, "hitch context follows the race lap counter")
	bridge_probe.free()
	monitor.events.clear(); monitor.history.clear()
	monitor.observe(monitor.latest, true)
	var pending_capture: Dictionary = monitor._capture_for_writer()
	monitor.observe(monitor.latest, false)
	check(pending_capture.events[0].after.is_empty() and monitor.events[0].after.size() == 1, "later frames cannot modify an in-flight log revision")
	monitor.events.clear(); monitor.history.clear()
	for index: int in range(80): monitor.history.append(monitor.latest)
	for index: int in range(monitor.MAX_EVENTS):
		monitor.events.append({"frame": monitor.latest, "before": monitor.history.slice(0,monitor.HISTORY_FRAMES), "after": monitor.history.slice(0,monitor.AFTER_FRAMES)})
	var full: Dictionary = monitor.snapshot()
	check(full.render_contexts.size() == 1 and full.events[0].frame.render_context_id == 0 and full.dropped_render_contexts == 0, "repeated frame contexts serialize once without losing their association")
	check(JSON.stringify(full).to_utf8_buffer().size() <= monitor.MAX_FILE_BYTES, "full eight-event actual-frame capture fits the existing storage cap")
	check(monitor.latest.has("previous_render_context"), "serialization never rewrites the live sampled frame")
	check(RewindHistory.properties(game.sim.state) == state_before, "observer never advances canonical state")
	late.free()
	game.free()
	print("RACE_HITCH_TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
