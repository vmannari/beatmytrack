class_name PropStructures
extends RefCounted
## Original fictional service vehicles and track buildings; opaque shared meshes.
const METAL := Color("738482")
const DARK := Color("293b3c")
const WOOD := Color("8e7757")

static func append(tool: SurfaceTool, kit: Node, kind: String, center: Vector3, scale: float, turn: float, optimize: bool = true) -> bool:
	if kind not in ["parked_car","van","car_wreck","shed","hut","grandstand"]: return false
	var local: SurfaceTool = PropGeometry.model(0.00001 if optimize else -1.0)
	if kind in ["parked_car","van","car_wreck"]: _vehicle(local,kind)
	elif kind == "grandstand": _grandstand(local)
	else: _building(local,kit,kind)
	PropGeometry.append_transformed(tool,local,center,scale,turn)
	return true

static func burning_wreck() -> ArrayMesh:
	var tool: SurfaceTool = PropGeometry.model(-1.0)
	_vehicle(tool,"car_wreck",true)
	return PropGeometry.finish(tool)

static func _vehicle(tool: SurfaceTool, kind: String, burning: bool = false) -> void:
	var wreck: bool = kind == "car_wreck"
	var van: bool = kind == "van"
	var paint := Color("8b9e91") if not van else Color("b4b5a1")
	if wreck: paint = Color("815842")
	var half: float = 2.50 if van else 2.10
	var axle: float = 1.60 if van else 1.30
	var belt: float = 0.88
	var rear: float = -2.23 if van else -1.34
	var roof_rear: float = -2.18 if van else -0.90
	var roof_front: float = 0.58 if van else 0.32
	var front: float = 1.20 if van else 0.98
	var roof: float = 2.12 if van else 1.55
	if wreck: roof = 1.15; roof_front = 0.10
	# The wheel openings, folded shoulders and decks share the same outer skin.
	var samples: Array[float] = [-half,-axle-0.45,-axle-0.36,-axle-0.22,-axle,-axle+0.22,-axle+0.36,-axle+0.45,axle-0.45,axle-0.36,axle-0.22,axle,axle+0.22,axle+0.36,axle+0.45,half,rear,front]
	samples.sort()
	for side: float in [-1.0,1.0]:
		var outward := Vector3.BACK*side
		for i: int in range(samples.size()-1):
			var a: float = samples[i]; var b: float = samples[i+1]
			var taper_a: float = maxf(0,maxf((a-front)/(half-front),(rear-a)/(rear+half)))
			var taper_b: float = maxf(0,maxf((b-front)/(half-front),(rear-b)/(rear+half)))
			var za: float = lerpf(0.84,0.73,pow(taper_a,4.0))
			var zb: float = lerpf(0.84,0.73,pow(taper_b,4.0))
			var ya: float = _arch(a,axle); var yb: float = _arch(b,axle)
			var top_a: float = belt-0.08*taper_a
			var top_b: float = belt-0.08*taper_b
			var lip_a := Vector3(a,ya,side*za)
			var lip_b := Vector3(b,yb,side*zb)
			var edge_a := Vector3(a,maxf(ya+0.02,top_a-0.065),side*za)
			var edge_b := Vector3(b,maxf(yb+0.02,top_b-0.065),side*zb)
			PropGeometry.face(tool,[lip_a,lip_b,edge_b,edge_a],paint.darkened(0.08),outward)
			PropGeometry.face(tool,[edge_a,edge_b,Vector3(b,top_b,side*lerpf(0.79,0.73,taper_b)),Vector3(a,top_a,side*lerpf(0.79,0.73,taper_a))],paint.lightened(0.035),outward+Vector3.UP)
			if ya > 0.30 or yb > 0.30:
				PropGeometry.face(tool,[lip_a,lip_b,lip_b-outward*0.055,lip_a-outward*0.055],DARK.darkened(0.20),Vector3.DOWN)
		PropGeometry.beam(tool,Vector3(-axle+0.48,0.28,side*0.80),Vector3(axle-0.48,0.28,side*0.80),0.10,0.10,DARK)
		for x: float in [-0.64,0.62]:
			PropGeometry.beam(tool,Vector3(x,0.43,side*0.847),Vector3(x,0.85,side*0.847),0.014,0.008,paint.darkened(0.32))
			PropGeometry.box(tool,Vector3(x-0.16,0.78,side*0.856),Vector3(0.16,0.038,0.026),METAL,0.009)
		# Only the span between the arches carries the rubbing strip.
		PropGeometry.beam(tool,Vector3(-axle+0.46,0.51,side*0.839),Vector3(axle-0.46,0.51,side*0.839),0.043,0.024,DARK.lightened(0.10))
	PropGeometry.box(tool,Vector3(0,0.28,0),Vector3(half*2-0.12,0.20,1.25),DARK,0.055)
	for end: float in [-1.0,1.0]:
		PropGeometry.box(tool,Vector3(end*(half-0.07),0.54,0),Vector3(0.12,0.49,1.46),paint,0.065)
		PropGeometry.box(tool,Vector3(end*(half+0.015),0.38,0),Vector3(0.045,0.13,1.48),DARK.lightened(0.07),0.04)
		PropGeometry.box(tool,Vector3(end*(half+0.04),0.52,0),Vector3(0.012,0.11,0.34),Color("c8cbbb"),0.009)
		for z: float in [-0.56,0.56]:
			PropGeometry.box(tool,Vector3(end*(half+0.035),0.70,z),Vector3(0.025,0.145,0.29),Color("d6d4ac") if end > 0 else Color("9f4637"),0.025)
	var grille_x: float = half+0.003
	PropGeometry.face(tool,[Vector3(grille_x,0.755,-0.36),Vector3(grille_x,0.755,0.36),Vector3(grille_x,0.60,0.29),Vector3(grille_x,0.60,-0.29)],DARK.darkened(0.36),Vector3.RIGHT)
	for y: float in [0.637,0.683,0.729]:
		PropGeometry.face(tool,[Vector3(grille_x+0.002,y,-0.29),Vector3(grille_x+0.002,y,0.29),Vector3(grille_x+0.002,y+0.010,0.29),Vector3(grille_x+0.002,y+0.010,-0.29)],METAL,Vector3.RIGHT)
	var glass := Color("324e59")
	if wreck: glass = Color("273231")
	if not wreck:
		for side: float in [-1.0,1.0]:
			var center_back := Vector3(front,belt+0.028,0)
			var center_front := Vector3(half,belt-0.08+0.016,0)
			var fold_back := Vector3(front,belt+0.020,0.51*side)
			var fold_front := Vector3(half,belt-0.08+0.010,0.45*side)
			PropGeometry.face(tool,[center_back,center_front,fold_front,fold_back],paint.lightened(0.09),Vector3.UP)
			PropGeometry.face(tool,[fold_back,fold_front,Vector3(half,belt-0.08,0.73*side),Vector3(front,belt,0.79*side)],paint.lightened(0.035),Vector3.UP)
	else:
		# An actual opening exposes the engine, with a folded bonnet at one side.
		if not burning:
			PropGeometry.face(tool,[Vector3(front,belt,-0.79),Vector3(half,belt-0.08,-0.73),Vector3(half,belt-0.08,-0.50),Vector3(front,belt,-0.52)],paint,Vector3.UP)
			PropGeometry.face(tool,[Vector3(front,belt,0.52),Vector3(half,belt-0.08,0.50),Vector3(half,belt-0.08,0.73),Vector3(front,belt,0.79)],paint.darkened(0.15),Vector3.UP)
		PropGeometry.box(tool,Vector3(1.52,0.69,0),Vector3(0.83,0.08,1.02),DARK.darkened(0.24),0.02)
	PropGeometry.face(tool,[Vector3(-half,belt-0.08,-0.73),Vector3(rear,belt,-0.79),Vector3(rear,belt,0.79),Vector3(-half,belt-0.08,0.73)],paint.lightened(0.06),Vector3.UP)
	var middle: float = (roof_rear+roof_front)*0.5
	var crown: float = 0.035 if not wreck else -0.17
	var skew: float = 0.0 if not wreck else -0.13
	if not burning:
		PropGeometry.face(tool,[Vector3(roof_rear,roof,-0.68),Vector3(middle,roof+crown,-0.68),Vector3(middle,roof+crown+skew,0.68),Vector3(roof_rear,roof,0.68)],paint.lightened(0.10),Vector3.UP)
		PropGeometry.face(tool,[Vector3(middle,roof+crown,-0.68),Vector3(roof_front,roof,-0.68),Vector3(roof_front,roof,0.68),Vector3(middle,roof+crown+skew,0.68)],paint.lightened(0.08),Vector3.UP)
	_glazed_panel(tool,[Vector3(front,belt,-0.79),Vector3(front,belt,0.79),Vector3(roof_front,roof,0.68),Vector3(roof_front,roof,-0.68)],paint,glass,Vector3.RIGHT,Vector2(0.07,0.12))
	var hatch: Array = [Vector3(rear,belt,0.79),Vector3(rear,belt,-0.79),Vector3(roof_rear,roof,-0.68),Vector3(roof_rear,roof,0.68)]
	if van: PropGeometry.face(tool,hatch,paint.darkened(0.06),Vector3.LEFT)
	else: _glazed_panel(tool,hatch,paint,glass.darkened(0.12),Vector3.LEFT,Vector2(0.09,0.16))
	for side: float in [-1.0,1.0]:
		var outward := Vector3.BACK*side
		var roof_middle := Vector3(middle,roof+crown+(skew if side > 0 else 0.0),side*0.68)
		var quarter: Array = [Vector3(rear,belt,side*0.79),Vector3(middle,belt,side*0.79),roof_middle,Vector3(roof_rear,roof,side*0.68)]
		var door: Array = [Vector3(middle,belt,side*0.79),Vector3(front,belt,side*0.79),Vector3(roof_front,roof,side*0.68),roof_middle]
		if van:
			# A pressed cargo panel gives the van a readable side without glass or floating trim.
			_glazed_panel(tool,quarter,paint,paint.darkened(0.13),outward,Vector2(0.12,0.25),false)
		else:
			_glazed_panel(tool,quarter,paint,glass.darkened(0.12),outward,Vector2(0.12,0.15))
		_glazed_panel(tool,door,paint,glass,outward,Vector2(0.075,0.13))
		if not wreck:
			PropGeometry.beam(tool,Vector3(front-0.17,belt+0.12,side*0.75),Vector3(front-0.12,belt+0.17,side*0.94),0.035,0.035,DARK)
			PropGeometry.box(tool,Vector3(front-0.10,belt+0.18,side*0.94),Vector3(0.23,0.13,0.105),paint.darkened(0.12),0.026)
	for x: float in [-axle,axle]:
		for side: float in [-1.0,1.0]:
			if wreck and x > 0 and side > 0:
				PropGeometry.tube(tool,Vector3(x,0.31,0.69),Vector3(x,0.31,0.86),0.10,0.10,Color("816951"),12)
				continue
			_wheel(tool,Vector3(x,0.34,side*0.80),side,wreck)
	if wreck:
		PropGeometry.box(tool,Vector3(1.36,0.91,0.02),Vector3(0.53,0.24,0.52),DARK,0.025)
		for z: float in [-0.19,0,0.19]: PropGeometry.beam(tool,Vector3(1.13,1.04,z),Vector3(1.56,1.04,z),0.055,0.055,Color("817b68"))
		if not burning:
			PropGeometry.face(tool,[Vector3(1.05,0.878,-0.768),Vector3(1.97,0.813,-0.710),Vector3(1.97,1.19,-0.22),Vector3(1.05,1.14,-0.27)],paint.lightened(0.05),Vector3.UP)
		for side: float in [-1.0,1.0]:
			PropGeometry.face(tool,[Vector3(-0.73,0.58,side*0.842),Vector3(-0.26,0.52,side*0.842),Vector3(-0.05,0.71,side*0.842),Vector3(-0.61,0.76,side*0.842)],Color("a16e45"),Vector3.BACK*side)

