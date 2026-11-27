extends RefCounted
## Wheels and fitted external details for the reference fastback.
const M = preload("res://vehicle/electric_reference_mesh.gd")
const BODY = preload("res://vehicle/electric_reference_body.gd")
const CABIN = preload("res://vehicle/electric_reference_cabin.gd")
const AXLE := 1.398
const HALF_TRACK := 0.841
const FRONT_HALF_TRACK := 0.791
static var tires: Dictionary = {}
static var brake_track: ShaderMaterial

static func build(car: CarVisual, paint: Material, trim: Material, bright: Material, glass: Material) -> void:
	var graphite := CompactFinish.alloy(Color("525963"))
	graphite.metallic = 0.72
	graphite.roughness = 0.24
	var inner := CompactFinish.alloy(Color("252a2d"))
	inner.roughness = 0.52
	for side: float in [-1.0, 1.0]:
		for axle: float in [-AXLE, AXLE]:
			wheel(car, side, axle, trim, graphite, inner, bright)
		mirror(car, side, paint, trim, glass)
		# Flush pulls sit near the trailing edge of each door, as in the
		# side reference. Negative Z is the front of the car.
		for z: float in [BODY.cabin_z(BODY.WINDOW_B_FOOT) - 0.16, 0.86]:
			handle(car, side, z, paint, trim)

static func wheel(car: CarVisual, side: float, axle: float, rubber: Material, graphite: Material, inner: Material, bright: Material) -> void:
	var pivot := Node3D.new()
	pivot.name = ("Front" if axle < 0 else "Rear") + ("Left" if side < 0 else "Right") + "Wheel"
	pivot.position = Vector3(side * (FRONT_HALF_TRACK if axle < 0 else HALF_TRACK), 0.37, axle)
	car.add_child(pivot)
	CompactDetail.tire(pivot, rubber, car.simple_model)
	# The bead meets the alloy barrel at its real radius.
	var tire := pivot.get_child(0) as MeshInstance3D
	tire.mesh = _bead_seat(tire.mesh)
	var rim_parent: Node3D = car.new_kit_frame("rims",pivot) if car.editable_kits else pivot
	if str(car.customisation.rims)=="stock":
		stock_rim(car,rim_parent,side,graphite,inner,bright)
	else:
		preload("res://vehicle/electric_kits.gd").rim(car,rim_parent,side)
	if axle < 0:
		car.front_wheels.append(pivot)
	car.register_rolling_wheel(pivot, 0.37)
	# Brake assembly follows steering but stays stationary while the wheel spins.
	var fixed := Node3D.new()
	fixed.name = "BrakeAssembly"
	pivot.add_child(fixed)
	var rotor: Node3D = car.rolling_wheels.back()
	var brake_hat := VisualGeometry.cylinder(rotor, 0.119, 0.010, Vector3(side * 0.087, 0, 0), inner, true)
	brake_hat.name = "VoltBrakeBell"
	brake_hat.rotation.z = PI * 0.5
	if brake_track == null:
		brake_track = ShaderMaterial.new()
		brake_track.shader = preload("res://vehicle/electric_brake_track.gdshader")
	M.patch(rotor, "VoltBrakeTrack" + str(side), 40, 1, func(u: float, v: float) -> Vector3:
		return _radial(side, 0.09, lerpf(0.115, 0.232, v), TAU * u), brake_track, Vector3(side, 0, 0))
	var caliper := CompactFinish.alloy(Color("b68c54"))
	caliper.metallic = 0.48
	caliper.roughness = 0.36
	# Taper the ends of the casting around the swept brake track.
	M.patch(fixed, "RefCaliperGT" + str(side), 7, 6, func(u: float, v: float) -> Vector3:
		var angle := PI + lerpf(-0.50, 0.58, u)
		var end_scale := minf(1.0, 2.2 * sin(PI * u))
		var section := TAU * v
		var radius := 0.214 + 0.039 * cos(section) * end_scale
		var depth := 0.109 + 0.032 * sin(section) * end_scale
		return _radial(side, depth, radius, angle), caliper, Vector3(side, 0, 0), false, Callable(),
		func(u: float, v: float) -> Vector3:
			var angle := PI + lerpf(-0.50, 0.58, u)
			return _radial(side, sin(TAU * v), cos(TAU * v), angle).normalized())
	if car.simple_model:
		for mesh: MeshInstance3D in fixed.find_children("*", "MeshInstance3D", true, false):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func _bead_seat(source: ArrayMesh) -> ArrayMesh:
	if tires.has(source):
		return tires[source]
	var arrays := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i: int in range(vertices.size()):
		var p := vertices[i]
		var radial := Vector2(p.y, p.z)
		if radial.length() < 0.25:
			radial = radial.normalized() * 0.297
			vertices[i] = Vector3(p.x, radial.x, radial.y)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	tires[source] = mesh
	return mesh

