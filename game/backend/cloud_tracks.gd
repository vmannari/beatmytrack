extends "res://backend/run_outbox.gd"
## Network/cache work lives outside canonical simulation. Public cache is server scoped;
## durable submissions are additionally scoped to the authenticated player.
const PREPARED_TRACKS = preload("res://backend/prepared_track_cache.gd")
var entries: Array[Dictionary] = []
var refreshing: bool = false
var catalog_url: String = ""
var last_refresh_msec: int = -60000
var _catalog_serial: int = 0
const MAX_CATALOG_ENTRIES: int = 1000
var discovery_pages: Node
var _discovery_filters: Dictionary = {}
var _discovery_favorites: Array = []
var _discovery_raced: Array = []
var _publication_pin: Dictionary = {}

func _init() -> void:
	status = "Cloud tracks have not been refreshed."

func _ready() -> void:
	super._ready()
	if is_instance_valid(client.get("safety")): client.safety.changed.connect(_safety_changed)

func _index_path() -> String:
	# Filtered v3 results can reveal personal favourites/history. Keep the
	# lightweight reopening index under the same account boundary as cursors.
	return cache_root().path_join("index-v3-"+str(client.player.get("id","")).sha256_text()+".json")

func load_cached() -> void:
	if is_instance_valid(discovery_pages):
		discovery_pages.generation += 1
		discovery_pages.query_key = ""
		discovery_pages.total = -1
		discovery_pages.pages.clear()
		client.cancel_public_reads(discovery_pages.get_instance_id())
	_publication_pin.clear()
	_catalog_serial += 1
	catalog_url = str(client.base_url())
	last_refresh_msec = -60000
	entries.clear()
	var cached: Variant = _read(_index_path()).get("entries",[])
	var aliases: Dictionary = _read(cache_root().path_join("aliases.json"))
	if cached is Array:
		for item: Variant in cached:
			if item is Dictionary and _valid_entry(item) and _allowed(item):
				if not aliases.has("_read_error"): aliases["cloud_"+str(item.version_id)] = "cloud_"+str(item.track_id)
				if FileAccess.file_exists(cache_root().path_join(str(item.content_hash)+".json")): _retain_metadata(item)
				if entries.size() < MAX_CATALOG_ENTRIES: entries.append(item)
	if not aliases.has("_read_error"): _write(cache_root().path_join("aliases.json"),aliases)
	status = "Cached cloud catalog · refresh to check for updates"

func _valid_entry(item: Dictionary) -> bool:
	var version: String = str(item.get("version_id",""))
	var hash_value: String = str(item.get("content_hash",""))
	return version.length() == 36 and version.replace("-","").is_valid_hex_number(false) and hash_value.length() == 64 and hash_value.is_valid_hex_number(false) and item.get("points") is Array

func _safety_changed() -> void:
	load_cached()
	changed.emit()
	if client.signed_in(): refresh.call_deferred(true)

func _allowed(entry: Dictionary) -> bool:
	return not is_instance_valid(client.get("safety")) or client.safety.allows(entry)

func retained_entry(identity: String) -> Dictionary:
	var value: Dictionary = _read(cache_root().path_join("retained").path_join(identity.sha256_text()+".json"))
	if value.get("alias") is String:
		value = _read(cache_root().path_join("retained").path_join(str(value.alias).sha256_text()+".json"))
	return entry_from_metadata(value) if _valid_entry(value) and _allowed(value) else {}

func _retain_metadata(metadata: Dictionary) -> bool:
	var directory: String = cache_root().path_join("retained")
	var identity: String = "cloud_"+str(metadata.track_id)
	if metadata.get("_compiled_source_hash","") != metadata.get("content_hash",""):
		for field: String in ["_compiled_hash","_compiled_version","_compiled_engine","_compiled_source_hash"]: metadata.erase(field)
	var previous: Dictionary = _read(directory.path_join(identity.sha256_text()+".json"))
	if previous.get("version_id","") == metadata.get("version_id","") and previous.get("content_hash","") == metadata.get("content_hash",""):
		for key: String in ["_compiled_hash","_compiled_version","_compiled_engine","_compiled_source_hash"]:
			if not metadata.has(key) and previous.has(key): metadata[key] = previous[key]
	var alias_path: String = directory.path_join(("cloud_"+str(metadata.version_id)).sha256_text()+".json")
	var alias: Dictionary = {"alias":identity}
	return (previous == metadata or _write(directory.path_join(identity.sha256_text()+".json"),metadata)) and (_read(alias_path) == alias or _write(alias_path,alias))

