class_name PropEquipment
extends RefCounted
## Original track furniture with construction details sized for overhead viewing.
const METAL := Color("7d8988")
const DARK := Color("354442")
const WOOD := Color("8b7453")
const FOAM_CORAL := Color("c65a35")
const FOAM_CORE := Color("e5d7b4")

static func append(tool: SurfaceTool, kit: Node, kind: String, center: Vector3, scale: float, turn: float, length: float, paint: String = "", optimize: bool = true) -> bool:
	if kind not in ["barrier","fence","guardrail","wire_fence","cone","chevron","braking_board","banner","flag","light","gantry","crate","barrel","pallet","container","hay_bale","foam_block"]: return false
	var local: SurfaceTool = PropGeometry.model((0.045 if kind == "barrier" else 0.00001) if optimize else -1.0)
	var span: float = length/scale if length >= 0 else 6.0
	match kind:
		"hay_bale": hay(local,0)
		"barrier": _barrier(local,span)
		"fence", "guardrail", "wire_fence": _fence(local,kind,span,length >= 0)
		"cone":
			PropGeometry.box(local,Vector3(0,0.065,0),Vector3(0.7,0.13,0.7),Color("303a38"),0.055)
			CreatorPropVisual._lathe(local,kit,Vector3.ZERO,1,0,[Vector2(0.29,0.13),Vector2(0.28,0.20),Vector2(0.21,0.40),Vector2(0.18,0.51),Vector2(0.125,0.67),Vector2(0.08,0.80),Vector2(0.06,0.88),Vector2(0.027,0.88),Vector2(0.027,0.83)],
				[Color("ba5628"),Color("d77837"),Color("e4dfc9"),Color("e4dfc9"),Color("d77837"),Color("c5672b"),Color("e8a056"),Color("593d2f")])
			PropGeometry.ring(local,Vector3(0,0.20,0),Vector3.UP,0.282,0.258,0.045,Color("dc8441"))
		"chevron", "braking_board", "banner": _sign(local,kind)
		"flag": _flag(local)
		"light": _light(local)
		"gantry": _gantry(local)
		"crate": _crate(local)
		"foam_block": _foam_block(local)
		"barrel": _barrel(local,kit)
		"pallet": _pallet(local)
		"container": ContainerVisual.append(local,Color(paint if ContainerPaint.valid(paint) else ContainerPaint.DEFAULT))
	PropGeometry.append_transformed(tool,local,center,scale,turn)
	return true

static func _barrier(tool: SurfaceTool, span: float) -> void:
	# Paint runs over the crown and down both faces of the existing concrete section.
	var profile: Array[Vector2] = [Vector2(-0.5,0),Vector2(-0.5,0.17),Vector2(-0.24,0.55),Vector2(-0.2376,0.59),Vector2(-0.22,0.88),Vector2(-0.18,0.93),Vector2(0.18,0.93),Vector2(0.22,0.88),Vector2(0.2376,0.59),Vector2(0.24,0.55),Vector2(0.5,0.17),Vector2(0.5,0)]
	const BANDS: Array[float] = [-0.50,-0.386,-0.254,-0.066,0.066,0.254,0.386,0.50]
	var concrete := Color("b7b5a7")
	var oxide := Color("aa4638")
	for i: int in range(profile.size()):
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[(i+1)%profile.size()]
		var left := Vector3(-span*0.5,a.y,a.x)
		var right := Vector3(span*0.5,a.y,a.x)
		var edge := Vector3(0.0,b.x-a.x,a.y-b.y)
		PropGeometry.face(tool,[left,Vector3(left.x,b.y,b.x),Vector3(left.x,0.47,0.0)],concrete.darkened(0.15),Vector3.LEFT)
		PropGeometry.face(tool,[right,Vector3(right.x,b.y,b.x),Vector3(right.x,0.47,0.0)],concrete.darkened(0.15),Vector3.RIGHT)
		if i < 3 or i > 7:
			var foot: Color = concrete.darkened(0.31 if i in [0,10,11] else 0.14)
			PropGeometry.face(tool,[left,right,Vector3(right.x,b.y,b.x),Vector3(left.x,b.y,b.x)],foot,edge)
			continue
		var shift_a: float = clampf((0.93-a.y)*0.13,0.0,0.045)
		var shift_b: float = clampf((0.93-b.y)*0.13,0.0,0.045)
		for band: int in range(BANDS.size()-1):
			var x0: float = BANDS[band]
			var x1: float = BANDS[band+1]
			var shift_lo: float = 0.0 if band == 0 else 1.0
			var shift_hi: float = 0.0 if band == BANDS.size()-2 else 1.0
			var paint: Color = oxide if band%2 == 1 else concrete
			if i == 5: paint = paint.lightened(0.11)
			PropGeometry.face(tool,[Vector3((x0+shift_a*shift_lo)*span,a.y,a.x),Vector3((x1+shift_a*shift_hi)*span,a.y,a.x),Vector3((x1+shift_b*shift_hi)*span,b.y,b.x),Vector3((x0+shift_b*shift_lo)*span,b.y,b.x)],paint,edge)
	for x: float in [-span*0.22,span*0.22]:
		var half: float = minf(0.07,span*0.035)
		PropGeometry.face(tool,[Vector3(x-half,0.933,-0.038),Vector3(x+half,0.933,-0.038),Vector3(x+half,0.933,0.038),Vector3(x-half,0.933,0.038)],DARK,Vector3.UP)