static func _glazed_panel(tool: SurfaceTool, panel: Array, paint: Color, glass: Color, outward: Vector3, inset: Vector2, reflective: bool = true) -> void:
	# Four edge faces meet the glass flush with the body. Their shared points
	# make the painted pillars visible from either side of the course.
	var lower_left: Vector3 = panel[0].lerp(panel[1],inset.x)
	var lower_right: Vector3 = panel[1].lerp(panel[0],inset.x)
	var upper_left: Vector3 = panel[3].lerp(panel[2],inset.x)
	var upper_right: Vector3 = panel[2].lerp(panel[3],inset.x)
	var pane: Array = [lower_left.lerp(upper_left,inset.y),lower_right.lerp(upper_right,inset.y),upper_right.lerp(lower_right,inset.y),upper_left.lerp(lower_left,inset.y)]
	for i: int in range(4):
		var next: int = (i+1)%4
		PropGeometry.face(tool,[panel[i],panel[next],pane[next],pane[i]],paint,outward)
	if not reflective:
		PropGeometry.face(tool,pane,glass,outward)
		return
	# Two large tones sell reflected sky and dark cabin at racing distance.
	var left: Vector3 = pane[0].lerp(pane[3],0.68)
	var right: Vector3 = pane[1].lerp(pane[2],0.45)
	PropGeometry.face(tool,[pane[0],pane[1],right,left],glass,outward)
	PropGeometry.face(tool,[left,right,pane[2],pane[3]],glass.lerp(Color("91adb2"),0.30),outward)

