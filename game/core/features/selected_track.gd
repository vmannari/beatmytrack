extends Node
## Owns one selected-track preparation through cancellation, download and publication.
const Event = preload("res://race/selected_event.gd")

var _worker: Script:
	get:
		if _worker == null: _worker = load("res://race/selected_track_preparation.gd")
		return _worker
var app: Node
var _job: RefCounted
var _track: NativeTrack
var _browser: WeakRef
var _scope: String = ""
var _navigation: int = 0
var _vehicle: String = ""
var _serial: int = 0
var _generation: int = 0
var _pending: bool = false
var _entry: Dictionary = {}
var _pin: Array = []
var _source: Dictionary = {}
var _queued: bool = false
var _event: Dictionary = {}

func is_preparing() -> bool: return _pending

func cancel() -> void:
	_generation += 1
	if _job != null: _worker.cancel(_job)
	_job = null
	_pending = false
	_track = null
	_browser = null
	_entry = {}
	_pin = []
	_source = {}
	_queued = false
	_event = {}

func daily_event_for(track: NativeTrack) -> Dictionary:
	return _event if _track == track and _event.get("kind","") == "daily" else {}

func prepare_event(kind: String, page: Control, entry: Dictionary, source: Dictionary = {}) -> void:
	if app.screen != kind or not page.is_inside_tree() or is_instance_valid(app.game) or not app.cloud._allowed(entry): return
	if kind == "daily" and page.page_preview: return
	var event_pin: Array = Event.pin(app,kind,page)
	if event_pin.is_empty(): return
	var actual: Dictionary = page.entry if kind == "daily" else app.cloud.entry_from_metadata(app.rivalry.model.tracks[app.rivalry_track].entry)
	if Event.identity(actual) != Event.identity(entry): return
	var old: Dictionary = _event
	if not old.is_empty() and old.kind == kind and old.page.get_ref() == page and old.pin == event_pin and Event.matches(app.selected_track,entry) and _vehicle == VehicleCatalog.selected and _scope == app.lifecycle.scope() and _navigation == app._navigation_generation:
		if _pending or not app.selected_track.metadata.get("metadata_only",false): return
	if app.cloud_starting: return
	cancel()
	_event = {"kind":kind,"page":weakref(page),"pin":event_pin,"due":Time.get_ticks_msec()+Event.SETTLE_MS,"started":false,"expires":Time.get_ticks_msec()+maxi(0,page._ends_at-page._server_now)*1000-(Time.get_ticks_msec()-page._sample_msec) if kind == "daily" else 0}
	app.selected_track = Event.track_for(app,entry)
	_track = app.selected_track
	_browser = weakref(page)
	_scope = app.lifecycle.scope()
	_navigation = app._navigation_generation
	_vehicle = VehicleCatalog.selected
	_entry = entry.duplicate(true)
	_pin = [app.selected_track.identity,app.selected_track.content_hash,app.selected_track.metadata.get("cloud_version",""),entry.get("content_hash","")]
	_source = source
	_pending = true
	if not Event.current(app,_event): cancel()

func prepare_track(track: NativeTrack, browser: TrackBrowser) -> void:
	if app.screen != "tracks" or app.selected_track != track or app.cloud_starting or is_instance_valid(app.game): return
	cancel()
	_track = track
	_browser = weakref(browser)
	_scope = app.lifecycle.scope()
	_navigation = app._navigation_generation
	_vehicle = VehicleCatalog.selected
	_serial = browser._selection_serial
	_entry = track.metadata.get("cloud_entry",{}).duplicate(true)
	_pin = [track.identity,track.content_hash,track.metadata.get("cloud_version",""),track.metadata.get("cloud_entry",{}).get("content_hash","")]
	_pending = true
	var generation: int = _generation
	if obsolete(generation): cancel(); return
	if track.metadata.get("metadata_only",false):
		if app.cloud == null or not app.cloud.has_method("download_document") or _entry.is_empty(): cancel(); return
		_worker.download(weakref(self),generation,app.cloud,_entry)
	else:
		begin_geometry(generation,_entry,{})

