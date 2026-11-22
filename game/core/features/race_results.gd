extends Node
## Race result presentation and post-result menu composition.
const RaceLoading = preload("res://ui/race_loading.gd")
const DailyPreparation = preload("res://race/daily_start_preparation.gd")

func run_daily_results(app: Node) -> void:
	if app.game.has_node("DailyResults"): return
	var request: Dictionary = app.game.get_meta("daily_request",{})
	var result_saved: bool = preload("res://persistence/daily_progress.gd").commit(app.game.preference_records,int(request.get("day",-1)),str(request.get("version_id","")),str(app.game.vehicle_id),app.game.track_session,app.game.daily_elimination)
	app._telemetry_race_finished = true
	if app.client_quality != null: app.client_quality.finish_race("finished")
	if app.product_telemetry != null: app.product_telemetry.set_transport_allowed(true)
	app.game.hud.hide()
	var layer = CanvasLayer.new()
	layer.name = "DailyResults"
	layer.layer = 20
	app.game.add_child(layer)
	var panel = preload("res://ui/daily_elimination_results.gd").new()
	panel.rules = app.game.daily_elimination
	panel.session = app.game.track_session
	panel.result_saved = result_saved
	panel.ticket_id = str(app.cloud_ticket.get("ticket_id",""))
	panel.client = app.online.client
	panel.cloud = app.cloud
	panel.day = int(request.get("day",-1))
	panel.version = str(request.get("version_id",""))
	panel.vehicle = str(app.game.vehicle_id)
	panel.track_name = str(app.game.native_track.metadata.get("name","Track of the Day"))
	panel.theme_id = str(app.game.native_track.metadata.get("theme","pine"))
	panel.retry_requested.connect(app._retry_race)
	panel.return_requested.connect(func() -> void:
		if not app.cloud_ticket.is_empty():
			app._save_result_upload(app.game,app.cloud_ticket,app.game.online_frames,"",app.game.online_rewinds)
			if not app.cloud_ticket.is_empty(): return
		app._leave_race())
	layer.add_child(panel)
	if not app.cloud_ticket.is_empty() and app.game.attempt_evidence.eligible(app.game.race_proof):
		app._save_result_upload(app.game,app.cloud_ticket,app.game.online_frames,"",app.game.online_rewinds)