static func _fence(tool: SurfaceTool, kind: String, span: float, continuous: bool) -> void:
	if kind == "guardrail":
		preload("res://track/guardrail_visual.gd").append(tool,span)
		return
	var count: int = maxi(1,ceili(span/3.0))
	var reach: float = span*0.5 if continuous else span*0.5-0.1
	for i: int in range(count+1):
		var x: float = lerpf(-reach,reach,float(i)/count)
		if kind == "fence":
			PropGeometry.box(tool,Vector3(x,0.62,0),Vector3(0.20,1.24,0.20),WOOD.darkened(0.12),0.028)
			PropGeometry.box(tool,Vector3(x,1.25,0),Vector3(0.24,0.09,0.24),WOOD.lightened(0.12),0.035)
			for h: float in [0.42,1.02]:
				PropGeometry.tube(tool,Vector3(x,h,-0.113),Vector3(x,h,-0.126),0.027,0.027,DARK,8)
		else:
			PropGeometry.tube(tool,Vector3(x,0,0),Vector3(x,1.46,0),0.055,0.045,METAL,10)
			PropGeometry.box(tool,Vector3(x,0.07,0),Vector3(0.20,0.14,0.20),DARK,0.02)
	if kind == "fence":
		for h: float in [0.42,1.02]:
			PropGeometry.box(tool,Vector3(0,h,0.04),Vector3(span,0.18,0.15),WOOD,0.018)
			PropGeometry.beam(tool,Vector3(-span*0.5,h+0.04,-0.041),Vector3(span*0.5,h+0.04,-0.041),0.023,0.008,WOOD.lightened(0.24))
	else:
		for h: float in [0.18,1.38]: PropGeometry.tube(tool,Vector3(-span*0.5,h,0),Vector3(span*0.5,h,0),0.024,0.024,METAL,6)
		# Clipped diamond mesh, rather than a rectangular cage.
		var steps: int = ceili((span+1.2)/0.34)
		for i: int in range(steps):
			for slope: float in [-1.0,1.0]:
				var start: float = -span*0.5-1.2+i*0.34
				var xa: float = maxf(-span*0.5,start)
				var xb: float = minf(span*0.5,start+1.2)
				if xb <= xa: continue
				var ya: float = 0.18+(xa-start) if slope > 0 else 1.38-(xa-start)
				var yb: float = 0.18+(xb-start) if slope > 0 else 1.38-(xb-start)
				PropGeometry.beam(tool,Vector3(xa,ya,0),Vector3(xb,yb,0),0.011,0.011,METAL.darkened(0.05))

const GRAPHICS = preload("res://track/circuit_graphics.gd")