static func _wheel(tool: SurfaceTool, center: Vector3, side: float, wreck: bool) -> void:
	var outward := Vector3.BACK*side
	# One turned shape gives the tread, shoulder, inset steel rim and hub.
	var profile: Array[Vector2] = [Vector2(0.30,-0.10),Vector2(0.34,-0.067),Vector2(0.34,0.073),Vector2(0.30,0.107),Vector2(0.171,0.107),Vector2(0.140,0.089),Vector2(0.058,0.123)]
	var rubber := Color("303734")
	var rim := Color("827668") if wreck else Color("82908a")
	var colors: Array[Color] = [rubber.darkened(0.09),rubber,rubber.lightened(0.10),rubber,rim.lightened(0.20),rim.darkened(0.25)]
	var rings: Array = []
	for row: Vector2 in profile:
		var points: Array[Vector3] = []
		for i: int in range(16):
			var angle: float = TAU*i/16.0
			points.append(center+Vector3(cos(angle),sin(angle),0)*row.x+outward*row.y)
		rings.append(points)
	for row: int in range(profile.size()-1):
		for i: int in range(16):
			var next: int = (i+1)%16
			var normal: Vector3 = (rings[row][i]+rings[row][next])*0.5-center-outward*profile[row].y
			if row == 0: normal -= outward*0.20
			elif row > 1: normal += outward*(0.20 if row < 3 else 1.0)
			var color: Color = rim if row == 5 and i%4 < 2 else colors[row]
			PropGeometry.face(tool,[rings[row][i],rings[row][next],rings[row+1][next],rings[row+1][i]],color,normal)
	PropGeometry.face(tool,rings.front(),rubber.darkened(0.20),-outward)
	PropGeometry.face(tool,rings.back(),rim.lightened(0.16),outward)

