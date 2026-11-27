class_name VehicleAudio
extends Node
## Recorded local sound bank. All state is presentation-only and scoped to this race.
const BANK: String = "res://assets/audio/vehicles/"
const COMPRESSED_LOOPS: Array[String] = ["road", "wind", "water", "sand_roll", "sand", "sand_debris", "kerb_roll", "loose", "grass"]
const IMPACTS: Array[String] = ["impact_0","impact_1","impact_2"]
const BODY_CLIPS: Array[String] = ["impact_0","impact_1","impact_2","chassis","snow_hit"]
const KERB_GAIN: float = 0.75 # About -2.5 dB for both axle strikes and rolling contact.
const GRIT: Array[String] = ["grit_0","grit_1","grit_2"]
const GRIT_SPACING: Array[float] = [4.2,6.6,5.1,3.7]
const STREAM_CACHE_BYTES: int = 24 * 1024 * 1024
static var prepared_streams: Array[Dictionary] = []
var model := VehicleAudioModel.new()
var surface_model := SurfaceAudioModel.new()
var engine_load: Array[AudioStreamPlayer] = []
var engine_coast: Array[AudioStreamPlayer] = []
var layers: Dictionary = {}
var events: Array[AudioStreamPlayer] = []
var debris_events: Array[AudioStreamPlayer] = []
var streams: Dictionary = {}
var levels: Dictionary = {}
var active: bool = false
var output_enabled: bool = DisplayServer.get_name() != "headless"
var impact_cooldown: float = 0.0
var chassis_cooldown: float = 0.0
var event_index: int = 0
var impact_index: int = 0
var last_tick: int = -1
var last_jump: float = 0.0
var last_jump_velocity: float = 0.0
var was_silent: bool = true
var event_count: int = 0
var engine_envelope: float = 0.0
var coast_pedal: float = 0.0
var grit_distance: float = 0.0
var grit_cooldown: float = 0.0
var grit_count: int = 0
var pending_scrape: float = 0.0
var pending_scrape_speed: float = 0.0
var scrape_hold: float = 0.0
var held_scrape: float = 0.0
var held_scrape_speed: float = 0.0
var contact_radius: float = 1.0
var pending_kerb: float = 0.0
var kerb_hold: float = 0.0
var held_kerb: float = 0.0
var previous_kerb_axles: int = 0
var kerb_cooldown: float = 0.0
var kerb_count: int = 0
var bridge_layer_known: bool = false
var bridge_layer: bool = false
var bridge_tick: int = -1
var bridge_count: int = 0
const RUBBING_SKIN: float = 0.025
var debris_index: int = 0
var impact_count: int = 0
var countdown_active: bool = false
var sand_frequency: float = 0.94
var contact_enabled: bool = false
var snow_touching: bool = false
var snow_cooldown: float = 0.0
var snow_count: int = 0
var snow_release: float = 0.0
var visible_contact := VisibleContactAudio.new()
var use_windows_impacts: bool = true
var windows_impacts := WindowsImpactAudio.new()
var collision_trace_enabled: bool = false
var last_impact_route: String = "none"

func _ready() -> void:
	name = "VehicleAudio"
	collision_trace_enabled = OS.is_debug_build() and OS.get_cmdline_user_args().has("--collision-audio-trace")
	for i: int in range(3):
		engine_load.append(_player("EngineLoad%d"%i,"Engine"))
		engine_coast.append(_player("EngineCoast%d"%i,"Engine"))
	for layer: String in ["tire","road","loose","grass","wind","water","sand","sand_roll","sand_debris","scrape","kerb_roll"]:
		var player: AudioStreamPlayer = _player(layer.capitalize(),"Tires" if layer in ["tire","road","loose","grass","water"] else "Vehicle")
		layers[layer] = player
		player.stream = _stream(layer,true)
		levels[layer] = 0.0
	for i: int in range(4): events.append(_player("BodyEvent%d"%i,"Vehicle"))
	# Debris cannot steal a collision voice or truncate its settling tail.
	for i: int in range(2): debris_events.append(_player("DebrisEvent%d"%i,"Vehicle"))
	for clip: String in IMPACTS+GRIT+ ["chassis"]: _stream(clip,false)
	levels.snow = 0.0
	if use_windows_impacts:
		var impact_samples: Array[AudioStreamWAV] = []
		for clip: String in BODY_CLIPS: impact_samples.append(_stream(clip,false) as AudioStreamWAV)
		windows_impacts.configure(impact_samples)

func _exit_tree() -> void:
	windows_impacts.close()
	for child: Node in get_children():
		if child is AudioStreamPlayer:
			var player: AudioStreamPlayer = child as AudioStreamPlayer
			player.stop()
			player.stream = null
	streams.clear()