static func metadata_track(entry: Dictionary) -> NativeTrack:
	# Presentation only; _start_race must hydrate this before any simulation.
	var track := NativeTrack.new()
	track.identity = str(entry.id)
	track.metadata = {"metadata_only":true,"cloud_entry":entry.duplicate(true),"cloud_version":str(entry.version_id),"cloud_track_id":str(entry.get("track_id","")),"title":str(entry.name),"theme":str(entry.get("theme","pine")),"cloud_creator":str(entry.get("creator",""))}
	for point: Array in entry.get("points",[]): track.route.append(Vector2(point[0],point[1]))
	track._build_route_distance()
	var hint: String = str(entry.get("_compiled_hash",""))
	if hint.length() == 64 and hint.is_valid_hex_number() and entry.get("_compiled_source_hash","") == entry.get("content_hash","") and entry.get("_compiled_version","") == TrackCompiler.VERSION and entry.get("_compiled_engine","") == Engine.get_version_info().string:
		track.content_hash = hint
	return track

func presentation_track(entry: Dictionary) -> NativeTrack:
	var retained: Dictionary = retained_entry(str(entry.id))
	if retained.get("version_id","") == entry.get("version_id","") and retained.get("content_hash","") == entry.get("content_hash",""):
		for field: String in ["_compiled_hash","_compiled_version","_compiled_engine","_compiled_source_hash"]:
			if retained.has(field): entry[field] = retained[field]
	return metadata_track(entry)

func remember_compiled_entry(entry: Dictionary, track: NativeTrack) -> void:
	var metadata: Dictionary = entry.duplicate(true)
	metadata._compiled_hash = track.content_hash
	metadata._compiled_source_hash = entry.content_hash
	metadata._compiled_version = TrackCompiler.VERSION
	metadata._compiled_engine = Engine.get_version_info().string
	_retain_metadata(metadata)

func add_to_catalog(catalog: TrackCatalog, discovery: TrackDiscoveryProvider = null, retained: Array = []) -> void:
	catalog.server_ordered = paged_discovery_available() and is_instance_valid(discovery_pages) and discovery_pages.total >= 0
	catalog.entries = catalog.entries.filter(func(item: Dictionary) -> bool: return item.source != "cloud")
	var available: Array[Dictionary] = entries.duplicate()
	var known: Dictionary = {}
	for item: Dictionary in available: known["cloud_"+str(item.track_id)] = true
	for identity: Variant in retained:
		if catalog.server_ordered: break # Collections are queried globally; do not scan every favorite file per page.
		if known.has(str(identity)): continue
		var saved: Dictionary = retained_entry(str(identity))
		if saved.is_empty() or known.has(str(saved.id)): continue
		available.append(saved)
		known[str(saved.id)] = true
	for item: Dictionary in available:
		if not _allowed(item): continue
		var entry: Dictionary = item.duplicate(true)
		entry.id = "cloud_"+str(item.track_id)
		entry.source = "cloud"
		entry.read_only = true
		entry.owned = str(item.get("creator_id","")) == str(client.player.get("id","")) and client.signed_in()
		entry.theme = TrackTheme.normalized(str(item.get("theme","pine")))
		entry.cache_path = cache_root().path_join(str(item.content_hash)+".json")
		catalog.entries.append(entry)
		if discovery != null:
			discovery.track_stats[entry.id] = {"score":float(item.rating_average) if item.rating_average != null else -1.0,"new":true}
			if item.has("verified_finishers"): discovery.track_stats[entry.id].plays = int(item.verified_finishers)
	if discovery != null: discovery.available = true
	if discovery != null and catalog.server_ordered:
		var active: Dictionary = {}
		for entry: Dictionary in catalog.entries: active[str(entry.id)] = true
		for identity: Variant in discovery.track_stats.keys():
			if str(identity).begins_with("cloud_") and not active.has(str(identity)): discovery.track_stats.erase(identity)

func entry_from_metadata(metadata: Dictionary) -> Dictionary:
	var entry: Dictionary = metadata.duplicate(true)
	entry.id = "cloud_"+str(entry.track_id)
	entry.source = "cloud"
	entry.read_only = true
	entry.owned = str(entry.get("creator_id","")) == str(client.player.get("id","")) and client.signed_in()
	entry.cache_path = cache_root().path_join(str(entry.content_hash)+".json")
	entry.theme = TrackTheme.normalized(str(entry.get("theme","pine")))
	return entry

