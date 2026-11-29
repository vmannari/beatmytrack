extends MeshInstance3D
## A short translucent sheet lifts off the waterline. UV.y runs from the
## submerged body edge to the foot of the wave. The shoreline clips each pixel.

const PULSE_NAMES := [&"water_pulse_a",&"water_pulse_b",&"water_pulse_c",&"water_pulse_d"]
static var pulse_owner := 0
var pulse_centres := PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
var pulse_birth := PackedInt32Array([-1000,-1000,-1000,-1000])
var pulse_energy := PackedFloat32Array([0,0,0,0])
var last_hull_flow := Vector4.ZERO
var hull_extent := Vector4.ZERO
var last_hull_tick := -1000
var hull_active := false
var next_pulse := 0
var last_pulse_tick := -1000
var last_pulse_position := Vector2.INF

var source: NativeTrack
var pond_height := 0.0

func configure(track: NativeTrack, half_size: Vector2) -> void:
	clear_water()
	source = track
	hull_extent = Vector4(half_size.y,half_size.x,0,0)
	pond_height = -0.06 if not track.metadata.get("creator_document",{}).get("pieces",[]).is_empty() else 0.0
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SECTORS := 48
	const ROWS := 6
	for i in SECTORS+1:
		var angle := TAU*float(i)/SECTORS
		var radial := Vector2(cos(angle),sin(angle))
		var edge := radial.sign()*Vector2(pow(absf(radial.x),0.58),pow(absf(radial.y),0.58))
		var normal := (edge.sign()*Vector2(pow(absf(edge.x),2.45),pow(absf(edge.y),2.45))/half_size).normalized()
		for j in ROWS:
			var u := float(j)/(ROWS-1)
			var point := edge*half_size+normal*lerpf(-0.06,0.34,u)
			tool.set_uv(Vector2(float(i)/SECTORS,u))
			tool.set_color(Color(0.5+0.5*normal.x,0.5+0.5*normal.y,0,1))
			tool.set_normal(Vector3.UP)
			tool.add_vertex(Vector3(point.x,0.0,point.y))
			if i == 0 or j == 0: continue
			var k := i*ROWS+j
			for index in [k-ROWS-1,k-ROWS,k,k-ROWS-1,k,k-1]: tool.add_index(index)
	mesh = tool.commit()
	custom_aabb = AABB(Vector3(-half_size.x-1,-0.1,-half_size.y-1),Vector3(half_size.x*2+2,1.5,half_size.y*2+2))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = preload("res://vehicle/bow_wave.gdshader")
	material.render_priority = 2
	var wet := PackedByteArray()
	wet.resize(track.cells.size())
	for kind: int in [3,6]:
		var i := track.cells.find(kind)
		while i >= 0:
			wet[i] = 255
			i = track.cells.find(kind,i+1)
	material.set_shader_parameter("wet_mask",ImageTexture.create_from_image(Image.create_from_data(track.grid_width,track.grid_height,false,Image.FORMAT_R8,wet)))
	material.set_shader_parameter("extent",track.half_extent)
	material_override = material
	hide()


func displace(state: VehicleState, forward: Vector2, centre: Vector2, depth: float, height: float) -> void:
	var speed := state.velocity.length()
	var drive := state.velocity/speed
	var pressure := 0.24*smoothstep(0.6,4.0,speed)+0.76*smoothstep(3.5,16.0,speed)
	if pulse_owner != get_instance_id():
		RenderingServer.global_shader_parameter_set("water_car_extent",hull_extent)
	pulse_owner = get_instance_id()
	hull_active = true
	position = Vector3(state.position.x,height,-state.position.y)
	rotation.y = -state.heading
	if not visible: show()
	last_hull_tick = state.tick
	last_hull_flow = Vector4(drive.x,-drive.y,pressure*depth,speed)
	RenderingServer.global_shader_parameter_set("water_car_pose",Vector4(state.position.x,-state.position.y,forward.x,-forward.y))
	RenderingServer.global_shader_parameter_set("water_car_flow",last_hull_flow)
	if state.tick-last_pulse_tick < 28 or centre.distance_squared_to(last_pulse_position) <= 0.49: return
	pulse_centres[next_pulse] = centre
	pulse_birth[next_pulse] = state.tick
	pulse_energy[next_pulse] = depth*lerpf(0.085,0.31,smoothstep(1.0,18.0,speed))
	last_pulse_position = centre
	last_pulse_tick = state.tick
	next_pulse = (next_pulse+1)%4


func age_pulses(tick: int) -> void:
	if pulse_owner != get_instance_id() or tick%3 != 0: return
	if not hull_active and last_hull_flow.z > 0:
		var age := float(tick-last_hull_tick)/VehicleSimulation.TICK_RATE
		var released := last_hull_flow
		released.z *= 1.0-smoothstep(0.0,0.48,age)
		RenderingServer.global_shader_parameter_set("water_car_flow",released)
		if released.z == 0.0:
			last_hull_flow = Vector4.ZERO
			hide()
	for i in 4:
		if pulse_energy[i] == 0.0: continue
		var age := float(tick-pulse_birth[i])/VehicleSimulation.TICK_RATE
		if age < 0.0 or age >= 1.05:
			pulse_energy[i] = 0.0
		var p := pulse_centres[i]
		RenderingServer.global_shader_parameter_set(PULSE_NAMES[i],Vector4(p.x,p.y,age,pulse_energy[i]))
	if not hull_active and last_hull_flow.z == 0.0 and pulse_energy.count(0.0) == 4: pulse_owner = 0


func _exit_tree() -> void:
	clear_water()


func clear_water() -> void:
	hide()
	hull_active = false
	last_hull_flow = Vector4.ZERO
	if pulse_owner == get_instance_id():
		RenderingServer.global_shader_parameter_set("water_car_flow",Vector4.ZERO)
		for param in PULSE_NAMES: RenderingServer.global_shader_parameter_set(param,Vector4.ZERO)
		pulse_owner = 0
	pulse_energy.fill(0.0)
	last_pulse_tick = -1000
	last_pulse_position = Vector2.INF


func release_water() -> void:
	hull_active = false
	last_pulse_position = Vector2.INF
