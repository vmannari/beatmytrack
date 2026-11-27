extends Node
## Race coordinator. Owns attempt preparation, cancellation, retry and return.
const RaceLoading = preload("res://ui/race_loading.gd")
const LaunchRequest = preload("res://race/launch_request.gd")
var editor_state: RefCounted
const RaceStateType = preload("res://core/race_state.gd")
var race_state: RaceStateType
const NavigationType = preload("res://core/navigation_state.gd")
var navigation: NavigationType
const ModesType = preload("res://core/competition_state.gd")
var modes: ModesType
var actions = preload("res://race/coordinator_actions.gd").new()
var mount: Control
var client: Node
var game_scene: Callable
var can_start: Callable
var begin_daily: Callable
var profile_owner: Callable
var cloud: Node
var lifecycle: TrackLifecycle
var library: TrackLibrary
var records: LocalRecords
var rivalry: Node
var challenges: ChallengesClient
var tutorial: Node
var product_telemetry: Node
var client_quality: Node
var race_ad_breaks: Node
var track_catalog: TrackCatalog
const DailyPreparation = preload("res://race/daily_start_preparation.gd")

func run_load_daily_limits(track: NativeTrack, vehicle: String, request: Dictionary) -> RefCounted:
	var preparation: RefCounted = DailyPreparation.find(self.race_state.loading)
	if preparation != null and not preparation.matches(track,vehicle,request): return null
	var request_started: int = Time.get_ticks_msec()
	# A race tap may already own the read while CPU work runs. Retries still
	# request fresh limits through this same transport and validation path.
	var response: Dictionary = await preparation.await_response(get_tree()) if preparation != null else await DailyPreparation.request_limits(client,vehicle,request,get_instance_id())
	if not is_instance_valid(self) or not is_inside_tree() or is_queued_for_deletion(): return null
	if not response.get("ok",false): return null
	var data: Dictionary = response.get("data",{})
	if int(data.get("day",-1)) != int(request.get("day",-2)) or int(data.get("ends_at",0)) <= int(data.get("server_now",0)): return null
	if preparation == null and Time.get_ticks_msec()-request_started >= (int(data.ends_at)-int(data.server_now))*1000: return null
	return load("res://race/daily_race_limits.gd").validate(data,track,vehicle)

func _daily_ticket(track: NativeTrack, vehicle: String) -> Dictionary:
	if not client.signed_in() or int(client._capabilities.get("daily_lap_upload_version",0)) < 1: return {}
	var owner: String = str(client.player.id)
	var origin: String = str(client.base_url())
	var issued: Dictionary = await self.cloud.ticket(track,false,vehicle,null,{},"daily_laps")
	if not client.signed_in() or owner != str(client.player.id) or origin != str(client.base_url()): return {}
	if not issued.is_empty():
		issued._owner_id = owner
		issued._origin = origin
	return issued

func run_retry_daily_race() -> void:
	if self.race_state.starting or not self.race_state.game.preparation_complete: return
	var active: Node = self.race_state.game
	var scope: String = actions.daily_cache_scope.call()
	var vehicle: String = str(active.vehicle_id)
	self.race_state.starting = true
	var rules: RefCounted = await run_load_daily_limits(active.native_track,vehicle,active.get_meta("daily_request",{}))
	if not is_instance_valid(active) or self.race_state.game != active: return
	self.race_state.starting = false
	if scope != actions.daily_cache_scope.call(): return
	if rules == null:
		actions.notice.call("Lap limits are unavailable. Return to Track of the Day and try again.")
		return
	# Do not discard a completed recording when durable save admission failed.
	if not self.race_state.ticket.is_empty():
		run_save_result_upload(active,self.race_state.ticket,active.online_frames,"",active.online_rewinds)
		if not self.race_state.ticket.is_empty(): return
	self.race_state.starting = true
	var daily_ticket: Dictionary = await _daily_ticket(active.native_track,vehicle)
	self.race_state.starting = false
	if not is_instance_valid(active) or self.race_state.game != active or scope != actions.daily_cache_scope.call(): return
	self.race_state.ticket = daily_ticket
	var results: Node = self.race_state.game.get_node_or_null("DailyResults")
	if results != null:
		self.race_state.game.remove_child(results)
		results.queue_free()
	self.race_state.game.daily_elimination = rules
	self.race_state.game.hud.show()
	self.race_state.result_game_id = 0
	actions.telemetry_begin_attempt.call(self.race_state.game.native_track)
	self.race_state.game.restart()

func run_prepare_metadata_race(track: NativeTrack, from_editor: bool, offline_only: bool, issued: Dictionary, daily_request: Dictionary = {}, prepared_loading: RaceLoading = null) -> void:
	daily_request = daily_request.duplicate(true)
	var scope: String = self.lifecycle.scope()
	var navigation: int = self.navigation.generation
	var starting_screen: String = self.navigation.screen
	var vehicle: String = VehicleCatalog.selected
	var selection: NativeTrack = self.navigation.selected_track
	var entry: Dictionary = track.metadata.cloud_entry.duplicate(true)
	var overlay: RaceLoading = prepared_loading if is_instance_valid(prepared_loading) else actions.open_race_loading.call(track,from_editor,not daily_request.is_empty())
	var overlay_id: int = overlay.get_instance_id()
	self.race_state.starting = true
	await actions.present_race_loading.call()
	if actions.race_preparation_changed.call(overlay_id,scope,navigation,starting_screen,vehicle,selection): return
	if not daily_request.is_empty(): begin_daily.call(track,vehicle,daily_request,overlay)
	if not await actions.await_selected_preparation.call(track,overlay_id,scope,navigation,starting_screen,vehicle,selection): return
	if not track.metadata.get("metadata_only",false):
		self.race_state.starting = false
		await run_start_race(track,from_editor,offline_only,issued,overlay,daily_request)
		return
	overlay.stage("Downloading track...")
	var downloaded: Dictionary = await self.cloud.download_document(entry)
	if actions.race_preparation_changed.call(overlay_id,scope,navigation,starting_screen,vehicle,selection): return
	if downloaded.is_empty():
		actions.close_race_loading.call(overlay_id)
		actions.notice.call(self.cloud.last_error if not self.cloud.last_error.is_empty() else "Track download failed. Check your connection and try again.")
		return
	overlay.stage("Preparing track…")
	var ready: Variant = await client._background(self.cloud.compile_document.bind(entry,downloaded))
	if actions.race_preparation_changed.call(overlay_id,scope,navigation,starting_screen,vehicle,selection): return
	if not ready is NativeTrack:
		actions.close_race_loading.call(overlay_id)
		actions.notice.call("Track could not be prepared. Try again.")
		return
	# Keep the selected object identity, but hydrate every pinned geometry field
	# before the existing ticket/manifest checks and canonical scene construction.
	for property: Dictionary in ready.get_property_list():
		if int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE: track.set(property.name,ready.get(property.name))
	track.metadata["cloud_entry"] = entry.duplicate(true)
	self.cloud.remember_compiled_entry(entry,track)
	actions.ensure_track_catalog.call()
	self.track_catalog.remember_track(entry,track)
	self.race_state.starting = false
	await run_start_race(track,from_editor,offline_only,issued,overlay,daily_request)

