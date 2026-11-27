extends RefCounted
## Opaque folded blades and layered deciduous sprays for the track camera.
const BARK := Color("66503d")
const GOLDEN_ANGLE: float = 2.399963

static func leaf(tool: SurfaceTool, base: Vector3, tip: Vector3, width: float, color: Color) -> void:
	var axis: Vector3 = tip-base
	var side: Vector3 = axis.cross(Vector3.UP).normalized()*width
	var shoulder: Vector3 = base+axis*0.32
	var mid: Vector3 = base+axis*0.54+Vector3.UP*width*0.55
	var taper: Vector3 = base+axis*0.77
	for sign_value: float in [-1.0,1.0]:
		var lo: Vector3 = shoulder+side*sign_value*0.81
		var hi: Vector3 = taper+side*sign_value*0.62
		var tint: Color = color if sign_value < 0 else color.lightened(0.04)
		PropGeometry.face(tool,[base,lo,mid],tint.darkened(0.10),Vector3.UP)
		PropGeometry.face(tool,[lo,hi,mid],tint,Vector3.UP)
		PropGeometry.face(tool,[hi,tip,mid],tint.lightened(0.035),Vector3.UP)

static func broadleaf(tool: SurfaceTool, color: Color) -> void:
	var fork := Vector3(-0.09,1.02,0.04)
	var leader := Vector3(0.20,2.45,0.05)
	PropGeometry.tube(tool,Vector3.ZERO,fork,0.22,0.13,BARK,8)
	PropGeometry.tube(tool,fork,leader,0.14,0.042,BARK.lightened(0.07),7)
	for i: int in range(5):
		var radial := Vector3(cos(i*GOLDEN_ANGLE),0,sin(i*GOLDEN_ANGLE))
		PropGeometry.tube(tool,radial*0.38+Vector3.UP*0.03,fork*0.52,0.032,0.084,BARK,5)
	# Lower limbs spread wide, then the crown narrows to an offset leader.
	for i: int in range(12):
		var t: float = float(i)/11
		var angle: float = i*GOLDEN_ANGLE
		var radial := Vector3(cos(angle),0,sin(angle))
		var tangent := Vector3(-radial.z,0,radial.x)
		var origin: Vector3 = fork.lerp(leader,t*0.92)
		var reach: float = lerpf(1.25,0.46,t)
		var elbow: Vector3 = origin+radial*reach*0.55+Vector3.UP*(0.24+0.1*sin(i))
		var end: Vector3 = origin+radial*reach+Vector3.UP*(0.72+t*0.25)
		PropGeometry.tube(tool,origin,elbow,0.095-t*0.045,0.05,BARK,6)
		PropGeometry.tube(tool,elbow,end,0.053,0.022,BARK.lightened(0.07),5)
		for arm: int in range(3):
			var spread: float = (arm-1)*0.40
			var spray: Vector3 = end+tangent*spread+radial*(0.1 if arm == 1 else -0.19)+Vector3.UP*(0.16 if arm == 1 else -0.06)
			PropGeometry.tube(tool,elbow.lerp(end,0.7),spray,0.031,0.01,BARK,4)
			var tint: Color = color.lerp(Color("9cac58"),0.16+0.30*t+0.08*sin(arm*2.3+i))
			_cluster(tool,spray,0.45+0.08*sin(arm+i*2.1),angle+arm*1.7,tint)

static func _cluster(tool: SurfaceTool, p: Vector3, radius: float, phase: float, tint: Color) -> void:
	# Uneven, scalloped fans overlap inside the canopy. Leaves projecting
	# beyond their margins catch light individually against the sky.
	var top: Vector3 = p+Vector3.UP*radius*0.61
	var bottom: Vector3 = p-Vector3.UP*radius*0.22
	var rim := PackedVector3Array()
	for i: int in range(12):
		var a: float = phase+i*TAU/12
		var radial := Vector3(cos(a),0,sin(a))
		var lobe: float = (0.88 if i%2 else 1.02)+0.12*cos(i*2.1+phase)
		rim.append(p+radius*(radial*lobe+Vector3.UP*(0.13*sin(i*2.6+phase))))
	for i: int in range(rim.size()):
		var next: int = (i+1)%rim.size()
		var radial: Vector3 = (rim[i]-p).normalized()
		PropGeometry.face(tool,[top,rim[i],rim[next]],tint.lightened(0.04+0.04*cos(i*2.2)),Vector3.UP)
		PropGeometry.face(tool,[bottom,rim[next],rim[i]],tint.darkened(0.22),Vector3.DOWN)
		if i%2 == 0:
			var base: Vector3 = top.lerp(rim[i],0.61)
			var end: Vector3 = rim[i]+radial*radius*0.25-Vector3.UP*radius*0.12
			leaf(tool,base,end,radius*0.29,tint.lerp(Color("b4bb68"),0.18))

