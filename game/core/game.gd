extends Node
## Composition and lifecycle; canonical dynamics live in VehicleSimulation.

const SandDustEffect = preload("res://vehicle/sand_dust.gd")
const ImpactCracksEffect = preload("res://camera/impact_cracks.gd")
const GraphicsPreferences = preload("res://presentation/graphics_preferences.gd")
const HandlingTestPresets = preload("res://vehicle/handling_test_presets.gd")

signal exit_requested
signal race_completed
signal retry_requested
signal edit_here_requested(position: Vector2)
signal practice_lap_completed
signal handling_test_started

var practice_validation: TrackSession
var practice_validation_eligible: bool = true

var storm_weather: Control
const AMBIENCE_BY_THEME: Dictionary = {
	"pine":["grass_birds","grass_nature"],
	"desert":["desert_ambience","desert_rattlesnake"],
	"night_city":["night_ambience"],
	"winter":["winter_wind"]
}
var _ambience_nodes: Dictionary = {}
var _active_ambience: Array[Node] = []
var night_ambience: Node:
	get: return _ambience_node("night_ambience")
var grass_birds: Node:
	get: return _ambience_node("grass_birds")
var grass_flock: Node3D
var grass_nature: Node:
	get: return _ambience_node("grass_nature")
var desert_ambience: Node:
	get: return _ambience_node("desert_ambience")
var desert_sand_wind: Node3D
var desert_rattlesnake: Node:
	get: return _ambience_node("desert_rattlesnake")
var winter_wind: Node:
	get: return _ambience_node("winter_wind")
var winter_snow_wind: Node3D
var weather_layer: CanvasLayer
var mobile_world_aa: CanvasLayer
var biome_light: DirectionalLight3D
var biome_environment: Environment
var initial_track: NativeTrack
var production_mode: bool = false
var editor_test: bool = false
var free_drive_mode: bool = false
var attempt_practice: bool = false
var handling_test_enabled: bool = true
var handling_test_index: int = -1
var countdown_ticks: int = 0
var cooperative_preparation: bool = false
var _preparation_slice_started: int = 0
var preparation_complete: bool = false
var preparation_current: Callable
var _preparation_cancelled: bool = false
var _preparation_backgrounded: bool = false
var _ground_preparation_job: RefCounted
var cold_race_preparation: RefCounted
var preparation_costs: Dictionary = {}
var countdown_label: Label
var race_cues: Control
var finish_sim: VehicleSimulation
var finish_ticks: int = 0
var rating_records: LocalRecords
var cloud_rating: Node
var preference_records: LocalRecords
var attempt_evidence: RefCounted = preload("res://race/attempt_evidence.gd").new()
var online_frames := PackedInt64Array()
var online_rewinds: Array = []
var race_proof = preload("res://backend/race_proof.gd").new()
var resume_client: Node
var resume_ticket_id: String = ""
var resume_credits: Node
var rewind_history := RewindHistory.new()
var rewind_panel: CanvasLayer
var rewind_origin: Dictionary = {}
var rewind_choices: Array[Dictionary] = []
var rewind_selected: int = 0
var rewind_was_paused: bool = false
var rewind_return := RewindReturn.new()
var rewind_ghosts: Node3D
var personal_ghost: PersonalGhost
var prepared_road_packet: Dictionary = {}
var prepare_roads_on_world_miss: bool = false
var ghost_mode: String = "lap"
var opponent_ghost: bool = false
var ghost_run := PersonalGhostRun.new()
var ghost_store: LocalGhosts
var ghost_bests: Dictionary = {}
var music_personal_ghosts: Dictionary = {}
var finish_rating_pending: bool = false
const FINISH_TICKS: int = 216

const PROFILE_PATHS: Array[String] = HandlingSelection.PROFILE_PATHS
var profile_index: int = HandlingSelection.ORIGINAL_PLUS_INDEX
var resume_after_handling: bool = false
var vehicle_id: String = VehicleCatalog.selected
var handling: HandlingConfig
var sim: VehicleSimulation
var yard := PlaygroundData.new()
var driver := DriverInput.new()
var launch_early: bool = false
var launch_countdown_seen: bool = false
var frame := DriveFrame.new()
var tire_effect_frame := DriveFrame.new()
var recorder := HandlingRecorder.new()
var car: CarVisual
var car_weathering := VehicleWeathering.new()
var electric_glass_lighting := preload("res://race/electric_glass_lighting.gd").new()
var condition_save_elapsed: float = 0.0
var contact_shadow: MeshInstance3D
var cloud_shadow: MeshInstance3D
var cloud_elapsed: float = 0.0
var contact_lighting_enabled: bool = true
var camera: FollowCamera
var impact_cracks: Control
var trails: SkidTrails
var sand_dust: SandDustEffect
var vehicle_audio: VehicleAudio
var drift_haptics = preload("res://platform/drift_haptics.gd").new()
var drift_haptics_enabled: bool = true
var hud: PlaygroundHUD
var paused: bool = false
var _paused_presentation_key: Array = []
var presentation_world_updates: int = 0
var world_render_preparation: Node
var previous_position: Vector2
var previous_heading: float = 0.0
var demo_capture: bool = false
var capture_path: String = ""
var track_index: int = -1
var TRACK_NAMES: Array[String] = BuiltinTracks.ids()
var native_track: NativeTrack
var lap_telemetry := LapTelemetry.new()
var track_session: TrackSession
var daily_elimination: RefCounted
var track_ground: Node3D
var track_debug: TrackDebug
var ai_enabled: bool = false
var route_driver := RouteDriver.new()
var overview: bool = false
var capture_tick: int = 0
var bridge_presentation: BridgePresentation
var checkpoint_marker: CheckpointMarker
var profile_enabled: bool = false
var profile_sim_us: int = 0
var profile_rules_us: int = 0
var profile_ai_us: int = 0
var profile_present_us: int = 0
var profile_particles_us: int = 0
var profile_trails_us: int = 0
var profile_telemetry_us: int = 0
var profile_weather_us: int = 0
var profile_car_us: int = 0
var profile_props_us: int = 0
var profile_camera_us: int = 0
var profile_hud_us: int = 0
var profile_audio_us: int = 0
var profile_contact_us: int = 0
var profile_music_us: int = 0
var profile_water_us: int = 0
var profile_history_us: int = 0
var profile_condition_us: int = 0
var profile_weathering_us: int = 0
var profile_physics_total_us: int = 0
var profile_process_total_us: int = 0
var condition_save_count: int = 0
var weathering_prepared: bool = false
var bridge_prepared: bool = false
var bridge_preparation_meshes: int = 0
var bridge_preparation_ms: float = 0.0
var hazards_prepared: bool = false
var hazard_preparation_meshes: int = 0
var trails_prepared: bool = false
var effects_prepared: bool = false
var effect_preparation_counts: Dictionary = {}
var night_preparation: Dictionary = {"drawn":false,"items":0,"contexts":0,"sets":0,"elapsed_ms":0.0,"truncated":0,"light_limit":false}
var hitch_diagnostics_enabled: bool = true
var hitch_diagnostics_detailed: bool = OS.is_debug_build()
var hitch_diagnostics: Node
var profile_skip_telemetry: bool = false
var _render_viewport: Viewport
var _base_msaa: Viewport.MSAA = Viewport.MSAA_DISABLED
var _base_render_scale: float = 1.0
var _graphics: Dictionary = {}
var shader_profile: Node
var shader_telemetry: Node
var _shadow_size_changed: bool = false
var _base_shadow_size: int = 1024
var _base_shadow_16_bits: bool = true
var _presentation_has_water: bool = false
const MOBILE_WORLD_PIXEL_BUDGET: float = 1500000.0