static func _radial(side: float, depth: float, radius: float, angle: float) -> Vector3:
	return Vector3(side * depth, radius * sin(angle), radius * cos(angle))

static func _blade(side: float, across: float, t: float) -> Vector3:
	# The hub is dished. The leading flange twists outwards as the blade
	# broadens and merges nearly tangentially into the outer hoop.
	var radius := lerpf(0.046, 0.305, t)
	var sweep := 0.15 * sin(PI * t) - 0.65 * t * t
	var width := lerpf(0.25, 0.148, t) - 0.026 * sin(t * PI)
	var depth := lerpf(0.157, 0.150, t)
	depth += (0.016 * sin(across * PI) + 0.016 * (1.0 - across)) * sin(PI * t)
	return _radial(side, depth, radius, sweep + (2.0 * across - 1.0) * width)

static func stock_rim(_car: CarVisual, parent: Node3D, side: float, graphite: Material, inner: Material, bright: Material) -> void:
	M.patch(parent, "RefWheelBarrelGT" + str(side), 32, 1, func(u: float, v: float) -> Vector3:
		return _radial(side, lerpf(0.036, 0.151, v), lerpf(0.273, 0.295, v), TAU * u),
		inner, Vector3(side, 0, 0), false, Callable(), func(u: float, _v: float) -> Vector3:
			return _radial(side, 0.19, -1.0, TAU * u).normalized())
	M.patch(parent, "RefWheelRimGT" + str(side), 48, 1, func(u: float, v: float) -> Vector3:
		return _radial(side, lerpf(0.151, 0.146, v), lerpf(0.295, 0.308, v), TAU * u),
		bright, Vector3(side, 0, 0))
	var turned_edge := CompactFinish.alloy(Color("848995"))
	turned_edge.roughness = 0.27
	for spoke: int in range(5):
		var blade := Node3D.new()
		blade.name = "AeroBlade" + str(spoke)
		blade.rotation.x = TAU * spoke / 5.0 + 0.31
		parent.add_child(blade)
		M.patch(blade, "RefBladeFaceGT" + str(side), 3, 5, func(u: float, v: float) -> Vector3:
			return _blade(side, lerpf(0.10, 1.0, u), v), graphite, Vector3(side, 0, 0))
		M.patch(blade, "SportMachinedSpokeGT" + str(side), 1, 5, func(u: float, v: float) -> Vector3:
			var p := _blade(side, 0.10 * u, v)
			p.x -= side * 0.002 * (1.0 - u)
			return p, turned_edge, Vector3(side, 0, 0))
		for edge: float in [0.0, 1.0]:
			# Both returns meet on one rear rib. The triangular section closes the
			# wheel-facing underside all the way from the centre cap to the hoop.
			M.patch(blade, "RefBladeEdgeGT" + str(side) + str(edge), 5, 1, func(t: float, v: float) -> Vector3:
				var rib := _blade(side, 0.5, t)
				rib.x = side * (0.130 + 0.012 * t)
				var face := _blade(side, edge, t)
				if edge == 0.0:
					face.x -= side * 0.002
				return rib.lerp(face, v), inner, Vector3(-side, 0, 0))
	var cap := VisualGeometry.cylinder(parent, 0.057, 0.013, Vector3(side * 0.159, 0, 0), inner, true)
	cap.name = "WheelCentre"
	cap.rotation.z = PI * 0.5
	for bolt: int in range(5):
		var angle := TAU * bolt / 5.0 + 0.18
		var offset := _radial(side, 0.167, 0.041, angle)
		M.patch(parent, "RefLugGT" + str(side) + "_" + str(bolt), 6, 1, func(u: float, v: float) -> Vector3:
			return offset + _radial(side, 0.0, 0.006 * v, TAU * u), graphite, Vector3(side, 0, 0))
	# Engraved lightning flash in the centre cap, viewed from the outside.
	M.patch(parent, "VoltHubFlashUpper" + str(side), 1, 1, func(u: float, v: float) -> Vector3:
		return Vector3(side * 0.167, lerpf(0.021, -0.002, v),
			side * lerpf(-0.010, lerpf(-0.005, 0.011, u), v)), bright, Vector3(side, 0, 0))
	M.patch(parent, "VoltHubFlashLower" + str(side), 1, 1, func(u: float, v: float) -> Vector3:
		return Vector3(side * 0.167, lerpf(-0.002, -0.020, v),
			side * lerpf(lerpf(-0.005, 0.011, u), 0.005, v)), bright, Vector3(side, 0, 0))

