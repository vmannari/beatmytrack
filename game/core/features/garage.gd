extends Node
## Garage composition. Owns its page and free-drive scene; retained resources share GarageState.
const GarageState = preload("res://core/garage_state.gd")
var garage_state: GarageState
const Navigation = preload("res://core/navigation_state.gd")
var navigation: Navigation
const RaceState = preload("res://core/race_state.gd")
var race_state: RaceState
const Modes = preload("res://core/competition_state.gd")
var modes: Modes
var client: Node
var track_title: Callable
var preview_allowed: Callable
var opening_allowed: Callable
var actions = preload("res://garage/controller_actions.gd").new()
var records: LocalRecords
var cloud: Node
var lifecycle: TrackLifecycle
var header_car_cache: Node
var achievements: Node
var cosmetic_economy: Node
var product_telemetry: Node
var content: VBoxContainer
var track_catalog: TrackCatalog
const RaceLoading = preload("res://ui/race_loading.gd")

func run_garage(parent: Control = null) -> void:
	if parent == null: parent = self.content
	if is_instance_valid(garage_state.page) and garage_state.page.records != self.records:
		garage_state.page.get_parent().remove_child(garage_state.page)
		garage_state.page.queue_free()
		garage_state.page = null
	if is_instance_valid(garage_state.page) and garage_state.page.records == self.records:
		var sliding: bool = is_instance_valid(garage_state.preloader) and garage_state.preloader.motion_running.call()
		garage_state.page.showroom.set_menu_departing(navigation.screen != "garage" or sliding)
		if garage_state.page.get_parent() != parent: garage_state.page.reparent(parent,false)
		garage_state.page.showroom._reflection_visibility()
		garage_state.page.refresh_selection()
		garage_state.page.circuit_title = track_title.call(self.navigation.selected_track).to_upper()
		return
	var page = GaragePage.new()
	garage_state.page = page
	# A prepared studio transfers directly; an early visit presents the page
	# with a neutral car while the exact saved live studio prepares underneath.
	page.cached_carousel = true
	page.shared_header_cache = self.header_car_cache
	page.prepared_pictures=garage_state.preloader.picture_pool() if is_instance_valid(garage_state.preloader) else {}
	page.preview_can_render=preview_allowed
	if is_instance_valid(garage_state.preloader): page.preloaded_showroom=garage_state.preloader.take()
	page.progressive_entry=page.preloaded_showroom==null or page.preloaded_showroom.preparing
	page.opening_can_begin=opening_allowed
	page.achievements = self.achievements
	page.news_client = client.news
	page.account_requested.connect(actions.open_account)
	page.records = self.records
	page.economy = self.cosmetic_economy
	page.circuit_title = track_title.call(self.navigation.selected_track).to_upper()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.vehicle_selected.connect(actions.select_vehicle)
	page.race_requested.connect(func() -> void: actions.start_race.call(self.navigation.selected_track,false))
	page.free_drive_requested.connect(run_start_garage_free_drive)
	page.news_race_requested.connect(run_race_news_story)
	page.news_share_requested.connect(actions.share_track_link)
	page.circuit_requested.connect(actions.open_library.bind("all"))
	page.save_failed.connect(func() -> void: actions.notice.call("Garage changes could not be saved. Check free storage space."))
	parent.add_child(page)

func run_start_garage_free_drive() -> void:
	if self.navigation.screen != "garage" or self.race_state.starting or is_instance_valid(self.race_state.game) or is_instance_valid(self.race_state.loading): return
	var original_scope: String = self.lifecycle.scope()
	var navigation: int = self.navigation.generation
	var vehicle: String = VehicleCatalog.selected
	var selection: NativeTrack = self.navigation.selected_track
	var loading: RaceLoading = actions.open_race_loading.call()
	var loading_id: int = loading.get_instance_id()
	loading.configure("Parking hall","night_city",PackedVector2Array(),true)
	loading.facts_label.text = "P1 parking hall · Free drive · 120 × 72 m"
	loading.stage("Opening parking hall…")
	self.race_state.starting = true
	await actions.present_race_loading.call()
	if actions.race_preparation_changed.call(loading_id,original_scope,navigation,"garage",vehicle,selection): return
	actions.stop_menu_page_motion.call()
	actions.race_menu_visible.call(false)
	# Driving dependencies are needed only after the explicit Test drive cover.
	# Loading this feature for ordinary Garage entry must not parse that scene.
	self.race_state.game = load("res://garage/parking_hall_drive.tscn").instantiate()
	self.race_state.game.process_mode = Node.PROCESS_MODE_DISABLED
	self.race_state.game.cooperative_preparation = true
	self.race_state.game.preparation_current = actions.race_installation_current.bind(loading_id,original_scope,navigation,"garage",vehicle,selection)
	self.race_state.game.vehicle_id = vehicle
	self.race_state.game.preference_records = self.records
	self.race_state.game.exit_requested.connect(actions.leave_race)
	add_child(self.race_state.game)
	var prepared_game: Node = self.race_state.game
	while is_instance_valid(prepared_game) and self.race_state.game == prepared_game and not prepared_game.preparation_complete:
		await get_tree().process_frame
		if actions.race_preparation_changed.call(loading_id,original_scope,navigation,"garage",vehicle,selection):
			actions.discard_preparing_game.call(prepared_game)
			return
	if not is_instance_valid(prepared_game) or self.race_state.game != prepared_game: return
	if is_instance_valid(prepared_game.world_render_preparation):
		loading.stage("Preparing your drive...")
		var stage_current: Callable = actions.race_installation_current.bind(loading_id,original_scope,navigation,"garage",vehicle,selection)
		if not await prepared_game.world_render_preparation.prepare(actions.present_race_loading,stage_current):
			if is_queued_for_deletion(): return
			actions.race_preparation_changed.call(loading_id,original_scope,navigation,"garage",vehicle,selection)
			if is_instance_valid(prepared_game): actions.discard_preparing_game.call(prepared_game)
			actions.close_race_loading.call(loading_id)
			return
	var touch: TouchControls = self.race_state.game.hud.touch
	touch.control_scale = self.race_state.touch_scale
	touch.left_handed = self.race_state.left_handed
	touch.haptic_strength = float(self.records.settings.get("steering_haptics",0.2))
	touch.layout = ControlLayout.from_settings(self.records.settings)
	touch.show_labels = bool(self.records.settings.get("control_labels",true))
	self.race_state.game.call("_process",0.0)
	await actions.present_race_loading.call()
	if actions.race_preparation_changed.call(loading_id,original_scope,navigation,"garage",vehicle,selection):
		actions.discard_preparing_game.call(prepared_game)
		return
	self.race_state.game.preparation_current = Callable()
	self.race_state.game.process_mode = Node.PROCESS_MODE_INHERIT
	actions.close_race_loading.call(loading_id)

