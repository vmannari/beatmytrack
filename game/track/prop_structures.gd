class_name PropStructures
extends RefCounted
## Original fictional service vehicles and track buildings; opaque shared meshes.
const METAL := Color("738482")
const DARK := Color("293b3c")
const WOOD := Color("8e7757")

static func append(tool: SurfaceTool, _kit: Node, kind: String, center: Vector3, scale: float, turn: float, optimize: bool = true) -> bool:
	if kind not in ["parked_car","van","car_wreck","shed","hut","grandstand"]: return false
	var local: SurfaceTool = PropGeometry.model(0.00001 if optimize else -1.0)
	if kind in ["parked_car","van","car_wreck"]: _vehicle(local,kind)
	elif kind == "grandstand": _grandstand(local)
	elif kind == "shed": preload("res://track/circuit_buildings.gd").garage(local)
	else: preload("res://track/circuit_buildings.gd").hut(local)
	PropGeometry.append_transformed(tool,local,center,scale,turn)
	return true

static func burning_wreck() -> ArrayMesh:
	var tool: SurfaceTool = PropGeometry.model(-1.0)
	_vehicle(tool,"car_wreck",true)
	return PropGeometry.finish(tool)

static func _vehicle(tool: SurfaceTool, kind: String, burning: bool = false) -> void:
	var wreck: bool = kind == "car_wreck"
	var van: bool = kind == "van"
	var paint := Color("64847c") if not van else Color("bfc3ad")
	if wreck: paint = Color("815842")
	var half: float = 2.50 if van else 2.10
	var axle: float = 1.60 if van else 1.30
	var belt: float = 0.88
	var rear: float = -2.23 if van else -1.34
	var roof_rear: float = -2.18 if van else -0.90
	var roof_front: float = 0.58 if van else 0.32
	var front: float = 1.20 if van else 0.98
	var roof: float = 2.08 if van else 1.49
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
			# Roll the lip back into a dark wheelhouse. The inboard wall
			# closes the view through the car above the tyre on the far side.
			var inside_a := Vector3(a,ya,0.57*side)
			var inside_b := Vector3(b,yb,0.57*side)
			PropGeometry.face(tool,[lip_a,lip_b,inside_b,inside_a],DARK.darkened(0.34),Vector3.DOWN)
			PropGeometry.face(tool,[inside_a,inside_b,Vector3(b,0.20,0.57*side),Vector3(a,0.20,0.57*side)],DARK.darkened(0.46),outward)
			if b <= rear or (a >= front and not wreck):
				var center_lift := 0.027 if a >= front else 0.014
				var camber_a := center_lift*maxf(taper_a,0.0)
				var camber_b := center_lift*maxf(taper_b,0.0)
				var deck_a := Vector3(a,top_a,side*lerpf(0.79,0.73,taper_a))
				var deck_b := Vector3(b,top_b,side*lerpf(0.79,0.73,taper_b))
				var crease_a := Vector3(a,top_a+camber_a,deck_a.z*0.72)
				var crease_b := Vector3(b,top_b+camber_b,deck_b.z*0.72)
				PropGeometry.face(tool,[deck_a,deck_b,crease_b,crease_a],paint.lightened(0.042),Vector3.UP)
				PropGeometry.face(tool,[crease_a,crease_b,Vector3(b,crease_b.y,0),Vector3(a,crease_a.y,0)],paint.lightened(0.065),Vector3.UP)
		PropGeometry.beam(tool,Vector3(-axle+0.48,0.28,side*0.80),Vector3(axle-0.48,0.28,side*0.80),0.10,0.10,DARK)
		for x: float in [-0.64,0.62]:
			PropGeometry.beam(tool,Vector3(x,0.43,side*0.847),Vector3(x,0.85,side*0.847),0.014,0.008,paint.darkened(0.32))
			PropGeometry.box(tool,Vector3(x-0.16,0.78,side*0.856),Vector3(0.16,0.038,0.026),METAL,0.009)
		# Only the span between the arches carries the rubbing strip.
		PropGeometry.beam(tool,Vector3(-axle+0.46,0.51,side*0.839),Vector3(axle-0.46,0.51,side*0.839),0.043,0.024,DARK.lightened(0.10))
	PropGeometry.box(tool,Vector3(0,0.28,0),Vector3(half*2-0.12,0.20,1.25),DARK,0.055)
	for end: float in [-1.0,1.0]:
		var end_x := end*half
		var outward := Vector3.RIGHT*end
		# Close the fascia to the same four crowned deck edges. A separate
		# inset box left a slot below the bonnet and above the wheel openings.
		for z: float in [-1.0,1.0]:
			var crown_y := belt-0.08+(0.027 if end > 0 and not wreck else 0.014 if end < 0 else 0.0)
			var top := Vector3(end_x,belt-0.08,z*0.73)
			var crease := Vector3(end_x,crown_y,z*0.73*0.72)
			PropGeometry.face(tool,[top,crease,Vector3(end_x,0.27,crease.z),Vector3(end_x,0.27,top.z)],paint,outward)
			PropGeometry.face(tool,[crease,Vector3(end_x,crown_y,0),Vector3(end_x,0.27,0),Vector3(end_x,0.27,crease.z)],paint,outward)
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
	if wreck:
		# An actual opening exposes the engine, with a folded bonnet at one side.
		if not burning:
			PropGeometry.face(tool,[Vector3(front,belt,-0.79),Vector3(half,belt-0.08,-0.73),Vector3(half,belt-0.08,-0.50),Vector3(front,belt,-0.52)],paint,Vector3.UP)
			PropGeometry.face(tool,[Vector3(front,belt,0.52),Vector3(half,belt-0.08,0.50),Vector3(half,belt-0.08,0.73),Vector3(front,belt,0.79)],paint.darkened(0.15),Vector3.UP)
		PropGeometry.box(tool,Vector3(1.52,0.69,0),Vector3(0.83,0.08,1.02),DARK.darkened(0.24),0.02)
	var middle: float = -0.08 if van else (roof_rear+roof_front)*0.5
	var crown: float = 0.038 if not wreck else -0.082
	var skew: float = 0.0 if not wreck else -0.064
	if not burning:
		# Crown the roof across its width as well as its length. The exact
		# eave stations are shared with the glazing, including the dented side.
		var roof_x := [roof_rear,middle,roof_front]
		var roof_y := [roof,roof+crown,roof]
		for station: int in range(2):
			for side: float in [-1.0,1.0]:
				var corners: Array[Vector3] = []
				for row: int in [station,station+1]:
					var y: float = roof_y[row]
					var dent := skew if row == 1 and side > 0 else 0.0
					corners.append(Vector3(roof_x[row],y+dent,0.68*side))
					corners.append(Vector3(roof_x[row],y+(0.042 if row == 1 and not wreck else 0.0)+(skew*0.5 if row == 1 else 0.0),0))
				PropGeometry.face(tool,[corners[0],corners[1],corners[3],corners[2]],paint.lightened(0.085),Vector3.UP)
	PropGeometry.glazed_panel(tool,[Vector3(front,belt,-0.79),Vector3(front,belt,0.79),Vector3(roof_front,roof,0.68),Vector3(roof_front,roof,-0.68)],paint,glass,Vector3.RIGHT,Vector2(0.07,0.12))
	var hatch: Array = [Vector3(rear,belt,0.79),Vector3(rear,belt,-0.79),Vector3(roof_rear,roof,-0.68),Vector3(roof_rear,roof,0.68)]
	if van: PropGeometry.face(tool,hatch,paint.darkened(0.06),Vector3.LEFT)
	else: PropGeometry.glazed_panel(tool,hatch,paint,glass.darkened(0.12),Vector3.LEFT,Vector2(0.09,0.16))
	for side: float in [-1.0,1.0]:
		var outward := Vector3.BACK*side
		var roof_middle := Vector3(middle,roof+crown+(skew if side > 0 else 0.0),side*0.68)
		var quarter: Array = [Vector3(rear,belt,side*0.79),Vector3(middle,belt,side*0.79),roof_middle,Vector3(roof_rear,roof,side*0.68)]
		var door: Array = [Vector3(middle,belt,side*0.79),Vector3(front,belt,side*0.79),Vector3(roof_front,roof,side*0.68),roof_middle]
		if van:
			# Pressed sheet metal carries the paddock service flashes. The
			# paint lies directly on the four-point cargo side, clear of glazing.
			PropGeometry.face(tool,quarter,paint,outward)
			var graphic: Array[Vector3] = []
			for uv: Vector2 in [Vector2(0.08,0.30),Vector2(0.80,0.30),Vector2(0.91,0.48),Vector2(0.08,0.37)]:
				var lo: Vector3 = quarter[0].lerp(quarter[1],uv.x)
				var hi: Vector3 = quarter[3].lerp(quarter[2],uv.x)
				graphic.append(lo.lerp(hi,uv.y)+outward*0.004)
			PropGeometry.face(tool,graphic,Color("436a66"),outward)
		else:
			PropGeometry.glazed_panel(tool,quarter,paint,glass.darkened(0.12),outward,Vector2(0.12,0.15))
		PropGeometry.glazed_panel(tool,door,paint,glass,outward,Vector2(0.075,0.13))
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

