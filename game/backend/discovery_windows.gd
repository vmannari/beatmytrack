extends Node
## V3 cursor windows reserve adjacent cursor coordinates for bounded refetches.
## Presentation uses actual entries only. Eviction rebases fetch coordinates.
signal changed
signal first_page_received(items: Array)
var client: Node
var query: Dictionary = {}
var query_key: String = ""
var origin: String = ""
var generation: int = 0
var total: int = -1 # Local window extent; never an exact remote count.
var cursor: String = ""
var pages: Dictionary = {}
var loading: bool = false
var error: String = ""
var desired_index: int = 0
var _visible_count: int = 0
var last_used: int = 0
var cache_directory: String = ""
var coordinate_shift: int = 0
var has_more: bool = false
var retry_at_msec: int = 0
var failure_count: int = 0
var snapshot_cache = preload("res://backend/menu_snapshot_cache.gd").new()
var preview_dictionary = preload("res://backend/preview_dictionary.gd").new()
const PAGE_SIZE: int = 20
const MAX_PAGES: int = 13

func scope() -> String:
	return str(client.base_url())+"/"+str(client.player.get("id",""))+"/discovery-v3"

func payload(filters: Dictionary, favorites: Array = [], raced: Array = []) -> Dictionary:
	var body: Dictionary = preload("res://backend/discovery_filters.gd").payload(filters,favorites,raced)
	if body.feed == "daily" and int(client.get("_capabilities").get("discovery_daily_version",0)) < 1:
		body.feed = "recommended"
	return body

func begin(filters: Dictionary, favorites: Array = [], raced: Array = [], fresh: bool = false, locate_version: String = "") -> void:
	var body: Dictionary = payload(filters,favorites,raced)
	var key: String = JSON.stringify(body)
	var same_query: bool = key == query_key and origin == scope()
	if same_query and Time.get_ticks_msec() < retry_at_msec: return
	if not same_query:
		retry_at_msec = 0
		failure_count = 0
	if not fresh and same_query and locate_version.is_empty():
		if loading: return
		if total >= 0 and error.is_empty() and Time.get_ticks_msec()-last_used < 60000:
			request_visible(desired_index)
			return
	generation += 1
	client.cancel_public_reads(get_instance_id())
	query = body
	query_key = key
	origin = scope()
	_reset_window()
	snapshot_cache.max_entries = 3
	snapshot_cache.max_age_seconds = 86400
	snapshot_cache.configure(cache_directory.path_join(scope().sha256_text()+".json") if not cache_directory.is_empty() else "",scope())
	var cached: Dictionary = {}
	if locate_version.is_empty():
		cached = snapshot_cache.read(key)
		if not _valid_page(cached) or cached.get("anchored",false):
			cached = {}
		elif not fresh:
			_install(0,cached)
			cursor = "" # Cached cards are a preview; establish a fresh server view.
	await _fetch(0,locate_version,cached)

func _reset_window() -> void:
	total = -1
	cursor = ""
	pages.clear()
	loading = false
	error = ""
	desired_index = 0
	_visible_count = 0
	coordinate_shift = 0
	has_more = false

func _fetch(page_number: int, locate_version: String = "", cached: Dictionary = {}) -> void:
	if loading or query.is_empty() or Time.get_ticks_msec() < retry_at_msec: return
	var body: Dictionary = {}
	var numbers: Array = pages.keys()
	if locate_version.is_empty() and not cursor.is_empty():
		var target: String = ""
		if pages.has(page_number): target = str(pages[page_number].cursor)
		elif not numbers.is_empty() and page_number == int(numbers.max())+1: target = str(pages[int(numbers.max())].next)
		elif not numbers.is_empty() and page_number == int(numbers.min())-1: target = str(pages[int(numbers.min())].previous)
		if target.is_empty(): return
		body.cursor = target
	else:
		body.query = query.duplicate(true)
		if not locate_version.is_empty(): body.locate_version = locate_version
	var preview_capability: Variant = client.get("_capabilities")
	var reusable_previews: bool = preview_capability is Dictionary and int(preview_capability.get("discovery_preview_version",0)) == 1
	if reusable_previews:
		preview_dictionary.configure(cache_directory.path_join("previews") if not cache_directory.is_empty() else "",scope())
		body.preview_cache = true
		body.known_previews = preview_dictionary.known() if page_number == 0 or pages.has(page_number) else []
		if body.has("query") and locate_version.is_empty() and int(preview_capability.get("discovery_card_cache_version",0)) == 1:
			var signature: Variant = cached.get("cards_hash","")
			body.known_cards = signature if signature is String and signature.length() == 64 and signature.lstrip("0123456789abcdef").is_empty() else ""
	loading = true
	var serial: int = generation
	changed.emit()
	var result: Dictionary = await client.request_discovery(body,get_instance_id())
	if serial != generation or origin != scope(): return
	loading = false
	if not result.ok:
		_failed(result)
		changed.emit()
		return
	var data: Variant = result.get("data")
	if reusable_previews and data is Dictionary and not _restore_cards(data,cached):
		# A corrupt/evicted presentation cache cannot make cards unreachable.
		loading = true
		body.known_previews = []
		if body.has("known_cards"): body.known_cards = ""
		result = await client.request_discovery(body,get_instance_id())
		if serial != generation or origin != scope(): return
		loading = false
		if not result.get("ok",false) or not result.get("data") is Dictionary or not _restore_cards(result.data,{}):
			_failed({"status":0})
			changed.emit()
			return
		data = result.data
	if not _valid_page(data):
		_failed({"status":0})
		error = "Could not load this track page. Refresh to retry."
		changed.emit()
		return
	if not locate_version.is_empty():
		if not data.items.any(func(item: Dictionary) -> bool: return item.version_id == locate_version):
			_failed({"status":409})
			changed.emit()
			return
		if not pages.is_empty(): _reset_window()
	elif cursor.is_empty():
		pages.clear()
	_install(page_number,data)
	error = ""
	retry_at_msec = 0
	failure_count = 0
	last_used = Time.get_ticks_msec()
	if data.previous_cursor == null and pages.has(0):
		# The account index reopens the last selection, including a located track.
		# The query cache supplies the first page when browsing from the beginning.
		if locate_version.is_empty() and not data.get("anchored",false): snapshot_cache.remember(query_key,data)
		first_page_received.emit(pages[0].items)
	changed.emit()
	if _visible_count > 0: _prefetch_visible.call_deferred(serial)

