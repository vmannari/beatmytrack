extends SceneTree
const Cloud = preload("res://backend/cloud_tracks.gd")
const Client = preload("res://backend/backend_client.gd")
var checks: int = 0
var failures: int = 0

class ReplayInput extends DriverInput:
	var frames: Array = []
	var cursor: int = 0
	func sample() -> DriveFrame:
		var frame := DriveFrame.new()
		if cursor < frames.size():
			frame.steer = int(frames[cursor][0])
			frame.throttle = int(frames[cursor][1])
			frame.brake = int(frames[cursor][2])
			cursor += 1
		return frame

func _initialize() -> void:
	call_deferred("run")
	get_root().ready.connect(func() -> void:
		create_timer(90.0).timeout.connect(func() -> void:
			print("FAIL: cloud integration deadline exceeded")
			quit(1)))

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures += 1
		print("FAIL: "+description)

func settle(cloud: Node) -> void:
	for attempt: int in range(100):
		await cloud.flush_outbox()
		var jobs: Array = (await cloud.upload_history())
		if not jobs.is_empty() and jobs.all(func(job: Dictionary) -> bool: return job.has("done") or job.has("failure")): return
		await create_timer(0.2).timeout
	check(false,"verification completes before deadline: "+cloud.status)

func capture(filename: String) -> void:
	var output: String = OS.get_environment("BMT_CAPTURE_CLOUD")
	if output.is_empty() or DisplayServer.get_name() == "headless": return
	DirAccess.make_dir_recursive_absolute(output)
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(filename+".png")) == OK,"screenshot "+filename)

func creator_trajectory(document: Dictionary) -> Dictionary:
	var track: NativeTrack = TrackCompiler.compile(document)
	track.spawn = Vector2(document.start_line.position[0],document.start_line.position[1])
	track.spawn_heading = PI*0.5-deg_to_rad(float(document.start_line.heading))
	var sim := VehicleSimulation.new(VehicleCatalog.config("compact"))
	sim.reset(track.spawn,track.spawn_heading)
	var witness := TrackSession.new(120,1)
	var trajectory = preload("res://backend/race_proof.gd").new()
	trajectory.capture(sim.state,witness,true)
	var driver := RouteDriver.new()
	for tick: int in range(24000):
		var input: DriveFrame = driver.sample(sim.state,track,sim.config)
		var before: Vector2 = sim.state.position
		sim.step(input,track)
		witness.advance(track,before,sim.state.position,sim.state.route_index,sim.state.track_elevated)
		trajectory.capture(sim.state,witness)
		if witness.finished: break
	check(witness.finished,"creator completes one local ordered lap before Publish")
	return trajectory.recording(witness)