func run_start_race_road_job(track: NativeTrack) -> RefCounted:
	return load("res://editor/road_preparation_job.gd").start(track,get_tree())

func _road_workers_available() -> bool:
	# An unloaded provider cannot own an in-flight save or selection job.
	var bakes: Script = ResourceLoader.get_cached_ref("res://track/road_cache_bakes.gd")
	var selection: Script = ResourceLoader.get_cached_ref("res://race/selected_track_preparation.gd")
	return (bakes == null or (bakes.job == null and bakes.pending_track == null)) and (selection == null or selection.ready_for_job())

func run_start_race(track: NativeTrack, from_editor: bool, offline_only: bool = false, rivalry_issued: Dictionary = {}, prepared_loading: RaceLoading = null, daily_request: Dictionary = {}) -> void:
	daily_request = daily_request.duplicate(true)
	if not can_start.call(track,from_editor,prepared_loading): return
	var tutorial_lesson: bool = self.tutorial != null and self.tutorial.authorizes(track)
	if track.metadata.get("metadata_only",false):
		await run_prepare_metadata_race(track,from_editor,offline_only,rivalry_issued,daily_request,prepared_loading)
		return
	var launch = LaunchRequest.new(self.lifecycle.scope(),self.navigation.generation,self.navigation.screen,VehicleCatalog.selected,self.navigation.selected_track,profile_owner.call())
	var original_scope: String = launch.scope
	var navigation_generation: int = launch.navigation
	var starting_screen: String = launch.screen
	var selected_vehicle: String = launch.vehicle
	var attempt_vehicle: String = self.rivalry.model.vehicle_id if not rivalry_issued.is_empty() and not rivalry_issued.has("challenge_code") else selected_vehicle
	var starting_selection: NativeTrack = launch.selection
	var loading: RaceLoading = prepared_loading if is_instance_valid(prepared_loading) else actions.open_race_loading.call(track, from_editor, not daily_request.is_empty())
	var loading_id: int = loading.get_instance_id()
	self.race_state.starting = true
	if prepared_loading == null: await actions.present_race_loading.call()
	if not actions.race_loading_matches.call(loading_id): return
	if not from_editor: preload("res://race/bundled_race_world.gd").prefetch(track,loading)
	if actions.race_preparation_changed.call(loading_id,original_scope,navigation_generation,starting_screen,selected_vehicle,starting_selection): return
	var daily_preparation: RefCounted
	if not daily_request.is_empty(): daily_preparation = begin_daily.call(track,selected_vehicle,daily_request,loading)
	if not await actions.await_selected_preparation.call(track,loading_id,original_scope,navigation_generation,starting_screen,selected_vehicle,starting_selection): return
	var daily_rules: RefCounted
	if not daily_request.is_empty():
		loading.stage("Loading lap limits?")
		daily_preparation.geometry_finished()
		daily_rules = await run_load_daily_limits(track,selected_vehicle,daily_request)
		if actions.race_preparation_changed.call(loading_id,original_scope,navigation_generation,starting_screen,selected_vehicle,starting_selection): return
		if daily_rules == null:
			self.race_state.starting = false
			actions.close_race_loading.call(loading_id)
			actions.notice.call("Lap limits are unavailable for this car. Try again shortly.")
			return
	self.race_state.ticket = {}
	if daily_rules != null:
		var daily_ticket: Dictionary = await _daily_ticket(track,selected_vehicle)
		if actions.race_preparation_changed.call(loading_id,original_scope,navigation_generation,starting_screen,selected_vehicle,starting_selection): return
		self.race_state.ticket = daily_ticket
	var road_overlap: RefCounted
	var bundle = preload("res://race/bundled_race_world.gd")
	var bundled: bool = not from_editor and bundle.available(track,bundle.renderer_for_track(track))
	var early: RefCounted = loading.cold_preparation
	if early != null and early.track != track: early = null
	if daily_rules == null and not offline_only and not from_editor and track.metadata.has("cloud_version") and client.signed_in():
		loading.stage("Connecting race…")
		# Once the exact track is compiled, its presentation arrays can be built
		# while an ordinary ticket request is in flight. Keep ticket issuance at
		# the same point, and do not compete with an editor/save road builder.
		if not bundled and early == null and rivalry_issued.is_empty() and preload("res://track/track_visual_identity.gd").race_roads_need_preparation(track) and _road_workers_available():
			road_overlap = preload("res://race/road_ticket_overlap.gd").new()
			road_overlap.attach(run_start_race_road_job(track),get_tree(),loading)
		var issued: Dictionary = await self.cloud.ticket(track,false,attempt_vehicle,null,rivalry_issued) if not rivalry_issued.is_empty() else await self.cloud.ticket(track)
		if not actions.race_loading_matches.call(loading_id): return
		if actions.race_preparation_changed.call(loading_id,original_scope,navigation_generation,starting_screen,selected_vehicle,starting_selection): return
		self.race_state.ticket = issued
		if not self.race_state.ticket.is_empty():
			self.race_state.ticket._owner_id = str(client.player.id)
			self.race_state.ticket._origin = str(client.base_url())
			if rivalry_issued.has("challenge_code"): self.challenges.result_ticket = str(self.race_state.ticket.ticket_id)
			elif not rivalry_issued.is_empty(): self.rivalry.result_ticket = str(self.race_state.ticket.ticket_id)
		if self.race_state.ticket.is_empty():
			self.race_state.starting = false
			actions.close_race_loading.call(loading_id)
			var failure: String = self.cloud.last_error if not self.cloud.last_error.is_empty() else "Could not connect the race. Check your connection and try again."
			if not rivalry_issued.is_empty():
				if rivalry_issued.has("challenge_code"):
					self.challenges.error = failure
					actions.challenges.call()
				else:
					self.rivalry.error = failure
					actions.rivalry.call()
				actions.notice.call(failure)
				return
			var offline_dialog = ConfirmationDialog.new()
			offline_dialog.title = "Online race unavailable"
			offline_dialog.dialog_text = failure+"\nRace offline with a local time? This attempt will not enter the online leaderboard."
			offline_dialog.ok_button_text = "Race offline"
			actions.own_dialog.call(offline_dialog)
			offline_dialog.confirmed.connect(func() -> void:
				if navigation_generation == self.navigation.generation and self.navigation.screen == starting_screen and VehicleCatalog.selected == selected_vehicle and self.navigation.selected_track == starting_selection:
					run_start_race(track,from_editor,true))
			offline_dialog.popup_centered()
			return
	# Start the numeric layout as soon as the selected track and ticket are
	# settled. Its worker can run alongside the main-thread scene load.
	if bundled and early == null:
		var ground: RefCounted = load("res://race/cold_race_preparation.gd").new()
		var current: Callable = run_race_installation_current.bind(loading_id,original_scope,navigation_generation,starting_screen,selected_vehicle,starting_selection)
		if ground.begin(track,loading,current):
			early = ground
			loading.cold_preparation = ground
	loading.stage("Loading track…")
	await actions.present_race_loading.call()
	if not actions.race_loading_matches.call(loading_id): return
	if actions.race_preparation_changed.call(loading_id,original_scope,navigation_generation,starting_screen,selected_vehicle,starting_selection): return
	var prepared_roads: Dictionary = {}
	var prepare_roads_on_world_miss: bool = bundled or early != null or (offline_only and not from_editor and road_overlap == null)
	var road_job: RefCounted = road_overlap.take() if road_overlap != null else null
	if not bundled and early == null and road_job == null and preload("res://track/track_visual_identity.gd").race_roads_need_preparation(track):
		# Reap cancelled work, and share a save-time bake only when it has the
		# exact same disk identity. Unrelated saved tracks must not delay a race.
		var road_disk_key: Array = load("res://editor/road_preparation.gd").disk_key_for(track)
		var selection_workers: Script = load("res://race/selected_track_preparation.gd")
		var bakes: Script = load("res://track/road_cache_bakes.gd")
		while not selection_workers.ready_for_job() or bakes.baking_key(road_disk_key):
			await get_tree().process_frame
			if actions.race_preparation_changed.call(loading_id,original_scope,navigation_generation,starting_screen,selected_vehicle,starting_selection): return
		if not prepare_roads_on_world_miss: road_job = run_start_race_road_job(track)
	if road_job != null:
		while not road_job.done:
			await get_tree().process_frame
			if actions.race_preparation_changed.call(loading_id,original_scope,navigation_generation,starting_screen,selected_vehicle,starting_selection):
				load("res://race/selected_track_preparation.gd").cancel(road_job,get_tree())
				return
		prepared_roads = road_job.result if road_job.result is Dictionary else {}
		preload("res://track/road_mesh_disk_cache.gd").publish_arrays(prepared_roads.get("receipt",{}))
		prepared_roads.erase("receipt")
	self.race_state.returning_to_editor = from_editor
	self.modes.challenge_racing = rivalry_issued.has("challenge_code")
	self.modes.challenge_practice = offline_only and self.navigation.screen == "challenges" and not self.challenges.selected.is_empty()
	self.modes.rivalry_racing = not rivalry_issued.is_empty() and not self.modes.challenge_racing
	self.editor_state.test_return_to_drafts = from_editor and self.navigation.screen == "drafts"
	self.editor_state.test_document = self.editor_state.document.duplicate(true) if from_editor else {}
	if from_editor:
		self.editor_state.test_library = self.library
		self.editor_state.test_scope = self.lifecycle.scope() if self.lifecycle != null else ""
		self.editor_state.test_vehicle = VehicleCatalog.selected
	if not from_editor and not tutorial_lesson and self.records.settings.get("last_track","") != track.identity:
		var previous_track: String = str(self.records.settings.get("last_track",""))
		self.records.settings["last_track"] = track.identity
		if self.records.save_records() != OK:
			self.records.settings["last_track"] = previous_track
			self.navigation.pending_notice = "This circuit could not be remembered for next time. Check available storage."
	if is_instance_valid(self.editor_state.canvas):
		self.editor_state.canvas.cancel_gesture()
		self.editor_state.view = {"zoom":self.editor_state.canvas.zoom,"pan":self.editor_state.canvas.pan,"mode":self.editor_state.canvas.mode,"selected":self.editor_state.canvas.selected,"selected_object":self.editor_state.canvas.selected_object,"stamp_kind":self.editor_state.canvas.stamp_kind,"stamp_scale":self.editor_state.canvas.stamp_scale,"stamp_span":self.editor_state.canvas.stamp_span,"stamp_jump_profile":self.editor_state.canvas.stamp_jump_profile,"stamp_container_color":self.editor_state.canvas.stamp_container_color,"run_shape":self.editor_state.canvas.run_shape,"free_run":self.editor_state.canvas.free_run,"brush_surface":self.editor_state.canvas.brush_surface,"brush_width":self.editor_state.canvas.brush_width,"paint_mode":self.editor_state.canvas.paint_mode,"brush_shape":self.editor_state.canvas.brush_shape,"selected_piece":self.editor_state.canvas.selected_piece,"selected_objects":self.editor_state.canvas.object_indices(),"multi_select":self.editor_state.canvas.multi_select,"object_snap":self.editor_state.canvas.object_snap,"detailed_scenery":not self.editor_state.world._detail.enabled if is_instance_valid(self.editor_state.world) else false}
	actions.stop_menu_page_motion.call()
	self.race_state.practice_editor = {}
	if from_editor and self.navigation.screen == "create" and is_instance_valid(self.editor_state.canvas) and self.editor_state.canvas.document == self.editor_state.document:
		self.race_state.practice_editor = {"root":mount.get_instance_id(),"navigation":self.navigation.generation,"mode":mount.process_mode}
	actions.race_menu_visible.call(false)
	self.race_state.game = game_scene.call().instantiate()
	self.race_state.game.profile_enabled = self.race_state.profile_enabled
	self.race_state.game.daily_elimination = daily_rules
	self.race_state.game.set_meta("daily_request",daily_request.duplicate(true))
	self.race_state.game.set("vehicle_id",attempt_vehicle)
	self.race_state.game.process_mode = Node.PROCESS_MODE_DISABLED
	self.race_state.game.cooperative_preparation = true
	self.race_state.game.preparation_current = run_race_installation_current.bind(loading_id,original_scope,navigation_generation,starting_screen,selected_vehicle,starting_selection)
	self.race_state.game.set_meta("soundtrack_rivalry", self.modes.rivalry_racing)
	self.race_state.game.set_meta("race_offline_only", offline_only)
	self.race_state.game.set_meta("tutorial_lesson", tutorial_lesson)
	if self.modes.challenge_racing:
		self.race_state.game.set_meta("challenge_attempt",{"code":str(rivalry_issued.challenge_code),"stage":int(rivalry_issued.get("_challenge_stage",self.challenges.selected_stage)),"scope":self.challenges.scope()})
	self.race_state.game.set("initial_track", track)
	self.race_state.game.set("prepared_road_packet",prepared_roads)
	self.race_state.game.cold_race_preparation = early
	self.race_state.game.prepare_roads_on_world_miss = prepare_roads_on_world_miss
	self.race_state.game.set("production_mode", true)
	self.race_state.game.set("resume_client",null if tutorial_lesson else client)
	self.race_state.game.set("resume_ticket_id",str(self.race_state.ticket.get("ticket_id","")))
	self.race_state.game.set("rating_records", null if tutorial_lesson or track.metadata.has("cloud_version") else self.records)
	self.race_state.game.set("preference_records", self.records)
	self.race_state.game.set("shader_telemetry", self.product_telemetry)
	self.race_state.game.set("editor_test", from_editor)
	# Competitive tickets can consume limited attempts; keep those races on the
	# handling contract they were issued for. Tutorial driving also stays fixed.
	self.race_state.game.set("handling_test_enabled", not (self.modes.rivalry_racing or self.modes.challenge_racing or tutorial_lesson or daily_rules != null))
	run_prepare_race_rating(track)
	self.race_state.game.connect("exit_requested", run_leave_race)
	self.race_state.game.connect("edit_here_requested", run_edit_here)
	self.race_state.game.connect("race_completed", actions.results)
	self.race_state.game.connect("practice_lap_completed", actions.complete_draft_test,CONNECT_DEFERRED)
	self.race_state.game.connect("retry_requested", run_retry_race)
	self.race_state.game.connect("handling_test_started", func() -> void:
		if not is_instance_valid(self.race_state.game): return
		self.race_state.ticket = {}
		self.race_state.game.set("resume_ticket_id", "")
		self.race_state.game.set_meta("race_offline_only", true)
		var vote: Variant = self.race_state.game.get("cloud_rating")
		if is_instance_valid(vote): vote.abandon()
		self.race_state.game.set("cloud_rating", null))
	add_child(self.race_state.game)
	var prepared_game: Node = self.race_state.game
	while is_instance_valid(prepared_game) and self.race_state.game == prepared_game and not prepared_game.preparation_complete:
		await get_tree().process_frame
		if actions.race_preparation_changed.call(loading_id,original_scope,navigation_generation,starting_screen,selected_vehicle,starting_selection):
			run_discard_preparing_game(prepared_game)
			return
	if not is_instance_valid(prepared_game) or self.race_state.game != prepared_game: return
	var distant_graphics: Node
	var submitted_draw: Callable = actions.present_race_loading.bind(true)
	if is_instance_valid(prepared_game.world_render_preparation):
		distant_graphics = prepared_game.world_render_preparation.split_distant(prepared_game.camera,VisualGeometry.world(prepared_game.sim.state.position),prepared_game.track_ground)
		loading.stage("Preparing your drive...")
		var stage_current: Callable = run_race_installation_current.bind(loading_id,original_scope,navigation_generation,starting_screen,selected_vehicle,starting_selection)
		if not await prepared_game.world_render_preparation.prepare(submitted_draw,stage_current):
			if is_queued_for_deletion(): return
			actions.race_preparation_changed.call(loading_id,original_scope,navigation_generation,starting_screen,selected_vehicle,starting_selection)
			if is_instance_valid(prepared_game): run_discard_preparing_game(prepared_game)
			actions.close_race_loading.call(loading_id)
			return
	self.race_state.game.opponent_ghost = self.modes.rivalry_racing or self.modes.challenge_racing or (offline_only and self.navigation.screen == "challenges")
	if self.modes.rivalry_racing:
		self.race_state.game.ghost_mode = "race" if not self.modes.rivalry_recording.is_empty() else "off"
		self.race_state.game.ghost_bests = {"race":self.modes.rivalry_recording} if not self.modes.rivalry_recording.is_empty() else {}
	elif self.modes.challenge_racing or (offline_only and self.navigation.screen == "challenges"):
		self.race_state.game.ghost_mode = "race" if not self.modes.challenge_recording.is_empty() else "off"
		self.race_state.game.ghost_bests = {"race":self.modes.challenge_recording} if not self.modes.challenge_recording.is_empty() else {}
	self.race_state.game.call("_prepare_personal_ghost")
	var hud: PlaygroundHUD = self.race_state.game.get("hud")
	if tutorial_lesson and hud.rewind_button != null: hud.rewind_button.hide()
	hud.touch.control_scale = self.race_state.touch_scale
	hud.touch.left_handed = self.race_state.left_handed
	hud.touch.haptic_strength = float(self.records.settings.get("steering_haptics",0.2))
	hud.touch.layout = ControlLayout.from_settings(self.records.settings)
	hud.touch.show_labels = bool(self.records.settings.get("control_labels", true))
	# Render the prepared world once with the countdown/input still frozen.
	self.race_state.game.call("_process", 0.0)
	loading.stage("Preparing start…")
	var prepared_finish: VehicleWeathering = self.race_state.game.get("car_weathering")
	var finish_warmed: bool = prepared_finish.begin_render_warmup()
	var prepared_personal_ghost: PersonalGhost = self.race_state.game.get("personal_ghost")
	var ghost_pose: Transform3D = Transform3D.IDENTITY
	var ghost_visible: bool = false
	if is_instance_valid(prepared_personal_ghost) and prepared_personal_ghost.mesh != null:
		ghost_pose = prepared_personal_ghost.transform
		ghost_visible = prepared_personal_ghost.visible
		prepared_personal_ghost.position = self.race_state.game.get("car").position+Vector3.UP*0.05
		prepared_personal_ghost.rotation = self.race_state.game.get("car").rotation
		prepared_personal_ghost.show()
	var bridge_preparation = preload("res://track/bridge_render_preparation.gd")
	var prepared_bridges: Array[Dictionary] = []
	if DisplayServer.get_name() != "headless": prepared_bridges = bridge_preparation.begin(self.race_state.game.get("track_ground"), self.race_state.game.get("camera"))
	var bridge_meshes: int = prepared_bridges.size()
	var prepared_hazards: Array[Dictionary] = []
	if DisplayServer.get_name() != "headless": prepared_hazards = bridge_preparation.begin_groups(self.race_state.game.get("track_ground"), self.race_state.game.get("camera"), ["race_hazard_rendering"])
	var hazard_meshes: int = prepared_hazards.size()
	var trail_preparation = preload("res://vehicle/trail_render_preparation.gd")
	var prepared_trail: MultiMeshInstance3D = trail_preparation.begin(self.race_state.game.get("trails"), self.race_state.game.get("camera"), track, self.race_state.game.get("sim").state)
	var trail_warmed: bool = prepared_trail != null
	var effect_preparation = preload("res://race/wheel_effect_preparation.gd")
	var preparation_started: int = Time.get_ticks_usec()
	var effect_current: Callable = run_race_installation_current.bind(loading_id,original_scope,navigation_generation,starting_screen,selected_vehicle,starting_selection)
	if is_instance_valid(prepared_game.world_render_preparation):
		prepared_game.world_render_preparation.cover_finished_ground(prepared_game.track_ground)
	if distant_graphics != null: distant_graphics.prepare_distant(submitted_draw,effect_current)
	var prepared_effects: Dictionary = await effect_preparation.prepare_wheels(self.race_state.game.get_node("World"),self.race_state.game.get("sand_dust"),self.race_state.game.get("camera"),self.race_state.game.get("impact_cracks"),self,submitted_draw,effect_current)
	var effects_drawn: bool = bool(prepared_effects.get("complete",false))
	var effect_counts: Dictionary = {"particles":prepared_effects.particles,"batches":prepared_effects.batches,"damage_meshes":prepared_effects.damage_meshes,"canvas":prepared_effects.canvas,"reused":int(prepared_effects.get("reused",0))}
	if is_instance_valid(distant_graphics):
		while not distant_graphics.distant_complete and effect_current.call():
			await get_tree().process_frame
			if not is_instance_valid(distant_graphics): break
		if is_instance_valid(distant_graphics):
			effects_drawn = effects_drawn and distant_graphics.distant_ok
			if is_instance_valid(prepared_game):
				prepared_game.world_render_preparation.frame_groups += distant_graphics.frame_groups
			distant_graphics.queue_free()
	var finish_drawn: bool = false
	if is_instance_valid(prepared_game) and is_instance_valid(prepared_game.world_render_preparation):
		prepared_game.world_render_preparation.reveal_covered()
	if effects_drawn and effect_current.is_valid() and effect_current.call() and is_instance_valid(prepared_game) and self.race_state.game == prepared_game:
		finish_drawn = await actions.present_race_loading.call(true)
	var night_preparation: Dictionary = {"drawn":false,"items":0,"contexts":0,"sets":0,"elapsed_ms":0.0,"truncated":0,"light_limit":false}
	if effects_drawn and is_instance_valid(prepared_game) and self.race_state.game == prepared_game:
		night_preparation = await run_prepare_night_lighting(loading_id, prepared_game)
	if is_instance_valid(prepared_personal_ghost) and prepared_personal_ghost.mesh != null:
		prepared_personal_ghost.transform = ghost_pose
		prepared_personal_ghost.visible = ghost_visible
	# Restore even if navigation or the loading deadline removed the game.
	bridge_preparation.end(prepared_bridges)
	bridge_preparation.end(prepared_hazards)
	if is_instance_valid(prepared_trail): trail_preparation.end(prepared_trail)
	effect_preparation.end(prepared_effects)
	var preparation_ms: float = (Time.get_ticks_usec() - preparation_started) / 1000.0
	# Always restore after the bounded draw wait, including cancellation/focus loss.
	prepared_finish.end_render_warmup()
	if not effects_drawn:
		if is_queued_for_deletion(): return
		actions.race_preparation_changed.call(loading_id,original_scope,navigation_generation,starting_screen,selected_vehicle,starting_selection)
		if is_instance_valid(prepared_game): run_discard_preparing_game(prepared_game)
		actions.close_race_loading.call(loading_id)
		return
	if finish_warmed and night_preparation.contexts > 0 and is_instance_valid(prepared_game) and self.race_state.game == prepared_game:
		# Clean and weathered car materials can have separate shader RIDs.
		# Only the car changed material bindings after the weathered pass.
		var clean_night: Dictionary = await run_prepare_night_lighting(loading_id, prepared_game, prepared_game.car)
		night_preparation.drawn = night_preparation.drawn and clean_night.drawn
		night_preparation.contexts += clean_night.contexts
		night_preparation.sets += clean_night.sets
		night_preparation.elapsed_ms += clean_night.elapsed_ms
		night_preparation.truncated = maxi(night_preparation.truncated, clean_night.truncated)
		night_preparation.light_limit = night_preparation.light_limit or clean_night.light_limit
	if (finish_warmed or night_preparation.contexts > 0) and actions.race_loading_matches.call(loading_id) and is_instance_valid(prepared_game) and self.race_state.game == prepared_game:
		self.race_state.game.call("_process", 0.0)
		# The restored finish has already been submitted for the next covered draw.
		await actions.present_race_loading.call(true)
	if not actions.race_loading_matches.call(loading_id):
		if is_instance_valid(prepared_game) and self.race_state.game == prepared_game and prepared_game.process_mode == Node.PROCESS_MODE_DISABLED:
			run_leave_race()
		return
	if not is_instance_valid(prepared_game) or self.race_state.game != prepared_game:
		self.race_state.starting = false
		actions.close_race_loading.call(loading_id)
		return
	if actions.race_preparation_changed.call(loading_id,original_scope,navigation_generation,starting_screen,selected_vehicle,starting_selection):
		self.race_state.starting = false
		actions.close_race_loading.call(loading_id)
		run_leave_race()
		return
	self.race_state.game.set("weathering_prepared", finish_drawn)
	self.race_state.game.set("bridge_prepared", finish_drawn and bridge_meshes > 0)
	self.race_state.game.set("bridge_preparation_meshes", bridge_meshes)
	self.race_state.game.set("hazards_prepared", finish_drawn and hazard_meshes > 0)
	self.race_state.game.set("hazard_preparation_meshes", hazard_meshes)
	self.race_state.game.set("trails_prepared", finish_drawn and trail_warmed)
	self.race_state.game.set("effects_prepared", finish_drawn and effect_counts.particles > 0)
	self.race_state.game.set("effect_preparation_counts",effect_counts)
	self.race_state.game.set("night_preparation",night_preparation)
	# This is the shared covered finish/bridge draw, not isolated bridge GPU time.
	self.race_state.game.set("bridge_preparation_ms", preparation_ms)
	self.race_state.game.preparation_current = Callable()
	self.race_state.game.process_mode = Node.PROCESS_MODE_INHERIT
	actions.telemetry_begin_attempt.call(track)
	if self.race_ad_breaks != null and not tutorial_lesson and not self.race_state.returning_to_editor and not bool(self.race_state.game.get("attempt_practice")): self.race_ad_breaks.prepare()
	self.race_state.starting = false
	actions.close_race_loading.call(loading_id)