static func _arch(x: float, axle: float) -> float:
	var d: float = minf(absf(x-axle),absf(x+axle))
	return 0.34+sqrt(maxf(0.0,0.43*0.43-d*d)) if d < 0.43 else 0.27

static func _building(tool: SurfaceTool, kit: Node, kind: String) -> void:
	var shed: bool = kind == "shed"
	var width: float = 7.0 if shed else 2.5
	var depth: float = 5.0 if shed else 2.5
	var wall := Color("827c66") if shed else Color("8b7656")
	var roof := Color("566b68") if shed else Color("845b46")
	PropGeometry.box(tool,Vector3(0,1.5,0),Vector3(width,3,depth),wall,0.025)
	PropGeometry.box(tool,Vector3(0,0.14,0),Vector3(width+0.02,0.28,depth+0.02),Color("626e64"),0.025)
	CreatorPropVisual._roof(tool,kit,Vector3.ZERO,1,0,width,depth,roof)
	for side: float in [-1.0,1.0]:
		PropGeometry.face(tool,[Vector3(side*width*0.5,3,-depth*0.5),Vector3(side*width*0.5,3,depth*0.5),Vector3(side*width*0.5,4,0)],wall.darkened(0.08),Vector3.RIGHT*side)
		PropGeometry.beam(tool,Vector3(-width*0.5-0.13,3.0,side*(depth*0.5+0.15)),Vector3(width*0.5+0.13,3.0,side*(depth*0.5+0.15)),0.14,0.13,roof.darkened(0.22))
		for x: float in [-width*0.47,width*0.47]:
			PropGeometry.box(tool,Vector3(x,1.55,side*(depth*0.5+0.021)),Vector3(0.14,2.90,0.075),wall.lightened(0.16),0.015)
		_siding(tool,width,depth,side,wall)
		PropGeometry.tube(tool,Vector3(width*0.47,0.12,side*(depth*0.5+0.09)),Vector3(width*0.47,3,side*(depth*0.5+0.09)),0.042,0.042,roof.darkened(0.15),8)
	PropGeometry.beam(tool,Vector3(-width*0.5-0.15,4.025,0),Vector3(width*0.5+0.15,4.025,0),0.14,0.10,roof.lightened(0.14))
	for side: float in [-1.0,1.0]:
		for edge: float in [-width*0.5-0.16,width*0.5+0.16]: PropGeometry.beam(tool,Vector3(edge,3.01,side*(depth*0.5+0.15)),Vector3(edge,4.03,0),0.10,0.08,roof.lightened(0.12))
	if shed:
		var dw: float = width*0.51
		PropGeometry.box(tool,Vector3(0,1.27,-depth*0.5-0.022),Vector3(dw+0.24,2.57,0.055),DARK,0.025)
		PropGeometry.box(tool,Vector3(0,1.24,-depth*0.5-0.056),Vector3(dw,2.40,0.024),METAL.darkened(0.12),0.01)
		for i: int in range(11):
			var y: float = 0.16+i*0.21
			var z: float = -depth*0.5-0.071
			PropGeometry.face(tool,[Vector3(-dw*0.5,y,z),Vector3(dw*0.5,y,z),Vector3(dw*0.5,y+0.025,z),Vector3(-dw*0.5,y+0.025,z)],METAL.lightened(0.09),Vector3.FORWARD)
		for x: float in [-0.94,0,0.94]: _window(tool,Vector3(x,2.05,-depth*0.5-0.085),Vector2(0.67,0.28))
		PropGeometry.box(tool,Vector3(0,0.57,-depth*0.5-0.086),Vector3(0.34,0.038,0.036),DARK,0.01)
		for x: float in [-width*0.39,width*0.39]: _window(tool,Vector3(x,1.91,-depth*0.5-0.08),Vector2(0.70,0.82))
		# Rooflights sit on the actual pitch, with opaque inset glass.
		for x: float in [-1.70,1.70]:
			var pitch: float = 0.98/(depth*0.5+0.15)
			var low: float = 4.0-1.35*pitch+0.012
			var high: float = 4.0-0.50*pitch+0.012
			var corners: Array = [Vector3(x-0.44,low,-1.35),Vector3(x+0.44,low,-1.35),Vector3(x+0.44,high,-0.50),Vector3(x-0.44,high,-0.50)]
			_glazed_panel(tool,corners,DARK,Color("526d73"),Vector3.UP,Vector2(0.07,0.08))
	else:
		PropGeometry.box(tool,Vector3(0,1.10,-depth*0.5-0.04),Vector3(0.79,2.20,0.08),DARK,0.022)
		PropGeometry.box(tool,Vector3(0,1.10,-depth*0.5-0.086),Vector3(0.63,2.03,0.023),Color("62766a"),0.012)
		_window(tool,Vector3(0,1.62,-depth*0.5-0.11),Vector2(0.49,0.67))
		PropGeometry.box(tool,Vector3(0.22,0.97,-depth*0.5-0.107),Vector3(0.038,0.11,0.032),Color("c1c5ad"),0.009)
		for x: float in [-0.87,0.87]: _window(tool,Vector3(x,1.91,-depth*0.5-0.055),Vector2(0.40,0.85))
		for side: float in [-1.0,1.0]:
			PropGeometry.box(tool,Vector3(side*(width*0.5+0.025),1.95,0),Vector3(0.04,0.98,1.52),Color("c0b596"),0.02)
			PropGeometry.box(tool,Vector3(side*(width*0.5+0.052),1.95,0),Vector3(0.02,0.78,1.32),Color("35565d"),0.01)
			PropGeometry.beam(tool,Vector3(side*(width*0.5+0.07),1.52,0),Vector3(side*(width*0.5+0.07),2.38,0),0.052,0.03,Color("b9b397"))
		PropGeometry.box(tool,Vector3(0,0.055,-depth*0.5-0.13),Vector3(1.02,0.11,0.23),Color("898e7c"),0.028)

