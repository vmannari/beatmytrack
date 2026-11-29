extends SceneTree
## LH01-LH03: bounded liquid penalties, recovery and exact verifier replay.
const VerificationTrack = preload("res://backend/verification_track.gd")
var checks: int = 0
var failures: int = 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",label)

func track_for(kind: int, liquid: String = "") -> NativeTrack:
	var track := NativeTrack.new()
	track.cell_size = 10.0
	track.grid_width = 100
	track.grid_height = 100
	track.half_extent = Vector2(500,500)
	track.cells.resize(10000)
	track.cells.fill(kind)
	track.deck_cells.resize(10000)
	track.deck_cells.fill(0)
	track.route = PackedVector2Array([Vector2(0,-400),Vector2(0,400)])
	track.metadata = {"theme":"pine"}
	if not liquid.is_empty():
		track.hazard_objects = [{"kind":liquid,"position":[0,0],"rotation":0,"scale":2.0}]
	return track

func _initialize() -> void:
	var dry: NativeTrack = track_for(0)
	var frozen_dry: NativeTrack = VerificationTrack.frozen(dry)
	var stamped: NativeTrack = track_for(6,"puddle")
	var raster: NativeTrack = track_for(6)
	var object_only: NativeTrack = track_for(0,"puddle")
	var oil: NativeTrack = track_for(0,"oil")
	check(is_equal_approx(oil.surface_factors(VehicleState.new()).x,0.55),"oil retains 55 percent contact grip")
	check(oil.surface_factors(VehicleState.new()).y==0.0,"oil does not add water-like braking drag")
	for speed: float in [0.0,5.0,12.0,24.0,40.0]:
		var state := VehicleState.new()
		state.velocity = Vector2(0,speed)
		check(stamped.surface_factors(state)==raster.surface_factors(state),"puddle raster and object do not double-apply at %s" % speed)
		check(stamped.surface_factors(state)==object_only.surface_factors(state),"object-only puddle matches stamped puddle at %s" % speed)
		var twice: NativeTrack = track_for(6,"puddle")
		twice.hazard_objects.append(twice.hazard_objects[0].duplicate(true))
		check(twice.surface_factors(state)==stamped.surface_factors(state),"overlapping puddles do not multiply at %s" % speed)
		state.track_elevated = true
		check(stamped.surface_factors(state)==dry.surface_factors(state),"bridge deck ignores underlying puddle")
	for id: String in VehicleCatalog.IDS:
		var config: HandlingConfig = VehicleCatalog.config(id)
		if not config.air_cushion:
			var clean := VehicleSimulation.new(config)
			var coated := VehicleSimulation.new(config)
			clean.state.velocity = Vector2(3,16)
			coated.state.velocity = clean.state.velocity
			coated.state.tire_oil = 1.0
			for tick: int in range(30):
				clean.step(DriveFrame.sample(0,0.5,0),dry)
				coated.step(DriveFrame.sample(0,0.5,0),dry)
			check(coated.state.position.x>clean.state.position.x,id+" oil coating still increases lateral slide")
			check(coated.state.position.x<clean.state.position.x*1.6,id+" oil carryover slide remains bounded")
		for speed: float in [12.0,24.0]:
			var baseline := VehicleSimulation.new(config)
			var wet := VehicleSimulation.new(config)
			baseline.state.velocity = Vector2(0,speed)
			wet.state.velocity = baseline.state.velocity
			for tick: int in range(30):
				baseline.step(DriveFrame.sample(0,0.5,0),dry)
				wet.step(DriveFrame.sample(0,0.5,0),stamped)
			var loss: float = baseline.state.velocity.length()-wet.state.velocity.length()
			if config.air_cushion:
				check(wet.state.snapshot()==baseline.state.snapshot(),"air cushion remains independent of shallow-water tyre drag")
			else:
				check(loss>0.0 and loss<speed*0.10,id+" retains momentum across shallow water")
			print("PUDDLE ",id," entry_mps=",speed," extra_loss_mps=",loss)
		for liquid: String in ["oil","puddle"]:
			var track: NativeTrack = track_for(6 if liquid=="puddle" else 0,liquid)
			var frozen: NativeTrack = VerificationTrack.frozen(track)
			var live := VehicleSimulation.new(config)
			var replay := VehicleSimulation.new(config)
			live.state.velocity = Vector2(0,16)
			replay.state.velocity = live.state.velocity
			var exact: bool = true
			for tick: int in range(360):
				var frame: DriveFrame = DriveFrame.sample(0.2 if tick<120 else -0.2,0.5,0)
				live.step(frame,track if tick<120 else dry)
				replay.step(frame,frozen if tick<120 else frozen_dry)
				exact = exact and live.state.snapshot()==replay.state.snapshot()
			check(exact,id+" "+liquid+" exact verifier parity through pickup and recovery")
			check(is_finite(live.state.heading) and live.state.velocity.length()>1.0,id+" "+liquid+" remains driveable")
			if not config.air_cushion:
				var coating: float = live.state.tire_oil if liquid=="oil" else live.state.tire_water
				check(coating<1.0,id+" "+liquid+" coating recovers on dry ground")
	print("LIQUID_HANDLING: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
