extends SceneTree

const GAME = preload("res://core/game.tscn")
const Flock = preload("res://track/grass_flock.gd")
const SPEED: float = 22.0

var checks: int = 0
var failures: int = 0
var capture_directory: String = ""


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", message)


func run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-directory="):
			capture_directory = argument.trim_prefix("--capture-directory=")
	var game: Node = GAME.instantiate()
	game.production_mode = true
	game.track_index = 0
	game.hitch_diagnostics_enabled = false
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	await process_frame
	game.paused = false
	game._preparation_backgrounded = false
	var flock: Flock = game.grass_flock
	check(game.preparation_complete and flock != null, "the shipped Grass race installs the effect")
	if flock == null:
		quit(1)
		return
	flock._rng.seed = 9357
	var route: PackedVector2Array = game.native_track.route
	var trees: int = 0
	for bucket: PackedVector3Array in flock._trees.values():
		trees += bucket.size()
	check(trees == game.native_track.metadata.scenery_objects.size(), "shipped tree positions are used")
	check(flock._bodies.instance_count == Flock.MAX_BIRDS and flock._wings.instance_count == Flock.MAX_BIRDS * 2, "fixed draw capacity")
	check_creator_trees(game.bridge_presentation.road_surface)
	if DisplayServer.get_name() != "headless": await check_covered_draw(game, flock)
	for index: int in range(route.size()):
		present_pose(game, route[index], route[(index + 1) % route.size()])
	check(flock._cooldown == 0.0 and flock._bodies.visible_instance_count == 0, "no countdown takeoffs")
	game.countdown_ticks = 0
	game.race_cues.reset()
	flock.reset()
	game.camera.follow(route[0], Vector2.ZERO, 0.0, 0.0, true)
	var takeoffs: int = 0
	var elapsed: float = 0.0
	var previous_takeoff: float = -INF
	var next_allowed: float = 0.0
	var captured_takeoff: int = 0
	for index: int in range(route.size() * 3):
		var at: Vector2 = route[index % route.size()]
		var next: Vector2 = route[(index + 1) % route.size()]
		var previous_cooldown: float = flock._cooldown
		elapsed += present_pose(game, at, next)
		if flock._cooldown > previous_cooldown:
			takeoffs += 1
			check(elapsed >= next_allowed and elapsed >= previous_takeoff + Flock.MIN_COOLDOWN, "takeoffs respect the shared cooldown")
			check(flock._cooldown >= Flock.MIN_COOLDOWN and flock._cooldown <= Flock.MAX_COOLDOWN, "new cooldown is between five and ten seconds")
			check(flock._flock.size() >= 3 and flock._flock.size() <= Flock.MAX_BIRDS, "a takeoff launches a small flock")
			check(flock._bodies.visible_instance_count == 1, "the first bird leads a staggered takeoff")
			previous_takeoff = elapsed
			next_allowed = elapsed + flock._cooldown
		if flock._flight_age >= 0.48 and flock._flight_age < 0.65 and takeoffs > captured_takeoff:
			captured_takeoff = takeoffs
			check(flock._bodies.visible_instance_count == flock._flock.size(), "each bird is airborne after the stagger")
			check(flock._wings.visible_instance_count == flock._bodies.visible_instance_count * 2, "each visible bird has two wings")
			var held_cooldown: float = flock._cooldown
			var held_age: float = flock._flight_age
			flock.present(0.5, at, game.camera, true, true)
			check(flock._cooldown == held_cooldown and flock._flight_age == held_age, "pause freezes both cooldown and flight")
			# The headless renderer does not return stored MultiMesh transforms.
			if DisplayServer.get_name() != "headless":
				var visible_birds: int = 0
				for bird_index: int in range(flock._flock.size()):
					var bird: Flock.BirdFlight = flock._flock[bird_index]
					var pose: Transform3D = flock._bodies.get_instance_transform(bird_index)
					check(pose.origin.y > bird.origin.y and pose.origin.distance_to(bird.origin) > 0.7, "each bird climbs and flies away")
					if game.camera.is_position_in_frustum(pose.origin): visible_birds += 1
				check(visible_birds > 0, "the flock can be seen from the normal follow camera")
				if not capture_directory.is_empty():
					await RenderingServer.frame_post_draw
					var capture_path: String = capture_directory.path_join("flock-%02d.png" % takeoffs)
					check(root.get_texture().get_image().save_png(capture_path) == OK, "saved a race screenshot")
	check(takeoffs >= 3, "normal Ellipse racing reliably comes within range of trees")
	check(captured_takeoff == takeoffs, "every flock visibly animates during the route")

	game.restart()
	check(flock._bodies.visible_instance_count == 0 and flock._cooldown == 0.0, "Retry clears the previous departure")
	game.countdown_ticks = 0
	for index: int in range(60):
		flock.present(1.0 / 60.0, route[50], game.camera, false, true)
	check(flock._cooldown == 0.0, "an idle car cannot trigger a takeoff")
	game.track_session.finished = true
	for index: int in range(route.size()):
		present_pose(game, route[index], route[(index + 1) % route.size()])
	check(flock._cooldown == 0.0, "no new takeoffs after the race is finished")
	var flock_ref: WeakRef = weakref(flock)
	await game.cycle_track()
	await process_frame
	check(game.grass_flock == null and flock_ref.get_ref() == null, "cycling to Storm releases the Grass effect")
	game.queue_free()
	await process_frame
	print("GRASS_FLOCK: %d checks, %d failures, %d Ellipse departures" % [checks, failures, takeoffs])
	quit(1 if failures else 0)


