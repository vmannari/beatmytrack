extends RefCounted
## Cheap, recognizable planning meshes. Coordinates fit a unit box centred at zero.
static func color(kind: String, biome: String, object: Dictionary) -> Color:
	if kind in PropNature.STONES: return TrackTheme.stone(biome)
	if kind == "container": return Color(ContainerPaint.value(object))
	if kind in ["tree","broadleaf","bush","grass_clump","flowers","firefly_bush"]: return TrackTheme.foliage(biome).lightened(0.10)
	return Color("d8e3e7") if biome == "winter" else Color("d28b31") if kind == "cone" else Color("64847c") if kind == "parked_car" else Color("bfc3ad") if kind == "van" else Color("815842") if kind == "car_wreck" else Color("6e807d") if kind in ["barrel","burning_barrel"] else Color("997b56") if kind in ["crate","pallet","hut","shed"] else Color("aaa18c")

static func height(kind: String) -> float:
	match kind:
		"shed": return 3.98
		"hut": return 3.44
		"grandstand": return 3.91
		"hay_bale": return 0.98
		"cliff": return 3.94
		"boulder": return 2.08
		"rock": return 0.72
		"slate": return 0.88
		"pebbles": return 0.12
		"log": return 0.81
	return 5.0 if kind == "tree" else 4.0 if kind == "broadleaf" else 2.6 if kind == "container" else 2.12 if kind == "van" else 1.55 if kind == "parked_car" else 1.15 if kind == "car_wreck" else 0.85 if kind == "cone" else 0.5 if kind in ["grass_clump","flowers","pallet"] else 1.2

