extends Node3D
## Race presentation only. Tree positions come from the same data as scenery.

const TRIGGER_RADIUS: float = 22.0
const MIN_SPEED: float = 2.5
const CELL_SIZE: float = 16.0
const MAX_TRAVEL: float = 24.0
const MIN_COOLDOWN: float = 5.0
const MAX_COOLDOWN: float = 10.0
const MAX_BIRDS: int = 5
const FLIGHT_DURATION: float = 3.8

class BirdFlight:
	var origin: Vector3
	var direction: Vector3
	var delay: float
	var speed: float
	var turn: float
	var size: float
	var flap_rate: float

var _trees: Dictionary[Vector2i, PackedVector3Array] = {}
var _rng := RandomNumberGenerator.new()
var _bodies: MultiMesh
var _wings: MultiMesh
var _flock: Array[BirdFlight] = []
var _previous_point: Vector2 = Vector2.INF
var _cooldown: float = 0.0
var _flight_age: float = 0.0


func configure(track: NativeTrack, ground: RefCounted) -> void:
	var document: Dictionary = track.metadata.get("creator_document", {})
	for object: Dictionary in document.get("objects", []) + track.metadata.get("scenery_objects", []):
		if object.kind != "tree": continue
		var point := Vector2(float(object.position[0]), float(object.position[1]))
		var origin: Vector3 = VisualGeometry.world(point)
		# Launch among the upper branches, scaled with the placed tree.
		origin.y = ground.ground(point) + 2.7 * float(object.get("scale", 1.0))
		var cell: Vector2i = _cell(point)
		var bucket: PackedVector3Array = _trees.get(cell, PackedVector3Array())
		bucket.append(origin)
		_trees[cell] = bucket
	if _trees.is_empty(): return
	_rng.randomize()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bodies = _batch("GrassBirdBodies", _body_mesh(), material, MAX_BIRDS)
	_wings = _batch("GrassBirdWings", _wing_mesh(), material, MAX_BIRDS * 2)


func reset() -> void:
	_previous_point = Vector2.INF
	_cooldown = 0.0
	_flight_age = 0.0
	_flock.clear()
	if _bodies != null:
		_bodies.visible_instance_count = 0
		_wings.visible_instance_count = 0


func present(delta: float, point: Vector2, camera: Camera3D, paused: bool, can_startle: bool) -> void:
	if _trees.is_empty(): return
	var from: Vector2 = _previous_point
	_previous_point = point if can_startle and not paused else Vector2.INF
	if paused or delta <= 0.0: return
	_cooldown = maxf(0.0, _cooldown - delta)
	if not _flock.is_empty():
		_flight_age += delta
		_draw_flock()
	if not can_startle or _cooldown > 0.0 or not from.is_finite(): return
	var travel: Vector2 = point - from
	var distance_squared: float = travel.length_squared()
	if distance_squared < (MIN_SPEED * delta) ** 2 or distance_squared > MAX_TRAVEL * MAX_TRAVEL: return
	var tree: Vector3 = _nearby_tree(from, point, travel, distance_squared, camera)
	if not tree.is_finite(): return
	var tree_point := Vector2(tree.x, -tree.z)
	var away: Vector2 = tree_point - Geometry2D.get_closest_point_to_segment(tree_point, from, point)
	if away.length_squared() < 0.01: away = travel.orthogonal()
	var direction: Vector2 = (away.normalized() + 0.45 * travel.normalized()).normalized()
	_take_off(tree, VisualGeometry.world(direction))


func _nearby_tree(from: Vector2, point: Vector2, travel: Vector2, travel_squared: float, camera: Camera3D) -> Vector3:
	var margin := Vector2.ONE * TRIGGER_RADIUS
	var low: Vector2i = _cell(from.min(point) - margin)
	var high: Vector2i = _cell(from.max(point) + margin)
	var best_distance: float = TRIGGER_RADIUS * TRIGGER_RADIUS
	var nearest: Vector3 = Vector3.INF
	var view: Rect2 = camera.get_viewport().get_visible_rect()
	view = view.grow(-view.size.y * 0.04)
	for x: int in range(low.x, high.x + 1):
		for y: int in range(low.y, high.y + 1):
			var cell := Vector2i(x, y)
			if not _trees.has(cell): continue
			for origin: Vector3 in _trees[cell]:
				var offset := Vector2(origin.x, -origin.z) - from
				var along: float = offset.dot(travel)
				# A tree behind the car cannot trigger once the cooldown expires.
				if along <= 0.0: continue
				var distance: float = (offset - travel * minf(along / travel_squared, 1.0)).length_squared()
				if distance < best_distance and camera.is_position_in_frustum(origin) and view.has_point(camera.unproject_position(origin)):
					best_distance = distance
					nearest = origin
	return nearest