func run_race_installation_current(loading_id: int, scope: String, navigation: int, starting_screen: String, vehicle: String, selection: NativeTrack) -> bool:
	return not is_queued_for_deletion() and actions.race_loading_matches.call(loading_id) and scope == self.lifecycle.scope() and navigation == self.navigation.generation and starting_screen == self.navigation.screen and vehicle == VehicleCatalog.selected and selection == self.navigation.selected_track and (DailyPreparation.find(self.race_state.loading) == null or DailyPreparation.find(self.race_state.loading).valid())


func run_discard_preparing_game(prepared_game: Node) -> void:
	if not is_instance_valid(prepared_game) or self.race_state.game != prepared_game or prepared_game.process_mode != Node.PROCESS_MODE_DISABLED: return
	prepared_game.cancel_preparation()
	prepared_game.get_parent().remove_child(prepared_game)
	prepared_game.queue_free()
	self.race_state.game = null
	self.race_state.ticket = {}
	if not self.race_state.practice_editor.is_empty() and is_instance_valid(mount) and mount.get_instance_id() == self.race_state.practice_editor.root:
		mount.process_mode = self.race_state.practice_editor.mode
	self.race_state.practice_editor = {}
	actions.race_menu_visible.call(true)

func run_prepare_night_lighting(loading_id: int, prepared_game: Node, geometry_root: Node3D = null) -> Dictionary:
	var summary: Dictionary = {"drawn":false,"items":0,"contexts":0,"sets":0,"elapsed_ms":0.0,"truncated":0,"light_limit":false}
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "gl_compatibility": return summary
	if not actions.race_loading_matches.call(loading_id) or not is_instance_valid(prepared_game) or self.race_state.game != prepared_game: return summary
	var track: NativeTrack = prepared_game.get("native_track")
	if track == null or track.metadata.get("theme", "pine") != "night_city": return summary
	var preparation: Script = load("res://track/night_render_preparation.gd")
	var started: int = Time.get_ticks_usec()
	var prepared: Dictionary = preparation.begin(prepared_game.get_node("World"), prepared_game.get("camera"), geometry_root)
	summary.items = prepared.items
	summary.truncated = prepared.truncated
	summary.light_limit = prepared.light_limit
	if prepared.nodes.size() == 2:
		for context: int in range(preparation.CONTEXTS):
			if not actions.race_loading_matches.call(loading_id) or not is_instance_valid(prepared_game) or self.race_state.game != prepared_game: break
			preparation.set_context(prepared, context)
			if not await actions.present_race_loading.call(true): break
			summary.contexts += 1
		summary.drawn = summary.contexts == preparation.CONTEXTS
		summary.sets = 1
	preparation.end(prepared)
	summary.elapsed_ms = (Time.get_ticks_usec() - started) / 1000.0
	return summary