func _restore_cards(data: Dictionary, cached: Dictionary) -> bool:
	if not data.has("card_stats"): return preview_dictionary.restore(data)
	if cached.is_empty() or not data.get("cards_hash") is String or data.cards_hash != cached.get("cards_hash"): return false
	if not data.get("items") is Array or not data.items.is_empty(): return false
	var stats: Variant = data.card_stats
	if not stats is Array or stats.is_empty() or stats.size() != cached.items.size(): return false
	for row: Variant in stats:
		if not row is Array or row.size() != 3: return false
		if not preload("res://backend/backend_client.gd")._whole(row[0]) or not preload("res://backend/backend_client.gd")._whole(row[2]): return false
		if row[1] != null and not (row[1] is int or row[1] is float): return false
	data.items = cached.items
	for index: int in range(stats.size()):
		data.items[index].rating_count = stats[index][0]
		data.items[index].rating_average = stats[index][1]
		data.items[index].verified_finishers = stats[index][2]
	data.erase("card_stats")
	return true

func _install(number: int, data: Dictionary) -> void:
	cursor = str(data.page_cursor)
	pages[number] = {"items":data.items.duplicate(true),"cursor":cursor,
		"next":"" if data.next_cursor == null else str(data.next_cursor),
		"previous":"" if data.previous_cursor == null else str(data.previous_cursor),
		"used":Time.get_ticks_msec()}
	while pages.size() > MAX_PAGES:
		var keys: Array = pages.keys()
		var remove: int = int(keys.min()) if number > int(keys.min()) else int(keys.max())
		pages.erase(remove)
	var numbers: Array = pages.keys()
	var low: int = int(numbers.min())
	var target: int = 0 if str(pages[low].previous).is_empty() else 1
	var shift: int = target-low
	var remapped: Dictionary = {}
	for old_number: int in numbers:
		var new_number: int = old_number+shift
		var item: Dictionary = pages[old_number]
		for index: int in range(item.items.size()): item.items[index].discovery_index = new_number*PAGE_SIZE+index
		remapped[new_number] = item
	pages = remapped
	coordinate_shift += shift*PAGE_SIZE
	desired_index = maxi(0,desired_index+shift*PAGE_SIZE)
	var high: int = int(pages.keys().max())
	has_more = not str(pages[high].next).is_empty()
	total = (high+1)*PAGE_SIZE+PAGE_SIZE if has_more else high*PAGE_SIZE+pages[high].items.size()

func _valid_page(data: Variant) -> bool:
	if not data is Dictionary or not data.has_all(["page_cursor","next_cursor","previous_cursor"]): return false
	if data.get("schema","") != "bmt-discovery-page-v3" or not data.get("items") is Array or data.items.size() > PAGE_SIZE: return false
	if data.get("total") != null or not data.get("has_more") is bool or not data.page_cursor is String: return false
	if data.page_cursor.is_empty() or data.page_cursor.length() > 400: return false
	for field: String in ["next_cursor","previous_cursor"]:
		if data.get(field) != null and (not data[field] is String or data[field].is_empty() or data[field].length() > 400): return false
	if bool(data.has_more) != (data.next_cursor != null): return false
	var seen: Dictionary = {}
	for item: Variant in data.items:
		if not item is Dictionary or str(item.get("version_id","")).length() != 36 or str(item.get("content_hash","")).length() != 64 or not item.get("points") is Array: return false
		if not item.get("track_id") is String or str(item.track_id).is_empty() or not item.get("name") is String or not item.get("creator") is String: return false
		if seen.has(item.track_id): return false
		seen[item.track_id] = true
	return true