func _take_off(tree: Vector3, away: Vector3) -> void:
	_cooldown = _rng.randf_range(MIN_COOLDOWN, MAX_COOLDOWN)
	_flight_age = 0.0
	for index: int in range(_rng.randi_range(3, MAX_BIRDS)):
		var bird := BirdFlight.new()
		bird.direction = away.rotated(Vector3.UP, _rng.randf_range(-0.78, 0.78))
		bird.origin = tree + bird.direction * _rng.randf_range(0.1, 0.42) + Vector3.UP * _rng.randf_range(-0.18, 0.35)
		bird.delay = index * _rng.randf_range(0.065, 0.09)
		bird.speed = _rng.randf_range(7.2, 10.5)
		bird.turn = _rng.randf_range(-0.43, 0.43)
		bird.size = _rng.randf_range(0.83, 1.12)
		bird.flap_rate = _rng.randf_range(4.4, 5.6)
		_flock.append(bird)
	_draw_flock()


func _draw_flock() -> void:
	var count: int = 0
	for bird: BirdFlight in _flock:
		var age: float = _flight_age - bird.delay
		if age < 0.0 or age >= FLIGHT_DURATION: continue
		var side: Vector3 = bird.direction.cross(Vector3.UP)
		var burst: float = 1.0 - exp(-4.0 * age)
		var rise: float = 2.1 * burst + 0.82 * age
		var at: Vector3 = bird.origin + bird.direction * (bird.speed * (age - 0.2 * burst))
		at += side * (bird.turn * age * age) + Vector3.UP * rise
		var heading: Vector3 = bird.direction + side * (2.0 * bird.turn * age / bird.speed)
		var pitch: float = lerpf(0.40, 0.08, burst)
		var bank := Basis(Vector3.FORWARD, -bird.turn * 0.42)
		var size: float = bird.size * (1.0 - 0.98 * smoothstep(FLIGHT_DURATION - 0.6, FLIGHT_DURATION, age))
		var basis: Basis = (Basis.looking_at(heading) * bank * Basis(Vector3.RIGHT, pitch)).scaled(Vector3.ONE * size)
		var pose := Transform3D(basis, at)
		_bodies.set_instance_transform(count, pose)
		var flap: float = sin(TAU * bird.flap_rate * age + bird.delay * 11.0) * lerpf(0.95, 0.65, burst)
		_wings.set_instance_transform(count * 2, pose * Transform3D(Basis(Vector3.BACK, flap), Vector3(0.082, 0.01, -0.02)))
		var mirrored: Basis = Basis(Vector3.BACK, -flap).scaled_local(Vector3(-1.0, 1.0, 1.0))
		_wings.set_instance_transform(count * 2 + 1, pose * Transform3D(mirrored, Vector3(-0.082, 0.01, -0.02)))
		count += 1
	_bodies.visible_instance_count = count
	_wings.visible_instance_count = count * 2
	if count == 0: _flock.clear()


func _batch(batch_name: String, mesh: Mesh, material: Material, capacity: int) -> MultiMesh:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = mesh
	instances.instance_count = capacity
	instances.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.name = batch_name
	node.multimesh = instances
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return instances


static func _cell(point: Vector2) -> Vector2i:
	return Vector2i((point / CELL_SIZE).floor())


static func _body_mesh() -> ArrayMesh:
	var tool: SurfaceTool = PropGeometry.model(-1.0)
	PropGeometry.tube(tool, Vector3(0.0, -0.02, 0.19), Vector3(0.0, 0.0, -0.14), 0.043, 0.105, Color("393940"), 7)
	PropGeometry.tube(tool, Vector3(0.0, 0.016, -0.085), Vector3(0.0, 0.047, -0.25), 0.091, 0.054, Color("282c31"), 7)
	PropGeometry.tube(tool, Vector3(0.0, 0.034, -0.242), Vector3(0.0, 0.024, -0.318), 0.029, 0.003, Color("ae8653"), 4)
	PropGeometry.face(tool, [Vector3(0.0, -0.018, 0.116), Vector3(-0.086, -0.012, 0.354), Vector3(0.0, -0.017, 0.316), Vector3(0.086, -0.012, 0.354)], Color("30343b"))
	return PropGeometry.finish(tool)


static func _wing_mesh() -> ArrayMesh:
	var tool: SurfaceTool = PropGeometry.model(-1.0)
	var front := Vector3(0.0, 0.0, -0.105)
	var shoulder := Vector3(0.19, 0.026, -0.135)
	var wrist := Vector3(0.31, 0.004, -0.076)
	var elbow := Vector3(0.24, -0.018, 0.12)
	var rear := Vector3(0.0, -0.013, 0.145)
	PropGeometry.face(tool, [front, shoulder, wrist, elbow, rear], Color("52545a"), Vector3.UP)
	PropGeometry.face(tool, [wrist, Vector3(0.465, -0.036, -0.017), Vector3(0.445, -0.042, 0.057), elbow], Color("373b43"), Vector3.UP)
	PropGeometry.face(tool, [elbow, Vector3(0.445, -0.042, 0.057), Vector3(0.388, -0.044, 0.105), Vector3(0.402, -0.043, 0.112), Vector3(0.326, -0.039, 0.158)], Color("30363f"), Vector3.UP)
	return PropGeometry.finish(tool)