func run_edit_here(position: Vector2) -> void:
	run_leave_race()
	if is_instance_valid(self.editor_state.canvas):
		self.editor_state.canvas.pan += self.editor_state.canvas.size*0.5-self.editor_state.canvas.to_screen(position)
		self.editor_state.canvas.refresh()

func run_leave_race() -> void:
	if is_instance_valid(self.race_state.game) and self.race_state.game.get("free_drive_mode") == true:
		actions.leave_garage_free_drive.call()
		return
	if not self.editor_state.test_save_context.is_empty() or is_instance_valid(self.editor_state.test_save_dialog):
		if actions.draft_test_save_is_current.call(self.editor_state.test_save_context):
			actions.show_draft_test_save_recovery.call()
			return
		actions.clear_draft_test_save_recovery.call()
	if self.race_ad_breaks != null and self.race_ad_breaks.blocking: return
	if is_instance_valid(self.race_state.game) and self.race_state.game.preparation_complete and not self.race_state.ticket.is_empty() and bool(self.race_state.game.get("track_session").finished):
		actions.results.call()
		if not self.race_state.ticket.is_empty(): return
	if is_instance_valid(self.race_state.game) and self.race_state.game.preparation_complete and not self.race_state.telemetry_finished:
		var complete: bool = bool(self.race_state.game.get("track_session").finished)
		if self.client_quality != null: self.client_quality.finish_race("finished" if complete else "abandoned")
		actions.telemetry_observe.call("race_finished" if complete else "race_abandoned",actions.telemetry_track_properties.call(self.race_state.game.get("native_track"),"finished" if complete else "exit"))
		self.race_state.telemetry_finished = complete
	if self.product_telemetry != null: self.product_telemetry.set_transport_allowed(true)
	if is_instance_valid(self.race_state.game):
		self.race_state.game.get_parent().remove_child(self.race_state.game)
		self.race_state.game.queue_free()
	self.race_state.game = null
	if not self.navigation.queued_track_link.is_empty():
		var queued_track: String = self.navigation.queued_track_link
		self.navigation.queued_track_link = ""
		actions.show_screen.call("tracks")
		actions.receive_track_link.call_deferred(queued_track)
		return
	if not self.modes.challenge_queued_invitation.is_empty():
		var queued: String = self.modes.challenge_queued_invitation
		self.modes.challenge_queued_invitation = ""
		self.modes.challenge_racing = false
		self.modes.rivalry_racing = false
		self.modes.challenge_result_view = false
		actions.receive_challenge.call(queued)
		return
	if self.modes.challenge_racing or self.modes.challenge_practice:
		self.modes.challenge_racing = false
		self.modes.challenge_practice = false
		self.modes.challenge_result_view = false
		actions.show_screen.call("challenges")
	elif self.modes.rivalry_racing:
		self.modes.rivalry_racing = false
		self.modes.rivalry_section = "overview"
		actions.show_screen.call("rivalry")
	elif not run_resume_practice_editor(): actions.show_screen.call("drafts" if self.editor_state.test_return_to_drafts else "create" if self.race_state.returning_to_editor else "daily" if self.navigation.race_area == "daily" else "tracks")
	self.race_state.practice_editor = {}
	self.editor_state.test_return_to_drafts = false
	if not self.navigation.pending_notice.is_empty():
		actions.notice.call(self.navigation.pending_notice)
		self.navigation.pending_notice = ""

