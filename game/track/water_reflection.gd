extends RefCounted
## One static scenery capture for water. Only the terrain sheet and puddle
## films receive it. Moving vehicles and effects are outside the capture mask.
const RECEIVER := 1 << 17
const SCENERY := 1 << 18

static func install(ground: Node3D, track: NativeTrack) -> void:
	var sought := 3 if track.cells.has(3) else 6
	var slot := track.cells.find(sought,track.cells.size() >> 1)
	if slot < 0: slot = track.cells.find(sought)
	if slot < 0: return
	for node in ground.find_children("*","GeometryInstance3D",true,false):
		var mesh := node as GeometryInstance3D
		if mesh.layers != 0 and not (mesh.layers & RECEIVER): mesh.layers |= SCENERY
	var probe := ReflectionProbe.new()
	probe.name = "WaterReflection"
	probe.cull_mask = SCENERY
	probe.reflection_mask = RECEIVER
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	probe.box_projection = true
	var extent := track.half_extent
	var column := slot % track.grid_width
	@warning_ignore("integer_division")
	var row := slot / track.grid_width
	probe.size = Vector3(extent.x*2.0+8.0,36.0,extent.y*2.0+8.0)
	probe.origin_offset = Vector3((column+0.5)*track.cell_size-extent.x,1.0,(row+0.5)*track.cell_size-extent.y)
	probe.max_distance = maxf(60.0,extent.length()*2.0)
	ground.add_child(probe)
