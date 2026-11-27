extends "res://backend/runner.gd"
const RaceProof = preload("res://backend/race_proof.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("test_all")

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func test_all() -> void:
	var fixture_path: String = ""
	var proof_path: String = ""
	var geometry_path: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--fixture="): fixture_path = arg.trim_prefix("--fixture=")
		if arg.begins_with("--proof-output="): proof_path = arg.trim_prefix("--proof-output=")
		if arg.begins_with("--geometry-output="): geometry_path = arg.trim_prefix("--geometry-output=")
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(fixture_path))
	var original: NativeTrack = TrackCompiler.compile(fixture.document)
	var fast: NativeTrack = VerificationTrack.frozen(original)
	var sim: VehicleSimulation = initial_simulation(original,"compact")
	var accelerated: VehicleSimulation = initial_simulation(fast,"compact")
	var session := TrackSession.new()
	var ranked_session := TrackSession.new()
	ranked_session.driver_feedback = false
	var trace = RaceProof.new()
	session._configure(original)
	trace.capture(sim.state,session,true)
	var frame := DriveFrame.new()
	fast.begin_creator_queries()
	for values: Array in fixture.replay.frames:
		frame.steer = int(values[0]); frame.throttle = int(values[1]); frame.brake = int(values[2])
		frame.handbrake = int(values[3]) if values.size() >= 4 else 0
		var previous: Vector2 = sim.state.position
		var layer: int = int(sim.state.track_elevated)
		sim.step(frame,original)
		accelerated.step(frame,fast)
		expect(RewindHistory.properties(sim.state) == RewindHistory.properties(accelerated.state),"Immutable query acceleration changed canonical state at %d" % sim.state.tick)
		session.advance(original,previous,sim.state.position,sim.state.route_index,sim.state.track_elevated,layer)
		ranked_session.advance(fast,previous,accelerated.state.position,accelerated.state.route_index,accelerated.state.track_elevated,layer)
		expect(session.next_checkpoint == ranked_session.next_checkpoint and session.finish_armed == ranked_session.finish_armed and session.finished == ranked_session.finished and session.lap_times == ranked_session.lap_times,"Ranked gate and finish state differs at tick %d" % sim.state.tick)
		trace.capture(sim.state,session)
	fast.end_creator_queries()
	expect(fast._creator_query().scope_depth == 0,"Completed replay releases its query scope")
	var proof: Dictionary = trace.recording(session)
	expect(not proof.is_empty(),"Five-lap fixture must produce sparse evidence")
	var initial: VehicleSimulation = initial_simulation(fast,"compact")
	var descriptor: Dictionary = race_geometry(fast,fixture.document,manifest())
	if not geometry_path.is_empty():
		var file := FileAccess.open(geometry_path,FileAccess.WRITE)
		file.store_string(JSON.stringify({"geometry":descriptor,"width":original.grid_width,"height":original.grid_height,"cx":original.half_extent.x,"cy":original.half_extent.y,"cell_size":original.cell_size,"cells":Array(original.cells)}))
		file.close()
	expect(descriptor.gates.size() == session.checkpoint_count()+1,"Static geometry includes every gate and the finish")
	expect(descriptor.start == [initial.state.position.x,initial.state.position.y,int(initial.state.track_elevated)],"Static standing start matches the actual game start")
	# Tile boundaries, exterior cells, wet shores, variable radii and both layers.
	original.cells[10*original.grid_width+10] = 3
	original.cells[11*original.grid_width+11] = 6
	original.cells[15*original.grid_width+15] = 4
	original.deck_cells[16*original.grid_width+16] = 4
	fast = VerificationTrack.frozen(original)
	for y: int in range(-1,24):
		for x: int in range(-1,24):
			var point := Vector2((x+0.51)*original.cell_size-original.half_extent.x,original.half_extent.y-(y+0.49)*original.cell_size)
			expect(original.water_depth(point) == fast.water_depth(point),"Dry/wet shoreline acceleration must remain exact")
			for radius: float in [0.1,0.88,2.5]:
				for elevated: bool in [false,true]:
					expect(original._contact(point,radius,elevated) == fast._contact(point,radius,elevated),"Collision occupancy shortcut must remain exact")
	for hint: int in range(original.route.size()):
		expect(original.nearest_route(original.route[hint],hint) == fast.nearest_route(original.route[hint],hint),"Route tie order must remain exact")
	# A fast or reversed sweep can cross a kerb with both endpoints on clear road.
	original.kerbs._add(Vector2.ZERO,Vector2(1,0),Vector2(0,1),0.1,0.1,0.1,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO)
	var with_kerb: NativeTrack = VerificationTrack.frozen(original)
	var config: HandlingConfig = VehicleCatalog.config("compact")
	expect(with_kerb.may_cross_kerb(Vector2(30,0),Vector2(-30,0),config),"Retain samples between different buckets")
	expect(with_kerb.may_cross_kerb(Vector2(0.5,0.5),Vector2(0.6,0.6),config),"Retain samples inside the wheel envelope")
	expect(not with_kerb.may_cross_kerb(Vector2(400,400),Vector2(401,401),config),"Skip samples in one clear bucket")
	check_frozen_hazards(original)
	if not proof_path.is_empty():
		var file := FileAccess.open(proof_path,FileAccess.WRITE)
		file.store_string(JSON.stringify(proof)); file.close()
	print("LIGHTWEIGHT_VERIFIER: %d checks, %d failures" % [checks,failures])
	quit(0 if failures == 0 else 1)

func check_frozen_hazards(original: NativeTrack) -> void:
	var ramp: Dictionary = {"kind":"jump","position":[8.0,8.0],"rotation":35.0,"scale":1.5}
	original.hazard_objects.assign([
		{"kind":"oil","position":[8.0,8.0],"rotation":45.0},
		{"kind":"puddle","position":[8.0,8.0],"rotation":10.0},ramp])
	var track: NativeTrack = VerificationTrack.frozen(original)
	track.begin_creator_queries()
	for point: Vector2 in [Vector2(8,8),Vector2(8.1,7.9),Vector2(70,70)]:
		var state := VehicleState.new()
		state.position = point
		state.velocity = Vector2(12,0)
		var base: Vector2 = original._native_surface_factors(state)
		var effects: Vector2 = TrackHazards.factors(state,original.hazard_objects)
		expect(track.surface_factors(state) == Vector2(base.x*effects.x,base.y+effects.y),"Frozen track matches full fluid scan")
	var direction: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(35.0))
	var lip: Vector2 = Vector2(8,8) + direction * CreatorObjects.size_of(ramp).x * 0.5
	var actual := VehicleState.new()
	var expected := VehicleState.new()
	for state: VehicleState in [actual,expected]:
		state.position = lip+direction*3.0
		state.velocity = direction*15.0
	track.launch_jump(actual,lip-direction*3.0)
	TrackHazards.launch(expected,lip-direction*3.0,original.hazard_objects)
	expect(actual.jump_height > 0 and actual.snapshot() == expected.snapshot(),"Swept rotated ramp matches full scan")
	track.end_creator_queries()