func run_resume_practice_editor() -> bool:
	if not self.race_state.returning_to_editor or self.editor_state.test_return_to_drafts or self.race_state.practice_editor.is_empty(): return false
	return load("res://editor/practice_return.gd").resume(editor_state,race_state,navigation,mount,library,lifecycle,actions)

func run_save_result_upload(completed_game: Node, ticket_data: Dictionary, frames: Variant, publish_version: String, rewinds: Array) -> void:
	ticket_data = ticket_data.duplicate()
	if is_instance_valid(completed_game) and not completed_game.attempt_evidence.eligible(completed_game.race_proof): return
	if is_instance_valid(completed_game) and completed_game.get("race_proof") != null and bool(self.cloud.client.get("_capabilities").get("lightweight_race_proofs",false)):
		load("res://race/result_proof_payload.gd").attach(completed_game,ticket_data)
	if not self.cloud.enqueue_completed(ticket_data,frames,publish_version,rewinds):
		actions.notice.call("This recorded result could not enter the save queue. Keep this race open and free storage.")
		return
	# Ownership transfers immediately; navigation never cancels its durable save.
	if is_instance_valid(completed_game) and self.race_state.game == completed_game:
		self.race_state.ticket = {}

func run_result_capacity_available() -> bool:
	self.cloud._ensure_result_saves()
	if self.cloud.result_saves.can_start_attempt(): return true
	actions.notice.call("Previous results are waiting for storage. Free space or race offline.")
	return false

