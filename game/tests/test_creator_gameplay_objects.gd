extends SceneTree
## Also runs in the standalone verification project.

var checks: int = 0
var failures: int = 0
var comparisons: int = 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: ",description)

func run() -> void:
	var document: Dictionary = TrackDocument.create_blank()
	document["automatic_scenery"] = false
	var road: Dictionary = RoadPieces.create("straight",Vector2(-55,0),0,12)
	road.length = 110.0
	document.pieces = [road]
	var control: NativeTrack = TrackCompiler.compile(document)
	var ramp: Dictionary = {"kind":"jump","position":[0,0],"rotation":0,"jump_profile":"timber_ramp_v1"}
	var foam: Dictionary = {"kind":"foam_block","position":[18,0],"rotation":0}
	var gravel: Dictionary = {"kind":"gravel_trap","position":[29,0],"rotation":0}
	document.objects = [ramp,foam,gravel]
	var saved: Dictionary = JSON.parse_string(JSON.stringify(document))
	check(TrackDocument.validate(saved).is_empty(),"serialized object IDs and the new jump profile validate")
	var track: NativeTrack = TrackCompiler.compile(saved)
	check(track != null and control != null,"both straight tracks compile")
	if track == null or control == null:
		finish()
		return
	check(track.cells == control.cells and track.deck_cells == control.deck_cells,"all three objects preserve collision and road surfaces")
	check(track.content_hash != control.content_hash and track.content_hash == TrackCompiler.document_hash(document,""),"the authored object content owns its track identity")
	check_ramp(ramp)
	check_gravel(track,control,gravel)
	check_foam(foam)
	check_replay(track)
	finish()

func check_ramp(ramp: Dictionary) -> void:
	var state := VehicleState.new()
	var lip := Vector2(3.5,0)
	check(is_equal_approx(TrackHazards.ramp_height(lip,[ramp]),0.4),"the timber lip is 40 cm high")
	check(is_equal_approx(TrackHazards.ramp_height(Vector2.ZERO,[ramp]),0.1),"the approach rises gently")
	state.position = lip+Vector2(0.1,0)
	state.velocity = Vector2(14,0)
	TrackHazards.launch(state,lip-Vector2(0.1,0),[ramp])
	check(state.jump_height == 0.4 and is_equal_approx(state.jump_velocity,1.6),"the lip launches according to forward speed and deck slope")
	for test: Array in [[lip+Vector2(-0.1,0),Vector2(-14,0),lip+Vector2(0.1,0),false],
			[lip+Vector2(0.1,3.1),Vector2(14,0),lip+Vector2(-0.1,3.1),false],
			[lip+Vector2(0.1,0),Vector2(3,10),lip+Vector2(-0.1,0),false],
			[lip+Vector2(0.1,0),Vector2(14,0),lip+Vector2(-0.1,0),true]]:
		state = VehicleState.new()
		state.position = test[0]; state.velocity = test[1]; state.track_elevated = test[3]
		TrackHazards.launch(state,test[2],[ramp])
		check(state.jump_height == 0.0,"reverse, out-of-width, sideways and overhead crossings leave the car grounded")
	var rotated: Dictionary = ramp.duplicate()
	rotated.rotation = 90; rotated.scale = 1.5
	state = VehicleState.new(); state.position = Vector2(0,5.3); state.velocity = Vector2(0,14)
	TrackHazards.launch(state,Vector2(0,5.2),[rotated])
	check(is_equal_approx(state.jump_height,0.6) and is_equal_approx(state.jump_velocity,1.6),"rotated and scaled ramps launch along their authored axis")

func check_gravel(track: NativeTrack, control: NativeTrack, gravel: Dictionary) -> void:
	var state := VehicleState.new()
	state.velocity = Vector2(20,0)
	state.position = Vector2(29,0)
	var clean: Vector2 = control.surface_factors(state)
	var loose: Vector2 = track.surface_factors(state)
	check(is_equal_approx(loose.x,clean.x*0.66) and is_equal_approx(loose.y-clean.y,6.0),"indexed gravel adds drag and reduces grip")
	check(track.tire_fluids(state) == control.tire_fluids(state),"gravel applies no oil or water coating")
	state.jump_height = 0.1
	check(track.surface_factors(state) == control.surface_factors(state),"airborne cars clear the gravel")
	state.jump_height = 0.0; state.track_elevated = true
	check(track.surface_factors(state) == control.surface_factors(state),"the bridge above a gravel patch keeps its grip")
	state.track_elevated = false; state.position = Vector2(33.8,2.8)
	check(track.surface_factors(state) == control.surface_factors(state),"the empty corners of the rounded footprint retain original grip")
	var rotated: Dictionary = gravel.duplicate(); rotated.rotation = 90
	check(not CreatorObjects.contains(rotated,Vector2(33.0,0)) and CreatorObjects.contains(rotated,Vector2(29.0,4.0)),"gravel grip follows authored rotation")