func _error_message(result: Dictionary) -> String:
	var status: int = int(result.get("status",0))
	if status == 410: return "Refresh tracks to continue this expired list."
	if status == 426: return "Update the game to load tracks."
	if status == 409: return "This track is still updating or is no longer available. Refresh to retry."
	if status == 429 or status == 503: return "Track search is busy. Retry or narrow your filters."
	return "Could not load tracks. Retry when connected."

func _failed(result: Dictionary) -> void:
	error = _error_message(result)
	failure_count = mini(6,failure_count+1)
	var delay_seconds: int = maxi(int(result.get("retry_after",0)),mini(30,1 << (failure_count-1)))
	retry_at_msec = Time.get_ticks_msec()+delay_seconds*1000+randi_range(0,250)

func request_visible(index: int, visible_count: int = 0) -> void:
	desired_index = clampi(index,0,maxi(0,total-1))
	_visible_count = clampi(visible_count,0,PAGE_SIZE*3)
	if loading or total < 0 or not error.is_empty(): return
	if _visible_count > 0:
		_prefetch_visible(generation)
		return
	var number: int = desired_index/PAGE_SIZE
	if not pages.has(number):
		_fetch(number)
		return
	pages[number].used = Time.get_ticks_msec()
	var high: int = int(pages.keys().max())
	var low: int = int(pages.keys().min())
	if number == high and desired_index%PAGE_SIZE >= 8 and not str(pages[high].next).is_empty(): _fetch(high+1)
	elif number == low and low > 0 and desired_index%PAGE_SIZE < 3 and not str(pages[low].previous).is_empty(): _fetch(low-1)

func _prefetch_visible(serial: int) -> void:
	if serial != generation or _visible_count <= 0 or loading or total < 0 or not error.is_empty() or pages.is_empty(): return
	var low: int = int(pages.keys().min())
	var high: int = int(pages.keys().max())
	var reserve: int = clampi(_visible_count*2,PAGE_SIZE,PAGE_SIZE*3)
	# Keep two viewports ahead, including when a wide grid fills several pages.
	# Completion revisits the latest demand; there is only one owned HTTP read.
	if desired_index < low*PAGE_SIZE+reserve and not str(pages[low].previous).is_empty(): _fetch(low-1)
	elif desired_index+_visible_count+reserve >= (high+1)*PAGE_SIZE and not str(pages[high].next).is_empty(): _fetch(high+1)

func entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var numbers: Array = pages.keys()
	numbers.sort()
	for number: int in numbers:
		for item: Dictionary in pages[number].items: result.append(item)
	return result

func entry_at(index: int) -> Dictionary:
	if index < 0: return {}
	var number: int = index/PAGE_SIZE
	if not pages.has(number): return {}
	var offset: int = index%PAGE_SIZE
	return pages[number].items[offset] if offset < pages[number].items.size() else {}

func unavailable_slot(index: int) -> bool:
	return index >= 0 and pages.has(index/PAGE_SIZE) and entry_at(index).is_empty()

func status_text(loaded_count: int) -> String:
	var prefix: String = "Daily picks & more · " if query.get("feed","") == "daily" else ""
	return prefix+"%d tracks loaded%s" % [loaded_count," · more available" if has_more else ""]

func random_entry(exclude: String) -> Dictionary:
	if loading or Time.get_ticks_msec() < retry_at_msec: return {}
	var serial: int = generation
	var body: Dictionary = {"cursor":cursor} if not cursor.is_empty() else {"query":query.duplicate(true)}
	body.exclude = exclude.trim_prefix("cloud_")
	var response: Dictionary = await client.request_discovery(body,get_instance_id(),true)
	if serial != generation or origin != scope(): return {}
	if not response.ok:
		_failed(response)
		changed.emit()
		return {}
	var items: Variant = response.data.get("items")
	if not items is Array or items.is_empty() or not items[0] is Dictionary: return {}
	var chosen: Dictionary = items[0]
	if not chosen.get("version_id") is String or chosen.version_id.length() != 36: return {}
	retry_at_msec = 0
	failure_count = 0
	generation += 1
	client.cancel_public_reads(get_instance_id())
	# The generation fences an intervening prefetch. Keep its last good cards
	# until the server confirms the chosen revision in the replacement window.
	loading = false
	var anchor_serial: int = generation
	await _fetch(0,str(chosen.version_id))
	if anchor_serial != generation or origin != scope() or not error.is_empty(): return {}
	for item: Dictionary in entries():
		if item.version_id == chosen.version_id: return item
	return {}

func _exit_tree() -> void:
	generation += 1
	if is_instance_valid(client): client.cancel_public_reads(get_instance_id())