static func _sign(tool: SurfaceTool, kind: String) -> void:
	var banner := kind == "banner"
	var width := 4.0 if banner else 1.5
	for side: float in [-1.0,1.0]:
		var x: float = side * width * 0.39
		PropGeometry.beam(tool,Vector3(x,0.055,0),Vector3(x,1.46,0),0.085,0.095,METAL)
		PropGeometry.box(tool,Vector3(x,0.047,0),Vector3(0.21,0.094,0.36),DARK,0.024)
	PropGeometry.box(tool,Vector3(0,1.15,0),Vector3(width,0.80,0.135),DARK,0.035)
	var paint: Color = Color("f2b747") if kind == "chevron" else GRAPHICS.PAPER
	if banner: paint = Color("274950")
	for side: float in [-1.0,1.0]:
		var center := Vector3(0,1.15,side*0.073)
		GRAPHICS.stripe(tool,center-Vector3.UP*0.36,side,-width*0.5+0.035,width-0.07,0.72,0,paint)
		var origin := center+Vector3.BACK*side*0.003
		match kind:
			"chevron":
				# Both faces point towards the same physical turn.
				for x: float in [-0.54,0.08]:
					var offset := origin+Vector3.RIGHT*x
					for arm: float in [-1.0,1.0]:
						GRAPHICS.patch(tool,offset,side,[Vector2(-0.07*side,0.33*arm),Vector2(0.19*side,0.33*arm),Vector2(0.48*side,0),Vector2(0.21*side,0)],GRAPHICS.INK)
			"braking_board":
				var baseline := origin-Vector3.UP*0.25
				GRAPHICS.one(tool,baseline-Vector3.RIGHT*side*0.54,side,0.50,GRAPHICS.INK)
				for x: float in [-0.31,0.12]:
					GRAPHICS.zero(tool,baseline+Vector3.RIGHT*side*x,side,0.34,0.50,GRAPHICS.INK)
				GRAPHICS.stripe(tool,baseline,side,0.53,0.065,0.50,0.035,GRAPHICS.VERMILION)
			"banner":
				# A two-colour speed pennant and a swept chequered fly.
				var base := origin-Vector3.UP*0.35
				GRAPHICS.patch(tool,base,side,[Vector2(-1.95,0.07),Vector2(0.47,0.07),Vector2(0.78,0.38),Vector2(-1.95,0.21)],Color("df6949"))
				GRAPHICS.patch(tool,base,side,[Vector2(-1.95,0.29),Vector2(0.84,0.46),Vector2(1.07,0.69),Vector2(-1.95,0.42)],GRAPHICS.PAPER)
				for col: int in range(4):
					for row: int in range(3):
						if (col+row)%2 == 0:
							GRAPHICS.stripe(tool,base+Vector3.UP*(0.04+row*0.20),side,0.78+col*0.21+row*0.08,0.21,0.20,0.08,GRAPHICS.PAPER)

static func _flag_point(u: float, v: float) -> Vector3:
	var fold := u * sin(7.4*u-1.6*v)
	return Vector3(0.04+0.95*u-0.07*absf(fold),2.30+0.64*v+0.11*fold-0.08*u*u,0.18*fold+0.04*u*v)

static func _flag(tool: SurfaceTool) -> void:
	PropGeometry.box(tool,Vector3(0,0.07,0),Vector3(0.27,0.14,0.27),DARK,0.03)
	PropGeometry.tube(tool,Vector3(0,0.14,0),Vector3(0,3.0,0),0.048,0.026,METAL,10)
	PropGeometry.tube(tool,Vector3(0,3.0,0),Vector3(0,3.07,0),0.049,0.014,GRAPHICS.PAPER,8)
	for row: int in range(4):
		for col: int in range(12):
			var u := float(col)/12
			var v := float(row)/4
			var corners := [_flag_point(u,v),_flag_point(u+1.0/12,v),_flag_point(u+1.0/12,v+0.25),_flag_point(u,v+0.25)]
			var shade: Color = GRAPHICS.PAPER if (col/2+row)%2 == 0 else GRAPHICS.INK
			PropGeometry.face(tool,corners,shade,Vector3.BACK)
			PropGeometry.face(tool,corners,shade,Vector3.FORWARD)
	for h: float in [2.32,2.91]:
		PropGeometry.tube(tool,Vector3(0,h,0),Vector3(0,h+0.036,0),0.054,0.054,Color("bd6a43"),8)
	PropGeometry.beam(tool,_flag_point(0,0),_flag_point(0,1),0.042,0.032,GRAPHICS.VERMILION)