func _ready() -> void:
	if preference_records != null:
		drift_haptics_enabled = bool(preference_records.settings.get("drift_haptics", true))
	_render_viewport = get_viewport()
	_base_msaa = _render_viewport.msaa_3d
	_graphics = GraphicsPreferences.preferences(preference_records.settings if preference_records != null else {})
	var safe_depth: bool = OS.has_feature("mobile") and load("res://track/mobile_world_aa.gd").required(true,RenderingServer.get_current_rendering_method(),RenderingServer.get_video_adapter_name())
	var aa: Dictionary = GraphicsPreferences.antialiasing(_graphics.anti_aliasing,_base_msaa,safe_depth)
	_render_viewport.msaa_3d = aa.msaa
	if aa.fxaa:
		# Adreno's implicit MSAA depth copy loses opaque surfaces and corrupts
		# soft particles/contact shadows. Preserve AA after the world instead.
		_render_viewport.msaa_3d = Viewport.MSAA_DISABLED
		mobile_world_aa = load("res://track/mobile_world_aa.gd").new()
		add_child(mobile_world_aa)
	_base_render_scale = _render_viewport.scaling_3d_scale
	_base_shadow_size = int(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/size"))
	_base_shadow_16_bits = bool(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/16_bits"))
	var shadow_size: int = GraphicsPreferences.shadow_size(_graphics.shadow_quality)
	if shadow_size > 0:
		RenderingServer.directional_shadow_atlas_set_size(shadow_size,_base_shadow_16_bits)
		_shadow_size_changed = true
	_render_viewport.size_changed.connect(_refresh_render_scale)
	if Engine.physics_ticks_per_second != VehicleSimulation.TICK_RATE:
		push_error("Project physics rate must match the canonical 120 Hz step.")
		get_tree().quit(1)
		return
	handling = VehicleCatalog.config(vehicle_id, profile_index)
	sim = VehicleSimulation.new(handling)
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--track="):
			track_index = TRACK_NAMES.find(argument.trim_prefix("--track="))
		if argument == "--overview": overview = true
		if argument == "--ai": ai_enabled = true
		if argument.begins_with("--capture-tick="): capture_tick = int(argument.trim_prefix("--capture-tick="))
	if track_index >= 0:
		native_track = NativeTrack.read("res://resources/tracks/" + TRACK_NAMES[track_index] + ".json")
		yard = native_track
	if initial_track != null:
		native_track = initial_track
		yard = native_track
	shader_profile = preload("res://rendering/biome_shader_profile.gd").new()
	add_child(shader_profile)
	shader_profile.begin(self,shader_telemetry)
	var world: Node3D = $World
	countdown_ticks = 360 if production_mode and not editor_test else 0
	# Load the sound bank while the ground worker and scenery reader run.
	vehicle_audio = VehicleAudio.new()
	add_child(vehicle_audio)
	await _build_ground(world)
	if not _preparation_is_current(): return
	var renderer: String = RenderingServer.get_current_rendering_method()
	var fit_directional_shadows: bool = renderer == "mobile"
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-58, -35, 0)
	light.light_color = Color("fff1d8")
	light.light_energy = 1.0
	light.shadow_enabled = true
	# One stable shadow projection suits the compact overhead view.
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.directional_shadow_max_distance = 65.0
	if fit_directional_shadows:
		# Fade beyond the visible terrain even at the shallowest angle and widest zoom.
		light.directional_shadow_fade_start = 0.95
	elif renderer == "gl_compatibility":
		# Reduce the gap at shadow contacts while keeping the projection size and fill cost.
		light.shadow_normal_bias = 1.25
	world.add_child(light)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("647158")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("bac8ce")
	environment.environment.ambient_light_energy = 0.35
	world.add_child(environment)
	biome_light = light
	biome_environment = environment.environment
	var preparation_mark: int = Time.get_ticks_usec() if profile_enabled else 0
	_update_weather()
	if profile_enabled: preparation_costs.weather_us = Time.get_ticks_usec()-preparation_mark
	if not await _preparation_checkpoint(): return
	checkpoint_marker = CheckpointMarker.new()
	world.add_child(checkpoint_marker)
	preparation_mark = Time.get_ticks_usec() if profile_enabled else 0
	car = CarVisual.new()
	car.cooperative_build = cooperative_preparation
	car.vehicle_id = vehicle_id
	# The stronger model reduction is a local, next-race graphics preference.
	# The retired preference remains ignored; existing profiles default to standard.
	car.simple_model = true
	if preference_records != null:
		car.livery = VehicleLivery.for_car(preference_records.settings, vehicle_id)
		car.customisation = VehicleCustomisation.for_car(preference_records.settings, vehicle_id)
	world.add_child(car)
	while not car.model_ready:
		if not await _preparation_checkpoint(true): return
	if profile_enabled: preparation_costs.car_us = Time.get_ticks_usec()-preparation_mark
	if profile_enabled:
		preparation_costs.car_yields = car.model_yields
		preparation_costs.car_slice_max_us = car.model_max_slice_us
		preparation_costs.car_slice_at = car.model_slice_at
	# Weather is created before the car during startup; bind its real footprint
	# as soon as the presentation node exists.
	preload("res://presentation/rally_finish.gd").apply_paint(car)
	preload("res://presentation/rally_finish.gd").apply_driving_glass(car)
	if winter_snow_wind != null: winter_snow_wind.car_visual = car
	if production_mode and not editor_test and native_track != null and preference_records != null:
		personal_ghost = PersonalGhost.new()
		world.add_child(personal_ghost)
		personal_ghost.configure(car,false)
	contact_shadow = ContactShading.car_shadow(world)
	car.set_night_headlights(native_track != null and native_track.metadata.get("theme","pine") == "night_city")
	electric_glass_lighting.configure(car, str(native_track.metadata.get("theme", "pine")) if native_track != null else "pine")
	preparation_mark = Time.get_ticks_usec() if profile_enabled else 0
	car_weathering.configure(car, str(native_track.metadata.get("theme", "pine")) if native_track != null else "pine", handling)
	car_weathering.restore(VehicleCondition.read(preference_records, vehicle_id))
	if profile_enabled: preparation_costs.weathering_us = Time.get_ticks_usec()-preparation_mark
	if not await _preparation_checkpoint(): return
	preparation_mark = Time.get_ticks_usec() if profile_enabled else 0
	trails = SkidTrails.new()
	trails.visible = not handling.air_cushion
	trails.wheelbase = handling.wheelbase
	trails.track_width = handling.track_width
	world.add_child(trails)
	sand_dust = SandDustEffect.new()
	sand_dust.visible = not handling.air_cushion
	sand_dust.wheelbase = handling.wheelbase
	sand_dust.track_width = handling.track_width
	sand_dust.collision_radius = handling.collision_radius
	world.add_child(sand_dust)
	sand_dust.prepare_track(native_track)
	if native_track != null and native_track.metadata.get("theme", "pine") == "winter":
		await sand_dust.configure_snow_surface(track_ground,cooperative_preparation,_preparation_is_current)
		if not _preparation_is_current(): return
	vehicle_audio.configure(vehicle_id,handling,car)
	if profile_enabled: preparation_costs.effects_audio_wall_us = Time.get_ticks_usec()-preparation_mark
	if not await _preparation_checkpoint(): return
	if cooperative_preparation and DisplayServer.get_name() != "headless":
		preparation_mark = Time.get_ticks_usec() if profile_enabled else 0
		world_render_preparation = preload("res://race/world_render_preparation.gd").new()
		world_render_preparation.isolate_draws = true
		add_child(world_render_preparation)
		world_render_preparation.hold(world)
		if profile_enabled: preparation_costs.hold_us = Time.get_ticks_usec()-preparation_mark
	preparation_mark = Time.get_ticks_usec() if profile_enabled else 0
	camera = FollowCamera.new()
	camera.fit_directional_shadows = fit_directional_shadows
	if preference_records != null:
		camera.set_mode(str(preference_records.settings.get("camera_mode", "overhead")))
		camera.speed_zoom_enabled = bool(preference_records.settings.get("camera_speed_zoom", true))
		camera.speed_zoom_strength = float(preference_records.settings.get("camera_speed_zoom_strength", CameraProfile.DEFAULT_SPEED_ZOOM_STRENGTH))
	world.add_child(camera)
	camera.current = true
	_update_cloud_shadows()
	hud = PlaygroundHUD.new()
	hud.production_mode = production_mode
	hud.editor_test = editor_test
	hud.free_drive_mode = free_drive_mode
	hud.handling_test_enabled = handling_test_enabled
	hud.handling_test_index = handling_test_index
	hud.community_client = resume_client
	hud.config = handling
	hud.driver = driver
	add_child(hud)
	hud.direction_requested.connect(func() -> void:
		if sim.state.velocity.length() > 0.15: return
		driver.reverse_selected = not driver.reverse_selected
		hud.direction_button.text = "R" if driver.reverse_selected else "D")
	impact_cracks = ImpactCracksEffect.new()
	add_child(impact_cracks)
	impact_cracks.configure(str(native_track.metadata.get("theme", "pine")) if native_track != null else "pine")
	hud.restart_requested.connect(func() -> void:
		if production_mode and not editor_test: retry_requested.emit()
		else: restart())
	hud.rewind_requested.connect(open_rewind)
	hud.pause_requested.connect(toggle_pause)
	hud.profile_requested.connect(select_profile)
	hud.handling_menu_opened.connect(_open_handling_menu)
	hud.handling_menu_closed.connect(_close_handling_menu)
	hud.handling_edited.connect(restart)
	hud.handling_test_requested.connect(select_handling_test)
	hud.record_requested.connect(toggle_recording)
	hud.track_requested.connect(cycle_track)
	hud.exit_requested.connect(func() -> void: exit_requested.emit())
	hud.edit_here_requested.connect(_edit_here)
	track_debug = TrackDebug.new()
	var debug_layer := CanvasLayer.new()
	debug_layer.layer = 5
	add_child(debug_layer)
	debug_layer.add_child(track_debug)
	countdown_label = Label.new()
	countdown_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	countdown_label.offset_left = -160
	countdown_label.offset_right = 160
	countdown_label.offset_top = -170
	countdown_label.offset_bottom = -70
	countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	countdown_label.add_theme_font_override("font", RaceHUDStyle.DISPLAY)
	countdown_label.add_theme_color_override("font_color", RaceHUDStyle.TEXT)
	countdown_label.add_theme_font_size_override("font_size",26)
	countdown_label.add_theme_color_override("font_outline_color",Color("172129"))
	countdown_label.add_theme_constant_override("outline_size",0)
	countdown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var launch_notice: Control = preload("res://ui/launch_notice.gd").new()
	debug_layer.add_child(launch_notice)
	launch_notice.add_child(countdown_label)
	launch_notice.label = countdown_label
	race_cues = preload("res://ui/race_cues.gd").new()
	debug_layer.add_child(race_cues)
	resume_credits = preload("res://platform/resume_credits.gd").new()
	resume_credits.client = resume_client
	resume_credits.show_ads = OS.is_debug_build() and preference_records != null and bool(preference_records.settings.get("development_show_ads", false))
	add_child(resume_credits)
	if profile_enabled: preparation_costs.hud_setup_us = Time.get_ticks_usec()-preparation_mark
	if not await _preparation_checkpoint(): return
	preparation_mark = Time.get_ticks_usec() if profile_enabled else 0
	restart()
	if profile_enabled: preparation_costs.restart_us = Time.get_ticks_usec()-preparation_mark
	preparation_complete = true
	if _preparation_backgrounded and not paused: toggle_pause(false)
	if "--race-hitch-detail" in OS.get_cmdline_user_args(): hitch_diagnostics_detailed = true
	if hitch_diagnostics_enabled:
		preparation_mark = Time.get_ticks_usec() if profile_enabled else 0
		hitch_diagnostics = preload("res://diagnostics/race_hitch_monitor.gd").new()
		hitch_diagnostics.game = self
		hitch_diagnostics.detailed = hitch_diagnostics_detailed
		add_child(hitch_diagnostics)
		if profile_enabled: preparation_costs.diagnostics_us = Time.get_ticks_usec()-preparation_mark
	print("PLAYGROUND_READY")
	if OS.is_debug_build():
		for argument: String in OS.get_cmdline_user_args():
			if argument == "--demo":
				demo_capture = true
			if argument.begins_with("--capture="):
				capture_path = argument.trim_prefix("--capture=")
		if not capture_path.is_empty() and not demo_capture and capture_tick == 0:
			_capture_frame()


func _physics_process(_delta: float) -> void:
	var started: int = Time.get_ticks_usec() if profile_enabled else 0
	_advance_physics(_delta)
	if profile_enabled: profile_physics_total_us += Time.get_ticks_usec() - started

func _advance_physics(_delta: float) -> void:
	if not preparation_complete or sim == null or paused:
		return
	if finish_sim != null:
		_advance_finish()
		return
	if countdown_ticks > 0:
		frame = driver.sample()
		launch_countdown_seen = true
		launch_early = launch_early or frame.throttle > 0
		race_cues.show_start(countdown_ticks, 0)
		countdown_label.text = ""
		countdown_ticks -= 1
		if countdown_ticks == 0: race_cues.show_start(0, 0)
		return
	if not rewind_return.step_due(): return
	race_cues.show_start(0, sim.state.tick) if production_mode and not editor_test else race_cues.reset()
	previous_position = sim.state.position
	previous_heading = sim.state.heading
	if hud.direction_button != null:
		hud.direction_button.disabled = sim.state.velocity.length() > 0.15
		hud.direction_button.text = "R" if driver.reverse_selected else "D"
	var layer_before_step: int = int(sim.state.track_elevated)
	frame = driver.sample()
	var profile_start: int = Time.get_ticks_usec() if profile_enabled else 0
	if ai_enabled and native_track != null:
		frame = route_driver.sample(sim.state, native_track, handling)
	if profile_enabled:
		profile_ai_us += Time.get_ticks_usec() - profile_start
		profile_start = Time.get_ticks_usec()
	if demo_capture:
		frame = DriveFrame.sample(0.7 if sim.state.tick > 190 else 0.0, 1.0, 0.0)
	if online_frames.is_empty() and sim.state.tick == 0 and launch_countdown_seen and production_mode and not editor_test:
		frame.launch_start = 2 if launch_early else 1
		LaunchStart.initialize(sim.state,frame.launch_start)
		if not rewind_history.entries.is_empty() and int(rewind_history.entries[0].tick) == 0:
			rewind_history.entries[0].state = RewindHistory.pack_state(sim.state)
	if production_mode and not free_drive_mode and not attempt_evidence.overflow and (not editor_test or not practice_validation.finished):
		attempt_evidence.append_input(online_frames,frame)
		if attempt_evidence.overflow:
			race_proof.overflow = true
			ghost_run.overflow = true
			if editor_test: practice_validation_eligible = false
			hud.message_label.text = "Recording limit reached. Restart for a validated result, or keep driving locally."
	vehicle_audio.begin_physics_feedback()
	var incoming_contact_velocity: Vector2 = sim.state.velocity
	sim.step(frame, yard)
	var contact_start: int = Time.get_ticks_usec() if profile_enabled else 0
	vehicle_audio.resolved_contact(sim.state,native_track,incoming_contact_velocity,previous_position,previous_heading)
	if profile_enabled: profile_contact_us += Time.get_ticks_usec() - contact_start
	if production_mode and not editor_test and sim.state.tick < 180:
		countdown_label.text = sim.state.launch_result.to_upper()
		countdown_label.modulate.a = 1.0 - smoothstep(120.0,180.0,float(sim.state.tick))
	elif not countdown_label.text.is_empty(): countdown_label.text = ""
	if sim.state.collision_impulse != Vector2.ZERO:
		var resolved_impact: Vector2 = sim.state.collision_impulse
		camera.add_collision_impact(resolved_impact)
		car.add_collision_impact(sim.state,resolved_impact)
		if vehicle_id not in ["kart", "forklift"]:
			impact_cracks.show_impact(resolved_impact)
		GameSoundtrack.instance().notify_collision(self,resolved_impact.length())
	if sim.state.scrape_strength > 0.0:
		car.add_scrape(sim.state)
		vehicle_audio.scrape(sim.state.scrape_strength,sim.state.scrape_speed)
	var roughness: float = native_track.off_road_rumble(sim.state,handling) if native_track != null else 0.0
	var off_track_rumble: float = smoothstep(3.0, 22.0, sim.state.velocity.length()) * roughness
	camera.set_off_track_rumble(off_track_rumble)
	if profile_enabled:
		profile_sim_us += Time.get_ticks_usec() - profile_start
		profile_start = Time.get_ticks_usec()
	if native_track != null and editor_test:
		_advance_practice_validation(previous_position,sim.state.position,sim.state.route_index,layer_before_step)
	if native_track != null and not editor_test:
		track_session.advance(native_track, previous_position, sim.state.position, sim.state.route_index,sim.state.track_elevated,layer_before_step)
		if daily_elimination != null: daily_elimination.observe(track_session)
		if production_mode: race_proof.capture(sim.state,track_session)
		if profile_enabled:
			profile_rules_us += Time.get_ticks_usec() - profile_start
			profile_start = Time.get_ticks_usec()
		if not (profile_enabled and profile_skip_telemetry):
			lap_telemetry.observe_incidents(track_session, native_track, sim.state, handling)
			lap_telemetry.observe(track_session, native_track, sim.state.position, sim.state.velocity.length(), attempt_practice)
		if profile_enabled: profile_telemetry_us += Time.get_ticks_usec() - profile_start
		var history_start: int = Time.get_ticks_usec() if profile_enabled else 0
		if production_mode: rewind_history.capture(sim.state,track_session,false,lap_telemetry,impact_cracks.side_damage)
		if ghost_store != null: ghost_run.capture(sim.state,track_session,native_track,bridge_presentation,handling)
		if profile_enabled: profile_history_us += Time.get_ticks_usec() - history_start
		if production_mode and track_session.finished:
			_begin_finish()
	profile_start = Time.get_ticks_usec() if profile_enabled else 0
	var tire_input: DriveFrame = _tire_effect_frame(frame)
	if trails.visible: trails.sample(sim.state, tire_input, bridge_presentation, native_track)
	if profile_enabled: profile_trails_us += Time.get_ticks_usec() - profile_start
	var particle_start: int = Time.get_ticks_usec() if profile_enabled else 0
	if sand_dust.visible: sand_dust.sample(sim.state, tire_input, native_track, bridge_presentation)
	if profile_enabled: profile_particles_us += Time.get_ticks_usec() - particle_start
	recorder.append(frame, sim.state)
	if recorder.active and recorder.frames.size() >= HandlingRecorder.LIMIT:
		_save_recording()
	if demo_capture and sim.state.tick == 400:
		demo_capture = false
		paused = true
		_capture_frame()
	if capture_tick > 0 and sim.state.tick == capture_tick and not capture_path.is_empty():
		paused = true
		_capture_frame()


func _begin_finish() -> void:
	car_weathering.present(sim.state, native_track, false)
	_save_condition()
	race_cues.reset()
	# A separate simulation coasts visually; scored state and telemetry stay at the line.
	finish_sim = VehicleSimulation.new(handling)
	finish_sim.prepare_ground(native_track,bridge_presentation)
	for property: Dictionary in sim.state.get_property_list():
		if int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = sim.state.get(property.name)
			finish_sim.state.set(property.name, value.duplicate(true) if value is Array or value is Dictionary else value)
	finish_ticks = 0
	driver.clear()
	hud.touch.enabled = false
	race_cues.show_finish(0.0)
	finish_rating_pending = rating_records != null and not editor_test and not attempt_practice and int(rating_records.settings.get("track_ratings",{}).get(native_track.identity,0)) == 0
	if is_instance_valid(cloud_rating) and not editor_test and not attempt_practice:
		finish_rating_pending = cloud_rating.should_prompt()
	if finish_rating_pending:
		race_cues.prepare_rating(rating_records,native_track.identity,_complete_finish,cloud_rating)


func _advance_finish() -> void:
	# A late prefetch may still offer its unrated track during the short coast.
	if not finish_rating_pending and is_instance_valid(cloud_rating) and not editor_test and not attempt_practice and cloud_rating.should_prompt():
		finish_rating_pending = true
		race_cues.prepare_rating(rating_records,native_track.identity,_complete_finish,cloud_rating)
	previous_position = finish_sim.state.position
	previous_heading = finish_sim.state.heading
	# Retain steering briefly, then release it while gently braking through real collisions.
	var steering: float = finish_sim.state.steering * 0.97
	frame = DriveFrame.sample(steering, 0.0, 0.22)
	finish_sim.step(frame, yard)
	if trails.visible: trails.sample(finish_sim.state, _tire_effect_frame(frame), bridge_presentation, native_track)
	if sand_dust.visible: sand_dust.sample(finish_sim.state, _tire_effect_frame(frame), native_track, bridge_presentation)
	finish_ticks += 1
	race_cues.show_finish(minf(float(finish_ticks) / FINISH_TICKS,0.75) if finish_rating_pending else float(finish_ticks) / FINISH_TICKS)
	if finish_rating_pending and finish_ticks >= 90: race_cues.show_rating()
	if finish_ticks >= FINISH_TICKS and not finish_rating_pending:
		_complete_finish()


func _complete_finish(rating_selected: bool = false) -> void:
	if paused or race_cues.rating_confirmation != null: return
	_save_condition()
	paused = true
	if is_instance_valid(cloud_rating): cloud_rating.abandon()
	race_cues.reveal_results(rating_selected)
	race_completed.emit()


func _tire_effect_frame(input_frame: DriveFrame) -> DriveFrame:
	if not handling.single_pedal: return input_frame
	# D/R is a replay command, never a locked-wheel brake effect. Actual slip,
	# yaw and surface contacts still drive the ordinary marks and particles.
	tire_effect_frame.steer = input_frame.steer
	tire_effect_frame.throttle = input_frame.throttle
	tire_effect_frame.brake = 0
	tire_effect_frame.handbrake = 0
	return tire_effect_frame


func _process(delta: float) -> void:
	var started: int = Time.get_ticks_usec() if profile_enabled else 0
	_present_frame(delta)
	if profile_enabled: profile_process_total_us += Time.get_ticks_usec() - started

func _present_frame(delta: float) -> void:
	if not preparation_complete or sim == null: return
	if native_track != null: native_track.begin_creator_queries()
	_present_frame_scoped(delta)
	if native_track != null: native_track.end_creator_queries()

func _present_frame_scoped(delta: float) -> void:
	if not preparation_complete or sim == null:
		return
	if hud != null: hud.set_handling_test_hidden(countdown_ticks > 0 or track_session.finished)
	_present_drift_haptics(delta)
	var presented: VehicleSimulation = finish_sim if finish_sim != null else sim
	var profile_start: int = Time.get_ticks_usec() if profile_enabled else 0
	if storm_weather != null and storm_weather.visible: storm_weather.advance(delta,paused,finish_sim != null)
	for ambience: Node in _active_ambience: ambience.present(delta,paused,finish_sim != null)
	if _ambience_nodes.has("night_ambience"):
		var night_props: Node = track_ground.get_node_or_null("NightPropEffects") if is_instance_valid(track_ground) else null
		if night_props != null: night_props.advance(delta,paused)
	if sand_dust != null: sand_dust.set_water_paused(paused)
	if cloud_shadow != null and not paused:
		cloud_elapsed += delta
		(cloud_shadow.material_override as ShaderMaterial).set_shader_parameter("elapsed",cloud_elapsed)
	if profile_enabled: profile_weather_us += Time.get_ticks_usec() - profile_start
	profile_start = Time.get_ticks_usec() if profile_enabled else 0
	var section_start: int = profile_start
	var weight: float = Engine.get_physics_interpolation_fraction() if not paused else 1.0
	if not paused and finish_sim == null: weight = rewind_return.interpolation(weight)
	var point: Vector2 = previous_position.lerp(presented.state.position, weight)
	if desert_sand_wind != null: desert_sand_wind.present(delta, point, desert_ambience.strength, paused, finish_sim != null, desert_ambience.sand_lift)
	if winter_snow_wind != null: winter_snow_wind.present(delta, point, winter_wind.strength, paused, finish_sim != null)
	var heading: float = lerp_angle(previous_heading, presented.state.heading, weight)
	if paused:
		var pause_key: Array = [presented.state.tick,point,heading,countdown_ticks,finish_ticks,rewind_selected,overview,
			camera.mode,camera.speed_zoom_enabled,camera.speed_zoom_strength,get_viewport().get_visible_rect().size,
			TranslationServer.get_locale(),recorder.active,contact_lighting_enabled,ghost_mode,personal_ghost.mesh if personal_ghost != null else null]
		if pause_key == _paused_presentation_key:
			# Ambience/menu/music fades and camera settling remain live. Surface,
			# vehicle, props and HUD state are unchanged until an explicit invalidation.
			vehicle_audio.present(presented.state,frame,native_track,delta,true,countdown_ticks>0)
			GameSoundtrack.instance().present_race(self,sim.state,native_track,handling,track_session,true,countdown_ticks>0,finish_sim!=null)
			camera.follow(point,presented.state.velocity,heading,delta)
			return
		_paused_presentation_key = pause_key
	elif not _paused_presentation_key.is_empty():
		_paused_presentation_key.clear()
	presentation_world_updates += 1
	_present_personal_ghost(weight)
	var water_start: int = Time.get_ticks_usec() if profile_enabled else 0
	var water_depth: float = _presentation_water_depth(point)
	if profile_enabled: profile_water_us += Time.get_ticks_usec() - water_start
	car.present(point, heading, presented.state, frame)
	var weathering_start: int = Time.get_ticks_usec() if profile_enabled else 0
	var shared_contacts: SurfaceAudioModel = car_weathering.present(presented.state, native_track, paused or countdown_ticks > 0 or finish_sim != null)
	if finish_sim != null and not paused: car_weathering.melt(delta)
	if profile_enabled: profile_weathering_us += Time.get_ticks_usec() - weathering_start
	condition_save_elapsed += delta
	if condition_save_elapsed >= 5.0:
		_save_condition(true)
	car.set_headlight_bridge_occlusion(not presented.state.track_elevated)
	var audio_start: int = Time.get_ticks_usec() if profile_enabled else 0
	vehicle_audio.present(presented.state,frame,native_track,delta,paused,countdown_ticks>0,shared_contacts)
	if profile_enabled: profile_audio_us += Time.get_ticks_usec() - audio_start
	var music_start: int = Time.get_ticks_usec() if profile_enabled else 0
	GameSoundtrack.instance().present_race(self,sim.state,native_track,handling,track_session,paused,countdown_ticks>0,finish_sim!=null,{"personal":music_personal_ghosts,"rival":ghost_bests.get("race",{}) if bool(get_meta("soundtrack_rivalry",false)) else {}})
	if profile_enabled: profile_music_us += Time.get_ticks_usec() - music_start
	car.rotation.x = 0.0
	if native_track != null:
		var axle: Vector2 = Vector2(sin(heading), cos(heading)) * handling.wheelbase * 0.5
		var front: float = bridge_presentation.visual_height_at(point + axle, presented.state.route_index,1 if presented.state.track_elevated else 0)
		var rear: float = bridge_presentation.visual_height_at(point - axle, presented.state.route_index,1 if presented.state.track_elevated else 0)
		car.position.y = (front + rear) * 0.5
		car.rotation.x = atan2(front - rear, handling.wheelbase)
		car.position.y += presented.state.jump_height if presented.state.jump_height > 0.0 else (0.0 if presented.state.track_elevated else native_track.ramp_height(point))
		if presented.state.jump_height > 0.0: car.rotation.x = VehicleSimulation.BRIDGE_FLIGHT.pitch(presented.state)
		elif not presented.state.track_elevated:
			car.position.y -= water_depth
			car.rotation.x += native_track.ramp_pitch(point,axle.normalized())
	car.rotation.z = 0.0
	car.present_ramp(presented.state,car.position.y,car.rotation.x,native_track != null and presented.state.jump_height == 0.0 and presented.state.roll_ticks == 0 and water_depth == 0.0,true)
	var body_rumble: float = 0.0
	if native_track != null:
		body_rumble = native_track.off_road_rumble(presented.state,handling) * smoothstep(3.0,22.0,presented.state.velocity.length())
	var kerb_contacts: Vector4 = native_track.kerb_heights(presented.state,handling) if native_track != null else Vector4.ZERO
	var bump_track: bool = native_track != null and not native_track.speed_bump_objects.is_empty()
	var bump_candidates: Array = []
	if bump_track and not presented.state.track_elevated and (contact_lighting_enabled or (presented.state.jump_height == 0.0 and presented.state.roll_ticks == 0)):
		# Include all wheel and shadow sample points, while leaving the exact
		# rotated-footprint and overlapping-height tests to SpeedBumps.
		var reach: float = maxf(handling.wheelbase+handling.track_width,ContactShading.car_support_reach(car))
		bump_candidates = native_track.nearby_speed_bumps(point,reach)
	var bump_contacts: Vector4 = SpeedBumps.contacts(point,heading,handling,bump_candidates) if bump_track and not presented.state.track_elevated and presented.state.jump_height == 0.0 and presented.state.roll_ticks == 0 else Vector4.ZERO
	var bump_pose := Vector3((bump_contacts.x+bump_contacts.y+bump_contacts.z+bump_contacts.w)*0.25,
		atan2((bump_contacts.x+bump_contacts.y-bump_contacts.z-bump_contacts.w)*0.5,handling.wheelbase),
		atan2((bump_contacts.y+bump_contacts.w-bump_contacts.x-bump_contacts.z)*0.5,handling.track_width))
	var terrain_contacts: Vector4 = native_track.off_road_suspension_heights(presented.state,handling) if native_track != null and water_depth == 0.0 and car.ramp_lift <= 0.005 else Vector4.ZERO
	var terrain_pose := Vector3((terrain_contacts.x+terrain_contacts.y+terrain_contacts.z+terrain_contacts.w)*0.25,
		atan2((terrain_contacts.x+terrain_contacts.y-terrain_contacts.z-terrain_contacts.w)*0.5,handling.wheelbase),
		atan2((terrain_contacts.y+terrain_contacts.w-terrain_contacts.x-terrain_contacts.z)*0.5,handling.track_width))
	car.present_suspension(presented.state, car.rotation.x, water_depth == 0.0 and car.ramp_lift <= 0.005, body_rumble, kerb_contacts,bump_contacts,bump_track,bump_pose,terrain_contacts,terrain_pose)
	car.position.y += bump_pose.x
	car.rotation.x += bump_pose.y
	car.rotation.z += bump_pose.z
	if presented.state.jump_height == 0.0:
		car.position.y += presented.state.kerb_offset.x
		car.rotation.x += presented.state.kerb_offset.y
		car.rotation.z += presented.state.kerb_offset.z
	car.present_roll(presented.state, weight)
	if contact_lighting_enabled:
		ContactShading.present_car(contact_shadow,car,presented.state,point,heading,native_track,bridge_presentation,bump_candidates)
	else: contact_shadow.hide()
	if profile_enabled:
		profile_car_us += Time.get_ticks_usec() - section_start
		section_start = Time.get_ticks_usec()
	if native_track != null:
		track_ground.update_tyres(presented.state,native_track.tyre_origins)
		track_ground.update_light_props(presented.state)
	if profile_enabled:
		profile_props_us += Time.get_ticks_usec() - section_start
		section_start = Time.get_ticks_usec()
	camera.follow(point, presented.state.velocity, heading, rewind_return.visual_delta(delta) if not paused else delta)
	if grass_flock != null:
		var can_startle: bool = countdown_ticks <= 0 and not track_session.finished and not overview and rewind_return.remaining <= 0
		grass_flock.present(delta, point, camera, paused or _preparation_backgrounded, can_startle)
	if profile_enabled:
		profile_camera_us += Time.get_ticks_usec() - section_start
		section_start = Time.get_ticks_usec()
	if hud.rewind_button != null:
		hud.rewind_button.set_race_state(countdown_ticks > 0 or finish_sim != null or sim.state.tick < RewindHistory.STRIDE or online_rewinds.size() >= 3 or rewind_return.remaining > 0,maxi(0,3-online_rewinds.size()))
	hud.set_track(native_track)
	hud.update_values(presented.state, frame, delta, paused, recorder.active)
	track_debug.visible = overview and native_track != null
	if native_track != null:
		track_debug.track = native_track
		track_debug.state = presented.state
		if track_debug.visible: track_debug.queue_redraw()
		if editor_test:
			hud.title.text = "Practice (untimed)"
			hud.message_label.text = "Paused â€” tap Resume to continue" if paused else ""
		elif production_mode:
			hud.title.text = str(native_track.metadata.get("title", native_track.metadata.get("name", native_track.identity.replace("_"," ").to_upper())))
			hud.show_session(track_session)
			if daily_elimination != null: hud.show_daily_session(track_session,daily_elimination)
			checkpoint_marker.present(track_session,native_track,bridge_presentation)
			hud.checkpoint_notice.present(checkpoint_marker,camera,camera.unproject_position(car.global_position) if checkpoint_marker.visible else Vector2.INF)
			hud.message_label.text = "PAUSED  /  Resume to continue" if paused and not track_session.finished else ("Practice run" if attempt_practice else "")
		else:
			var progress_text: String = "FINISH" if track_session.next_checkpoint == track_session.checkpoint_count() else "CP %d/%d" % [track_session.next_checkpoint + 1, track_session.checkpoint_count()]
			var status_text: String = "PAUSED" if paused else ("FINISHED - R retry" if track_session.finished else ("AI practice" if ai_enabled else "practice"))
			hud.message_label.text = "%s | Lap %d/%d | %s | %.2fs | %s | F4 overview F5 track F9 AI" % [native_track.identity, mini(track_session.target_laps, track_session.completed_laps + 1), track_session.target_laps, progress_text, track_session.elapsed_ticks / 120.0, status_text]
	if profile_enabled: profile_present_us += Time.get_ticks_usec() - profile_start
	if profile_enabled: profile_hud_us += Time.get_ticks_usec() - section_start


func _present_drift_haptics(delta: float) -> void:
	var active: bool = not paused and countdown_ticks <= 0 and finish_sim == null and not is_instance_valid(rewind_panel) and rewind_return.remaining <= 0 and not ai_enabled and not demo_capture and sim.state.tick > 0
	drift_haptics.present(delta, sim.state, drift_haptics_enabled, active)


func restart() -> void:
	if is_instance_valid(rewind_panel): return
	_paused_presentation_key.clear()
	drift_haptics.reset()
	online_frames.clear()
	attempt_evidence = preload("res://race/attempt_evidence.gd").new()
	launch_early = false
	launch_countdown_seen = false
	countdown_label.modulate.a = 1.0
	online_rewinds.clear()
	rewind_return.reset()
	rewind_history = RewindHistory.new()
	if resume_credits != null: resume_credits.begin("" if handling_test_index >= 0 else resume_ticket_id)
	recorder.active = false
	driver.clear()
	driver.reverse_selected = false
	if hud.direction_button != null:
		hud.direction_button.text = "D"
		hud.direction_button.disabled = false
	frame = DriveFrame.new()
	paused = false
	if hud != null: hud.close_pause_menu()
	attempt_practice = editor_test or handling_test_index >= 0
	countdown_ticks = 360 if production_mode and not editor_test else 0
	if hud != null: hud.set_handling_test_hidden(countdown_ticks > 0)
	countdown_label.text = ""
	finish_sim = null
	finish_ticks = 0
	finish_rating_pending = false
	race_cues.reset()
	if countdown_ticks > 0: race_cues.show_start(countdown_ticks, 0)
	sim.reset(yard.spawn, yard.spawn_heading)
	if production_mode and not editor_test and native_track != null:
		# Leave room for the whole car before the stripe; retain starts already farther back.
		var distance_to_line: float = (sim.state.position - native_track.finish_center).dot(native_track.finish_forward)
		sim.state.position -= native_track.finish_forward * maxf(0.0, distance_to_line + 3.0)
	track_session = TrackSession.new()
	if daily_elimination != null:
		daily_elimination.reset()
		track_session.target_laps = preload("res://race/daily_elimination.gd").LAPS
	if vehicle_audio != null: vehicle_audio.reset()
	_save_condition()
	car_weathering.last_tick = -1
	for ambience: Node in _active_ambience:
		if ambience.has_method("reset"): ambience.reset()
	if grass_flock != null: grass_flock.reset()
	if desert_sand_wind != null: desert_sand_wind.reset()
	if winter_snow_wind != null: winter_snow_wind.reset()
	if preference_records != null:
		GameSoundtrack.instance().bind_records(preference_records)
		GameSoundtrack.instance().apply_settings(preference_records.settings)
	GameSoundtrack.instance().begin_race(self,str(native_track.metadata.get("theme","pine")) if native_track != null else "pine",sim.state)
	practice_validation = TrackSession.new(120,1)
	var authored: Dictionary = native_track.metadata.get("creator_document",{}) if native_track!=null else {}
	practice_validation_eligible = editor_test and handling_test_index < 0 and authored.has("start_line") and RoadPieces.route_from_pieces(authored).ok
	checkpoint_marker.previous_gate = -2
	checkpoint_marker.visible = false
	hud.checkpoint_notice.clear()
	lap_telemetry = LapTelemetry.new()
	lap_telemetry.begin(sim.state.position)
	hud.title.text = "CIRCUIT / 01  Â·  " + (native_track.identity.replace("_"," ").to_upper() if native_track != null else "HANDLING YARD")
	if native_track != null:
		sim.state.route_index = native_track.nearest_route(sim.state.position)
		sim.state.track_elevated = native_track.elevated_at(sim.state.position, sim.state.route_index)
		if CreatorBridges.at_any(native_track.creator_bridges,sim.state.position):
			sim.state.track_elevated = CreatorBridges.initial_layer(native_track.creator_bridges,sim.state.position,sim.state.heading)
	if production_mode and not editor_test and native_track != null:
		track_session._configure(native_track)
		rewind_history.capture(sim.state,track_session,true,lap_telemetry)
	ghost_run = PersonalGhostRun.new()
	race_proof = preload("res://backend/race_proof.gd").new()
	if production_mode and native_track != null: race_proof.capture(sim.state,practice_validation if editor_test else track_session,true)
	ghost_store = null
	ghost_bests = {}
	music_personal_ghosts = {}
	if personal_ghost != null and preference_records != null:
		ghost_mode = str(preference_records.settings.get("ghost_mode", "lap"))
		ghost_store = LocalGhosts.new(preference_records.path)
		var ghost_key: String = preference_records.key_for(native_track,handling)
		ghost_bests = ghost_store.load_best(ghost_key,preference_records.records.get(ghost_key,{}))
		music_personal_ghosts = ghost_bests.duplicate()
		ghost_run.capture(sim.state,track_session,native_track,bridge_presentation,handling,true)
		personal_ghost.hide()
		_prepare_personal_ghost()
	previous_position = sim.state.position
	previous_heading = sim.state.heading
	trails.clear()
	camera.follow(sim.state.position, Vector2.ZERO, sim.state.heading, 0.0, true)
	if native_track != null and not track_ground.has_meta("water_reflection_checked"):
		track_ground.set_meta("water_reflection_checked",true)
		preload("res://track/water_reflection.gd").install(track_ground,native_track)
	if track_ground != null and track_ground.has_node("NightLightBudget"): track_ground.get_node("NightLightBudget").update_camera(camera)
	impact_cracks.clear_effect()
	hud.touch.enabled = true
	hud.message_label.text = "" if editor_test else "Brake before the circle. Lift and countersteer. F5: handling test tracks."
	sand_dust.clear()
	hud.title.text = "Practice (untimed)" if editor_test else hud.title.text
	_refresh_resume_hud()


func _advance_practice_validation(from: Vector2, to: Vector2, route_index: int, previous_layer: int = -1) -> void:
	if ai_enabled or demo_capture: practice_validation_eligible = false
	if not practice_validation_eligible or practice_validation.finished: return
	practice_validation.advance(native_track,from,to,route_index,sim.state.track_elevated,previous_layer)
	race_proof.capture(sim.state,practice_validation)
	if practice_validation.finished: practice_lap_completed.emit()

func select_profile(index: int) -> void:
	if production_mode:
		return
	profile_index = clampi(index, 0, PROFILE_PATHS.size() - 1)
	HandlingSelection.index = profile_index
	handling = VehicleCatalog.config(vehicle_id, profile_index)
	sim.config = handling
	hud.show_config(handling)
	restart()


func select_handling_test(index: int) -> void:
	var names: Array = HandlingTestPresets.names(vehicle_id)
	if not handling_test_enabled or not preparation_complete or track_session.finished or is_instance_valid(rewind_panel) or index < -1 or index >= names.size() or names.is_empty():
		if hud != null and hud.handling_test_choice != null: hud.handling_test_choice.select(handling_test_index + 1)
		return
	if index == handling_test_index: return
	handling_test_index = index
	if index >= 0:
		# The ticket was issued for canonical physics before the race started.
		# Retire it before restarting so this attempt cannot submit against it.
		handling_test_started.emit()
	handling = VehicleCatalog.config(vehicle_id, profile_index) if index < 0 else HandlingTestPresets.config(vehicle_id, index)
	sim.config = handling
	hud.handling_test_index = index
	if hud.handling_test_choice != null: hud.handling_test_choice.select(index + 1)
	hud.show_config(handling)
	if hud.rewind_button != null: hud.rewind_button.visible = index < 0 and not bool(get_meta("tutorial_lesson",false))
	restart()


func _open_handling_menu() -> void:
	resume_after_handling = not paused
	if resume_after_handling:
		toggle_pause()


func _close_handling_menu() -> void:
	if resume_after_handling and paused:
		toggle_pause()
	resume_after_handling = false


func toggle_pause(capture: bool = true) -> void:
	if not preparation_complete: return
	if is_instance_valid(rewind_panel): return
	if production_mode and not editor_test and track_session.finished: return
	if paused and hud.pause_menu.settings_open():
		if not hud.pause_menu.settings_overlay.finish_for_resume(): return
	if not paused and capture: hud.pause_menu.capture_race()
	paused = not paused
	if paused and is_instance_valid(camera): camera.clear_shake()
	if sand_dust != null: sand_dust.set_water_paused(paused)
	hud.pause_menu.visible = paused
	if paused: hud.pause_menu.show_main()
	else: hud.pause_menu.close_settings()
	driver.clear()
	frame = DriveFrame.new()
	hud.touch.enabled = not paused
	if recorder.active:
		_save_recording()
	hud.message_label.text = "PAUSED Â· press Esc or Resume to continue" if paused else "Resumed. Inputs released."


func toggle_recording() -> void:
	if editor_test or not OS.is_debug_build():
		return
	if recorder.active:
		_save_recording()
	else:
		restart()
		recorder.start(sim, yard)


func _save_recording() -> void:
	var error: Error = recorder.save(sim.state)
	hud.message_label.text = "Saved user://handling_capture.json" if error == OK else "Capture failed: " + error_string(error)
	if error == OK:
		print("HANDLING_CAPTURE: " + ProjectSettings.globalize_path("user://handling_capture.json"))


func _unhandled_key_input(event: InputEvent) -> void:
	if not preparation_complete: return
	if not event.is_pressed() or event.is_echo():
		return
	if paused and hud.pause_menu.settings_open():
		if event.is_action_pressed("pause"): hud.pause_menu.settings_back()
		get_viewport().set_input_as_handled()
		return
	if production_mode and not editor_test and track_session.finished and event.is_action_pressed("restart"):
		retry_requested.emit()
		return
	if is_instance_valid(rewind_panel):
		if event.is_action_pressed("pause"): cancel_rewind()
		return
	if event is InputEventKey and event.physical_keycode == KEY_C:
		var next: int = (CameraProfile.MODES.find(camera.mode) + 1) % CameraProfile.MODES.size()
		set_camera_mode(CameraProfile.MODES[next])
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.physical_keycode == KEY_BACKSPACE:
		open_rewind()
		return
	if event.is_action_pressed("restart"):
		if production_mode and not editor_test: retry_requested.emit()
		else: restart()
	elif event.is_action_pressed("pause"):
		toggle_pause()
	elif event.is_action_pressed("debug_hud"):
		hud.debug_enabled = not hud.debug_enabled
	elif OS.is_debug_build() and not production_mode and event is InputEventKey:
		match event.physical_keycode:
			KEY_1: select_profile(0)
			KEY_2: select_profile(1)
			KEY_3: select_profile(2)
			KEY_4: select_profile(3)
			KEY_5: select_profile(4)
			KEY_6: select_profile(5)
			KEY_F2: hud.toggle_tuning()
			KEY_F3: toggle_recording()
			KEY_F6: select_profile(profile_index)
			KEY_F4: overview = not overview
			KEY_F7: track_debug.detail = (track_debug.detail + 1) % 3
			KEY_F5: cycle_track()
			KEY_F9:
				ai_enabled = not ai_enabled
				restart()


func apply_saved_driving_settings() -> void:
	if preference_records == null: return
	var settings: Dictionary = preference_records.settings
	camera.set_mode(str(settings.get("camera_mode", "overhead")))
	camera.speed_zoom_enabled = bool(settings.get("camera_speed_zoom", true))
	camera.speed_zoom_strength = float(settings.get("camera_speed_zoom_strength", CameraProfile.DEFAULT_SPEED_ZOOM_STRENGTH))
	var presented: VehicleSimulation = finish_sim if finish_sim != null else sim
	camera.follow(presented.state.position, presented.state.velocity, presented.state.heading, 0.0, true)
	hud.touch.layout = ControlLayout.from_settings(settings)
	hud.touch.show_labels = bool(settings.get("control_labels", true))
	hud.touch.haptic_strength = float(settings.get("steering_haptics", 0.2))
	drift_haptics_enabled = bool(settings.get("drift_haptics", true))
	if personal_ghost != null and not opponent_ghost:
		ghost_mode = str(settings.get("ghost_mode", "lap"))
		_prepare_personal_ghost()
	# Apply presentation preferences without entering the simulation or saving twice.
	driver.clear()
	frame = DriveFrame.new()

func set_ghost_mode(value: String) -> Error:
	if value not in PersonalGhostRun.MODES: return ERR_INVALID_PARAMETER
	ghost_mode = value
	_prepare_personal_ghost()
	if preference_records == null: return OK
	preference_records.settings.ghost_mode = value
	return preference_records.save_records()


func _present_personal_ghost(weight: float) -> void:
	if personal_ghost == null: return
	if countdown_ticks > 0 or finish_sim != null or is_instance_valid(rewind_panel) or ghost_mode == "off":
		personal_ghost.hide()
		return
	var tick: float = float(track_session.elapsed_ticks)
	if not paused: tick = maxf(0.0,tick - 1.0 + weight)
	if ghost_mode == "lap":
		# Boundary ticks reset exactly at the player's accepted finish crossing.
		tick = maxf(0.0,tick - track_session.lap_start_time * VehicleSimulation.TICK_RATE)
	personal_ghost.present(PersonalGhostRun.sample(ghost_bests.get(ghost_mode,{}),tick))
	if personal_ghost.visible and bridge_presentation != null:
		personal_ghost.position.y += bridge_presentation.visual_offset(Vector2(personal_ghost.position.x,-personal_ghost.position.z))


func _prepare_personal_ghost() -> void:
	if personal_ghost != null and personal_ghost.mesh == null and ghost_mode != "off" and ghost_bests.has(ghost_mode): personal_ghost.configure(car)


func save_personal_ghost() -> Error:
	if ghost_store == null or not track_session.finished or attempt_practice or editor_test: return OK
	var key: String = preference_records.key_for(native_track,handling)
	return ghost_store.save_run(key,preference_records.records.get(key,{}),ghost_run)


func set_camera_mode(value: String) -> Error:
	camera.set_mode(value)
	var presented: VehicleSimulation = finish_sim if finish_sim != null else sim
	camera.follow(presented.state.position, presented.state.velocity, presented.state.heading, 0.0, true)
	if preference_records == null: return OK
	preference_records.settings.camera_mode = camera.mode
	return preference_records.save_records()


func set_camera_speed_zoom(enabled: bool) -> Error:
	camera.speed_zoom_enabled = enabled
	if preference_records == null: return OK
	preference_records.settings.camera_speed_zoom = enabled
	return preference_records.save_records()


func set_camera_speed_zoom_strength(value: float, save_preference: bool = true) -> Error:
	camera.speed_zoom_strength = value
	if preference_records == null or not save_preference: return OK
	preference_records.settings.camera_speed_zoom_strength = camera.speed_zoom_strength
	return preference_records.save_records()


func _unhandled_input(event: InputEvent) -> void:
	if not preparation_complete: return
	if finish_sim == null or paused or finish_ticks < 30: return
	if finish_rating_pending and finish_ticks < 90: return
	var continue_pressed: bool = (event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed)
	if continue_pressed:
		_complete_finish()
		get_viewport().set_input_as_handled()


func _edit_here() -> void:
	if not editor_test:
		return
	driver.clear()
	frame = DriveFrame.new()
	hud.touch.enabled = false
	paused = true
	edit_here_requested.emit(sim.state.position)


func _build_ground(world: Node3D) -> void:
	_presentation_has_water = native_track != null and (native_track.cells.has(3) or native_track.cells.has(6))
	_refresh_render_scale()
	if native_track != null:
		var visual: Node3D = preload("res://track/prepared_race_world.gd").new()
		world.add_child(visual)
		visual.profile_build = profile_enabled
		visual.preserve_relief_surfaces = true
		visual.race_road_packet = prepared_road_packet
		prepared_road_packet = {}
		visual.cache_race_world = production_mode and not editor_test
		var builder_script: Script
		if cooperative_preparation:
			var prepared_ground: Dictionary = {}
			if cold_race_preparation != null and cold_race_preparation.job != null:
				_ground_preparation_job = cold_race_preparation.job
				if not cold_race_preparation.ground_only:
					builder_script = load("res://track/native_track_visual.gd")
				while not _ground_preparation_job.done:
					await get_tree().process_frame
					if not _preparation_is_current(): return
				if not _preparation_is_current(): return
				cold_race_preparation.take()
				var result: Dictionary = _ground_preparation_job.result if _ground_preparation_job.result is Dictionary else {}
				load("res://track/road_mesh_disk_cache.gd").publish_arrays(result.get("receipt",{}))
				visual.race_road_packet = result.get("roads",{})
				prepared_ground = result.get("ground",{})
				_ground_preparation_job = null
			cold_race_preparation = null
			if prepared_ground.is_empty():
				var bundle = preload("res://race/bundled_race_world.gd")
				var installed: bool = visual.cache_race_world and bundle.available(native_track,bundle.renderer_for_track(native_track))
				var work: Callable = preload("res://race/race_ground_preparation.gd").run.bind(native_track,not installed,installed)
				_ground_preparation_job = preload("res://editor/work_job.gd").start(work,get_tree())
				while not _ground_preparation_job.done:
					await get_tree().process_frame
					if not _preparation_is_current(): _ground_preparation_job.cancel(); return
				if not _preparation_is_current(): return
				prepared_ground = _ground_preparation_job.result if _ground_preparation_job.result is Dictionary else {}
			if profile_enabled: preparation_costs.ground_worker = prepared_ground.get("costs",{}).duplicate()
			bridge_presentation = prepared_ground.get("bridge")
			if not prepared_ground.get("winter_cover",{}).is_empty(): native_track.editor_winter_cover = prepared_ground.winter_cover
			_ground_preparation_job = null
		if bridge_presentation == null: bridge_presentation = BridgePresentation.new(native_track)
		sim.prepare_ground(native_track,bridge_presentation)
		visual.build_current = _preparation_is_current
		var restored: bool = await visual.restore(native_track, bridge_presentation, cooperative_preparation)
		if not _preparation_is_current(): return
		if not restored:
			if prepare_roads_on_world_miss and visual.race_road_packet.is_empty() and preload("res://track/track_visual_identity.gd").race_roads_need_preparation(native_track):
				var job: RefCounted = load("res://editor/road_preparation_job.gd").start(native_track,get_tree(),false,null,bridge_presentation.road_surface,bridge_presentation.visual_relief)
				# Main-thread renderer initialization overlaps the numeric road job.
				# A confirmed world miss requires this builder even if the road packet is empty.
				builder_script = load("res://track/native_track_visual.gd")
				while not job.done:
					await get_tree().process_frame
					if not _preparation_is_current():
						load("res://race/selected_track_preparation.gd").cancel(job,get_tree())
						return
				var packet: Dictionary = job.result if job.result is Dictionary else {}
				load("res://track/road_mesh_disk_cache.gd").publish_arrays(packet.get("receipt",{}))
				packet.erase("receipt")
				visual.race_road_packet = packet
			if builder_script == null: builder_script = load("res://track/native_track_visual.gd")
			var builder: Node3D = builder_script.new()
			builder.profile_build = profile_enabled
			builder.preserve_relief_surfaces = true
			# Transfer the verified miss and its diagnostics; do not read it twice.
			builder._world_disk_id = visual._world_disk_id
			builder._world_identity_job = visual.take_identity_job()
			builder.build_costs = visual.build_costs
			builder.race_road_packet = visual.race_road_packet
			builder.cache_race_world = production_mode and not editor_test
			builder.build_current = _preparation_is_current
			world.remove_child(visual)
			visual.free()
			visual = builder
			world.add_child(visual)
			await visual.build(native_track, bridge_presentation, cooperative_preparation, false)
		if not _preparation_is_current() or not visual.world_built: return
		track_ground = visual
	else:
		bridge_presentation = null
		var visual: Node3D = load("res://track/playground_visual.gd").new()
		world.add_child(visual)
		visual.build(yard)
		track_ground = visual


func _preparation_is_current() -> bool:
	return is_inside_tree() and not is_queued_for_deletion() and not _preparation_cancelled and (not preparation_current.is_valid() or preparation_current.call())


func cancel_preparation() -> void:
	_preparation_cancelled = true
	if _ground_preparation_job != null: _ground_preparation_job.cancel()


func _preparation_checkpoint(wait_for_work: bool = false) -> bool:
	if not _preparation_is_current(): return false
	# Fast stages can share a frame. An asynchronously building car still
	# needs the tree to advance even when its current slice costs very little.
	if cooperative_preparation and (wait_for_work or Time.get_ticks_usec()-_preparation_slice_started >= 6000):
		await get_tree().process_frame
		_preparation_slice_started = Time.get_ticks_usec()
	return _preparation_is_current()


func _refresh_render_scale() -> void:
	if not is_instance_valid(_render_viewport): return
	var theme: String = str(native_track.metadata.get("theme","pine")) if native_track != null else "pine"
	var pixels: Vector2i = _render_viewport.get_window().size
	var selected_scale: float = GraphicsPreferences.resolution(_graphics.get("render_resolution","auto"),_base_render_scale)
	var scale: float = render_scale_for(theme,selected_scale,OS.has_feature("mobile"),pixels)
	if not is_equal_approx(_render_viewport.scaling_3d_scale,scale): _render_viewport.scaling_3d_scale = scale


func _presentation_water_depth(point: Vector2) -> float:
	return native_track.water_depth(point) if native_track != null and _presentation_has_water else 0.0


static func render_scale_for(theme: String, base_scale: float, mobile: bool, pixels: Vector2i = Vector2i.ZERO) -> float:
	# Point-lit night scenes need extra fill-rate headroom; Canvas UI stays native.
	var scale: float = minf(base_scale,0.55) if mobile and theme == "night_city" else base_scale
	# A percentage alone lets large tablets render several times the phone budget.
	# Bound only the 3D buffer; neither projection nor the native Canvas is resized.
	if mobile and pixels.x > 0 and pixels.y > 0:
		scale = minf(scale,sqrt(MOBILE_WORLD_PIXEL_BUDGET/(float(pixels.x)*float(pixels.y))))
	return scale


func _save_condition(background: bool = false) -> void:
	var started: int = Time.get_ticks_usec() if profile_enabled else 0
	condition_save_elapsed = 0.0
	if preference_records != null and car != null:
		condition_save_count += 1
		var error: Error = VehicleCondition.save(preference_records, vehicle_id, car_weathering.snapshot(),background)
		if error != OK: push_warning("Local car condition save failed: " + error_string(error))
	if profile_enabled: profile_condition_us += Time.get_ticks_usec() - started

func _exit_tree() -> void:
	cancel_preparation()
	_save_condition()
	if is_instance_valid(cloud_rating): cloud_rating.abandon()
	GameSoundtrack.instance().leave_race(self)
	if is_instance_valid(_render_viewport):
		if _render_viewport.size_changed.is_connected(_refresh_render_scale): _render_viewport.size_changed.disconnect(_refresh_render_scale)
		_render_viewport.msaa_3d = _base_msaa
		_render_viewport.scaling_3d_scale = _base_render_scale
	if _shadow_size_changed:
		RenderingServer.directional_shadow_atlas_set_size(_base_shadow_size,_base_shadow_16_bits)
		_shadow_size_changed = false


func cycle_track() -> void:
	if is_instance_valid(shader_profile): shader_profile.finish()
	preparation_complete = false
	track_index = (track_index + 1) % (TRACK_NAMES.size() + 1)
	track_ground.queue_free()
	native_track = NativeTrack.read("res://resources/tracks/" + TRACK_NAMES[track_index] + ".json") if track_index < TRACK_NAMES.size() else null
	yard = native_track if native_track != null else PlaygroundData.new()
	if is_instance_valid(shader_profile): shader_profile.begin(self,shader_telemetry)
	await _build_ground($World)
	if not _preparation_is_current(): return
	_update_weather()
	restart()
	preparation_complete = true
	if _preparation_backgrounded and not paused: toggle_pause(false)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_IN,NOTIFICATION_APPLICATION_RESUMED]: _preparation_backgrounded = false
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_preparation_backgrounded = true
		if not preparation_complete or sim == null: return
		_save_condition()
		if not paused:
			toggle_pause(process_mode != Node.PROCESS_MODE_DISABLED)