func news_story_entry(story: Dictionary, cancelled: Callable = Callable()) -> Dictionary:
	# Explicit Race action only. Real news always pins its immutable version;
	# local stories identify an existing authored track without inventing a UUID.
	last_error = ""
	if cancelled.is_valid() and cancelled.call(): return {}
	var version: String = str(story.get("version_id",""))
	if version.is_empty():
		var authoring: String = str(story.get("authoring_id",""))
		if not TrackDocument.valid_id(authoring):
			last_error = "This story's track is no longer available."
			return {}
		var candidates: Array = entries
		var matches: Array = candidates.filter(func(item: Dictionary) -> bool: return item.get("authoring_id","") == authoring and _valid_entry(item))
		if matches.is_empty():
			var response: Dictionary = await client.request_api("/tracks?limit=20&q="+str(story.get("track_name","")).uri_encode())
			if cancelled.is_valid() and cancelled.call(): return {}
			if response.get("ok",false) and response.get("data") is Dictionary and response.data.get("items") is Array:
				for item: Variant in response.data.items:
					if item is Dictionary and item.get("authoring_id","") == authoring and _valid_entry(item): matches.append(item)
		if matches.is_empty():
			last_error = "This track is not available. Connect and try again."
			return {}
		matches.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("version",0)) > int(b.get("version",0)))
		version = str(matches[0].version_id)
	if version.length() != 36 or not version.replace("-","").is_valid_hex_number(false):
		last_error = "This story's track is no longer available."
		return {}
	var response: Dictionary = await client.request_api("/track-versions/"+version.uri_encode())
	if cancelled.is_valid() and cancelled.call(): return {}
	if not response.get("ok",false) or not response.get("data") is Dictionary:
		last_error = "This track could not be opened. Connect and try again."
		return {}
	var metadata: Dictionary = response.data
	if not _valid_entry(metadata) or str(metadata.version_id) != version or metadata.get("state","") != "published" or bool(metadata.get("hidden",false)):
		last_error = "This story's track is no longer available."
		return {}
	if not _allowed(metadata):
		last_error = "This player is blocked. Manage blocked players in Community safety."
		return {}
	return entry_from_metadata(metadata)

func remember_publication(metadata: Dictionary) -> bool:
	if not _retain_metadata(metadata): return false
	_publication_pin = metadata.duplicate(true)
	_publication_pin.discovery_index = 0
	if is_instance_valid(discovery_pages):
		discovery_pages.generation += 1
		discovery_pages.query_key = ""
		discovery_pages.total = -1
		discovery_pages.pages.clear()
		client.cancel_public_reads(discovery_pages.get_instance_id())
	# An older paginated snapshot cannot contain this newly committed revision.
	# Fence outstanding reads and start the next refresh at the newest page.
	_catalog_serial += 1
	last_refresh_msec = -60000
	entries = entries.filter(func(old: Dictionary) -> bool: return str(old.track_id) != str(metadata.track_id))
	entries.append(metadata.duplicate(true))
	while entries.size() > MAX_CATALOG_ENTRIES: entries.pop_front()
	if not _write(_index_path(),{"entries":entries}): return false
	_remember_aliases()
	changed.emit()
	return true

func paged_discovery_available() -> bool:
	return client != null and int(client.get("_capabilities").get("discovery_paging_version",0)) >= 3

func query_discovery(filters: Dictionary, favorites: Array = [], raced: Array = [], fresh: bool = false) -> void:
	_discovery_filters = filters.duplicate(true)
	_discovery_favorites = favorites.duplicate()
	_discovery_raced = raced.duplicate()
	if not paged_discovery_available():
		status = "This game update needs a matching server update to load online tracks."
		refreshing = false
		changed.emit()
		return
	_ensure_discovery_pages()
	discovery_pages.cache_directory = cache_root().path_join("discovery")
	var target: String = str(_publication_pin.get("version_id",""))
	await discovery_pages.begin(filters,favorites,raced,fresh or not target.is_empty(),target)

func _discovery_changed() -> void:
	var loaded: Array[Dictionary] = discovery_pages.entries()
	# The older public index is also useful on the first upgraded app launch.
	# Never carry its cards into a filtered query or a confirmed empty response.
	if not (loaded.is_empty() and discovery_pages.loading and discovery_pages.total < 0 and discovery_pages.query == discovery_pages.payload({})):
		entries = loaded
	if not _publication_pin.is_empty():
		if not discovery_pages.loading and discovery_pages.total >= 0 and discovery_pages.error.is_empty(): _publication_pin.clear()
		else: entries.append(_publication_pin)
	refreshing = discovery_pages.loading
	status = discovery_pages.error if not discovery_pages.error.is_empty() else ("Loading tracks…" if refreshing else "%d tracks" % maxi(0,int(discovery_pages.total)))
	if discovery_pages.error.is_empty() and not refreshing: status = discovery_pages.status_text(loaded.size())
	changed.emit()