static func _siding(tool: SurfaceTool, width: float, depth: float, side: float, wall: Color) -> void:
	# Pigment bands shade the timber laps on the opaque wall. No separate
	# closed beams are needed for joints that do not affect the silhouette.
	var z: float = side*(depth*0.5+0.002)
	var x: float = width*0.5-0.03
	for row: int in range(11):
		var y: float = 0.32+row*0.24
		var board: Color = wall.lightened(0.034*(row%3)).darkened(0.027*(row%2))
		PropGeometry.face(tool,[Vector3(-x,y,z),Vector3(x,y,z),Vector3(x,y+0.031,z),Vector3(-x,y+0.031,z)],board.darkened(0.20),Vector3.BACK*side)
		PropGeometry.face(tool,[Vector3(-x,y+0.031,z),Vector3(x,y+0.031,z),Vector3(x,y+0.24,z),Vector3(-x,y+0.24,z)],board,Vector3.BACK*side)

static func _window(tool: SurfaceTool, p: Vector3, size: Vector2) -> void:
	PropGeometry.box(tool,p,Vector3(size.x,size.y,0.04),Color("bcb99e"),0.018)
	PropGeometry.box(tool,p+Vector3(0,0,-0.026),Vector3(size.x-0.12,size.y-0.12,0.018),Color("35545b"),0.012)
	PropGeometry.beam(tool,p+Vector3(0,-size.y*0.43,-0.039),p+Vector3(0,size.y*0.43,-0.039),0.035,0.014,Color("afb298"))
	PropGeometry.box(tool,p+Vector3(0,-size.y*0.5,-0.036),Vector3(size.x+0.08,0.07,0.09),Color("b5b198"),0.018)