static func _light(tool: SurfaceTool) -> void:
	PropGeometry.box(tool,Vector3(0,0.11,0),Vector3(0.36,0.22,0.36),Color("747e76"),0.04)
	PropGeometry.tube(tool,Vector3(0,0.2,0),Vector3(0,4.72,0),0.10,0.063,METAL,12)
	PropGeometry.box(tool,Vector3(0,0.52,-0.095),Vector3(0.16,0.24,0.035),DARK,0.012)
	PropGeometry.beam(tool,Vector3(0,4.58,0),Vector3(0.43,4.82,0),0.11,0.11,METAL)
	PropGeometry.box(tool,Vector3(0.4,4.79,0),Vector3(1,0.23,0.40),DARK,0.07)
	PropGeometry.box(tool,Vector3(0.4,4.666,0),Vector3(0.80,0.027,0.30),Color("d3d1b1"),0.035)
	for x: float in [0.08,0.24,0.40,0.56,0.72]: PropGeometry.beam(tool,Vector3(x,4.92,-0.12),Vector3(x,4.92,0.12),0.025,0.018,METAL.darkened(0.3))

static func _gantry(tool: SurfaceTool) -> void:
	for x: float in [-5.7,5.7]:
		PropGeometry.box(tool,Vector3(x,0.15,0),Vector3(0.60,0.30,1),Color("8c968a"),0.045)
		for z: float in [-0.34,0.34]: PropGeometry.beam(tool,Vector3(x,0.3,z),Vector3(x,4.8,z),0.18,0.18,METAL)
		for i: int in range(4): PropGeometry.beam(tool,Vector3(x,0.5+i,z_sign(i)*0.34),Vector3(x,1.5+i,-z_sign(i)*0.34),0.075,0.075,DARK)
		for z: float in [-0.3,0.3]: PropGeometry.beam(tool,Vector3(x,4.45,z),Vector3(x,5.18,z),0.12,0.12,METAL)
		PropGeometry.beam(tool,Vector3(x,5.18,-0.3),Vector3(x,5.18,0.3),0.10,0.10,METAL)
	for z: float in [-0.3,0.3]:
		for h: float in [4.45,5.18]: PropGeometry.beam(tool,Vector3(-5.7,h,z),Vector3(5.7,h,z),0.12,0.12,METAL)
		for i: int in range(12): PropGeometry.beam(tool,Vector3(-5.7+i*0.95,4.45,z),Vector3(-4.75+i*0.95,5.18,z),0.065,0.065,DARK)
	PropGeometry.box(tool,Vector3(0,4.79,-0.37),Vector3(10.8,0.54,0.10),Color("303c3e"),0.03)
	# Flat paint sits inside the folded metal edge, on both approaches.
	for side: float in [-1.0,1.0]:
		var z: float = -0.37+side*0.052
		for i: int in range(20):
			var left: float = -5.32+i*0.532
			var right: float = left+0.532
			for row: int in range(2):
				if (i+row)%2 != 0: continue
				var bottom: float = 4.57+row*0.22
				PropGeometry.face(tool,[Vector3(left,bottom,z),Vector3(right,bottom,z),Vector3(right,bottom+0.22,z),Vector3(left,bottom+0.22,z)],Color("e2dfcc"),Vector3.BACK*side)
	for x: float in [-0.68,0,0.68]:
		PropGeometry.box(tool,Vector3(x,4.07,-0.15),Vector3(0.42,0.41,0.29),Color("263332"),0.045)
		PropGeometry.tube(tool,Vector3(x,4.07,-0.294),Vector3(x,4.07,-0.34),0.13,0.105,Color("5f6d66"),12)
		PropGeometry.tube(tool,Vector3(x,4.07,-0.338),Vector3(x,4.07,-0.351),0.092,0.092,Color("8a493b"),10)

static func z_sign(i: int) -> float: return -1.0 if i%2 == 0 else 1.0