func run_retry_race(offline_only: bool = false) -> void:
	if is_instance_valid(self.race_state.game) and self.race_state.game.daily_elimination != null:
		run_retry_daily_race()
		return
	if self.race_ad_breaks != null and self.race_ad_breaks.blocking: return
	if self.race_state.starting or not is_instance_valid(self.race_state.game) or not self.race_state.game.preparation_complete: return
	if self.product_telemetry != null: self.product_telemetry.set_transport_allowed(false)
	if not self.race_state.ticket.is_empty() and bool(self.race_state.game.get("track_session").finished):
		actions.results.call()
		if not self.race_state.ticket.is_empty(): return
	var active_game: Node = self.race_state.game
	var account_id: String = str(client.player.get("id",""))
	var origin: String = str(client.base_url())
	var track: NativeTrack = self.race_state.game.get("native_track")
	var replacement: Dictionary = {}
	var retry_offline: bool = (offline_only or bool(self.race_state.game.get_meta("race_offline_only",false))) and not (self.modes.rivalry_racing or self.modes.challenge_racing)
	var challenge_attempt: Dictionary = self.race_state.game.get_meta("challenge_attempt",{})
	if self.modes.challenge_racing and (not client.signed_in() or str(challenge_attempt.get("scope","")) != self.challenges.scope() or str(challenge_attempt.get("code","")) != str(self.challenges.selected.get("code",""))):
		actions.notice.call("Open the challenge and select a track to race again.")
		return
	if not retry_offline and track.metadata.has("cloud_version") and client.signed_in():
		if not run_result_capacity_available(): return
		self.race_state.starting = true
		var issued: Dictionary = await self.challenges.ticket(int(challenge_attempt.get("stage",0))) if self.modes.challenge_racing else await self.rivalry.ticket(self.modes.rivalry_track) if self.modes.rivalry_racing else {}
		if self.race_state.game != active_game or not is_instance_valid(active_game) or str(client.player.get("id","")) != account_id or str(client.base_url()) != origin:
			self.race_state.starting = false
			return
		replacement = await self.cloud.ticket(track,false,str(active_game.get("vehicle_id")),active_game.get("handling"),issued) if not (self.modes.rivalry_racing or self.modes.challenge_racing) or not issued.is_empty() else {}
		if self.race_state.game != active_game or not is_instance_valid(active_game) or str(client.player.get("id","")) != account_id or str(client.base_url()) != origin:
			self.race_state.starting = false
			return
		if replacement.is_empty():
			self.race_state.starting = false
			if self.modes.rivalry_racing or self.modes.challenge_racing:
				var failure: String = self.challenges.error if self.modes.challenge_racing and issued.is_empty() else self.cloud.last_error
				actions.notice.call("Could not start verified retry: "+(failure if not failure.is_empty() else "Check your connection and try again."))
			else:
				var offline_dialog = ConfirmationDialog.new()
				offline_dialog.title = "Online race unavailable"
				offline_dialog.dialog_text = self.cloud.last_error+"\nRestart offline with a local time? This attempt will not enter the online leaderboard."
				offline_dialog.ok_button_text = "Race offline"
				actions.own_dialog.call(offline_dialog)
				offline_dialog.confirmed.connect(func() -> void:
					if self.race_state.game == active_game and is_instance_valid(active_game) and str(client.player.get("id","")) == account_id and str(client.base_url()) == origin:
						run_retry_race(true))
				offline_dialog.popup_centered()
			return
	if self.modes.challenge_racing:
		# Keep the start lock through the optional download; repeated presses
		# during this await must not spend another track's try.
		self.modes.challenge_recording = await self.challenges.ghost(int(challenge_attempt.get("stage",0)))
		if self.race_state.game != active_game or not is_instance_valid(active_game) or str(client.player.get("id","")) != account_id or str(client.base_url()) != origin or str(challenge_attempt.get("code","")) != str(self.challenges.selected.get("code","")):
			self.race_state.starting = false
			return
		self.modes.challenge_result_view = false
		self.challenges.result_ticket = ""
		self.challenges.result_state = ""
	if self.modes.rivalry_racing:
		self.race_state.starting = true
		var refreshed_recording: Dictionary = await actions.rivalry_ghost.call(self.modes.rivalry_track,self.modes.rivalry_ghost_choice,true)
		self.race_state.starting = false
		if self.race_state.game != active_game or not is_instance_valid(active_game) or str(client.player.get("id","")) != account_id or str(client.base_url()) != origin: return
		self.modes.rivalry_recording = refreshed_recording
	self.race_state.starting = false
	self.race_state.ticket = replacement
	if self.modes.rivalry_racing:
		self.rivalry.result_ticket = str(replacement.get("ticket_id",""))
		self.rivalry.result_state = ""
		self.modes.rivalry_result_pending = false
	if not self.race_state.ticket.is_empty():
		self.race_state.ticket._owner_id = account_id
		self.race_state.ticket._origin = origin
	actions.race_menu_visible.call(false)
	(self.race_state.game.get("hud") as PlaygroundHUD).show()
	self.race_state.game.set("resume_ticket_id",str(self.race_state.ticket.get("ticket_id","")))
	self.race_state.game.set("preference_records",self.records) # A confirmed restart begins a new attempt.
	self.race_state.game.set("rating_records",null if bool(self.race_state.game.get_meta("tutorial_lesson",false)) or track.metadata.has("cloud_version") else self.records)
	run_prepare_race_rating(track)
	self.race_state.game.set_meta("race_offline_only",retry_offline)
	# Retry reuses the Game node but starts a new scored attempt. Keep duplicate
	# finish signals idempotent within an attempt, without suppressing its retry.
	self.race_state.result_game_id = 0
	if self.client_quality != null: self.client_quality.finish_race("restarted")
	if not self.race_state.telemetry_finished: actions.telemetry_observe.call("race_abandoned",actions.telemetry_track_properties.call(track,"restart"))
	actions.telemetry_observe.call("race_retried",actions.telemetry_track_properties.call(track,"restart"))
	actions.telemetry_begin_attempt.call(track)
	self.race_state.game.call("restart")
	self.race_state.game.opponent_ghost = self.modes.rivalry_racing or self.modes.challenge_racing
	if self.modes.rivalry_racing:
		self.race_state.game.ghost_mode = "race" if not self.modes.rivalry_recording.is_empty() else "off"
		self.race_state.game.ghost_bests = {"race":self.modes.rivalry_recording} if not self.modes.rivalry_recording.is_empty() else {}
	elif self.modes.challenge_racing:
		self.race_state.game.ghost_mode = "race" if not self.modes.challenge_recording.is_empty() else "off"
		self.race_state.game.ghost_bests = {"race":self.modes.challenge_recording} if not self.modes.challenge_recording.is_empty() else {}
	self.race_state.game.call("_prepare_personal_ghost")

func run_prepare_race_rating(track: NativeTrack) -> void:
	var previous_vote: Variant = self.race_state.game.get("cloud_rating")
	if is_instance_valid(previous_vote): previous_vote.abandon()
	self.race_state.game.set("cloud_rating",null)
	if self.race_state.ticket.is_empty() or bool(self.race_state.game.get("editor_test")) or not track.metadata.has("cloud_version"): return
	var vote: Node = load("res://backend/finish_rating.gd").new()
	vote.client = client
	vote.sync = self.cloud
	if self.modes.rivalry_racing: vote.rivalry_sync = self.rivalry
	vote.version = str(track.metadata.cloud_version)
	vote.creator_id = str(track.metadata.get("cloud_creator_id",""))
	self.cloud.add_child(vote)
	self.race_state.game.set("cloud_rating",vote)