func _remember_aliases() -> void:
	var path: String = cache_root().path_join("aliases.json")
	var aliases: Dictionary = _read(path)
	if aliases.has("_read_error"): return
	for entry: Dictionary in entries: aliases["cloud_"+str(entry.version_id)] = "cloud_"+str(entry.track_id)
	_write(path,aliases)

func migrate_record_identities(local: LocalRecords) -> Error:
	var aliases: Dictionary = _read(cache_root().path_join("aliases.json"))
	if aliases.has("_read_error"): return ERR_FILE_CORRUPT
	for entry: Dictionary in entries: aliases["cloud_"+str(entry.version_id)] = "cloud_"+str(entry.track_id)
	for key: String in ["favorites","raced_tracks"]:
		var values: Array = []
		for identity: Variant in local.settings.get(key,[]):
			var stable: String = str(aliases.get(str(identity),identity))
			if stable not in values: values.append(stable)
		local.settings[key] = values
	var last: String = str(local.settings.get("last_track",""))
	if not last.is_empty(): local.settings.last_track = aliases.get(last,last)
	else: local.settings.erase("last_track")
	return local.save_records()

static func cached_document(entry: Dictionary) -> Dictionary:
	var path: String = str(entry.get("cache_path",""))
	if not FileAccess.file_exists(path): path = preload("res://backend/bundled_tracks.gd").path(str(entry.get("content_hash","")))
	if path.is_empty() or not FileAccess.file_exists(path): return {}
	var file := FileAccess.open(path,FileAccess.READ)
	if file == null or file.get_length() > TrackDocument.MAX_BYTES: return {}
	var body: String = file.get_as_text()
	if body.sha256_text() != str(entry.content_hash): return {}
	var doc: Variant = JSON.parse_string(body)
	if not doc is Dictionary or not TrackDocument.validate(doc).is_empty(): return {}
	return doc

func download(entry: Dictionary) -> bool:
	return not (await download_document(entry)).is_empty()

