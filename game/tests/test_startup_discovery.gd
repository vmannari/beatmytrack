extends "res://tests/test_discovery_pages.gd"
## Startup cards remain visible while independent, scoped refreshes are held.

class CachedClient extends PagedClient:
	var reject_cache_once: bool = false
	func request_discovery(body: Dictionary, owner: int, random_choice: bool = false) -> Dictionary:
		var result: Dictionary = await super.request_discovery(body,owner,random_choice)
		if body.has("known_cards") and not result.data.items.is_empty():
			var signature: String = JSON.stringify(result.data.items).sha256_text()
			result.data.cards_hash = signature
			if body.known_cards == signature:
				var stats: Array = []
				for _item: Dictionary in result.data.items: stats.append([2,4.5,15])
				if reject_cache_once:
					stats.pop_back()
					reject_cache_once = false
				result.data.card_stats = stats
				result.data.items = []
		return result

func run() -> void:
	root.size = Vector2i(1280,720)
	root.theme = MenuStyle.theme()
	folder = "user://startup_discovery_"+TrackLibrary.unique_id()
	var client := CachedClient.new()
	root.add_child(client)
	client.configure("http://127.0.0.1:1")
	client._capabilities = {"discovery_paging_version":3,"discovery_preview_version":1,"discovery_card_cache_version":1}
	client.document = TrackDocument.from_builtin(NativeTrack.read("res://resources/tracks/ellipse.json"))
	client.hash_value = JSON.stringify(client.document).sha256_text()
	var cloud := Cloud.new()
	cloud.client = client
	cloud.root_override = folder.path_join("cloud")
	root.add_child(cloud)
	cloud.load_cached()
	var app: Node = load("res://core/app.gd").new()
	app.online = preload("res://backend/account_controller.gd").new()
	app.online.client.free()
	app.online.client = client
	app.add_child(app.online)
	app.cloud = cloud
	app.records = LocalRecords.new(folder.path_join("records.json"))
	client.hold_once = true
	app._prefetch_discovery()
	check(cloud.discovery_pages.loading and cloud.discovery_pages.total == -1,"cold startup remains unresolved while first page is held")
	var browser := TrackBrowser.new()
	browser.library = TrackLibrary.new(folder.path_join("drafts"))
	browser.records = LocalRecords.new(folder.path_join("records.json"))
	browser.catalog = TrackCatalog.new(browser.library)
	browser.selected_track = NativeTrack.read("res://resources/tracks/ellipse.json")
	browser.cloud = cloud
	browser.state = {}
	root.add_child(browser)
	MenuStyle.fill(browser)
	await process_frame
	await process_frame
	check(client.requests.size() == 1,"startup preload and opening Free Race share one pending request")
	app._prefetch_discovery()
	check(client.requests.size() == 1,"account/startup notifications coalesce discovery before menu activation")
	check(not _text(browser).contains("No tracks found"),"first unresolved frame never claims no tracks exist")
	check(_text(browser).contains("Loading tracks"),"uncached discovery uses the existing loading area")
	await _capture("cold-start-loading")
	client.release_read.emit()
	await settle(cloud.discovery_pages)
	check(browser.grid.get_child_count() > 0 and browser.grid.get_child(0) is TrackTile,"response replaces the loading control with real track cards")
	check(not _text(browser).contains("Loading tracks") and not _text(browser).contains("No tracks found"),"no stale empty-state control survives the page response")
	var first: Dictionary = cloud.discovery_pages.entry_at(0).duplicate(true)
	var first_cursor: String = cloud.discovery_pages.pages[0].cursor
	browser.queue_free()
	app.free()
	cloud.queue_free()
	await process_frame
	# Fresh adapter/app process: cached page is usable before the first reply.
	var reopened := Cloud.new()
	reopened.client = client
	reopened.root_override = folder.path_join("cloud")
	root.add_child(reopened)
	reopened.load_cached()
	client.hold_once = true
	var before: int = client.requests.size()
	reopened.query_discovery({})
	check(reopened.discovery_pages.total == 40 and reopened.discovery_pages.loading,"restart restores the cached local extent while fetching a fresh page")
	check(JSON.parse_string(JSON.stringify(reopened.discovery_pages.entry_at(0))) == JSON.parse_string(JSON.stringify(first)),"restart exposes every cached metadata value immediately after its JSON round trip")
	check(not client.requests[-1].has("cursor"),"restart never reuses the cached server cursor")
	check(str(client.requests[-1].get("known_cards","")).length() == 64,"restart sends its cached card signature")
	reopened.query_discovery({})
	check(client.requests.size() == before+1,"duplicate startup requests are coalesced even with cached cards")
	var warm := TrackBrowser.new()
	warm.library = browser.library if is_instance_valid(browser) else TrackLibrary.new(folder.path_join("drafts"))
	warm.records = LocalRecords.new(folder.path_join("records.json"))
	warm.catalog = TrackCatalog.new(warm.library)
	warm.selected_track = NativeTrack.read("res://resources/tracks/ellipse.json")
	warm.cloud = reopened
	warm.state = {}
	root.add_child(warm)
	MenuStyle.fill(warm)
	await process_frame
	await process_frame
	check(warm.grid.get_child(0) is TrackTile,"first reopened menu frames have their cached cards")
	check(not _text(warm).contains("No tracks found") and not _text(warm).contains("Loading tracks"),"warm cards need no loading or false-empty caption")
	await _capture("warm-start-cards")
	client.release_read.emit()
	await settle(reopened.discovery_pages)
	var updated: Dictionary = reopened.discovery_pages.entry_at(0)
	check(updated.get("verified_finishers") == 15 and updated.get("rating_average") == 4.5,"restart reuses cached cards with current statistics")
	check(updated.get("version_id") == first.version_id and reopened.discovery_pages.pages[0].cursor != first_cursor,"cached first page takes the current server cursor")
	before = client.requests.size()
	client.reject_cache_once = true
	await reopened.query_discovery({},[],[],true)
	check(client.requests.size() == before+2 and client.requests[-1].get("known_cards") == "" and reopened.discovery_pages.entry_at(0).get("version_id") == first.version_id,"incomplete cached reply retries once with full cards")
	client.hold_once = true
	reopened.query_discovery({"search":"does-not-exist"})
	await process_frame
	check(not _text(warm).contains("No tracks found"),"new filtered query cannot claim emptiness before its response")
	check(reopened.entries.is_empty(),"cached default cards never appear in a different filtered query")
	client.release_read.emit()
	await settle(reopened.discovery_pages)
	check(reopened.discovery_pages.total == 0,"server-confirmed empty query is retained as empty")
	# Match the UI's applied query and expose its confirmed empty state.
	warm.state = {"search":"does-not-exist"}
	warm._refresh()
	check(_text(warm).contains("No tracks found"),"only the completed empty query shows No tracks found")
	await _capture("confirmed-empty-search")
	client.player = {"id":"another-account"}
	client.hold_once = true
	reopened.query_discovery({})
	check(reopened.discovery_pages.total == -1 and reopened.discovery_pages.pages.is_empty(),"another account cannot hydrate the previous scoped page")
	check(client.requests[-1].get("known_cards") == "","another account starts without a card signature")
	client.release_read.emit()
	await settle(reopened.discovery_pages)
	warm.queue_free()
	reopened.queue_free()
	client.queue_free()
	await process_frame
	print("STARTUP_DISCOVERY: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func _text(node: Node) -> String:
	if node is CanvasItem and not node.is_visible_in_tree(): return ""
	var result: String = node.text if node is Label else ""
	for child: Node in node.get_children(): result += "\n"+_text(child)
	return result

func _capture(label: String) -> void:
	var destination: String = OS.get_environment("BMT_STARTUP_EVIDENCE")
	if destination.is_empty() or DisplayServer.get_name() == "headless": return
	DirAccess.make_dir_recursive_absolute(destination)
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(destination.path_join(label+".png")) == OK,"capture "+label)
