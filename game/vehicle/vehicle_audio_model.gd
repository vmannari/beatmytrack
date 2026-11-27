class_name VehicleAudioModel
extends RefCounted
## Virtual drivetrain for sound only. Never feeds RPM/gears back into handling.
var vehicle_id: String = "compact"
var engine_bank: String = "compact"
var body_pitch: float = 1.0
var maximum_speed: float = 46.0
var idle_rpm: float = 1000.0
var redline_rpm: float = 7200.0
var rpm: float = 1000.0
var load_amount: float = 0.0
var gear: int = 1
var shift_remaining: float = 0.0
var shift_duration: float = 0.12
var shift_cooldown: float = 0.0
var shifts: int = 0
var reverse: bool = false
var anchors := Vector3(1200.0, 3000.0, 6000.0)
const GEAR_TOPS: Array[float] = [0.30, 0.50, 0.71, 0.90, 1.13]

func configure(id: String, speed: float) -> void:
	vehicle_id = VehicleCatalog.valid_id(id)
	engine_bank = vehicle_id
	body_pitch = 1.0
	shift_duration = 0.12
	maximum_speed = maxf(10.0,speed)
	match vehicle_id:
		"hovercraft":
			body_pitch = 0.94
			idle_rpm = 1100.0; redline_rpm = 6400.0; anchors = Vector3(1200,3000,6000)
		"electric":
			body_pitch = 0.91
			idle_rpm = 600.0; redline_rpm = 12000.0; anchors = Vector3(1200,4800,9600)
		"pickup", "forklift":
			engine_bank = "pickup"
			body_pitch = 0.80
			idle_rpm = 800.0; redline_rpm = 5200.0; anchors = Vector3(950,2400,4400)
		"super_rally":
			body_pitch = 0.96
			shift_duration = 0.075
			idle_rpm = 900.0; redline_rpm = 6800.0; anchors = Vector3(1200,3120,6000)
		"formula":
			idle_rpm = 1800.0; redline_rpm = 13000.0; anchors = Vector3(2100,5800,11000)
		"kart":
			body_pitch = 1.19
			idle_rpm = 1600.0; redline_rpm = 10800.0; anchors = Vector3(1800,4700,9300)
		_:
			idle_rpm = 1000.0; redline_rpm = 7200.0; anchors = Vector3(1200,3000,6000)
	reset()

func reset() -> void:
	rpm = idle_rpm
	load_amount = 0.0
	gear = 1
	shift_remaining = 0.0
	shift_cooldown = 0.0
	shifts = 0
	reverse = false

func advance(state: VehicleState, frame: DriveFrame, delta: float, countdown: bool = false) -> bool:
	var dt: float = maxf(0.0,delta)
	var speed: float = state.velocity.length()
	var signed_speed: float = state.velocity.dot(state.forward())
	reverse = signed_speed < -0.6
	var pedal: float = float(frame.brake if reverse else frame.throttle)/255.0
	var load_response: float = 14.0 if pedal > load_amount else 7.0
	if vehicle_id == "super_rally":
		speed = absf(signed_speed)
		# Opposing pedals brake this car in either direction. A penalised launch
		# also holds drive off even while the accelerator is down.
		if (frame.brake > 0 and not reverse) or (frame.throttle > 0 and reverse) or state.tick < state.launch_delay_until:
			pedal = 0.0
		load_response = 45.0
	load_amount = lerpf(load_amount,pedal,1.0-exp(-dt*load_response))
	if vehicle_id == "hovercraft":
		# Fan speed follows power, including when the hull has no ground speed.
		gear = -1 if reverse else 1
		var fan_target: float = lerpf(idle_rpm,redline_rpm,clampf(maxf(load_amount,speed/maximum_speed*0.35),0.0,1.0))
		# The impeller takes longer to wind down than to spool up under thrust.
		rpm = lerpf(rpm,fan_target,1.0-exp(-dt*(5.0 if fan_target>rpm else 2.2)))
		return false
	if vehicle_id == "electric":
		gear = -1 if reverse else 1
		rpm = lerpf(idle_rpm,redline_rpm,clampf(speed / maximum_speed,0.0,1.0))
		shift_remaining = 0.0
		shift_cooldown = 0.0
		return false
	shift_cooldown = maxf(0.0,shift_cooldown-dt)
	shift_remaining = maxf(0.0,shift_remaining-dt)
	var changed: bool = false
	if reverse:
		gear = -1
	elif gear < 1:
		gear = 1
	elif vehicle_id not in ["kart","forklift"] and shift_cooldown == 0.0:
		if gear < GEAR_TOPS.size() and speed > maximum_speed*GEAR_TOPS[gear-1]*0.92:
			gear += 1
			changed = true
		elif gear > 1 and speed < maximum_speed*GEAR_TOPS[gear-2]*0.63:
			gear -= 1
			changed = true
	if changed:
		shift_remaining = shift_duration
		shift_cooldown = 0.32
		shifts += 1
	var top: float = maximum_speed*GEAR_TOPS[maxi(0,gear-1)] if vehicle_id not in ["kart","forklift"] else maximum_speed*1.04
	if reverse: top = 9.0
	var wheel_rpm: float = idle_rpm + clampf(speed/top,0.0,1.0)*(redline_rpm-idle_rpm)
	var neutral_rpm: float = idle_rpm+load_amount*(redline_rpm-idle_rpm)*0.56
	if vehicle_id == "super_rally":
		# Speed is already integrated by physics. Smoothing it again makes
		# the audible gear change finish after the car is pulling again.
		if countdown or state.jump_height > 0.0 or frame.handbrake > 0:
			rpm = lerpf(rpm,maxf(wheel_rpm,neutral_rpm),1.0-exp(-dt*16.0))
		else:
			rpm = wheel_rpm
		return changed
	var desired: float = lerpf(neutral_rpm,wheel_rpm,smoothstep(0.8,4.0,speed))
	var response: float = 11.0
	if vehicle_id == "forklift":
		# A loaded industrial motor pulls into its working band even at a crawl.
		desired = maxf(neutral_rpm, lerpf(idle_rpm,wheel_rpm,0.80))
		response = 5.5
	elif vehicle_id == "kart":
		# The centrifugal clutch lets the engine flare as the kart launches.
		desired = maxf(desired,neutral_rpm)
		response = 19.0
	if state.jump_height>0.0 or state.handbrake_pressure>0.4:
		desired += load_amount*(redline_rpm-idle_rpm)*0.12
	rpm = lerpf(rpm,clampf(desired,idle_rpm,redline_rpm),1.0-exp(-dt*(22.0 if changed else response)))
	return changed

func playback_pitch(band: int) -> float:
	var ratio: float = rpm / anchors[band]
	# The Cobra microphone take already contains the pipe and body resonances.
	# Limit their transposition while keeping neighbouring recordings in tune.
	return sqrt(ratio) if vehicle_id == "super_rally" else ratio

func weights() -> Vector3:
	# Equal-power fades in log RPM keep power stable between neighboring recordings.
	if rpm<=anchors.x: return Vector3(1,0,0)
	if rpm>=anchors.z: return Vector3(0,0,1)
	var lower: float = anchors.x if rpm<anchors.y else anchors.y
	var upper: float = anchors.y if rpm<anchors.y else anchors.z
	var blend: float = clampf(log(rpm/lower)/log(upper/lower),0.0,1.0)
	return Vector3(cos(blend*PI*.5),sin(blend*PI*.5),0) if rpm<anchors.y else Vector3(0,cos(blend*PI*.5),sin(blend*PI*.5))
