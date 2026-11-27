extends SceneTree

const PRESETS = preload("res://vehicle/handling_test_presets.gd")
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)


func car(config: HandlingConfig, speed_kph: float) -> VehicleSimulation:
	var sim := VehicleSimulation.new(config)
	sim.state.velocity.y = speed_kph / 3.6
	return sim


func advance(sim: VehicleSimulation, input: DriveFrame, ticks: int, track: NativeTrack = null) -> void:
	for tick: int in range(ticks):
		sim.step(input, track)


func track(surface: int, grass_side: int = 0) -> NativeTrack:
	var result := NativeTrack.new()
	result.cell_size = 1.0
	result.grid_width = 100
	result.grid_height = 100
	result.half_extent = Vector2(50, 50)
	result.cells.resize(10000)
	result.cells.fill(surface)
	result.deck_cells.resize(10000)
	result.deck_cells.fill(-1)
	result.route = PackedVector2Array([Vector2(0, -40), Vector2(0, 40)])
	if grass_side != 0:
		var column: int = 50 if grass_side > 0 else 0
		for row: int in range(100):
			for x: int in range(column, column + 50):
				result.cells[row * 100 + x] = 1
	return result


func compare_kart(stock: HandlingConfig, refined: HandlingConfig) -> void:
	var throttle := DriveFrame.sample(0.0, 1.0, 0.0)
	for side: int in [-1, 1]:
		var verge := track(0, side)
		for speed: float in [50.0, 70.0, 90.0, 110.0]:
			var current := car(stock, speed)
			var trial := car(refined, speed)
			current.state.position.x = -0.24 * side
			trial.state.position = current.state.position
			advance(current, throttle, 30, verge)
			advance(trial, throttle, 30, verge)
			var gain: float = (trial.state.velocity.length() - current.state.velocity.length()) * 3.6
			check(gain > 5.0, "Kart retains speed on grass-edge contact at %.0f km/h, side %d" % [speed, side])
			check(absf(trial.state.heading) < absf(current.state.heading), "Kart is pulled less toward the verge")
			print("KART_VERGE side=%d entry=%.0f current=%.2f refined=%.2f" % [side, speed, current.state.velocity.length() * 3.6, trial.state.velocity.length() * 3.6])
	for surface: int in [0, 1, 2]:
		var ground := track(surface)
		var current := car(stock, 70)
		var trial := car(refined, 70)
		for tick: int in range(60):
			var input := DriveFrame.sample(0.25, 1.0, 0.0)
			current.step(input, ground)
			trial.step(input, ground)
			check(current.state.snapshot() == trial.state.snapshot(), "Kart asphalt, full grass and dirt stay exact, surface %d" % surface)


func compare_volt(stock: HandlingConfig, refined: HandlingConfig) -> void:
	for speed: float in [40.0, 70.0, 120.0, 180.0]:
		for throttle: float in [0.0, 0.12, 0.24]:
			var previous_speed: float = INF
			var losses: Array[float] = []
			for brake: float in [0.0, 0.25, 0.50, 0.75, 1.0]:
				var trial := car(refined, speed)
				advance(trial, DriveFrame.sample(0.0, throttle, brake), 30)
				var resulting_speed: float = trial.state.velocity.length() * 3.6
				check(resulting_speed < previous_speed, "Volt deceleration builds with brake pressure at %.0f km/h and throttle %.2f" % [speed, throttle])
				previous_speed = resulting_speed
				losses.append(speed - resulting_speed)
			if is_zero_approx(throttle): print("VOLT_BRAKE entry=%.0f losses=%s" % [speed, losses])
		var current := car(stock, speed)
		var full_brake := car(refined, speed)
		var brake := DriveFrame.sample(0.0, 0.0, 1.0)
		advance(current, brake, 30)
		advance(full_brake, brake, 30)
		check(current.state.snapshot() == full_brake.state.snapshot(), "Volt retains full service braking")
	var stationary := car(refined, 0)
	advance(stationary, DriveFrame.sample(0.0, 1.0, 1.0), 60)
	check(stationary.state.velocity == Vector2.ZERO, "Volt brake wins simultaneous pedals from rest")
	var lift := car(refined, 70)
	advance(lift, DriveFrame.sample(0.0, 0.0, 0.0), 400)
	check(lift.state.velocity == Vector2.ZERO and lift.state.reverse_wait == 0.0, "Volt lift stops and holds without reversing")
	var reverse := car(refined, 0)
	advance(reverse, DriveFrame.sample(0.0, 0.0, 1.0), 24)
	check(reverse.state.velocity == Vector2.ZERO, "Volt still waits for a stopped hold before reverse")
	advance(reverse, DriveFrame.sample(0.0, 0.0, 1.0), 60)
	check(reverse.state.velocity.y < 0.0, "Volt engages reverse on a longer hold")


func powered_recovery(config: HandlingConfig) -> float:
	var sim := car(config, 72)
	sim.state.velocity = sim.state.velocity.rotated(-deg_to_rad(25.0))
	var throttle := DriveFrame.sample(0.0, 0.65, 0.0)
	for tick: int in range(480):
		sim.step(throttle)
		if absf(sim.state.slip_angle()) < deg_to_rad(5.0):
			return (tick + 1) * VehicleSimulation.STEP
	return INF


func compare_hover(stock: HandlingConfig, refined: HandlingConfig) -> void:
	var original: float = powered_recovery(stock)
	var recovery: float = powered_recovery(refined)
	check(recovery > 1.0 and recovery < original - 0.06, "Hover keeps the long slide and catches it sooner under power")
	print("HOVER_RECOVERY current=%.3f refined=%.3f" % [original, recovery])
	for brake: float in [0.0, 0.65, 1.0]:
		var current := car(stock, 72)
		var trial := car(refined, 72)
		for tick: int in range(60):
			var input := DriveFrame.sample(0.65, 0.0, brake)
			current.step(input)
			trial.step(input)
			check(current.state.snapshot() == trial.state.snapshot(), "Hover coasting and braking remain exact")


func compare_replay(refined: HandlingConfig) -> void:
	var original := car(refined, 72)
	var resumed := VehicleSimulation.new(refined)
	for tick: int in range(600):
		var frame := DriveFrame.sample(sin(tick * 0.06), 0.65 if tick % 90 < 60 else 0.0, 0.4 if tick % 90 >= 75 else 0.0)
		original.step(frame)
		if tick == 249:
			RewindHistory.restore(resumed.state, RewindHistory.pack_state(original.state))
		elif tick > 249:
			resumed.step(frame)
			check(original.state.snapshot() == resumed.state.snapshot(), refined.vehicle_id + " refined inputs replay exactly")


func run() -> void:
	compare_kart(PRESETS.config("kart", -1), PRESETS.config("kart", 0))
	compare_volt(PRESETS.config("electric", -1), PRESETS.config("electric", 0))
	compare_hover(PRESETS.config("hovercraft", -1), PRESETS.config("hovercraft", 0))
	for id: String in ["kart", "electric", "hovercraft"]:
		var stock: Dictionary = VehicleCatalog.config(id).snapshot()
		var refined := PRESETS.config(id, 0)
		check(not stock.has("partial_grass_drag_scale") and not stock.has("blend_regeneration_with_brake"), "Optional refinements stay out of stock hashes")
		check(refined.version.ends_with("-refined-1") and refined.snapshot() != stock, id + " uses a separately identified comparison tune")
		compare_replay(refined)
		check(VehicleCatalog.config(id).snapshot() == stock, id + " refined runs leave the stock resource exact")
	print("HANDLING_REFINEMENT_DYNAMICS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