func _player(label: String, target_bus: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = label
	player.bus = target_bus
	player.volume_linear = 0.0
	add_child(player)
	return player

func _stream(clip: String, looping: bool) -> AudioStream:
	if streams.has(clip): return streams[clip] as AudioStream
	var key: Array = [clip,looping]
	for index: int in range(prepared_streams.size()):
		if prepared_streams[index].key != key: continue
		var entry: Dictionary = prepared_streams.pop_at(index)
		prepared_streams.append(entry)
		streams[clip] = entry.stream
		return entry.stream
	var suffix: String = ".ogg" if clip in COMPRESSED_LOOPS else ".wav"
	var source: AudioStream = load(BANK+clip+suffix) as AudioStream
	var sample: AudioStream = AudioLoop.prepare(source) if looping else source.duplicate() as AudioStream
	var bytes: int = 4096
	if sample is AudioStreamWAV: bytes += sample.data.size()
	else:
		var file := FileAccess.open(BANK+clip+suffix,FileAccess.READ)
		if file != null:
			bytes += file.get_length()*2
			file.close()
	if bytes <= STREAM_CACHE_BYTES:
		var total: int = bytes
		for entry: Dictionary in prepared_streams: total += int(entry.bytes)
		while not prepared_streams.is_empty() and (prepared_streams.size() >= 48 or total > STREAM_CACHE_BYTES): total -= int(prepared_streams.pop_front().bytes)
		prepared_streams.append({"key":key,"stream":sample,"bytes":bytes})
	streams[clip] = sample
	return sample

func configure(id: String, config: HandlingConfig, car: Node3D = null) -> void:
	model.configure(id,config.maximum_speed)
	coast_pedal = config.coast_pedal
	surface_model.configure(config)
	contact_radius = config.collision_radius
	if car!=null: visible_contact.configure(car,car is CarVisual)
	else: visible_contact.outline = PackedVector2Array()
	# Only the selected vehicle's six engine loops are retained by this race.
	for i: int in range(3):
		engine_load[i].stream = _stream(model.engine_bank+"_%d_load"%i,true)
		engine_coast[i].stream = _stream(model.engine_bank+"_%d_coast"%i,true)
	reset()

func reset() -> void:
	windows_impacts.reset()
	model.reset()
	surface_model.reset()
	snow_touching = false
	snow_cooldown = 0.0
	snow_count = 0
	snow_release = 0.0
	levels.snow = 0.0
	impact_cooldown = 0.0
	countdown_active = false
	contact_enabled = false
	visible_contact.reset()
	sand_frequency = 0.94
	chassis_cooldown = 0.0
	event_index = 0
	impact_index = 0
	impact_count = 0
	debris_index = 0
	event_count = 0
	engine_envelope = 0.0
	grit_distance = 0.0
	grit_cooldown = 0.0
	grit_count = 0
	pending_scrape = 0.0
	pending_scrape_speed = 0.0
	scrape_hold = 0.0
	held_scrape = 0.0
	held_scrape_speed = 0.0
	pending_kerb = 0.0
	kerb_hold = 0.0
	held_kerb = 0.0
	previous_kerb_axles = 0
	kerb_cooldown = 0.0
	kerb_count = 0
	bridge_layer_known = false
	bridge_layer = false
	bridge_tick = -1
	bridge_count = 0
	last_tick = -1
	last_jump = 0.0
	last_jump_velocity = 0.0
	was_silent = true
	active = true
	for i: int in range(3):
		for player: AudioStreamPlayer in [engine_load[i],engine_coast[i]]:
			player.stop()
			player.volume_linear = 0.0
			player.stream_paused = false
			# All recorded orders represent one engine. Start even muted voices
			# at that engine's idle frequency, rather than their native bank RPM.
			player.pitch_scale = model.playback_pitch(i)
			if output_enabled: player.play()
	for layer: String in layers:
		var player: AudioStreamPlayer = layers[layer]
		player.stop()
		player.volume_linear = 0.0
		player.stream_paused = false
		levels[layer] = 0.0
		if output_enabled: player.play()
	for player: AudioStreamPlayer in events+debris_events: player.stop()

func begin_physics_feedback() -> void:
	# Caller passed live pause/countdown/rewind gates and is taking a real tick.
	# Avoid suppression by the previous render's paused/countdown latch.
	contact_enabled = active

func resolved_contact(state: VehicleState, track: NativeTrack, incoming: Vector2, previous_position: Vector2 = Vector2.INF, previous_heading: float = INF) -> void:
	if not active or not contact_enabled: return
	_observe_surfaces(state,track,incoming,previous_position,previous_heading)
	var requested_us: int = int(Time.get_unix_time_from_system()*1000000.0) if collision_trace_enabled else 0
	var count_before: int = impact_count
	var cooldown_before: float = impact_cooldown
	var visual_impulse: Vector2 = visible_contact.sample(state,track,incoming)
	_observe_bridge(state,track,incoming,previous_position,visual_impulse)
	# Canonical rubbing carries the actual wall normal even on elevated decks.
	# The outline observer supplies it only for a current visible solid contact.
	var normal: Vector2 = state.scrape_normal if state.scrape_strength>0.0 else visible_contact.normal
	if state.scrape_strength>0.0:
		scrape(state.scrape_strength,state.scrape_speed)
	elif visible_contact.touching and normal!=Vector2.ZERO:
		var inward: float = maxf(0.0,-incoming.dot(normal))
		var tangent: float = absf(incoming.cross(normal))
		var incidence: float = inward/maxf(incoming.length(),0.001)
		if inward>0.08:
			scrape((1.0-smoothstep(0.25,0.75,incidence))*clampf(inward/2.0,0.08,1.0),tangent)
	# The resolver removes inward motion as the car aligns with a rail. Its
	# force cue can then become zero while the body continues sliding along it.
	# Read the actual current collision layer within 25mm of the physical body;
	# a nearby pass, leaving the face or crossing below a deck cannot rub it.
	if pending_scrape==0.0 and track!=null and state.jump_height<=0.0 and state.roll_ticks==0 and incoming.length()>0.5:
		var rubbing_normal: Vector2 = track.collision_normal(state.position,contact_radius+RUBBING_SKIN,state.track_elevated)
		if rubbing_normal!=Vector2.ZERO:
			# A raster rail corner has a small along-span component even on a
			# straight fence. Use its authored face for rubbing direction only;
			# actual occupied cells must still confirm the physical contact.
			var span_index: int = CreatorBridges.span_at(track.creator_bridges,state.position) if state.track_elevated else -1
			if span_index>=0:
				var axis: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(float(track.creator_bridges[span_index].heading)))
				if absf(axis.dot(rubbing_normal))<0.25:
					var face: Vector2 = axis.orthogonal()
					rubbing_normal = face if face.dot(rubbing_normal)>0.0 else -face
			var outward: float = incoming.dot(rubbing_normal)
			var tangent: float = absf(incoming.cross(rubbing_normal))
			var incidence: float = maxf(0.0,-outward)/maxf(incoming.length(),0.001)
			if outward<=0.10 and incidence<0.60:
				scrape(lerpf(0.24,0.65,smoothstep(0.0,0.45,incidence)),tangent)
	if state.collision_impulse!=Vector2.ZERO:
		if not visible_contact.duplicate_physical(state.collision_impulse):
			var before: int = impact_count
			collision(state.collision_impulse,incoming,normal)
			visible_contact.sounded = visible_contact.touching and impact_count>before
			if visible_contact.sounded and visible_contact.normal==Vector2.ZERO:
				visible_contact.normal = state.collision_impulse.normalized()
	elif visual_impulse!=Vector2.ZERO:
		var before: int = impact_count
		collision(visual_impulse,incoming,visible_contact.normal)
		visible_contact.sounded = impact_count>before
	if collision_trace_enabled and (state.collision_impulse!=Vector2.ZERO or visual_impulse!=Vector2.ZERO):
		var started: bool = impact_count>count_before
		var trace: Dictionary = {"unix_us":requested_us,"tick":state.tick,"car":model.vehicle_id,"track":str(track.metadata.get("title",track.identity)) if track!=null else "physics_playground","source":"canonical" if state.collision_impulse!=Vector2.ZERO else "visible_contact","speed_mps":incoming.length(),"position":[state.position.x,state.position.y],"canonical_impulse":state.collision_impulse.length(),"visible_impulse":visual_impulse.length(),"played":started,"route":last_impact_route if started else "suppressed","cooldown_before":cooldown_before,"outline_points":visible_contact.outline.size(),"touching":visible_contact.touching,"normal":[visible_contact.normal.x,visible_contact.normal.y],"native":windows_impacts.stats(),"fps":Engine.get_frames_per_second(),"last_presented_tick":last_tick,"driver":AudioServer.get_driver_name(),"device":AudioServer.output_device,"vehicle_gain":db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Impacts")))}
		_emit_collision_trace.call_deferred(trace)

func _emit_collision_trace(trace: Dictionary) -> void:
	# Print after the physics callback. The development launcher retains stdout;
	# no diagnostic file/network write occurs in the canonical simulation step.
	print("COLLISION_AUDIO_TRACE: ",JSON.stringify(trace))

func _observe_surfaces(state: VehicleState, track: NativeTrack, incoming: Vector2, previous: Vector2, heading: float) -> void:
	if model.vehicle_id == "hovercraft": return
	kerb_cooldown = maxf(0.0,kerb_cooldown-VehicleSimulation.STEP)
	var old_grass: float = surface_model.grass
	var grounded: bool = state.jump_height<=0.0 and state.roll_ticks==0
	surface_model.sample_contacts(state,track,grounded)
	var speed: float = maxf(incoming.length(),state.velocity.length())
	var theme: String = str(track.metadata.get("theme","pine")) if track!=null else "pine"
	_observe_snow(state,speed,theme,grounded)
	if not grounded or theme=="desert" or surface_model.grass==0.0:
		levels.grass = 0.0
		(layers.grass as AudioStreamPlayer).volume_linear = 0.0
	elif surface_model.grass>old_grass:
		# Raise grass on the actual post-step wheel contact, before rendering.
		(layers.grass as AudioStreamPlayer).stream_paused = false
		_layer("grass",_grass_gain(state,speed),_grass_pitch(speed),VehicleSimulation.STEP,false)
	if theme=="desert":
		# Raised Desert borders are soft sand, never concrete/body impacts.
		# Clear a queued hard contact too when the presentation theme changes.
		pending_kerb = 0.0
		kerb_hold = 0.0
		held_kerb = 0.0
		levels.kerb_roll = 0.0
		(layers.kerb_roll as AudioStreamPlayer).volume_linear = 0.0
	if track==null or theme=="desert" or state.track_elevated or state.jump_height>0.0 or state.roll_ticks>0:
		_layer("kerb_roll",0.0,1.0,VehicleSimulation.STEP,true)
		previous_kerb_axles = 0
		return
	var current: float = surface_model.kerb
	var crossed: float = current
	# A fast narrow crossing can occur between render samples. Sweep only when
	# current/previous contact or canonical heave indicates a real kerb nearby.
	if is_finite(previous.x) and is_finite(previous.y) and (current>0.0 or previous_kerb_axles!=0 or state.kerb_velocity.x>.04):
		var steps: int = clampi(ceili(previous.distance_to(state.position)/.15),1,8)
		var from_heading: float = heading if is_finite(heading) else state.heading
		for step: int in range(steps): # Current endpoint was already sampled above.
			var weight: float = float(step)/steps
			crossed = maxf(crossed,surface_model.kerb_at(previous.lerp(state.position,weight),lerp_angle(from_heading,state.heading,weight),track))
	if crossed>0.0 and speed>.5:
		pending_kerb = maxf(pending_kerb,crossed)
		# Begin the continuous tyre/body contact on this real physics tick too.
		# Render-side holds still bridge swept crossings and sparse presentation.
		var compression: float = smoothstep(0.0,0.45,state.kerb_velocity.x)
		_layer("kerb_roll",_kerb_gain(speed,crossed,compression),_kerb_pitch(speed),VehicleSimulation.STEP,false)
		var new_axles: int = surface_model.kerb_axles & ~previous_kerb_axles
		var swept_entry: bool = previous_kerb_axles==0 and current==0.0
		if (new_axles!=0 or swept_entry) and kerb_cooldown==0.0:
			var bump: float = lerpf(.13,.33,smoothstep(.5,24.0,speed))*(.65+.35*sqrt(crossed))
			var pitch: float = .74 if new_axles==SurfaceAudioModel.REAR_AXLE else .83
			_event("chassis",KERB_GAIN*bump*(1.0+.40*compression),pitch*model.body_pitch)
			kerb_count += 1
			kerb_cooldown = .045
	previous_kerb_axles = surface_model.kerb_axles
	if crossed==0.0 or speed<=.5: _layer("kerb_roll",0.0,1.0,VehicleSimulation.STEP,true)

func _kerb_gain(speed: float, contact: float, compression: float) -> float:
	return KERB_GAIN*(1.35+.35*compression)*smoothstep(.35,3.0,speed)*(.25+smoothstep(.4,22.0,speed)*.35)*sqrt(contact)

func _kerb_pitch(speed: float) -> float:
	# The recorded suspension pulses quicken with speed. Keep the tyre detail in band.
	return lerpf(.64,1.43,smoothstep(1.0,36.0,speed))*lerpf(1.0,model.body_pitch,.45)

func _ensure_snow() -> void:
	if layers.has("snow"): return
	# Winter owns one additional loop at most; other biomes keep their voices.
	var player: AudioStreamPlayer = _player("Snow","Vehicle")
	player.stream = _stream("snow",true)
	layers.snow = player
	_stream("snow_hit",false)
	if output_enabled: player.play()

func _snow_gain(speed: float) -> float:
	var movement: float = smoothstep(.15,2.0,speed)
	var rolling: float = smoothstep(.5,24.0,speed)
	return movement*((.08+rolling*.12)*surface_model.snow+(.24+rolling*.36)*sqrt(maxf(surface_model.snow_bank,surface_model.snow_body)))

func _snow_pitch(speed: float) -> float:
	return .78+.36*smoothstep(.5,28.0,speed)

func _observe_snow(state: VehicleState, speed: float, theme: String, grounded: bool) -> void:
	snow_cooldown = maxf(0.0,snow_cooldown-VehicleSimulation.STEP)
	if theme=="winter": _ensure_snow()
	var contact: float = maxf(surface_model.snow_bank,surface_model.snow_body)
	var touching: bool = grounded and theme=="winter" and not state.track_elevated and contact>.08
	if touching and not snow_touching and speed>.6 and snow_cooldown==0.0:
		# Recorded compressed snow, using the existing bounded event pool.
		_event("snow_hit",lerpf(.16,.68,smoothstep(.6,22.0,speed))*sqrt(contact),.90)
		snow_count += 1
		snow_cooldown = .18
	# The physical seven-point sampler can briefly clear between bumper and
	# axle contacts on the same ridge. Rearm only after a short clear interval;
	# the continuous layer still follows current contact without a stale tail.
	if touching: snow_release = .35
	else: snow_release = maxf(0.0,snow_release-VehicleSimulation.STEP)
	snow_touching = touching or (snow_touching and snow_release>0.0)
	if not grounded or theme!="winter" or state.track_elevated:
		snow_touching = false
		snow_release = 0.0
	if not layers.has("snow"): return
	var player: AudioStreamPlayer = layers.snow
	player.stream_paused = false
	_layer("snow",_snow_gain(speed),_snow_pitch(speed),VehicleSimulation.STEP,not grounded or theme!="winter" or state.track_elevated or speed<=.15 or (surface_model.snow==0.0 and contact==0.0))

func _grass_gain(state: VehicleState, speed: float) -> float:
	var movement: float = smoothstep(.35,3.0,speed)
	var rolling: float = smoothstep(.4,22.0,speed)
	return .20*movement*(.16+rolling*.44+TireAudio.scrub_amount(state)*.10+surface_model.drive*.08)*sqrt(surface_model.grass)

func _grass_pitch(speed: float) -> float:
	# Rustle pace rises with travel speed while preserving the recorded texture.
	return .70+.65*smoothstep(.5,32.0,speed)

func _observe_bridge(state: VehicleState, track: NativeTrack, incoming: Vector2, previous: Vector2, visual_impulse: Vector2) -> void:
	var changed: bool = bridge_layer_known and bridge_layer!=state.track_elevated
	bridge_layer = state.track_elevated
	bridge_layer_known = true
	if not changed or track==null or state.tick<=bridge_tick or state.jump_height>0.0 or state.roll_ticks>0: return
	if state.collision_impulse!=Vector2.ZERO or visual_impulse!=Vector2.ZERO or visible_contact.touching: return
	if not is_finite(previous.x) or not is_finite(previous.y) or previous.distance_squared_to(state.position)<.000001: return
	var speed: float = maxf(incoming.length(),state.velocity.length())
	if speed<=.5: return
	var mouth: bool = false
	for span: Dictionary in track.creator_bridges:
		var a: Vector2 = CreatorBridges.local_point(span,previous)
		var b: Vector2 = CreatorBridges.local_point(span,state.position)
		for end: float in [0.0,float(span.length)]:
			if (a.x<end and b.x>=end) or (a.x>end and b.x<=end):
				var along: float = (end-a.x)/(b.x-a.x)
				if absf(lerpf(a.y,b.y,along))<float(span.width)*.5: mouth = true
	if track.creator_bridges.is_empty() and track.bridge_height>0.0:
		mouth = absf((state.position-previous).normalized().dot(track.bridge_axis))>.75
	if not mouth: return
	# One quiet recorded body/suspension thump at each real ground/deck
	# transition. It shares the existing event slots and has no glass source.
	_event("chassis",lerpf(.09,.22,smoothstep(.5,26.0,speed)),.86)
	bridge_tick = state.tick
	bridge_count += 1

func collision(impulse: Vector2, incoming: Vector2 = Vector2.ZERO, normal: Vector2 = Vector2.ZERO) -> void:
	# Game calls this directly after its canonical step resolves a contact.
	# Start playback here; render/presentation work must not delay the attack.
	var strength: float = impulse.length()
	if not active or not contact_enabled or strength<=1.2 or impact_cooldown>0.0: return
	var directness: float = 1.0
	if incoming.length()>0.1:
		var face: Vector2 = normal.normalized() if normal!=Vector2.ZERO else impulse.normalized()
		var incidence: float = clampf(-incoming.normalized().dot(face),0.0,1.0)
		directness = pow(smoothstep(0.15,1.0,incidence),2.0)
		scrape((1.0-directness)*clampf(strength/8.0,0.0,1.0),absf(incoming.cross(face)))
		# A high-speed lateral brush has little closing energy. Do not turn
		# frictional speed loss into the same heavy crash as a direct impact.
		strength *= lerpf(0.45,1.0,directness)
	var severity: float = smoothstep(1.2,22.0,strength)
	impact_index = 0 if strength<5.0 else (1 if strength<13.0 else 2)
	# Small taps have a short, higher ring. Heavy hits carry the recorded tail
	# closer to its natural pitch, while the struck body still colours the decay.
	var resonance: float = lerpf(model.body_pitch,1.0,severity*.45)
	var variation: float = [1.0,.98,1.025,.99][impact_count%4]
	var pitch: float = resonance*lerpf(1.13,.95,severity)*variation
	_event(IMPACTS[impact_index],lerpf(0.12,0.98,severity)*lerpf(0.55,1.0,directness),pitch)
	impact_count += 1
	impact_cooldown = lerpf(0.12,0.23,severity)

func scrape(strength: float, speed: float) -> void:
	if active and contact_enabled:
		pending_scrape = maxf(pending_scrape,clampf(strength,0.0,1.0))
		pending_scrape_speed = maxf(pending_scrape_speed,speed)

func _event(clip: String, amplitude: float, pitch: float = 1.0, debris: bool = false) -> void:
	var slot: int = event_index
	var player: AudioStreamPlayer = debris_events[debris_index] if debris else events[event_index]
	if not debris: windows_impacts.stop_voice(slot)
	if debris: debris_index = (debris_index+1)%debris_events.size()
	else: event_index = (event_index+1)%events.size()
	player.stream = _stream(clip,false)
	player.bus = "Impacts" if clip in IMPACTS else "Vehicle"
	player.stream_paused = false
	player.pitch_scale = pitch
	player.volume_db = linear_to_db(maxf(0.0001,amplitude))
	var native_played: bool = clip in BODY_CLIPS and windows_impacts.play(BODY_CLIPS.find(clip),amplitude,pitch,slot)
	if clip in IMPACTS and collision_trace_enabled: last_impact_route = "windows_raw" if native_played else "godot"
	if native_played:
		player.stop() # One playback path per event; no delayed second copy.
	elif output_enabled: player.play()
	event_count += 1

func present(state: VehicleState, frame: DriveFrame, track: NativeTrack, delta: float, silent: bool, countdown: bool = false, shared_contacts: SurfaceAudioModel = null) -> void:
	if not active: return
	if last_tick>state.tick: reset() # Restored rewind state cannot replay impact/landing events.
	countdown_active = countdown
	windows_impacts.sync_output(silent or countdown)
	contact_enabled = not silent and not countdown
	for player: AudioStreamPlayer in engine_load+engine_coast+events+debris_events: player.stream_paused = silent
	for layer: String in layers: (layers[layer] as AudioStreamPlayer).stream_paused = silent
	if silent:
		snow_touching = false
		snow_release = 0.0
		levels.snow = 0.0
		if layers.has("snow"): (layers.snow as AudioStreamPlayer).volume_linear = 0.0
		bridge_layer_known = false
		pending_scrape = 0.0
		pending_scrape_speed = 0.0
		scrape_hold = 0.0
		held_scrape = 0.0
		held_scrape_speed = 0.0
		levels.scrape = 0.0
		(layers.scrape as AudioStreamPlayer).volume_linear = 0.0
		pending_kerb = 0.0
		kerb_hold = 0.0
		held_kerb = 0.0
		levels.kerb_roll = 0.0
		(layers.kerb_roll as AudioStreamPlayer).volume_linear = 0.0
		last_tick = state.tick
		last_jump = state.jump_height
		last_jump_velocity = state.jump_velocity
		was_silent = true
		surface_model.has_speed = false
		return
	var dt: float = minf(maxf(delta,0.0),0.1)
	if countdown: bridge_layer_known = false
	var previous_gear: int = model.gear
	var changed: bool = model.advance(state,frame,dt,countdown)
	# Smooth acceleration already has the engine's RPM drop and shift cut.
	# Reserve the body thud for downshifts, including impact deceleration.
	if changed and model.gear<previous_gear and not countdown and not was_silent: _event("chassis",0.12,1.32)
	var weights: Vector3 = model.weights()
	var load_blend: float = clampf(model.load_amount,0.08,1.0)
	var load_gains: Vector2 = EngineAudioBlend.load_gains(load_blend)
	var engine_level: float = lerpf(0.31,0.72,load_blend)
	if model.vehicle_id == "super_rally":
		# Independent microphone passages use equal-power fades between takes.
		load_gains = Vector2(sqrt(model.load_amount), 0.84 * sqrt(1.0-model.load_amount))
	else:
		weights = EngineAudioBlend.rpm_gains(weights)
	if model.vehicle_id == "electric":
		# Passing through neutral unloads the motor; lifting further brings
		# the coast harmonic forward as regeneration takes up the load.
		var drive: float = smoothstep(coast_pedal,1.0,model.load_amount)
		var regen: float = 1.0-smoothstep(0.0,coast_pedal,model.load_amount) if frame.brake==0 else 0.0
		load_gains = EngineAudioBlend.load_gains(drive)
		engine_level = (.12+.26*drive+.11*regen)*smoothstep(.15,3.0,state.velocity.length())
	if model.shift_remaining>0.0:
		var shift_progress: float = 1.0-model.shift_remaining/model.shift_duration
		engine_level *= lerpf(.48,1.0,smoothstep(.25,1.0,shift_progress))
	engine_envelope = lerpf(engine_envelope,engine_level,1.0-exp(-dt*22.0))
	for i: int in range(3):
		# Muted banks must track the same engine too: clipping their rate would
		# let their phase diverge before they reenter the audible blend.
		var pitch: float = model.playback_pitch(i)
		engine_load[i].pitch_scale = pitch
		engine_coast[i].pitch_scale = pitch
		engine_load[i].volume_db = linear_to_db(maxf(0.0001,weights[i]*load_gains.x*engine_envelope))
		engine_coast[i].volume_db = linear_to_db(maxf(0.0001,weights[i]*load_gains.y*engine_envelope))
	var speed: float = state.velocity.length()
	var body_grounded: bool = state.jump_height<=0.0 and state.roll_ticks==0 and not countdown
	var grounded: bool = body_grounded and model.vehicle_id != "hovercraft"
	if pending_scrape>0.0:
		held_scrape = pending_scrape
		held_scrape_speed = pending_scrape_speed
		scrape_hold = 0.06 # Bridge adjacent ticks and render frames between physics ticks.
	else:
		scrape_hold = maxf(0.0,scrape_hold-dt)
	if not body_grounded: scrape_hold = 0.0
	var scrape_motion: float = smoothstep(0.5,4.0,held_scrape_speed)
	var scrape_gain: float = sqrt(maxf(held_scrape,0.18))*scrape_motion*0.82 if scrape_hold>0.0 else 0.0
	var scrape_pitch: float = (0.80+clampf(held_scrape_speed/40.0,0.0,1.0)*0.42)*model.body_pitch
	_layer("scrape",scrape_gain,scrape_pitch,dt,not body_grounded)
	pending_scrape = 0.0
	pending_scrape_speed = 0.0
	var rolling: float = smoothstep(0.4,22.0,speed) if grounded else 0.0
	var movement: float = smoothstep(0.35,3.0,speed) if grounded else 0.0
	var theme: String = str(track.metadata.get("theme","pine")) if track != null else "pine"
	var desert: bool = theme=="desert"
	surface_model.sample(state,frame,track,dt,grounded,shared_contacts)
	if theme=="winter": _ensure_snow()
	if layers.has("snow"):
		_layer("snow",_snow_gain(speed),_snow_pitch(speed),dt,not grounded or theme!="winter" or state.track_elevated or speed<=.15 or (surface_model.snow==0.0 and surface_model.snow_bank==0.0 and surface_model.snow_body==0.0))
	if not grounded or theme!="winter" or state.track_elevated: snow_touching = false
	var kerb_contact: float = maxf(surface_model.kerb,pending_kerb) if grounded and speed>.5 and not desert else 0.0
	if kerb_contact>0.0:
		held_kerb = kerb_contact
		kerb_hold = .04
	else: kerb_hold = maxf(0.0,kerb_hold-dt)
	if not grounded or speed<=.5 or desert or state.track_elevated: kerb_hold = 0.0
	# Keep tyre/body character across speeds. Extreme resampling made
	# slow kerbs sound like separate knocks and fast kerbs like a thin buzz.
	var compression: float = smoothstep(0.0,.45,state.kerb_velocity.x)
	_layer("kerb_roll",_kerb_gain(speed,held_kerb,compression) if kerb_hold>0.0 else 0.0,_kerb_pitch(speed),dt,kerb_hold==0.0)
	pending_kerb = 0.0
	var sand_contact: bool = surface_model.sand>0.0
	# Modest speed-driven spectral motion; pedal/acceleration change intensity.
	sand_frequency = lerpf(sand_frequency,0.94+clampf(speed/46.0,0.0,1.0)*0.14,1.0-exp(-dt*8.0))
	# Keep terrain below the engine, including lift-off when the engine quiets.
	var desert_gain: float = 0.16+load_blend*0.12
	var sand_depth: float = surface_model.sand_depth if desert else 0.0
	var scrub: float = TireAudio.scrub_amount(state) if not countdown else 0.0
	var asphalt: float = scrub*surface_model.pavement*(1.0-clampf(surface_model.water,0.0,1.0)) if theme!="winter" and not desert else 0.0
	# Desert replaces all tire/rolling beds immediately, including transition tails.
	var tires_silent: bool = not grounded or desert
	_layer("tire",asphalt*0.62,0.88+clampf(speed/46.0,0,1)*0.24,dt,tires_silent or surface_model.pavement==0.0 or surface_model.water>=1.0)
	# Owner deferred wet-asphalt rolling; no wet loop or dry-road replacement.
	_layer("road",rolling*0.13*surface_model.pavement*(1.0-surface_model.kerb),0.78+clampf(speed/46.0,0.0,1.0)*0.46,dt,tires_silent or theme=="storm" or surface_model.pavement==0.0 or speed<=0.4)
	_layer("loose",movement*(0.10+rolling*0.25+scrub*0.15)*surface_model.gravel,0.82+clampf(speed/46.0,0,1)*0.28,dt,tires_silent or surface_model.gravel==0.0 or movement==0.0)
	_layer("grass",_grass_gain(state,speed),_grass_pitch(speed),dt,tires_silent or surface_model.grass==0.0 or movement==0.0)
	# Softer, fuller tire rush in deep sand, with subdued stone detail. The
	# existing loops blend smoothly instead of adding rhythmic event voices.
	_layer("sand_roll",movement*(0.12+rolling*0.32)*surface_model.sand*(desert_gain*(1.0+sand_depth*.90) if desert else 1.0),sand_frequency*(.90-sand_depth*.05) if desert else 0.72+clampf(speed/46.0,0,1)*0.38,dt,not sand_contact or movement==0.0)
	_layer("sand",movement*(0.10+rolling*0.24+scrub*0.24+surface_model.drive*0.22)*surface_model.sand*((.40+sand_depth*.85)*desert_gain if desert else 1.0),sand_frequency*(1.0-sand_depth*.08) if desert else 0.86+clampf(speed/46.0,0,1)*0.20+surface_model.drive*0.06,dt,not sand_contact or movement==0.0)
	_layer("sand_debris",movement*(0.12+rolling*0.30+scrub*0.16+surface_model.drive*0.24)*surface_model.sand*desert_gain*(1.0-sand_depth*.15),sand_frequency,dt,not desert or not sand_contact or movement==0.0)
	# Fine sand/stone contacts merge into a steady noise bed in Desert.
	# Do not punctuate it with the former distance-spaced pebble one-shots.
	if desert:
		for player: AudioStreamPlayer in debris_events:
			if player.playing: player.stop()
	_present_grit(speed,rolling,scrub,dt,not desert and (sand_contact or surface_model.gravel>0.0))
	_layer("water",rolling*0.36*surface_model.water,0.9+clampf(speed/46.0,0,1)*0.2,dt,not grounded or surface_model.water==0.0 or speed<=0.4)
	_layer("wind",smoothstep(10.0,46.0,speed)*0.14,1.0,dt,false)
	impact_cooldown = maxf(0,impact_cooldown-dt)
	chassis_cooldown = maxf(0,chassis_cooldown-dt)
	if not was_silent and not countdown:
		var landing_speed: float = preload("res://vehicle/bridge_flight.gd").landing_feedback(state) if state.bridge_descending else -last_jump_velocity
		if last_jump>0.0 and state.jump_height<=0.0 and landing_speed>0.5:
			_event("chassis",lerpf(0.15,0.55,clampf(landing_speed/10.0,0,1)),0.76)
	last_tick = state.tick
	last_jump = state.jump_height
	last_jump_velocity = state.jump_velocity
	was_silent = false

func _present_grit(speed: float, rolling: float, slip: float, delta: float, on_sand: bool) -> void:
	if not on_sand or speed<3.0:
		grit_distance = 0.0
		grit_cooldown = 0.0
		return
	if was_silent: return
	grit_cooldown = maxf(0.0,grit_cooldown-delta)
	var contact: float = clampf(surface_model.sand+surface_model.gravel,0.0,1.0)
	grit_distance += speed*delta*(0.45+rolling*0.55)*(1.0+slip*0.9+surface_model.drive*0.65)*contact
	var spacing: float = GRIT_SPACING[grit_count%GRIT_SPACING.size()]
	if grit_cooldown==0.0 and grit_distance>=spacing:
		var variation: int = grit_count%GRIT.size()
		_event(GRIT[variation],(0.10+rolling*0.17+slip*0.10+surface_model.drive*0.14)*contact*[0.86,1.0,0.92][variation],[1.07,0.94,1.15][variation],true)
		grit_count += 1
		grit_distance = minf(grit_distance-spacing,1.0)
		grit_cooldown = 0.12 # Bounded foley; no unbounded catch-up burst after a slow frame.

func _layer(key: String, desired: float, pitch: float, delta: float, immediate_silence: bool) -> void:
	var response: float = 120.0 if key in ["grass","kerb_roll","snow"] else (32.0 if key=="scrape" else 14.0)
	levels[key] = 0.0 if immediate_silence else lerpf(float(levels[key]),desired,1.0-exp(-delta*response))
	var player: AudioStreamPlayer = layers[key]
	player.volume_linear = maxf(0.0,float(levels[key]))
	player.pitch_scale = pitch
