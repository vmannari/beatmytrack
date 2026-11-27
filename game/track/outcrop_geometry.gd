extends RefCounted
## Shared closed sculpts. Positions and baked exposure are in each prop's local space.
const SCULPTS := preload("res://assets/scenery/outcrops.tres")
const HEIGHTS := {"cliff":3.94,"slate":0.86,"boulder":2.09,"rock":0.73,"pebbles":0.13}

static func build(tool: SurfaceTool, kind: String, biome: String) -> void:
	var model: Array = SCULPTS.get_meta(kind)
	var points: PackedVector3Array = model[0]
	var triangles: PackedInt32Array = model[1]
	var exposure: PackedVector2Array = model[2]
	var winter: bool = biome == "winter"
	var base: Color = Color("6f7c85") if winter else TrackTheme.stone(biome)
	var colors := PackedColorArray()
	colors.resize(points.size())
	for i: int in range(points.size()):
		var p: Vector3 = points[i]
		var up: float = exposure[i].x
		var cavity: float = exposure[i].y
		var height: float = clampf(p.y / HEIGHTS[kind],0.0,1.0)
		var warmth: float = 0.5 + 0.5 * sin(1.9*p.x + 1.3*p.z + 0.65*sin(p.y*2.8-p.z))
		var shade: Color = base.lerp(Color("9b846c"),warmth*0.23).darkened(0.21*cavity + 0.09*(1.0-height))
		shade = shade.lightened(0.045*height)
		if winter:
			var snow: float = smoothstep(0.32,0.81,up+0.055*sin(p.x*3.4+p.z)) * smoothstep(0.0,0.18,height)
			shade = shade.lerp(Color("e1e9ef").darkened(0.10*cavity),snow)
		colors[i] = shade
	tool.set_smooth_group(0)
	for index: int in triangles:
		tool.set_color(colors[index])
		tool.add_vertex(points[index])

static func overview(tool: SurfaceTool, kind: String, tint: Color) -> void:
	var model: Array = SCULPTS.get_meta(kind+"_overview")
	var points: PackedVector3Array = model[0]
	var triangles: PackedInt32Array = model[1]
	for index: int in triangles:
		var p: Vector3 = points[index]
		tool.set_color(tint.darkened(0.13*(0.5-p.y)))
		tool.add_vertex(p)