static func _wheel(tool: SurfaceTool, center: Vector3, side: float, wreck: bool) -> void:
	var outward := Vector3.BACK*side
	# One turned shape gives the tread, shoulder, inset steel rim and hub.
	var profile: Array[Vector2] = [Vector2(0.30,-0.10),Vector2(0.34,-0.067),Vector2(0.34,0.073),Vector2(0.30,0.107),Vector2(0.171,0.107),Vector2(0.140,0.089),Vector2(0.058,0.123)]
	var rubber := Color("303734")
	var rim := Color("877264") if wreck else Color("a4aba4")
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
			var color: Color = rim.darkened(0.59) if row == 5 and i%2 == 0 else colors[row]
			PropGeometry.face(tool,[rings[row][i],rings[row][next],rings[row+1][next],rings[row+1][i]],color,normal)
	PropGeometry.face(tool,rings.front(),rubber.darkened(0.20),-outward)
	PropGeometry.face(tool,rings.back(),rim.lightened(0.16),outward)

static func _arch(x: float, axle: float) -> float:
	var d: float = minf(absf(x-axle),absf(x+axle))
	return 0.34+sqrt(maxf(0.0,0.43*0.43-d*d)) if d < 0.43 else 0.27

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
			var shade := Color("b9553b") if seat in [1,2,7,8] else Color("d7c8a8")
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

	# The rear masts carry two shallow, tensioned fabric bays. The leading
	# corners lift above the front rows, leaving a clear view down the aisle.
	var fabric := Color("e4d8b5")
	for x: float in [-3.88,0,3.88]:
		PropGeometry.beam(tool,Vector3(x,0.02,1.77),Vector3(x,3.76,1.83),0.12,0.12,DARK)
		PropGeometry.beam(tool,Vector3(x,3.63,1.82),Vector3(x,3.815,-0.64),0.10,0.12,METAL)
		PropGeometry.beam(tool,Vector3(x,2.56,1.81),Vector3(x,3.76,0.42),0.072,0.09,DARK)
	for bay: int in range(2):
		for part: int in range(8):
			var corners: Array[Vector3] = []
			for offset: int in [0,1]:
				var t := (part+offset)/8.0
				var sag := sin(PI*t)
				var x := -3.88+(bay+t)*3.88
				corners.append(Vector3(x,3.91-0.32*sag,-0.66+0.27*sag))
				corners.append(Vector3(x,3.75-0.06*sag,1.90-0.06*sag))
			PropGeometry.face(tool,[corners[0],corners[1],corners[3],corners[2]],fabric,Vector3.UP)
			PropGeometry.face(tool,[corners[0],corners[2],corners[2]-Vector3.UP*0.075,corners[0]-Vector3.UP*0.075],Color("984b38"),Vector3.FORWARD)
			var underside := [corners[0],corners[1],corners[3],corners[2]]
			for i: int in range(underside.size()): underside[i] -= Vector3.UP*0.016
			PropGeometry.face(tool,underside,fabric.darkened(0.18),Vector3.DOWN)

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
