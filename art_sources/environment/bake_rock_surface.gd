extends SceneTree
## Reproduce the earlier procedural texture for historical comparisons.
## The installed stone shader uses the channels from pack_outcrop_texture.py.
func _initialize() -> void:
	var broad := noise(31,3.6)
	var grains := noise(821,86.0)
	var fault := noise(76,6.4)
	var weather := noise(107,16.0)
	var texture := Image.create_empty(512,512,false,Image.FORMAT_RGB8)
	for y: int in range(512):
		for x: int in range(512):
			# Opposite edges sample the same torus, including the warp.
			var u: float = TAU*x/512
			var v: float = TAU*y/512
			var p := Vector3((1.6+0.52*cos(v))*cos(u),(1.6+0.52*cos(v))*sin(u),0.52*sin(v))
			var mass: float = broad.get_noise_3dv(p)
			var rough: float = grains.get_noise_3dv(p)
			var grain: float = weather.get_noise_3dv(p)
			var line: float = absf(fault.get_noise_3dv(p*Vector3(0.63,1.18,1.4)+Vector3.UP*mass*0.12))
			var vein: float = (1.0-smoothstep(0.012,0.063,line))*smoothstep(-0.12,0.42,mass+grain*0.32)
			texture.set_pixel(x,y,Color(clampf(0.5+mass*0.76+grain*0.22,0,1),0.5+rough*0.48,vein))
	quit(texture.save_png("user://legacy-outcrop-minerals.png"))

func noise(seed_value: int, frequency: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.frequency = frequency
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_octaves = 3
	return n