static func handle(car: CarVisual, side: float, z: float, _paint: Material, trim: Material) -> void:
	# A small, flush body-colour pull inside a fine perimeter seam.
	M.fitted_line(car.body, "RefHandleOutline" + str(side) + str(z), car.body.find_child("ReferenceSide"+str(side).replace(".","_"),false,false), func(t: float) -> Vector3:
		var angle: float = TAU * t
		var c: float = cos(angle)
		var s: float = sin(angle)
		var zz: float = z + 0.080 * signf(c) * pow(absf(c), 0.35)
		var yy: float = BODY.shoulder(z) - 0.082 + 0.016 * signf(s) * pow(absf(s), 0.35)
		return BODY.side_point(side, zz, yy), 40 if car.simple_model else 96, 0.0022, trim, Vector3(side,0,0), car.simple_model)
	M.fitted_line(car.body, "RefHandlePull" + str(side) + str(z), car.body.find_child("ReferenceSide"+str(side).replace(".","_"),false,false), func(t: float) -> Vector3:
		var zz: float = z + lerpf(-0.045, 0.045, t)
		var yy: float = BODY.shoulder(z) - 0.089 - 0.002 * sin(PI * t)
		return BODY.side_point(side, zz, yy), 12 if car.simple_model else 16, 0.0016, trim, Vector3(side,0,0), car.simple_model)

static func mirror(car: CarVisual, side: float, paint: Material, trim: Material, glass: Material) -> void:
	# A low stalk carries a body-coloured aerodynamic shell with a dark lower rim.
	var root: Vector3 = CABIN.side_point(side, 0.19, 0.16)
	var center: Vector3 = root + Vector3(side * 0.145, 0.040, 0.020)
	M.patch(car.body, "RefMirrorStalk" + str(side), 8, 4, func(u: float, v: float) -> Vector3:
		var p: Vector3 = root.lerp(center + Vector3(0, -0.035, 0), u)
		return p + Vector3(0, 0.018 * sin(PI * v), (v - 0.5) * 0.09), trim, Vector3(side, 1, 0), car.simple_model)
	for top: bool in [true, false]:
		var latitude_start: float = 0.0 if top else 0.5
		var latitude_end: float = 0.5 if top else 1.0
		var sample: Callable = func(u: float, v: float) -> Vector3:
			var a: float = TAU * u
			var b: float = PI * lerpf(latitude_start, latitude_end, v)
			return center + Vector3(side * 0.115 * cos(a) * sin(b), 0.047 * cos(b), 0.102 * sin(a) * sin(b))
		var normal: Callable = func(u: float, v: float) -> Vector3:
			var p: Vector3 = sample.call(u, v) - center
			return Vector3(p.x / (0.115 * 0.115), p.y / (0.047 * 0.047), p.z / (0.102 * 0.102)).normalized()
		M.patch(car.body, "RefMirrorShell" + str(side) + str(top), 40, 12, sample, paint if top else trim, Vector3.UP, car.simple_model, Callable(), normal)
	# Glass occupies the rear-facing end of the housing.
	M.patch(car.body, "RefMirrorGlass" + str(side), 16, 8, func(u: float, v: float) -> Vector3:
		var xx: float = (2.0 * u - 1.0) * 0.082
		var yy: float = (2.0 * v - 1.0) * 0.027 * sqrt(maxf(0.0, 1.0 - pow(xx / 0.085, 2)))
		var zz: float = 0.103 * sqrt(maxf(0.0, 1.0 - pow(xx / 0.115, 2) - pow(yy / 0.047, 2))) + 0.001
		return center + Vector3(side * xx, yy, zz), glass, Vector3.BACK, car.simple_model)