func _capture_frame() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Screenshot capture needs a graphical display.")
		get_tree().quit(1)
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var screenshot: Image = get_viewport().get_texture().get_image()
	var error: Error = screenshot.save_png(capture_path)
	if error != OK:
		push_error("Screenshot save failed: %s" % error_string(error))
		get_tree().quit(1)
		return
	print("CAPTURE_SAVED: " + capture_path)
	get_tree().quit()


func _ambience_node(component: String) -> Node:
	if _ambience_nodes.has(component): return _ambience_nodes[component]
	if not is_inside_tree(): return null
	var ambience: Node = load("res://track/"+component+".gd").new()
	_ambience_nodes[component] = ambience
	add_child(ambience)
	return ambience

func _update_weather() -> void:
	_update_cloud_shadows()
	if weather_layer != null:
		remove_child(weather_layer)
		weather_layer.queue_free()
		weather_layer = null
		storm_weather = null
	preload("res://presentation/circuit_lighting.gd").apply(str(native_track.metadata.get("theme","pine")) if native_track != null else "pine",biome_environment,biome_light)
	biome_light.shadow_enabled = _graphics.get("shadow_quality","auto") != "off"
	var weather_theme: String = str(native_track.metadata.get("theme","pine")) if native_track != null else "pine"
	if impact_cracks != null: impact_cracks.configure(weather_theme)
	if car != null: electric_glass_lighting.configure(car, weather_theme)
	if car != null and car_weathering.theme != weather_theme:
		car_weathering.configure(car, weather_theme, handling)
	_active_ambience.clear()
	for component: String in AMBIENCE_BY_THEME.get(weather_theme,[]):
		_active_ambience.append(_ambience_node(component))
	# Cycling circuits silences previously active voices. A fresh race loads
	# only the scripts and audio clips belonging to the course on screen.
	for ambience: Node in _ambience_nodes.values(): ambience.configure(weather_theme)
	if grass_flock != null:
		$World.remove_child(grass_flock)
		grass_flock.queue_free()
		grass_flock = null
	if weather_theme == "pine" and native_track != null:
		grass_flock = load("res://track/grass_flock.gd").new()
		grass_flock.name = "GrassFlock"
		$World.add_child(grass_flock)
		grass_flock.configure(native_track, bridge_presentation.road_surface)
	if desert_sand_wind != null:
		desert_sand_wind.get_parent().remove_child(desert_sand_wind)
		desert_sand_wind.queue_free()
		desert_sand_wind = null
	if weather_theme == "desert":
		desert_sand_wind = load("res://track/desert_sand_wind.gd").new()
		$World.add_child(desert_sand_wind)
		desert_sand_wind.configure(native_track, track_ground)
	if winter_snow_wind != null:
		winter_snow_wind.get_parent().remove_child(winter_snow_wind)
		winter_snow_wind.queue_free()
		winter_snow_wind = null
	if weather_theme == "winter":
		winter_snow_wind = load("res://track/winter_snow_wind.gd").new()
		$World.add_child(winter_snow_wind)
		winter_snow_wind.configure(native_track, track_ground, car)
		if sand_dust != null: sand_dust.configure_snow_surface(track_ground)
	if weather_theme not in ["storm", "winter"]: return
	weather_layer = CanvasLayer.new()
	weather_layer.layer = 0
	add_child(weather_layer)
	if weather_theme == "winter":
		weather_layer.add_child(load("res://camera/winter_frost.gd").new())
		return
	storm_weather = load("res://track/storm_weather.gd").new()
	storm_weather.name = "StormWeather"
	storm_weather.light = biome_light
	weather_layer.add_child(storm_weather)