static func shrub(tool: SurfaceTool, color: Color, night: bool = false) -> void:
	for i: int in range(17):
		var a: float = i*GOLDEN_ANGLE
		var radial := Vector3(cos(a),0,sin(a))
		var tangent := Vector3(-radial.z,0,radial.x)
		var stem: Vector3 = radial*0.09
		var reach: float = 0.52+0.22*sin(i*1.78)
		var elbow: Vector3 = stem+radial*reach*0.45+Vector3.UP*(0.29+0.10*cos(i))
		var end: Vector3 = radial*reach+Vector3.UP*(0.64+0.22*sin(i*2.18))
		if night:
			end.y *= 1.25
		else:
			end.y = 0.83-reach*0.57+0.30*cos(i*2.18)
		var bark: Color = Color(BARK,0.0) if night else BARK
		PropGeometry.tube(tool,stem,elbow,0.024,0.016,bark,5)
		PropGeometry.tube(tool,elbow,end,0.018,0.006,bark,4)
		for j: int in range(5):
			var t: float = 0.20+0.18*j
			var start: Vector3 = elbow.lerp(end,t)
			var length: float = (0.24 if night else 0.29)*(1.20-0.35*t)
			var tint: Color = color.lerp(Color("8eaa58"),0.13+0.28*t+0.08*sin(i+j))
			if night: tint = Color(color.lerp(Color("739a7e"),0.22+0.29*t),0.0)
			for side: float in [-1.0,1.0]:
				var tip: Vector3 = start+(radial*0.58+tangent*side*0.79+Vector3.UP*(0.33+0.27*cos(j+i)))*length
				leaf(tool,start,tip,length*(0.24 if night else 0.34),tint)
		if night and i%3 == 0:
			# Small pendent buds give the drifting lights a visible host.
			for j: int in range(3):
				var tip: Vector3 = end+tangent*(j-1)*0.058-Vector3.UP*(0.045+0.016*j)
				PropGeometry.tube(tool,end,tip,0.008,0.007,bark,4)
				PropGeometry.tube(tool,tip,tip-Vector3.UP*0.061,0.030,0.012,Color(0.84,0.72,0.28,0.0),6)

static func meadow(tool: SurfaceTool, color: Color, flowering: bool) -> void:
	for i: int in range(38):
		var angle: float = i*GOLDEN_ANGLE
		var radial := Vector3(cos(angle),0,sin(angle))
		var spread: float = 0.12+0.12*sin(i*1.79)
		var base: Vector3 = radial*spread
		var height: float = 0.22+0.32*(0.5+0.5*cos(i*2.15))
		var arch: Vector3 = base+radial*0.10+Vector3.UP*height*0.75
		var tip: Vector3 = arch+radial*(0.12+0.08*sin(i))+Vector3.UP*height*0.21
		var side: Vector3 = radial.cross(Vector3.UP)*(0.024+0.009*cos(i))
		var ridge: Vector3 = arch-radial*0.018
		var tint: Color = color.lerp(Color("a3aa59"),0.23+0.28*cos(i)*cos(i))
		PropGeometry.face(tool,[base,arch+side,ridge],tint.darkened(0.07),-radial)
		PropGeometry.face(tool,[base,ridge,arch-side],tint,-radial)
		PropGeometry.face(tool,[arch+side,tip,ridge],tint.lightened(0.06),Vector3.UP)
		PropGeometry.face(tool,[ridge,tip,arch-side],tint,Vector3.UP)
	for i: int in range(7 if flowering else 5):
		var a: float = i*GOLDEN_ANGLE
		var radial := Vector3(cos(a),0,sin(a))
		var foot: Vector3 = radial*(0.08+0.1*sin(i))
		var top: Vector3 = foot+radial*0.12+Vector3.UP*(0.56+0.19*cos(i*2.2))
		PropGeometry.tube(tool,foot,top,0.010,0.006,color.lightened(0.09),4)
		if flowering:
			for h: int in range(3):
				var ray := Vector3(cos(a+h*2.15),0,sin(a+h*2.15))
				var heart: Vector3 = top+ray*0.068+Vector3.UP*(h*0.028)
				PropGeometry.tube(tool,top-Vector3.UP*0.09,heart,0.007,0.004,color,4)
				var ivory: Color = Color("f2deb1") if i%3 else Color("bc9ccb")
				for k: int in range(6):
					var r := Vector3(cos(k*TAU/6+a),0,sin(k*TAU/6+a))
					leaf(tool,heart,heart+r*0.066+Vector3.UP*(0.009+0.013*r.x),0.022,ivory)
				PropGeometry.tube(tool,heart,heart+Vector3.UP*0.016,0.018,0.013,Color("cf902d"),6)
		else:
			for j: int in range(5):
				var seed_base: Vector3 = top-Vector3.UP*(0.12-j*0.025)
				var side: Vector3 = radial.rotated(Vector3.UP,2.4*j)
				leaf(tool,seed_base,seed_base+side*0.034+Vector3.UP*0.073,0.012,Color("a69c65"))