func check_creator_trees(ground: RefCounted) -> void:
	var track := NativeTrack.new()
	track.metadata = {"creator_document": {"objects": [
		{"kind": "tree", "position": [-17.0, 36.0], "scale": 1.5},
		{"kind": "boulder", "position": [10.0, -5.0]},
	]}}
	var flock := Flock.new()
	root.add_child(flock)
	flock.configure(track, ground)
	var point := Vector2(-17.0, 36.0)
	var bucket: PackedVector3Array = flock._trees[Flock._cell(point)]
	check(flock._trees.size() == 1 and bucket.size() == 1, "creator trees are eligible and other objects are excluded")
	var origin: Vector3 = bucket[0]
	check(Vector2(origin.x, -origin.z) == point and origin.y > ground.ground(point) + 4.0, "takeoff starts in the scaled tree crown")
	flock.free()


func check_covered_draw(game: Node, flock: Flock) -> void:
	var effects = preload("res://race/wheel_effect_preparation.gd")
	var packet: Dictionary = effects.begin(game.get_node("World"), null, game.camera)
	var warmed: int = 0
	for proxy: Node in packet.nodes:
		if proxy is MultiMeshInstance3D and proxy.multimesh.mesh in [flock._bodies.mesh, flock._wings.mesh]:
			warmed += 1
	check(warmed == 2, "the existing covered draw prepares both bird meshes")
	await RenderingServer.frame_post_draw
	effects.end(packet)
	check(flock._bodies.visible_instance_count == 0 and flock._wings.visible_instance_count == 0, "warmup leaves the live flock hidden")


func present_pose(game: Node, point: Vector2, next: Vector2) -> float:
	var travel: Vector2 = next - point
	var heading: float = atan2(travel.x, travel.y)
	game.previous_position = point
	game.previous_heading = heading
	game.sim.state.position = point
	game.sim.state.heading = heading
	game.sim.state.velocity = travel.normalized() * SPEED
	var delta: float = travel.length() / SPEED
	if game.countdown_ticks == 0 and not game.track_session.finished:
		game.sim.state.tick += roundi(delta * 120.0)
		game.track_session.elapsed_ticks = game.sim.state.tick
	game._present_frame(delta)
	return delta