func _update_cloud_shadows() -> void:
	if camera == null: return
	var theme: String = str(native_track.metadata.get("theme","pine")) if native_track != null else ""
	var sunlit: bool = theme in ["pine", "desert"]
	if sunlit and cloud_shadow == null:
		cloud_elapsed = 0.0
		cloud_shadow = ContactShading.cloud_shadow(camera)
	if sunlit:
		# Desert shares the warm sun veil, with clear skies rather than grass clouds.
		(cloud_shadow.material_override as ShaderMaterial).set_shader_parameter("cloud_coverage", 0.0 if theme == "desert" else 1.0)
	elif cloud_shadow != null:
		cloud_shadow.get_parent().remove_child(cloud_shadow)
		cloud_shadow.queue_free()
		cloud_shadow = null


func set_contact_lighting_enabled(enabled: bool) -> void:
	# Diagnostic comparison only; normal races always enable the visual kit.
	contact_lighting_enabled = enabled
	for effect: Node3D in get_tree().get_nodes_in_group("contact_lighting"):
		if is_ancestor_of(effect): effect.visible = enabled


func open_rewind() -> void:
	if handling_test_index >= 0: return
	if bool(get_meta("tutorial_lesson",false)): return
	if hud != null and hud.pause_menu_open(): return
	if not production_mode or editor_test or is_instance_valid(rewind_panel) or countdown_ticks > 0 or finish_sim != null or track_session.finished or online_rewinds.size() >= 3 or rewind_return.remaining > 0: return
	rewind_choices = rewind_history.choices(sim.state.tick)
	if rewind_choices.is_empty(): return
	rewind_was_paused = paused
	paused = true
	driver.clear()
	frame = DriveFrame.new()
	hud.touch.enabled = false
	hud.hide()
	trails.hide()
	sand_dust.hide()
	rewind_origin = {"state":RewindHistory.properties(sim.state),"session":RewindHistory.properties(track_session,true),"glass_damage":impact_cracks.side_damage}
	rewind_panel = load("res://ui/rewind_panel.gd").new()
	add_child(rewind_panel)
	rewind_panel.selected.connect(preview_rewind)
	rewind_panel.cancelled.connect(cancel_rewind)
	rewind_panel.confirmed.connect(confirm_rewind)
	rewind_panel.configure(rewind_choices,sim.state.tick,camera,native_track)
	rewind_ghosts = load("res://vehicle/rewind_ghosts.gd").new()
	add_child(rewind_ghosts)
	var markers: Array[Dictionary] = rewind_choices.duplicate()
	markers.append({"tick":sim.state.tick,"state":rewind_origin.state})
	rewind_ghosts.configure(car,native_track,bridge_presentation,markers,sim.state.tick)
	rewind_selected = rewind_choices.size()
	rewind_panel.select_index(rewind_selected)
	preview_rewind(rewind_selected)
	var panel: CanvasLayer = rewind_panel
	var result: Dictionary = await resume_credits.refresh()
	if not is_instance_valid(panel) or panel != rewind_panel: return
	if result.ok: panel.show_balance(result.data,online_rewinds.size())
	else:
		panel.status.text = "Could not check resumes: "+str(result.get("error","Connection unavailable"))+". Cancel and retry."