static func _crate(tool: SurfaceTool) -> void:
	var cedar := Color("a68864")
	PropGeometry.box(tool,Vector3(0,0.5,0),Vector3(1.02,0.96,1.02),WOOD.darkened(0.34),0.025)
	for normal: Vector3 in [Vector3.FORWARD,Vector3.BACK,Vector3.LEFT,Vector3.RIGHT]:
		var across: Vector3 = Vector3.UP.cross(normal)
		for i: int in range(5):
			var x: float = -0.43+i*0.215
			var middle: Vector3 = across*x+normal*0.506+Vector3.UP*0.50
			var tint: Color = cedar.darkened(float((i+1)%3)*0.055)
			_crate_plank(tool,middle,normal,across,0.198,0.94,0.037,tint)
			var face: Vector3 = middle+normal*0.038
			var split: float = 0.032 if i%2 == 0 else -0.042
			PropGeometry.face(tool,[face+across*(split-0.009)-Vector3.UP*0.29,face+across*split+Vector3.UP*0.05,face+across*(split-0.017)+Vector3.UP*0.29],tint.darkened(0.17),normal)
		for h: float in [0.12,0.88]:
			_crate_plank(tool,normal*0.535+Vector3.UP*h,normal,across,1.10,0.13,0.06,cedar.darkened(0.20))
			for x: float in [-0.43,0.43]:
				var head: Vector3 = normal*0.596+across*x+Vector3.UP*h
				PropGeometry.face(tool,[head-across*0.022,head-Vector3.UP*0.019,head+across*0.022,head+Vector3.UP*0.019],Color("514a40"),normal)
		if normal.z != 0.0:
			var diagonal: Vector3 = (across*0.85+Vector3.UP*0.54).normalized()
			_crate_plank(tool,normal*0.535+Vector3.UP*0.50,normal,diagonal,1.04,0.115,0.048,cedar.lightened(0.15))
	for i: int in range(5):
		var x: float = -0.43+i*0.215
		var tint: Color = cedar.darkened(float(i%3)*0.055)
		_crate_plank(tool,Vector3(x,0.974,0),Vector3.UP,Vector3.RIGHT,0.198,1.05,0.043,tint)
		PropGeometry.face(tool,[Vector3(x-0.02,1.018,-0.38),Vector3(x-0.034,1.018,0.16),Vector3(x-0.008,1.018,0.41),Vector3(x-0.023,1.018,0.16)],tint.darkened(0.16),Vector3.UP)
	for x: float in [-0.44,0.44]:
		var strap := Color("64675c")
		PropGeometry.face(tool,[Vector3(x-0.052,1.030,-0.526),Vector3(x+0.052,1.030,-0.526),Vector3(x+0.052,1.030,0.526),Vector3(x-0.052,1.030,0.526)],strap,Vector3.UP)
		for side: float in [-1.0,1.0]:
			var edge: float = x+side*0.052
			PropGeometry.face(tool,[Vector3(edge,1.018,-0.526),Vector3(edge,1.030,-0.526),Vector3(edge,1.030,0.526),Vector3(edge,1.018,0.526)],strap.darkened(0.15),Vector3.RIGHT*side)
			var z: float = side*0.42
			PropGeometry.face(tool,[Vector3(x-0.022,1.032,z),Vector3(x,1.032,z-0.023),Vector3(x+0.022,1.032,z),Vector3(x,1.032,z+0.023)],Color("a8a593"),Vector3.UP)

static func _crate_plank(tool: SurfaceTool, origin: Vector3, normal: Vector3, across: Vector3, width: float, height: float, depth: float, color: Color) -> void:
	# The dark core closes the hidden back of each plank. Keep the front, the
	# bevel that catches light, and the four exposed edges between planks.
	const CORNERS: Array[Vector2] = [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]
	const BEVEL: float = 0.007
	var up: Vector3 = normal.cross(across)
	var foot: Array[Vector3] = []
	var rim: Array[Vector3] = []
	var front: Array[Vector3] = []
	for corner: Vector2 in CORNERS:
		var offset: Vector3 = across*corner.x*width*0.5+up*corner.y*height*0.5
		foot.append(origin+offset)
		rim.append(origin+offset+normal*(depth-BEVEL))
		front.append(origin+offset+normal*depth-(across*corner.x+up*corner.y)*BEVEL)
	PropGeometry.face(tool,front,color,normal)
	for i: int in range(4):
		var next: int = (i+1)%4
		var edge: Vector3 = (rim[i]+rim[next])*0.5-origin-normal*(depth-BEVEL)
		PropGeometry.face(tool,[foot[i],foot[next],rim[next],rim[i]],color.darkened(0.19),edge)
		PropGeometry.face(tool,[rim[i],rim[next],front[next],front[i]],color.lightened(0.10),edge+normal*0.5)