static func mesh(kind: String, tint: Color) -> ArrayMesh:
	var tool: SurfaceTool = PropGeometry.model()
	var dark: Color = tint.darkened(0.48)
	if kind in ["parked_car","van","car_wreck"]:
		PropGeometry.box(tool,Vector3(0,-0.13,0),Vector3(0.98,0.38,0.9),tint,0.07)
		var cabin: Vector3 = Vector3(0,0.18,0) if kind != "car_wreck" else Vector3(-0.12,0.06,0.05)
		var size := Vector3(0.54,0.52,0.77) if kind != "van" else Vector3(0.81,0.65,0.79)
		PropGeometry.box(tool,cabin,size,tint.lightened(0.12),0.05)
		for side: float in [-1.0,1.0]:
			PropGeometry.box(tool,cabin+Vector3(0,0.03,side*0.394),Vector3(size.x*0.65,size.y*0.45,0.018),Color("294854"),0)
			for x: float in [-0.31,0.31]:
				if kind == "car_wreck" and x > 0 and side > 0: continue
				PropGeometry.tube(tool,Vector3(x,-0.28,side*0.41),Vector3(x,-0.28,side*0.49),0.11,0.11,Color("2b3333"),10)
		PropGeometry.box(tool,Vector3(0.497,-0.10,0),Vector3(0.015,0.08,0.56),Color("d5d2ad"),0)
		if kind == "car_wreck": PropGeometry.box(tool,Vector3(0.30,0.13,-0.08),Vector3(0.34,0.12,0.48),dark,0.02)
	elif kind in ["barrel","burning_barrel","snow_lantern","ice_lantern"]:
		PropGeometry.tube(tool,Vector3(0,-0.48,0),Vector3(0,0.48,0),0.45,0.45,tint,10)
		for y: float in [-0.25,0.25]: PropGeometry.tube(tool,Vector3(0,y-0.025,0),Vector3(0,y+0.025,0),0.47,0.47,tint.lightened(0.22),10)
	elif kind == "cone":
		PropGeometry.box(tool,Vector3(0,-0.45,0),Vector3(0.95,0.10,0.95),Color("39413e"),0.03)
		PropGeometry.tube(tool,Vector3(0,-0.40,0),Vector3(0,0.50,0),0.40,0.06,Color("dc8429"),10)
		PropGeometry.tube(tool,Vector3(0,-0.05,0),Vector3(0,0.13,0),0.27,0.20,Color("eee6ce"),10)
	elif kind == "shed":
		var buildings = preload("res://track/circuit_buildings.gd")
		PropGeometry.box(tool,Vector3(0,-0.15,0),Vector3(0.96,0.70,0.95),Color("adb8ae"),0.015)
		buildings.section(tool,-0.5,0.5,[Vector2(-0.5,0.20),Vector2(0.06,0.20),Vector2(0.06,0.365),Vector2(-0.5,0.26)],Color("526766"))
		buildings.section(tool,-0.5,0.5,[Vector2(0.06,0.20),Vector2(0.5,0.20),Vector2(0.5,0.27),Vector2(0.06,0.5)],Color("576e70"))
		PropGeometry.box(tool,Vector3(0,-0.19,-0.48),Vector3(0.65,0.57,0.022),Color("677e80"),0.01)
	elif kind == "hut":
		PropGeometry.box(tool,Vector3(0,-0.25,0),Vector3(0.90,0.5,0.90),Color("985e41"),0.018)
		PropGeometry.box(tool,Vector3(0,0.12,0),Vector3(0.91,0.26,0.91),Color("3f6167"),0.015)
		preload("res://track/circuit_buildings.gd").section(tool,-0.5,0.5,[Vector2(-0.5,0.25),Vector2(0.5,0.25),Vector2(0.5,0.40),Vector2(-0.5,0.50)],Color("9e4633"))
	elif kind == "grandstand":
		for row: int in range(4):
			PropGeometry.box(tool,Vector3(0,-0.43+row*0.105,-0.37+row*0.24),Vector3(0.98,0.07,0.21),Color("83908b"),0.008)
			for side: float in [-1.0,1.0]:
				PropGeometry.beam(tool,Vector3(0.25*side-0.18,-0.37+row*0.105,-0.34+row*0.24),Vector3(0.25*side+0.18,-0.37+row*0.105,-0.34+row*0.24),0.11,0.08,Color("b9553b"))
		for x: float in [-0.46,0.46]:
			PropGeometry.beam(tool,Vector3(x,-0.50,0.43),Vector3(x,0.46,0.43),0.024,0.024,dark)
		preload("res://track/circuit_buildings.gd").section(tool,-0.49,0.49,[Vector2(-0.16,0.46),Vector2(0.47,0.43),Vector2(0.47,0.46),Vector2(-0.16,0.50)],Color("ddcfae"))
	elif kind == "hay_bale":
		PropGeometry.box(tool,Vector3.ZERO,Vector3(0.98,0.97,0.97),Color("bb9557"),0.13)
		for x: float in [-0.25,0.25]:
			PropGeometry.beam(tool,Vector3(x,0.488,-0.40),Vector3(x,0.488,0.40),0.018,0.012,Color("71674d"))
	elif kind == "tree":
		PropGeometry.tube(tool,Vector3(0,-0.5,0),Vector3(0,0.15,0),0.07,0.05,Color("71644d"),6)
		for tier: int in range(3): PropGeometry.tube(tool,Vector3(0,-0.30+tier*0.22,0),Vector3(0,0.12+tier*0.19,0),0.48-tier*0.09,0.02,tint.lightened(tier*0.035),7)
	elif kind in ["broadleaf","bush","firefly_bush"]:
		var tree: bool = kind == "broadleaf"
		var fork := Vector3(0,-0.16 if tree else -0.47,0)
		PropGeometry.tube(tool,Vector3(0,-0.5,0),fork,0.05,0.03,Color("6e5740"),6)
		for i: int in range(6):
			var angle: float = i*2.4
			var radial := Vector3(cos(angle),0,sin(angle))
			var p: Vector3 = radial*(0.20+0.045*sin(i*1.7))+Vector3.UP*(-0.12+0.06*i)
			if not tree: p.y -= 0.14
			PropGeometry.tube(tool,fork,p,0.025,0.013,Color("6e5740"),4)
			var shade: Color = tint.lerp(Color("a3af66"),0.18+0.045*i)
			PropGeometry.tube(tool,p,p+Vector3.UP*0.14,0.18,0.23,shade,7)
			PropGeometry.tube(tool,p+Vector3.UP*0.14,p+Vector3.UP*0.28,0.23,0.09,shade.lightened(0.06),7)
	elif kind in PropNature.STONES:
		PropNature.OUTCROP.overview(tool,kind,tint)
	elif kind in ["grass_clump","flowers"]:
		for i: int in range(13):
			var radial := Vector3(cos(i*2.4),0,sin(i*2.4))
			var base: Vector3 = radial*0.15-Vector3.UP*0.49
			var tip: Vector3 = base+radial*0.24+Vector3.UP*(0.60+0.30*cos(i))
			PropNature.LEAVES.leaf(tool,base,tip,0.054,tint)
			if kind == "flowers" and i%2 == 0:
				PropGeometry.tube(tool,tip,tip+Vector3.UP*0.06,0.07,0.045,Color("e6cca1"),5)
	elif kind == "log":
		PropGeometry.tube(tool,Vector3(-0.49,0.0,0),Vector3(0.49,-0.07,0),0.44,0.27,Color("b7af95"),9)
		PropGeometry.tube(tool,Vector3(-0.23,0.12,-0.09),Vector3(-0.10,0.49,-0.49),0.095,0.045,Color("a69d83"),7)
	elif kind == "snowman":
		PropGeometry.tube(tool,Vector3(0,-0.5,0),Vector3(0,-0.10,0),0.12,0.08,dark,6)
		PropGeometry.tube(tool,Vector3(0,-0.22,0),Vector3(0,0.16,0),0.48,0.37,tint,7)
		PropGeometry.tube(tool,Vector3(0,0.16,0),Vector3(0,0.46,0),0.37,0.12,tint.lightened(0.12),7)
	else:
		PropGeometry.box(tool,Vector3.ZERO,Vector3(0.97,0.96,0.97),tint,0.035)
		if kind in ["crate","pallet"]:
			for x: float in [-0.35,0.0,0.35]: PropGeometry.box(tool,Vector3(x,0.49,0),Vector3(0.055,0.018,0.94),tint.lightened(0.25),0)
		if kind == "container":
			for x: float in [-0.35,-0.17,0.0,0.17,0.35]: PropGeometry.box(tool,Vector3(x,0.49,0),Vector3(0.035,0.018,0.92),tint.lightened(0.18),0)
	return PropGeometry.finish(tool)
