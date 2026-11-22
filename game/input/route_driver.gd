class_name RouteDriver
extends RefCounted
## Conservative diagnostic driver. Generated route guides ordinary quantized input.
var speed_scale: float = 1.0 # Opt-in device stress; ordinary diagnostics retain 1.0.


func sample(state: VehicleState, track: NativeTrack, config: HandlingConfig) -> DriveFrame:
	var index: int = track.nearest_route(state.position, state.route_index)
	var speed: float = state.velocity.length()
	var lookahead: int = 3
	if config.continuous_turn_radius:
		# A finite steering ramp needs an earlier target, not the old instant-lock
		# aim point. This affects diagnostic input planning, never car physics.
		lookahead = clampi(ceili(6.0+speed/maxf(config.steering_rate,0.1)*1.5),6,16)
	var target: Vector2 = track.route[(index + lookahead) % track.route.size()]
	var offset: Vector2 = target - state.position
	if not state.track_elevated and not state.loose_tyres.is_empty():
		offset += _tyre_detour(state, track, index, target, config.collision_radius)
	var avoidance: Vector2 = track.collision_normal(state.position + state.velocity * 0.35, config.collision_radius + 0.3, state.track_elevated)
	if avoidance != Vector2.ZERO:
		offset += avoidance * 3.0
	var desired: float = atan2(offset.x, offset.y)
	var error: float = wrapf(desired - state.heading, -PI, PI)
	var steer: float = clampf(error * 2.3 - state.yaw_rate * 0.15, -1.0, 1.0)
	if config.continuous_turn_radius:
		var wheel_angle: float = config.steering_angle*(1.0-config.high_speed_steering_reduction*clampf(speed/24.0,0.0,1.0))
		var radius: float = maxf(config.low_speed_turn_radius+speed*speed/config.low_speed_turn_acceleration,config.wheelbase/tan(wheel_angle)*config.rear_grip/config.front_grip)
		steer = clampf(2.0*radius*sin(error)/maxf(offset.length(),1.0)-state.yaw_rate*0.15,-1.0,1.0)
	var future: Vector2 = track.route[(index + lookahead + 9) % track.route.size()] - target
	var corner: float = absf(wrapf(atan2(future.x, future.y) - desired, -PI, PI))
	var target_speed: float = clampf(12.0 - corner * 10.0 - absf(error) * 8.0, 3.0, 12.0)
	target_speed *= clampf(speed_scale,1.0,3.0)
	if avoidance != Vector2.ZERO:
		target_speed = minf(target_speed, 4.0)
	var result := DriveFrame.new()
	result.steer = clampi(roundi(steer * 127), -127, 127)
	result.throttle = 166 if speed < target_speed else 0
	result.brake = 128 if speed > target_speed + 1.0 else 0
	if config.single_pedal: result.brake = 0 # Lift supplies all deceleration; keep Drive selected.
	return result


func _tyre_detour(state: VehicleState, track: NativeTrack, index: int, target: Vector2, car_radius: float) -> Vector2:
	var center: Vector2 = track.route[index]
	var forward: Vector2 = (target - center).normalized()
	var side: Vector2 = forward.orthogonal()
	var clearance: float = car_radius + LooseTyres.RADIUS + 0.75
	var horizon: float = clampf(4.0 + state.velocity.length() * 0.8, 6.0, 16.0)
	var lateral_positions := PackedFloat32Array()
	var blocked: bool = false
	for tyre: Array in state.loose_tyres:
		var position := Vector2(tyre[0], tyre[1])
		var ahead: float = (position - state.position).dot(forward)
		if ahead < -clearance or ahead > horizon:
			continue
		var lateral: float = (position - center).dot(side)
		lateral_positions.append(lateral)
		if absf(lateral) < clearance:
			blocked = true
	if not blocked:
		return Vector2.ZERO

	# Walk outwards from the centreline until the car fits beside the cluster.
	lateral_positions.sort()
	var left: float = 0.0
	var right: float = 0.0
	for lateral: float in lateral_positions:
		if absf(lateral - right) < clearance:
			right = lateral + clearance
	for i: int in range(lateral_positions.size() - 1, -1, -1):
		var lateral: float = lateral_positions[i]
		if absf(lateral - left) < clearance:
			left = lateral - clearance
	var width: float = track.route_widths[index] if index < track.route_widths.size() else float(track.metadata.get("representative_width_m", 9.0))
	var current_side: float = (state.position - center).dot(side)
	var choices: Array[float] = [left, right]
	if absf(right - current_side) < absf(left - current_side):
		choices.reverse()
	for shift: float in choices:
		if absf(shift) + car_radius > width * 0.5:
			continue
		var candidate: Vector2 = target + side * shift
		if track.cell_at(candidate) in [0, 2, 5] and track.collision_normal(candidate, car_radius, false) == Vector2.ZERO:
			return side * shift
	return Vector2.ZERO