func check_foam(foam: Dictionary) -> void:
	var state := VehicleState.new()
	var config: HandlingConfig = VehicleCatalog.config("compact")
	state.heading = PI*0.5; state.position = Vector2(17.8,0); state.velocity = Vector2(2,0)
	LightProps.step(state,[foam],clear,Vector2(17.4,0),VehicleSimulation.STEP,config.mass,config.collision_radius)
	check(state.prop_destruction[0][0] == 1.0 and state.light_props[0][2] > 0.0,"a gentle nudge moves the foam block intact")
	state = VehicleState.new(); state.heading = PI*0.5; state.position = Vector2(18.2,0); state.velocity = Vector2(18,0)
	LightProps.step(state,[foam],clear,Vector2(17.2,0),VehicleSimulation.STEP,config.mass,config.collision_radius)
	check(state.prop_destruction[0][0] == 0.0 and state.prop_fragments.size() == BreakableProps.FOAM_PIECES,"a swept fast impact breaks the foam exactly once")
	check(state.prop_fragments.all(func(row: Array) -> bool: return row[0] == BreakableProps.FOAM),"only foam material comes from the block")
	var no_debris: Array = state.snapshot().slice(0,23)
	for tick: int in range(370):
		BreakableProps.step_fragments(state,clear,Vector2(17.2,0),VehicleSimulation.STEP,config.mass,config.collision_radius)
	check(no_debris == state.snapshot().slice(0,23) and state.prop_fragments.is_empty(),"foam fragments expire and never change the car")
	var line: Array = []
	for index: int in range(22):
		var copy: Dictionary = foam.duplicate(); copy.position = [float(index),0.0]; line.append(copy)
	state = VehicleState.new(); state.position = Vector2(23,0); state.velocity = Vector2(45,0); state.heading = PI*0.5
	LightProps.step(state,line,clear,Vector2(-1,0),VehicleSimulation.STEP,config.mass,config.collision_radius)
	check(state.prop_destruction.all(func(row: Array) -> bool: return row[0] == 0.0),"a series of impacts destroys each intersected block")
	check(state.prop_fragments.size() == BreakableProps.MAX_FOAM_FRAGMENTS,"overflow discards the oldest foam pieces at a fixed cap")

func check_replay(track: NativeTrack) -> void:
	var frozen: NativeTrack = preload("res://backend/verification_track.gd").frozen(track)
	for car: String in VehicleCatalog.IDS:
		var config: HandlingConfig = VehicleCatalog.config(car)
		var live := VehicleSimulation.new(config)
		var replay := VehicleSimulation.new(config)
		var branch := VehicleSimulation.new(config)
		var frame := DriveFrame.new(); frame.throttle = 255
		for sim: VehicleSimulation in [live,replay,branch]:
			sim.reset(Vector2(-9,0),PI*0.5); sim.state.velocity = Vector2(14,0)
		var matching: bool = true
		var airborne: bool = false
		var struck: bool = false
		var airborne_ticks: int = 0
		for tick: int in range(565):
			live.step(frame,track); replay.step(frame,frozen)
			if not struck and not live.state.prop_fragments.is_empty():
				RewindHistory.restore(branch.state,RewindHistory.pack_state(live.state))
				struck = true
			elif struck: branch.step(frame,frozen)
			if live.state.jump_height > 0.0:
				airborne = true; airborne_ticks += 1
			matching = matching and live.state.snapshot() == replay.state.snapshot()
			if struck: matching = matching and live.state.snapshot() == branch.state.snapshot()
			comparisons += 1
		check(matching,car+" reproduces live, frozen and rewound states exactly")
		check(airborne and airborne_ticks < 100 and struck,car+" takes a short hop and strikes the foam block")
		live.reset(Vector2(-9,0),PI*0.5)
		check(live.state.prop_fragments.is_empty() and live.state.prop_destruction.is_empty(),car+" clears damage on a fresh attempt")

func clear(_point: Vector2, _radius: float, _deck: bool) -> Vector3:
	return Vector3.ZERO

func finish() -> void:
	print("CREATOR_GAMEPLAY_OBJECTS: %d checks, %d exact replay ticks, %d failures" % [checks,comparisons,failures])
	quit(0 if failures == 0 else 1)