func run_results(app: Node) -> void:
	if not is_instance_valid(app.game) or not app.game.preparation_complete: return
	if app.game.daily_elimination != null:
		app._daily_results()
		return
	var result_records: LocalRecords = app.game.get("preference_records")
	var session: TrackSession = app.game.get("track_session")
	var track: NativeTrack = app.game.get("native_track")
	var total: float = session.race_time_seconds()
	var clean: bool = not bool(app.game.get("attempt_practice")) and not app.returning_to_editor
	if app._result_game_id == app.game.get_instance_id(): return
	app._result_game_id = app.game.get_instance_id()
	if clean and session.finished and app.race_ad_breaks != null: app.race_ad_breaks.record_finish()
	if app.client_quality != null: app.client_quality.finish_race("finished")
	app._telemetry_race_finished = true
	app._telemetry_observe("race_finished",app._telemetry_track_properties(track,"finished"))
	if app.product_telemetry != null: app.product_telemetry.set_transport_allowed(true)
	var local_result_notice: String = ""
	if session.finished and not app.cloud_ticket.is_empty() and (not clean or not app.game.attempt_evidence.eligible(app.game.race_proof)):
		# Incomplete/practice evidence cannot be retried into a valid upload. It
		# must not strand Challenge Continue behind an impossible save admission.
		local_result_notice = "Recording limit reached. This race cannot enter online standings." if not app.game.attempt_evidence.eligible(app.game.race_proof) else "This practice run cannot enter online standings."
		app.cloud_ticket = {}
		app.challenge_seed = {}
		if app.challenge_racing:
			app.challenges.result_ticket = ""; app.challenges.result_state = ""; app.challenges.outcome = {}; app.challenges.error = local_result_notice
		if app.rivalry_racing:
			app.rivalry.result_ticket = ""; app.rivalry.result_state = ""; app.rivalry.error = local_result_notice
	var online_queued: bool = clean and session.finished and not app.cloud_ticket.is_empty() and app.game.attempt_evidence.eligible(app.game.race_proof)
	var challenge_source_ticket: String = str(app.cloud_ticket.get("ticket_id",""))
	var finished_challenge: Dictionary = app._challenge_finished_context(track,total,session.completed_laps,challenge_source_ticket,str(app.game.get("vehicle_id"))) if online_queued else {}
	if app.challenge_racing and online_queued:
		app.challenges.begin_result(challenge_source_ticket)
		app.challenges.poll_result()
	if not app.challenge_seed.is_empty():
		app.challenge_seed.ticket_id = challenge_source_ticket
		app.challenge_seed.finished = finished_challenge.duplicate(true)
	if app.rivalry_racing:
		app.rivalry_result_pending = online_queued
		# Verification runs behind the normal PB/lap summary until Continue.
		app.rivalry_section = "race_results"
		if online_queued: app.rivalry.model.preview_result(app.rivalry_track,session.elapsed_ticks,total)
		else: app.rivalry.model.last_result = {"ms":roundi(total*1000.0)}
		if online_queued: app.rivalry.poll_result()
	var previous: float = result_records.best_for(track, app.game.get("handling"))
	var first_reward_track: bool = track.identity not in result_records.settings.get("raced_tracks",[])
	if app.rivalry_racing:
		app.rivalry_race_details = {"previous":previous,"clean":clean and session.finished,
			"laps":session.completed_laps,"distance_m":track.route_length*session.completed_laps,
			"theme":str(track.metadata.get("theme","pine")),"route":track.route.duplicate()}
	GameSoundtrack.instance().results_feedback(previous - total if previous > 0.0 else 0.0, clean and session.finished)
	var previous_lap: float = float(result_records.records.get(result_records.key_for(track,app.game.get("handling")),{}).get("flying_ms",0))/1000.0
	var result_data: RaceResultData = RaceResultData.build(track,session.lap_times,app.game.get("lap_telemetry"),bool(app.game.get("attempt_practice")))
	var flying: float = 0.0
	for i: int in range(1,session.lap_times.size()):
		if flying == 0 or session.lap_times[i] < flying: flying = session.lap_times[i]
	var incident_free: bool = app.game.sim.state.collision_count == 0 and result_data.laps.size() == RaceRules.LAPS
	for lap: Dictionary in result_data.laps:
		if lap.get("samples",[]).is_empty() or not lap.get("events",[]).is_empty() or lap.get("events_truncated",false): incident_free = false
	var reward_facts: Dictionary = {"complete":clean and session.finished,"total":total,"previous":previous,"previous_lap":previous_lap,"flying":flying,"incident_free":incident_free,"first_track":first_reward_track,"track_id":track.identity}
	var saved: bool = not clean
	if clean:
		AchievementProgress.race(result_records,track,str(app.game.get("vehicle_id")),session.lap_times,reward_facts)
		saved = result_records.record(track, app.game.get("handling"), total, session.lap_times) == OK
	if clean and saved:
		var ghost_error: Error = app.game.save_personal_ghost()
		if ghost_error != OK: app.pending_menu_notice = "Best time saved. Could not save its local ghost."
	(app.game.get("hud") as PlaygroundHUD).hide()
	# The summary replaces the menu children. Retire their references before
	# Continue or a background result update can revisit the previous page.
	if app.screen == "rivalry" and is_instance_valid(app.content): app._remember_rivalry_standings(app.content)
	app._stop_menu_page_motion()
	if is_instance_valid(app._retained_garage) and app.root_ui.is_ancestor_of(app._retained_garage): app._park_garage()
	app._park_rivalry_page(app.root_ui)
	app.menu_neighbors.clear()
	app.content = null
	app.menu_body = null
	app.menu_body_slot = null
	app.menu_body_backgrounds.clear()
	app._race_menu_visible(true)
	for child: Node in app.root_ui.get_children():
		app.root_ui.remove_child(child)
		child.queue_free()
	var background = ColorRect.new()
	background.color = Color.WHITE
	var blur = ShaderMaterial.new()
	blur.shader = preload("res://ui/results_backdrop.gdshader")
	background.material = blur
	MenuStyle.fill(background)
	app.root_ui.add_child(background)
	var center = MarginContainer.new()
	MenuStyle.fill(center)
	for side: String in ["left","right"]: center.add_theme_constant_override("margin_"+side,32)
	for side: String in ["top","bottom"]: center.add_theme_constant_override("margin_"+side,16)
	app.root_ui.add_child(center)
	app._apply_editor_safe_area(center)
	center.resized.connect(app._apply_editor_safe_area.bind(center))
	var panel = RaceResults.new()
	panel.circuit = app.track_title(track)
	panel.vehicle_name = VehicleCatalog.title(app.game.vehicle_id)
	panel.total = total
	panel.previous = previous
	panel.best = result_records.best_for(track,app.game.get("handling"))
	panel.laps = session.lap_times.duplicate()
	panel.clean = clean
	panel.saved = saved
	panel.verification_notice = local_result_notice
	panel.editor = app.returning_to_editor
	panel.challenge_active = app.challenge_racing or app.challenge_practice or not app.challenge_seed.is_empty()
	panel.challenge_available = online_queued and not app.returning_to_editor and not panel.challenge_active
	panel.challenge_requested.connect(func() -> void:
		app._create_challenge_dialog(str(finished_challenge.entry.version_id),str(finished_challenge.vehicle_id),challenge_source_ticket,604800,finished_challenge,0,{},true))
	panel.result = result_data
	panel.set_meta("reward_facts",reward_facts)
	panel.set_meta("reward_ticket",challenge_source_ticket)
	panel.set_meta("coin_receipt",{"status":"pending" if online_queued else "unavailable","amount":0,"rows":[]})
	panel.continue_requested.connect(app._results_continue.bind(panel,center))
	panel.retry_requested.connect(app._retry_race)
	panel.return_requested.connect(app._leave_race)
	if bool(app.game.get_meta("tutorial_lesson",false)):
		var lesson_scroll = ScrollContainer.new()
		lesson_scroll.name = "TutorialResultScroll"
		lesson_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		center.add_child(lesson_scroll)
		lesson_scroll.add_child(panel)
	else: center.add_child(panel)
	if track.metadata.has("cloud_version"):
		var online_status = Label.new()
		online_status.name = "CloudRunStatus"
		online_status.text = "Could not connect to the server. We'll retry automatically."
		if not app.game.attempt_evidence.eligible(app.game.race_proof): online_status.text = "Saved locally. This attempt exceeds the online recording limit." if clean and saved else "Online recording limit reached. Restart for a verified result."
		online_status.visible = (online_queued and app.cloud.run_connection_failed) or not app.game.attempt_evidence.eligible(app.game.race_proof)
		panel.add_child(online_status)
		if online_queued:
			var update_status: Callable = func() -> void:
				if is_instance_valid(online_status): online_status.visible = app.cloud.run_connection_failed
			app.cloud.changed.connect(update_status)
			online_status.tree_exiting.connect(func() -> void:
				if app.cloud.changed.is_connected(update_status): app.cloud.changed.disconnect(update_status))
	app.root_ui.modulate.a = 0.0
	app.create_tween().tween_property(app.root_ui, "modulate:a", 1.0, 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if online_queued: app._save_result_upload(app.game,app.cloud_ticket,app.game.get("online_frames"),"",app.game.get("online_rewinds"))
	if clean and session.finished: app._try_race_ad.call_deferred(app._result_game_id,panel)

func run_try_race_ad(app: Node, finished_game: int, panel: Control) -> void:
	if is_instance_valid(app.game) and bool(app.game.get_meta("tutorial_lesson",false)): return
	if app.race_ad_breaks == null: return
	if app.game_configuration != null:
		app.game_configuration.set_transport_allowed(true)
		app.game_configuration.at_result(false)
		app._remote_config_changed()
	var at_break: Callable = func() -> bool:
		return app._publishing_slots_foreground and is_instance_valid(app.game) and app.game.preparation_complete and app.game.get_instance_id() == finished_game and bool(app.game.get("track_session").finished) and is_instance_valid(panel) and panel.is_visible_in_tree()
	if app.game_configuration != null and app.game_configuration.negotiated and app.race_ad_breaks.enabled and is_instance_valid(app.race_ad_breaks.adapter) and app.race_ad_breaks.adapter.supported():
		await app.game_configuration.renew_result_permission()
	if not at_break.call(): return
	if app.game_configuration != null and app.game_configuration.needs_ad_exposure() and app.race_ad_breaks.enabled and is_instance_valid(app.race_ad_breaks.adapter) and app.race_ad_breaks.adapter.supported():
		var eligible: bool = await app.race_ad_breaks._eligible(preload("res://backend/store_access_cache.gd").identity(app.online.client))
		if eligible and at_break.call() and app.game_configuration.needs_ad_exposure(): app.game_configuration.expose("ads","race_result")
	if not at_break.call(): return
	var was_due: bool = app.race_ad_breaks.due() and app.race_ad_breaks.can_present()
	var outcome: Dictionary = await app.race_ad_breaks.show_if_due(at_break)
	if app.game_configuration != null and at_break.call():
		app.game_configuration.record_ad_decision("shown" if outcome.get("shown",false) else "unavailable" if was_due else "suppressed")

func run_results_continue(app: Node, results: RaceResults, parent: Control) -> void:
	if app.race_ad_breaks != null and app.race_ad_breaks.blocking: return
	if app.challenge_practice:
		app.challenge_practice = false
		app._clear_challenge_game()
		app._show_screen("challenges")
		return
	if app.challenge_racing:
		if not app.cloud_ticket.is_empty():
			app._save_result_upload(app.game,app.cloud_ticket,app.game.get("online_frames"),"",app.game.get("online_rewinds"))
			if not app.cloud_ticket.is_empty(): return
		app.challenge_result_view = true
		# Feedback can select another track or invitation. It owns no retryable Game.
		app._clear_challenge_game()
		app._show_screen("challenges")
		app.challenges.poll_result()
		return
	if not app.challenge_seed.is_empty():
		var seed: Dictionary = app.challenge_seed.duplicate(true)
		app.challenge_seed = {}
		if is_instance_valid(app.game):
			app.game.get_parent().remove_child(app.game)
			app.game.queue_free()
			app.game = null
		app._open_challenges()
		app._create_challenge_dialog(str(seed.version_id),str(seed.vehicle_id),str(seed.get("ticket_id","")),int(seed.get("duration_seconds",604800)),seed.get("finished",{}),int(seed.get("attempt_limit",0)),seed.get("configuration",{}))
		return
	if app.rivalry_racing:
		app.rivalry_section = "result"
		app._show_screen("rivalry")
		if app.rivalry_result_pending: app.rivalry.poll_result()
		return
	results.hide()
	var page = RaceComplete.new()
	page.results = results
	page.rating_records = app.records
	page.rating_track_id = (app.game.get("native_track") as NativeTrack).identity
	page.cloud_client = app.online.client
	app._configure_result_comparisons()
	page.comparison_cache = app.discovery_provider.comparisons
	page.cloud_sync = app.cloud
	var finish_vote: Variant = app.game.get("cloud_rating")
	if is_instance_valid(finish_vote): page.finish_vote = finish_vote
	page.vehicle_id = str(app.game.get("vehicle_id"))
	page.cloud_version = str((app.game.get("native_track") as NativeTrack).metadata.get("cloud_version",""))
	page.facts = results.get_meta("reward_facts",{})
	page.economy = app.cosmetic_economy
	page.reward_ticket = str(results.get_meta("reward_ticket",""))
	page.coin_receipt = results.get_meta("coin_receipt",{})
	app._ensure_track_catalog()
	if app.track_catalog.indexed_revision != app.library.revision:
		app.track_catalog.entries.clear()
		if app.cloud != null:
			app.cloud.add_to_catalog(app.track_catalog,app.discovery_provider)
		else:
			for id: String in app.BUILTIN_IDS: app.track_catalog.add_builtin(id)
			for id: String in app.track_catalog.local_ids(): app.track_catalog.add_local(id)
		app.track_catalog.indexed_revision = app.library.revision
	page.recommendations = RaceRecommendations.suggest(app.track_catalog,app.game.get("native_track"))
	page.back_requested.connect(func() -> void:
		parent.remove_child(page)
		page.queue_free()
		results.show())
	page.home_requested.connect(func() -> void:
		if is_instance_valid(app.game):
			app.game.get_parent().remove_child(app.game)
			app.game.queue_free()
		app.game = null
		app.returning_to_editor = false
		app._show_screen("tracks"))
	page.tracks_requested.connect(app._leave_race)
	page.race_requested.connect(app._next_result_race)
	parent.add_child(page)

func run_next_result_race(app: Node, recommendation: Dictionary) -> void:
	if app.race_ad_breaks != null and app.race_ad_breaks.blocking: return
	var next_track: NativeTrack = app.track_catalog.cached_track(recommendation.entry)
	if next_track == null:
		next_track = app.cloud.presentation_track(recommendation.entry) if recommendation.entry.source == "cloud" else app.track_catalog.resolve(recommendation.entry)
	if next_track == null:
		app._notice("This track is no longer available. Choose another track.")
		return
	if is_instance_valid(app.game):
		app.game.get_parent().remove_child(app.game)
		app.game.queue_free()
	app.game = null
	app.selected_track = next_track
	app._start_race(next_track,false)