static func _foam_block(tool: SurfaceTool) -> void:
	# Three scored foam sections, a broad contrast band and two moulded grips.
	PropGeometry.box(tool,Vector3(0,0.32,0),Vector3(1.52,0.64,1.28),FOAM_CORAL.darkened(0.27),0.13)
	for i: int in range(3):
		var x: float = (i-1)*0.52
		var tint: Color = FOAM_CORE if i == 1 else FOAM_CORAL
		PropGeometry.box(tool,Vector3(x,0.42,0),Vector3(0.52,0.82,1.30),tint,0.09)
		if i == 1: continue
		PropGeometry.box(tool,Vector3(x,0.831,0),Vector3(0.18,0.009,0.55),FOAM_CORAL.darkened(0.47),0.004)
		for side: float in [-1.0,1.0]:
			PropGeometry.box(tool,Vector3(x,0.46,side*0.651),Vector3(0.28,0.12,0.009),FOAM_CORE,0.004)

static func hay(tool: SurfaceTool, phase: int) -> void:
	preload("res://track/pressed_hay.gd").sculpt(tool,phase)

static func _barrel(tool: SurfaceTool, kit: Node) -> void:
	var paint := Color("466968")
	var band := Color("b5ac8b")
	CreatorPropVisual._lathe(tool,kit,Vector3.ZERO,1,0,[Vector2(0.47,0.02),Vector2(0.51,0.08),Vector2(0.51,0.15),Vector2(0.48,0.18),Vector2(0.48,0.31),Vector2(0.51,0.34),Vector2(0.51,0.39),Vector2(0.48,0.42),Vector2(0.48,0.72),Vector2(0.51,0.75),Vector2(0.51,0.80),Vector2(0.48,0.83),Vector2(0.48,0.99),Vector2(0.51,1.03),Vector2(0.51,1.08),Vector2(0.46,1.08),Vector2(0.46,1.055),Vector2(0,1.055)],
		[paint.darkened(0.2),METAL.darkened(0.12),paint,paint,paint.lightened(0.05),METAL.darkened(0.06),paint,band,paint.lightened(0.05),METAL.darkened(0.06),paint,paint,paint,METAL,METAL,paint.darkened(0.32),paint.lightened(0.07)],false,18)
	PropGeometry.tube(tool,Vector3(0.22,1.06,0.15),Vector3(0.22,1.075,0.15),0.074,0.074,DARK,12)
	PropGeometry.tube(tool,Vector3(-0.22,1.06,-0.15),Vector3(-0.22,1.075,-0.15),0.037,0.037,METAL,10)
	PropGeometry.tube(tool,Vector3(0.22,1.055,0.15),Vector3(0.22,1.063,0.15),0.099,0.087,METAL.darkened(0.26),10)
	for i: int in range(3):
		var x: float = -0.15+i*0.10
		_drum_mark(tool,x,x+0.10,x,x+0.10,0.49,0.65,Color("4b5450"),0.006)
	for i: int in range(3):
		var x: float = -0.09+i*0.062
		_drum_mark(tool,x,x+0.04,x+0.02,x+0.06,0.53,0.61,Color("d4c692"),0.008)

static func _drum_mark(tool: SurfaceTool, a: float, b: float, c: float, d: float, bottom: float, top: float, color: Color, lift: float) -> void:
	var points: Array[Vector3] = [Vector3(a,bottom,0),Vector3(b,bottom,0),Vector3(d,top,0),Vector3(c,top,0)]
	for i: int in range(points.size()): points[i].z = -sqrt(0.48*0.48-points[i].x*points[i].x)-lift
	PropGeometry.face(tool,points,color,Vector3.FORWARD)

static func _pallet(tool: SurfaceTool) -> void:
	for x: float in [-0.72,0,0.72]:
		for z: float in [-0.52,0,0.52]: PropGeometry.box(tool,Vector3(x,0.14,z),Vector3(0.22,0.22,0.22),WOOD.darkened(0.22),0.008)
	for z: float in [-0.52,0,0.52]: PropGeometry.box(tool,Vector3(0,0.035,z),Vector3(1.94,0.07,0.17),WOOD.darkened(0.10),0.009)
	for i: int in range(7):
		var x: float = -0.85+i*0.283
		PropGeometry.box(tool,Vector3(x,0.285,0),Vector3(0.23,0.08,1.40),WOOD.lightened((i%3)*0.04),0.012)
		for z: float in [-0.52,0.52]: PropGeometry.tube(tool,Vector3(x,0.327,z),Vector3(x,0.330,z),0.016,0.016,DARK,6)