func obsolete(generation: int) -> bool:
	if generation != _generation or not app.is_inside_tree() or not _pending: return true
	var event: bool = not _event.is_empty()
	if (not event and app.screen != "tracks") or app._navigation_generation != _navigation or app.lifecycle == null or app.lifecycle.scope() != _scope: return true
	if VehicleCatalog.selected != _vehicle or app.selected_track != _track or _browser == null: return true
	if [app.selected_track.identity,app.selected_track.content_hash,app.selected_track.metadata.get("cloud_version",""),app.selected_track.metadata.get("cloud_entry",{}).get("content_hash","")] != _pin: return true
	if event:
		if not Event.current(app,_event): return true
	else:
		var browser: TrackBrowser = _browser.get_ref()
		if not is_instance_valid(browser) or not browser.is_inside_tree() or browser.page_preview or browser.list_open or browser.selected_track != app.selected_track or browser._selection_serial != _serial: return true
	if not _entry.is_empty() and str(app.selected_track.metadata.get("cloud_version","")) != str(_entry.get("version_id","")): return true
	if app.cloud != null and is_instance_valid(app.online.client.get("safety")) and not app.online.client.safety.allows(_entry): return true
	return false

func begin_geometry(generation: int, entry: Dictionary, source: Dictionary) -> void:
	if obsolete(generation): return
	if _track.metadata.get("metadata_only",false) and source.is_empty():
		cancel(); return
	var layout_ready: bool = _worker.ready_for_job() and _track._race_gates.get("rules_key","") == RaceRules.KEY and _track._race_gates.get("notice_version",0) == TrackSession.NOTICE_LAYOUT_VERSION
	if not _track.metadata.get("metadata_only",false) and not preload("res://track/track_visual_identity.gd").race_roads_need_preparation(_track) and layout_ready:
		cancel(); return
	_entry = entry.duplicate(true)
	_source = source
	_queued = true
	poll()

func poll() -> void:
	if not _pending: return
	if obsolete(_generation): cancel(); return
	if not _event.is_empty() and not _event.started:
		if Time.get_ticks_msec() < int(_event.due) and not app.cloud_starting: return
		_event.started = true
		if _track.metadata.get("metadata_only",false) and _source.is_empty():
			_worker.download(weakref(self),_generation,app.cloud,_entry)
		else: begin_geometry(_generation,_entry,_source)
		return
	if _job == null:
		if _queued and _worker.ready_for_job():
			var generation: int = _generation
			var current: Callable = func() -> bool: return not obsolete(generation)
			_job = _worker.start(_track,_entry,_source,app.get_tree(),app,current)
			_source = {}; _queued = false
		return
	if not _job.done: return
	var job: RefCounted = _job
	_job = null
	var result: Dictionary = job.result if job.result is Dictionary else {}
	job.result = null
	var ready: NativeTrack = result.get("track")
	if ready != null:
		if not result.get("winter_cover",{}).is_empty(): ready.editor_winter_cover = result.winter_cover
		var receipt: Dictionary = result.get("receipt",{})
		if not receipt.is_empty(): preload("res://track/road_mesh_disk_cache.gd").publish_arrays(receipt)
		if ready != _track:
			for property: Dictionary in ready.get_property_list():
				if int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE: _track.set(property.name,ready.get(property.name))
			# Compilation replaces metadata. Keep the validated selection pin for
			# exact event handoff instead of constructing another metadata track.
			_track.metadata["cloud_entry"] = _entry.duplicate(true)
			app.cloud.remember_compiled_entry(_entry,_track)
			app._ensure_track_catalog()
			app.track_catalog.remember_track(_entry,_track)
	else:
		preload("res://track/road_mesh_disk_cache.gd").discard_arrays(result.get("receipt",{}))
	_pending = false
	_track = null
	_browser = null
	_entry = {}
	_pin = []
	_source = {}; _queued = false

func await_ready(track: NativeTrack, loading_id: int, scope: String, navigation: int, starting_screen: String, vehicle: String, selection: NativeTrack) -> bool:
	while _pending and _track == track:
		poll()
		if not _pending: break
		await app.get_tree().process_frame
		if app._race_preparation_changed(loading_id,scope,navigation,starting_screen,vehicle,selection): return false
	return not app._race_preparation_changed(loading_id,scope,navigation,starting_screen,vehicle,selection)