static func _grandstand(tool: SurfaceTool) -> void:
	for row: int in range(4):
		var h: float = 0.25+row*0.40
		var z: float = -1.50+row
		PropGeometry.box(tool,Vector3(0,h,z),Vector3(8,0.18,0.85),METAL.darkened(0.16),0.025)
		for x: float in [-3.65,3.65]:
			PropGeometry.beam(tool,Vector3(x,0,z),Vector3(x,h,z),0.15,0.15,DARK)
		for seat: int in range(10):
			var x: float = -3.45+seat*0.77
			if absf(x) < 0.65: continue
			var shade := Color("577571") if absf(x) > 1.5 else Color("798b83")
			_seat(tool,x,h,z,shade)
		# Clear central aisle, two half-rise stair treads per tier.
		for step: int in range(2): PropGeometry.box(tool,Vector3(0,h-0.10+step*0.20,z-0.21+step*0.42),Vector3(1.03,0.07,0.40),METAL.lightened(0.10),0.012)
	for x: float in [-3.9,3.9]:
		PropGeometry.beam(tool,Vector3(x,0.06,-1.85),Vector3(x,1.68,1.90),0.12,0.12,DARK)
		PropGeometry.beam(tool,Vector3(x,1.10,-1.85),Vector3(x,2.70,1.90),0.075,0.075,METAL)
		for row: int in range(5): PropGeometry.beam(tool,Vector3(x,0.15+row*0.40,-1.65+row*0.86),Vector3(x,1.15+row*0.40,-1.65+row*0.86),0.055,0.055,METAL)
		PropGeometry.beam(tool,Vector3(x,0.15,-1.2),Vector3(x,1.38,1.35),0.08,0.08,DARK)
	for x: float in [-3.9,-1.3,1.3,3.9]: PropGeometry.beam(tool,Vector3(x,1.48,1.86),Vector3(x,2.60,1.86),0.06,0.06,METAL)
	for h: float in [1.84,2.59]: PropGeometry.beam(tool,Vector3(-3.9,h,1.86),Vector3(3.9,h,1.86),0.065,0.065,METAL)

static func _seat(tool: SurfaceTool, x: float, y: float, z: float, color: Color) -> void:
	var profile: Array[Vector2] = [Vector2(0.10,-0.07),Vector2(0.19,-0.07),Vector2(0.20,0.27),Vector2(0.52,0.36),Vector2(0.53,0.43),Vector2(0.10,0.34)]
	var left: Array[Vector3] = []
	var right: Array[Vector3] = []
	for point: Vector2 in profile:
		left.append(Vector3(x-0.28,y+point.x,z+point.y))
		right.append(Vector3(x+0.28,y+point.x,z+point.y))
	for i: int in range(profile.size()):
		var next: int = (i+1)%profile.size()
		var normal: Vector3 = (left[next]-left[i]).cross(Vector3.RIGHT)
		var shade: Color = color.lightened(0.12) if i in [1,3] else color.darkened(0.12)
		PropGeometry.face(tool,[left[i],left[next],right[next],right[i]],shade,normal)
	for end: Array in [left,right]:
		var normal: Vector3 = Vector3.RIGHT*signf(end[0].x-x)
		PropGeometry.face(tool,[end[0],end[1],end[2],end[5]],color,normal)
		PropGeometry.face(tool,[end[2],end[3],end[4],end[5]],color,normal)