func download_document(entry: Dictionary, cancelled: Callable = Callable()) -> Dictionary:
	if cancelled.is_valid() and cancelled.call(): return {}
	if not _allowed(entry):
		last_error = "This player is blocked. Manage blocked players in Community safety."
		return {}
	var cached: Dictionary = cached_document(entry)
	if not cached.is_empty(): return cached if _retain_metadata(entry) else {}
	var response: Dictionary = await client.request_api("/track-versions/"+str(entry.version_id).uri_encode()+"/document")
	if cancelled.is_valid() and cancelled.call(): return {}
	if not response.ok:
		last_error = "This track is not cached. Connect and retry. " + str(response.error)
		return {}
	var body: String = str(response.get("body",""))
	if body.to_utf8_buffer().size() > TrackDocument.MAX_BYTES or body.sha256_text() != str(entry.content_hash) or not TrackDocument.validate(response.data).is_empty():
		last_error = "Downloaded track failed its integrity check."
		return {}
	var path: String = str(entry.cache_path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file == null:
		last_error = "Not enough writable storage to cache this track."
		return {}
	file.store_string(body)
	file.flush()
	var ok: bool = file.get_error() == OK
	file.close()
	if not ok or DirAccess.rename_absolute(path+".tmp",path) != OK:
		last_error = "The downloaded track could not be saved."
		return {}
	return response.data if _retain_metadata(entry) else {}

static func compile_entry(entry: Dictionary, cancelled: Callable = Callable()) -> NativeTrack:
	var doc: Dictionary = cached_document(entry)
	if doc.is_empty(): return null
	return compile_document(entry,doc,cancelled)

static func compile_document(entry: Dictionary, doc: Dictionary, cancelled: Callable = Callable()) -> NativeTrack:
	if cancelled.is_valid() and cancelled.call(): return null
	# Only an already hash-checked/validated request snapshot enters this path.
	# Independent calls still use compile_entry and check actual cache bytes.
	var key: Array = [str(entry.get("cache_path","")),str(entry.content_hash),TrackCompiler.VERSION]
	var redacted_hash: String = str(entry.get("redacted_track_hash","")) if entry.get("redacted_track_hash") is String else ""
	var canonical_hash: String = str(entry.get("canonical_track_hash","")) if entry.get("canonical_track_hash") is String else ""
	if canonical_hash.is_empty() and entry.get("manifest") is Dictionary: canonical_hash = str(entry.manifest.get("track_content_hash",""))
	if not redacted_hash.is_empty():
		if redacted_hash.length() != 64 or not redacted_hash.is_valid_hex_number() or canonical_hash.length() != 64 or not canonical_hash.is_valid_hex_number(): return null
		key.append(redacted_hash)
		key.append(canonical_hash)
	var track: NativeTrack = PREPARED_TRACKS.restore(key)
	if track == null:
		track = TrackCompiler.compile(doc,{},cancelled)
		if track != null and not redacted_hash.is_empty():
			# The server authorizes a metadata-only redaction and supplies both exact
			# hashes. Verify the redacted compile before retaining the original pin.
			if track.content_hash != redacted_hash: return null
			track.content_hash = canonical_hash
		if track != null: PREPARED_TRACKS.remember(key,track)
	if track != null:
		track.identity = str(entry.id)
		track.metadata["title"] = str(entry.name)
		track.metadata["cloud_version"] = str(entry.version_id)
		track.metadata["cloud_track_id"] = str(entry.track_id)
		track.metadata["cloud_creator"] = str(entry.creator)
		track.metadata["cloud_creator_id"] = str(entry.get("creator_id",""))
	return track

func ticket(track: NativeTrack, creator_test: bool = false, vehicle_id: String = "", attempt_handling: HandlingConfig = null, issued: Dictionary = {}, purpose: String = "race") -> Dictionary:
	_ensure_result_saves()
	if not result_saves.can_start_attempt():
		last_error = "Previous results are waiting for storage. Free space or race offline."
		return {}
	if not client.signed_in(): return {}
	var version: String = str(track.metadata.get("cloud_version",""))
	if version.is_empty(): return {}
	var selected_vehicle: String = VehicleCatalog.selected if vehicle_id.is_empty() else vehicle_id
	var response: Dictionary = {"ok":true,"data":issued} if not issued.is_empty() else await client.race_ticket(version,selected_vehicle,client.new_operation_key(),"creator_test" if creator_test else purpose)
	if not response.ok:
		last_error = str(response.error)
		return {}
	var manifest: Dictionary = response.data.manifest
	# Compiler identity also changes the native track hash. Explain this first,
	# rather than misreporting a client/server rollout gap as a corrupt track.
	var compiler: String = str(manifest.get("compiler_version",""))
	if compiler != TrackCompiler.VERSION:
		var local_revision: int = int(TrackCompiler.VERSION.get_slice("-",2))
		var server_revision: int = int(compiler.get_slice("-",2))
		var numbered_compiler: bool = compiler.begins_with("creator-compiler-") and compiler.trim_prefix("creator-compiler-").is_valid_int()
		if numbered_compiler and server_revision < local_revision:
			last_error = "This game update needs a matching server update before online racing is available."
		elif numbered_compiler and server_revision > local_revision:
			last_error = "The server requires a newer game version. Update the game to race online."
		else:
			last_error = "The game and server versions do not match. Online racing is unavailable until they are updated."
		return {}
	if str(response.data.manifest.track_content_hash) != track.content_hash:
		last_error = "Track differs from the server's race contract."
		return {}
	var engine: Dictionary = Engine.get_version_info()
	var engine_version: String = "%s.%s.%s.%s.%s.%s" % [engine.major,engine.minor,engine.patch,engine.status,engine.build,str(engine.hash).left(9)]
	if str(manifest.get("engine_version","")) != engine_version or int(manifest.get("tick_rate",0)) != VehicleSimulation.TICK_RATE or manifest.get("track_schema") != TrackDocument.SCHEMA or manifest.get("replay_schema") != "bmt-replay-v1" or manifest.get("verifier_version") != "canonical-verifier-1":
		last_error = "The server requires a different verification contract. Update the game or backend."
		return {}
	if not RACE_COMPATIBILITY.physics_matches(str(manifest.physics_version),selected_vehicle) or str(manifest.compiler_version) != TrackCompiler.VERSION or str(manifest.rules_key) != RaceRules.KEY:
		last_error = "The server requires a different game build."
		return {}
	var config: HandlingConfig = attempt_handling if attempt_handling != null else VehicleCatalog.config(selected_vehicle) if creator_test or not vehicle_id.is_empty() else HandlingSelection.config()
	var values: Dictionary = config.snapshot()
	if str(manifest.config_hash) != JSON.stringify(values,"",true).sha256_text():
		last_error = "Selected handling differs from the server's race rules."
		return {}
	response.data["_submit_key"] = client.new_operation_key()
	return response.data

func show_uploads(parent: Node, page: int = 0) -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "Race uploads"
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(600,280)
	dialog.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var owner: String = str(client.player.get("id",""))
	var origin: String = str(client.base_url())
	var jobs: Array[Dictionary] = await upload_history(page)
	if not is_instance_valid(parent) or owner != str(client.player.get("id","")) or origin != str(client.base_url()):
		dialog.free()
		return
	_ensure_result_saves()
	for id: String in result_saves.jobs.keys():
		var entry: Dictionary = result_saves.jobs[id]
		if str(entry.ticket.get("_owner_id","")) != owner or str(entry.ticket.get("_origin","")) != origin: continue
		var row := HBoxContainer.new()
		var label := Label.new()
		label.text = str(entry.error) if not str(entry.error).is_empty() else "Saving recorded result…"
		label.custom_minimum_size.x = 380
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(label)
		row.add_child(MenuStyle.button("Retry saving",func() -> void: result_saves.retry(id)))
		list.add_child(row)
	for job: Dictionary in jobs:
		if job.get("dismissed",false): continue
		var row := HBoxContainer.new()
		list.add_child(row)
		var label := Label.new()
		label.text = "Verified" if job.has("done") else _upload_failure_message(str(job.failure)) if job.has("failure") else "Saved · waiting for verification"
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 380
		row.add_child(label)
		if job.get("failure","") in ["verifier_unavailable","build_mismatch"] and job.has("run_id"):
			var retry := Button.new()
			retry.text = "Retry"
			retry.pressed.connect(func() -> void:
				retry.disabled = true
				var retried: bool = await retry_upload(str(job.ticket))
				if is_instance_valid(label): label.text = "Saved · waiting for verification" if retried else "Retry unavailable · try again later"
				if is_instance_valid(retry): retry.disabled = false)
			row.add_child(retry)
		if job.get("retryable",false):
			var retry := Button.new()
			retry.text = "Retry"
			retry.pressed.connect(func() -> void:
				retry.disabled = true
				await retry_upload(str(job.ticket))
				await flush_outbox()
				dialog.queue_free()
				show_uploads(parent))
			row.add_child(retry)
		if job.has("done") or job.has("failure"):
			var ticket_id: String = str(job.ticket)
			var button := Button.new()
			button.text = "Dismiss"
			button.pressed.connect(func() -> void:
				if dismiss_upload(ticket_id): row.queue_free())
			row.add_child(button)
	if list.get_child_count() == 0:
		var empty := Label.new()
		empty.text = "No race uploads waiting."
		list.add_child(empty)
	if page > 0 or jobs.size() == 100:
		var paging := HBoxContainer.new()
		list.add_child(paging)
		if page > 0: paging.add_child(MenuStyle.button("Previous",func() -> void: dialog.queue_free(); show_uploads(parent,page-1)))
		if jobs.size() == 100: paging.add_child(MenuStyle.button("Next",func() -> void: dialog.queue_free(); show_uploads(parent,page+1)))
	parent.add_child(dialog)
	preload("res://ui/popup_style.gd").watch(dialog)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(660,360))

func refresh(force: bool = false) -> void:
	await query_discovery(_discovery_filters,_discovery_favorites,_discovery_raced,force)

func load_more() -> void:
	if not paged_discovery_available(): return
	_ensure_discovery_pages()
	var numbers: Array = discovery_pages.pages.keys()
	var page: int = 0 if numbers.is_empty() else int(numbers.max())+1
	if page*20 < int(discovery_pages.total): await discovery_pages._fetch(page)

func search(filters: Dictionary, append: bool = false) -> void:
	if append: await load_more()
	else: await query_discovery(filters,_discovery_favorites,_discovery_raced)

func _ensure_discovery_pages() -> void:
	if is_instance_valid(discovery_pages): return
	discovery_pages = preload("res://backend/discovery_windows.gd").new()
	discovery_pages.client = client
	discovery_pages.cache_directory = cache_root().path_join("discovery")
	add_child(discovery_pages)
	discovery_pages.changed.connect(_discovery_changed)
	discovery_pages.first_page_received.connect(func(items: Array) -> void: _write(_index_path(),{"entries":items}))