func run() -> void:
	var client := Client.new()
	root.add_child(client)
	client.configure(OS.get_environment("BMT_API_URL"))
	await client.request_api("/bootstrap")
	var cloud := Cloud.new()
	cloud.client = client
	cloud.root_override = "user://cloud_tests_"+TrackLibrary.unique_id()
	root.add_child(cloud)
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("BMT_CLOUD_FIXTURE")))
	var login: Dictionary = await client.development_login("cloud-creator","Cloud Creator",OS.get_environment("BMT_DEV_AUTH_KEY"))
	check(login.ok,"creator signs in")
	var terms: Dictionary = await client.request_api("/community/terms",HTTPClient.METHOD_GET,{},"",true)
	check(terms.ok and (await client.request_api("/community/terms",HTTPClient.METHOD_POST,{"version":terms.data.version,"accepted":true},"",true)).ok,"fixture creator accepts the public sharing rules")
	var publication_document: Dictionary = fixture.document.duplicate(true)
	publication_document.creator = "Cloud Creator"
	var publisher := Cloud.new()
	publisher.client = client
	publisher.root_override = cloud.root_override.path_join("publisher")
	root.add_child(publisher)
	var flow := TrackLifecycle.new()
	flow.cloud = publisher
	flow.library = TrackLibrary.new(publisher.root_override.path_join("drafts"))
	flow.records = LocalRecords.new(publisher.root_override.path_join("records.json"))
	root.add_child(flow)
	check(not flow.stage(publication_document,[],"compact",null,"",creator_trajectory(publication_document)).is_empty(),"native creator lap is saved locally without controls")
	check(await flow.request_publish(publication_document),"explicit Publish submits exact completed creator trajectory")
	for attempt: int in range(100):
		await flow.process_jobs()
		if flow.status_for(publication_document).get("state") == "published": break
		if flow.status_for(publication_document).has("failure"): print(flow.caption(publication_document)); break
		await create_timer(0.1).timeout
	var published: Dictionary = flow.status_for(publication_document)
	check(published.get("state") == "published","native client publishes server-verified local creator lap")
	if published.get("state") != "published":
		print("PUBLICATION_LOCAL_RECOVERY ",JSON.stringify({"state":published.get("state"),"error":flow.last_error,"cloud_error":publisher.last_error}))
		quit(1)
		return
	var version: String = str(published.receipt.version_id)
	check(await flow.request_publish(publication_document) and flow.status_for(publication_document).receipt.version_id == version,"repeated publication uses committed receipt without slot duplication")
	var ticket: Dictionary = await client.race_ticket(version,"compact",Client.new_idempotency_key())
	ticket.data["_race_proof"] = fixture.race_proof
	ticket.data["_race_ghost"] = fixture.ghost
	check(ticket.ok,"creator gets server contract")
	check((await cloud.queue_run_async(ticket.data,fixture.replay.frames)),"ordinary creator race replay durably queued after publication")
	await settle(cloud)
	await cloud.refresh(true)
	check(cloud.entries.size() == 1,"verified publication enters cloud discovery")
	var searched: Dictionary = await client.request_api("/tracks?q=oval&creator=Cloud%20Creator")
	check(searched.ok and searched.data.items.size() == 1,"server combines name and creator search")
	if cloud.entries.is_empty():
		print(cloud.status)
		quit(1)
		return
	var source := TrackLibrary.new(cloud.root_override.path_join("drafts"))
	var catalog := TrackCatalog.new(source)
	var discovery := TrackDiscoveryProvider.new()
	cloud.add_to_catalog(catalog,discovery)
	var entry: Dictionary = catalog.entries[0]
	check(catalog.query({"section":"saved"},[]).size() == 1,"My tracks includes owned cloud versions")
	check(not FileAccess.file_exists(entry.cache_path),"browsing downloads metadata only")
	check(await cloud.download(entry),"selected track downloads and passes content hash")
	var track: NativeTrack = catalog.resolve(entry)
	check(track != null and track.identity == entry.id,"immutable cloud identity survives compilation")
	check(track.content_hash == ticket.data.manifest.track_content_hash,"downloaded document matches pinned race hash")
	# These assertions exercise local name/creator/biome filtering.
	catalog.server_ordered = false
	check(discovery.query(catalog,{"search":"cloud creator","search_kind":2},[]).size() == 1,"creator search uses server-stamped author")
	check(discovery.query(catalog,{"search":"cloud creator","search_kind":1},[]).is_empty(),"name-only search excludes creator matches")
	check(discovery.query(catalog,{"theme":"winter"},[]).is_empty(),"biome filter")
	check(discovery.query(catalog,{"section":"favorites"},[entry.id]).size() == 1,"favorites find immutable versions")
	var creator_vote: Dictionary = await client.rate_track(version,5,Client.new_idempotency_key())
	check(not creator_vote.ok and creator_vote.status == 403,"self-rating rejected")
	var creator_outbox: String = cloud.outbox_path()
	await client.logout()
	await client.development_login("cloud-racer","Cloud Racer",OS.get_environment("BMT_DEV_AUTH_KEY"))
	check(cloud.outbox_path() != creator_outbox,"outbox separated by account")
	var premature: Dictionary = await client.rate_track(version,5,Client.new_idempotency_key())
	check(not premature.ok and premature.status == 403,"unverified rating rejected")
	var race: Dictionary = await cloud.ticket(track)
	check(not race.is_empty(),"cloud race gets compatible contract")
	var game: Node = preload("res://core/game.tscn").instantiate()
	game.initial_track = track
	game.production_mode = true
	game.resume_client = client
	game.resume_ticket_id = str(race.ticket_id)
	root.add_child(game)
	game.set_physics_process(false)
	var input := ReplayInput.new()
	input.frames = fixture.replay.frames
	game.driver = input
	game._physics_process(1.0/120.0)
	check(game.online_frames.is_empty(),"countdown excluded from replay")
	game.countdown_ticks = 0
	game.paused = true
	game._physics_process(1.0/120.0)
	check(game.online_frames.is_empty(),"pause excluded from replay")
	game.paused = false
	# This retained replay predates launch markers. Replay its exact standing
	# start after the countdown/pause checks; current launch behavior has its
	# own canonical tests. Countdown sampling must not consume a fixture frame.
	game.launch_countdown_seen = false
	input.cursor = 0
	for tick: int in range(3600): game._physics_process(1.0/120.0)
	await game.open_rewind()
	check(game.rewind_panel != null and game.rewind_panel.confirm.disabled,"current-position entry cannot spend a signed-in resume")
	for retry: int in range(3):
		if game.rewind_panel.funded or not game.rewind_panel.status.text.contains("DATABASE_UNAVAILABLE"): break
		# The disposable SQLite worker may hold a write lock. Exercise the UI's
		# explicit cancel/retry recovery without granting an unverified allowance.
		game.cancel_rewind()
		await create_timer(0.1).timeout
		await game.open_rewind()
	game.preview_rewind(0)
	for attempt: int in range(100):
		if not game.rewind_panel.confirm.disabled: break
		await create_timer(0.02).timeout # Wait for the actual selection to settle.
	check(not game.rewind_panel.confirm.disabled,"signed-in daily resume offered for a selected past position (funded=%s, busy=%s, selected=%s, slider=%s/%s, status=%s)" % [game.rewind_panel.funded,game.rewind_panel.busy,game.rewind_selected,game.rewind_panel.slider.value,game.rewind_panel.slider.max_value,game.rewind_panel.status.text])
	var resumed_tick: int = game.sim.state.tick
	await game.confirm_rewind()
	check(game.online_rewinds.size() == 1 and resumed_tick == 2400,"actual server authorizes full ten-second rewind")
	input.cursor = resumed_tick
	for tick: int in range(resumed_tick,fixture.replay.frames.size()+RewindReturn.RESUME_TICKS):
		if input.cursor >= fixture.replay.frames.size(): break
		game._physics_process(1.0/120.0)
	check(game.track_session.finished and game.track_session.elapsed_ticks == 12757,"actual game race matches canonical verifier timing")
	check(game.online_frames.size() == fixture.replay.frames.size()+1200,"audit includes original and resumed input segments")
	race["_race_proof"] = game.race_proof.recording(game.track_session)
	race["_race_ghost"] = game.ghost_run.recording("race")
	check((await cloud.queue_run_async(race,game.online_frames,"",game.online_rewinds)),"actual game replay persisted")
	game.restart()
	check(game.online_frames.is_empty(),"retry resets captured inputs")
	game.queue_free()
	await process_frame
	# Simulate controller restart before upload; use the same durable player/server scope.
	var restored := Cloud.new()
	restored.client = client
	restored.root_override = cloud.root_override
	root.add_child(restored)
	await settle(restored)
	check((await restored.upload_history())[-1].get("done",false),"rewind replay survives outbox reload and earns a verified leaderboard result")
	var board: Dictionary = await client.request_api("/track-versions/"+version+"/leaderboard?vehicle_id=compact&limit=1")
	check(board.ok and board.data.population == 2 and board.data.items.size() == 1 and board.data.next_offset == 1,"verified scores paginated per vehicle")
	var other: Dictionary = await client.request_api("/track-versions/"+version+"/leaderboard?vehicle_id=kart")
	check(other.ok and other.data.population == 0,"vehicle boards remain isolated")
	var vote: Dictionary = await client.rate_track(version,4,Client.new_idempotency_key())
	check(vote.ok and vote.data.rating_count == 1,"qualified cloud rating saved")
	var change: Dictionary = await client.rate_track(version,5,Client.new_idempotency_key())
	check(change.ok and change.data.rating_count == 1 and change.data.rating_average == 5,"changing vote preserves one vote per account")
	await cloud.refresh(true)
	cloud.add_to_catalog(catalog,discovery)
	check(catalog.entries[0].rating_average == 5,"aggregate rating refreshed from backend")
	var recovered := Cloud.new()
	recovered.client = client
	recovered.root_override = cloud.root_override
	root.add_child(recovered)
	recovered.load_cached()
	check(recovered.entries.size() == 1,"catalog survives restart")
	var before_url: String = client._base_url
	client._base_url = "http://127.0.0.1:1"
	check(await cloud.download(entry),"cached track works without network")
	client._base_url = before_url
	var file := FileAccess.open(entry.cache_path,FileAccess.WRITE)
	file.store_string("{}")
	file.close()
	check(Cloud.cached_document(entry).is_empty(),"corrupt cached document rejected")
	check(await cloud.download(entry),"corrupt cache repaired from backend")
	var browser := TrackBrowser.new()
	browser.library = source
	browser.records = LocalRecords.new(cloud.root_override.path_join("records.json"))
	browser.catalog = catalog
	browser.discovery = discovery
	browser.cloud = cloud
	browser.state = {}
	browser.selected_track = track
	browser.builtin_ids = BuiltinTracks.ids()
	root.size = Vector2i(1280,720)
	root.add_child(browser)
	browser.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	while browser.loading or cloud.refreshing: await process_frame
	await browser._load_cloud_detail(track)
	browser._open_rating()
	var rating: TrackRating = browser.find_child("TrackRating",true,false)
	while rating.vote_loading: await process_frame
	check(rating.value() == 5 and not rating.locked,"rating control restores server vote and eligibility")
	await rating.choose(4)
	while cloud.refreshing: await process_frame
	check(rating.value() == 4 and cloud.entries[0].rating_average == 4,"rating interaction refreshes public aggregate")
	await rating.choose(5)
	while cloud.refreshing: await process_frame
	check(browser.matches.size() == 1 and browser.matches[0].source == "cloud","Race menu contains backend publications only")
	var rating_dialog: Node = rating
	while rating_dialog != null and not rating_dialog is AcceptDialog: rating_dialog = rating_dialog.get_parent()
	check(rating_dialog is AcceptDialog,"styled rating keeps its owning dialog")
	if rating_dialog != null:
		rating_dialog.call("hide")
		rating_dialog.queue_free()
	await process_frame
	await capture("cloud-library")
	browser._open_scores()
	await create_timer(0.4).timeout
	await capture("cloud-scores")
	browser.queue_free()
	await process_frame
	var app: Node = preload("res://core/app.tscn").instantiate()
	app.records = LocalRecords.new(cloud.root_override.path_join("app/records.json"))
	app.library = TrackLibrary.new(cloud.root_override.path_join("app/tracks"))
	root.add_child(app)
	while not app.startup_complete: await process_frame
	var capabilities: Dictionary = await app.online.client.request_api("/bootstrap")
	check(capabilities.ok and bool(capabilities.data.get("lightweight_race_proofs",false)),"native client negotiates lightweight movement evidence")
	await app.online.client.development_login("cloud-racer","Cloud Racer",OS.get_environment("BMT_DEV_AUTH_KEY"))
	app._account_changed()
	app.cloud.root_override = cloud.root_override
	app.cloud.load_cached()
	app.selected_track = track
	app._show_screen("tracks")
	var integrated: TrackBrowser = app.root_ui.find_child("TrackBrowser",true,false)
	while integrated.loading or app.cloud.refreshing: await process_frame
	await integrated._load_cloud_detail(track)
	while app.online.client._busy: await process_frame
	check(integrated.matches.size() == 1 and integrated.matches[0].source == "cloud","real app exposes one backend track in Race")
	await capture("cloud-menu-1280")
	root.size = Vector2i(960,540)
	await process_frame
	await process_frame
	check(integrated.race_button.get_global_rect().end.y <= root.get_visible_rect().end.y+1,"Race action fits compact viewport: button="+str(integrated.race_button.get_global_rect())+" viewport="+str(root.get_visible_rect()))
	await capture("cloud-menu-960")
	await app._start_race(track,false)
	check(not app.cloud_ticket.is_empty(),"actual app race owns a server ticket before fixture driving")
	game = app.game
	game.set_physics_process(false)
	input = ReplayInput.new()
	input.frames = fixture.replay.frames
	game.driver = input
	game.countdown_ticks = 0
	game.launch_countdown_seen = false
	for tick: int in range(fixture.replay.frames.size()): game._physics_process(1.0/120.0)
	check(not game.race_proof.recording(game.track_session).is_empty(),"actual game captures the completed sparse movement proof")
	var completed_ticket: String = str(app.cloud_ticket.ticket_id)
	app._results()
	while app.cloud.result_saves.jobs.has(completed_ticket): await process_frame
	await settle(app.cloud)
	check(app.cloud.upload_job(completed_ticket).get("done",false),"actual app results queues and verifies that exact completed race")
	var results: RaceResults = app.root_ui.find_child("RaceResults",true,false)
	app._results_continue(results,results.get_parent())
	await process_frame
	var completion: RaceComplete = app.root_ui.find_child("RaceComplete",true,false)
	while completion.standings_busy or app.online.client._busy: await process_frame
	if completion.global_rank.text.is_empty(): print("RESULT_COMPARISON_FIXTURE ",JSON.stringify(completion.last_comparison))
	check(completion.global_rank.text.begins_with("POSITION ") or completion.global_rank.text.begins_with("TOP "),"results continuation displays the actual server comparison position")
	await capture("cloud-results-960")
	app.queue_free()
	await process_frame
	cloud.queue_free()
	restored.queue_free()
	recovered.queue_free()
	client.queue_free()
	await process_frame
	print("Cloud tracks: %d checks, %d failures" % [checks,failures])
	quit(0 if failures == 0 else 1)