func run_leave_garage_free_drive() -> void:
	var previous_game: Node = self.race_state.game
	self.race_state.game = null
	previous_game.cancel_preparation()
	previous_game.get_parent().remove_child(previous_game)
	previous_game.queue_free()
	if self.product_telemetry != null: self.product_telemetry.set_transport_allowed(true)
	actions.race_menu_visible.call(true)
	GameSoundtrack.instance().show_menu()
	if not self.navigation.queued_track_link.is_empty():
		var value: String = self.navigation.queued_track_link
		self.navigation.queued_track_link = ""
		actions.receive_track_link.call_deferred(value)
	elif not self.modes.challenge_queued_invitation.is_empty():
		var value: String = self.modes.challenge_queued_invitation
		self.modes.challenge_queued_invitation = ""
		actions.receive_challenge.call_deferred(value)

func run_race_news_story(story: Dictionary) -> void:
	if self.navigation.screen != "garage" or not is_instance_valid(garage_state.page) or garage_state.page.section != "news" or self.race_state.starting or is_instance_valid(self.race_state.loading): return
	if str(story.get("version_id","")).is_empty() and str(story.get("authoring_id","")).is_empty(): return
	var scope: String = self.lifecycle.scope()
	var navigation: int = self.navigation.generation
	var vehicle: String = VehicleCatalog.selected
	var selection: NativeTrack = self.navigation.selected_track
	var preview_track = NativeTrack.new()
	preview_track.metadata = {"title":str(story.get("track_name","Track"))}
	var points: Variant = story.get("track_points",[])
	if points is Array:
		for point: Variant in points.slice(0,96):
			if point is Array and point.size() >= 2 and (point[0] is float or point[0] is int) and (point[1] is float or point[1] is int):
				var p = Vector2(float(point[0]),float(point[1]))
				if is_finite(p.x) and is_finite(p.y) and absf(p.x) <= 100000 and absf(p.y) <= 100000: preview_track.route.append(p)
	var loading: RaceLoading = actions.open_race_loading.call(preview_track)
	var loading_id: int = loading.get_instance_id()
	# The article has no biome metadata; show only known facts until it arrives.
	loading.scenery.texture = null
	loading.facts_label.text = "5 laps  ·  "+VehicleCatalog.title()
	loading.stage("Opening track...")
	self.race_state.starting = true
	await actions.present_race_loading.call()
	if run_news_race_changed(loading_id,scope,navigation,vehicle,selection): return
	var cancelled: Callable = run_news_race_changed.bind(loading_id,scope,navigation,vehicle,selection)
	var entry: Dictionary = await self.cloud.news_story_entry(story,cancelled)
	if run_news_race_changed(loading_id,scope,navigation,vehicle,selection): return
	if entry.is_empty():
		actions.close_race_loading.call(loading_id)
		actions.notice.call(self.cloud.last_error)
		return
	loading.configure(str(entry.name),str(entry.get("theme","pine")),self.cloud.metadata_track(entry).route)
	loading.stage("Downloading track...")
	var downloaded: Dictionary = await self.cloud.download_document(entry,cancelled)
	if run_news_race_changed(loading_id,scope,navigation,vehicle,selection): return
	if downloaded.is_empty():
		actions.close_race_loading.call(loading_id)
		actions.notice.call(self.cloud.last_error)
		return
	loading.stage("Preparing track...")
	var ready: Variant = await client._background(self.cloud.compile_document.bind(entry,downloaded))
	if run_news_race_changed(loading_id,scope,navigation,vehicle,selection): return
	if not ready is NativeTrack:
		actions.close_race_loading.call(loading_id)
		actions.notice.call("Track could not be prepared. Try again.")
		return
	self.cloud.remember_compiled_entry(entry,ready)
	actions.ensure_track_catalog.call()
	self.track_catalog.remember_track(entry,ready)
	self.navigation.selected_track = ready
	self.race_state.starting = false
	await actions.start_race.call(ready,false,false,{},loading)
	# Standard admission can reject a newly blocked creator before starting.
	if not self.race_state.starting: actions.close_race_loading.call(loading_id)

func run_news_race_changed(loading_id: int, scope: String, navigation: int, vehicle: String, selection: NativeTrack) -> bool:
	if actions.race_preparation_changed.call(loading_id,scope,navigation,"garage",vehicle,selection): return true
	if not is_instance_valid(garage_state.page) or garage_state.page.section != "news":
		actions.close_race_loading.call(loading_id)
		return true
	return false