func preview_rewind(index: int) -> void:
	if not is_instance_valid(rewind_panel) or resume_credits.busy: return
	rewind_selected = clampi(index,0,rewind_choices.size())
	rewind_panel.select_index(rewind_selected)
	var live: bool = rewind_selected == rewind_choices.size()
	var item: Dictionary = rewind_origin if live else rewind_choices[rewind_selected]
	RewindHistory.restore(sim.state,item.state)
	RewindHistory.restore(track_session,item.session)
	impact_cracks.restore_damage(item.glass_damage)
	previous_position = sim.state.position
	previous_heading = sim.state.heading
	camera.follow(sim.state.position,sim.state.velocity,sim.state.heading,0.0,true)
	rewind_ghosts.present(rewind_selected)
	rewind_panel.show_moment(sim.state,track_session,rewind_ghosts.labels,rewind_ghosts.world(item.state),live)

func cancel_rewind() -> void:
	if not is_instance_valid(rewind_panel) or resume_credits.busy: return
	if not resume_credits.pending.is_empty():
		exit_requested.emit()
		return
	RewindHistory.restore(sim.state,rewind_origin.state)
	RewindHistory.restore(track_session,rewind_origin.session)
	impact_cracks.restore_damage(rewind_origin.glass_damage)
	_close_rewind(rewind_was_paused)

func confirm_rewind() -> void:
	if not is_instance_valid(rewind_panel) or resume_credits.busy or rewind_selected >= rewind_choices.size(): return
	if not attempt_evidence.can_resume(online_frames,race_proof):
		rewind_panel.status.text = "This attempt exceeds the recording limit. Restart to use a resume credit."
		return
	var target: Dictionary = rewind_choices[rewind_selected]
	var from_tick: int = int(rewind_origin.state.tick)
	rewind_panel.set_busy(true)
	rewind_panel.status.text = "Confirming resumeâ€¦"
	var result: Dictionary = await resume_credits.consume(from_tick,int(target.tick),online_frames.size())
	if not is_instance_valid(rewind_panel): return
	if not result.ok:
		rewind_panel.set_busy(false)
		rewind_panel.status.text = str(result.get("error","Connection unavailable"))
		if not resume_credits.pending.is_empty():
			rewind_panel.lock_pending()
			rewind_panel.cancel.text = "Leave race"
			var recoverable: bool = resume_client != null and resume_client.get("_capabilities") is Dictionary and bool(resume_client.get("_capabilities").get("resume_recovery",false))
			rewind_panel.status.text += " Retry, or leave to close this attempt and recover an unconfirmed credit." if recoverable else " Retry to resolve the pending resume, or leave. It may already be spent."
		return
	online_rewinds.append({"receipt_id":str(result.data.receipt_id),"input_offset":online_frames.size(),"from_tick":from_tick,"to_tick":int(target.tick)})
	RewindHistory.restore(sim.state,target.state)
	RewindHistory.restore(track_session,target.session)
	RewindHistory.restore(lap_telemetry,target.telemetry)
	rewind_history.branch(int(target.tick))
	ghost_run.branch(int(target.tick))
	race_proof.branch(int(target.tick),track_session)
	race_proof.capture(sim.state,track_session,true)
	if ghost_store != null: ghost_run.capture(sim.state,track_session,native_track,bridge_presentation,handling,true)
	trails.clear()
	sand_dust.clear()
	impact_cracks.restore_damage(target.glass_damage)
	car.last_tick = -1
	car.ramp_tick = -1
	car.wheel_last_tick = -1
	car.suspension = Vector3.ZERO
	car.suspension_speed = Vector3.ZERO
	checkpoint_marker.previous_gate = -2
	if vehicle_audio != null: vehicle_audio.reset()
	_close_rewind(false,true)
	_refresh_resume_hud()

func _refresh_resume_hud() -> void:
	if hud == null or hud.rewind_button == null or resume_credits == null:
		return
	var credits: Node = resume_credits
	var result: Dictionary = await credits.refresh()
	if not is_instance_valid(credits) or credits != resume_credits or hud == null or hud.rewind_button == null:
		return
	if result.ok:
		hud.rewind_button.show_resource(result.data,online_rewinds.size())

func _close_rewind(stay_paused: bool, resumed: bool = false) -> void:
	if is_instance_valid(rewind_ghosts):
		remove_child(rewind_ghosts)
		rewind_ghosts.queue_free()
		rewind_ghosts = null
	if resumed: rewind_return.resume()
	elif not stay_paused: rewind_return.cancel()
	remove_child(rewind_panel)
	rewind_panel.queue_free()
	rewind_panel = null
	rewind_origin = {}
	rewind_choices.clear()
	previous_position = sim.state.position
	previous_heading = sim.state.heading
	camera.follow(sim.state.position,sim.state.velocity,sim.state.heading,0.0,true)
	driver.clear()
	frame = DriveFrame.new()
	paused = stay_paused
	hud.show()
	hud.touch.enabled = not paused
	trails.show()
	sand_dust.show()
