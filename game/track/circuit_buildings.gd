extends RefCounted
## A folded steel maintenance bay and a timber marshal's observation booth.
const G = preload("res://track/circuit_graphics.gd")
const STEEL := Color("415353")
const GLAZING := Color("324e58")
const FRAME := Color("b7c1b5")
const TIMBER := Color("985e41")
const GARAGE_ROOF := [Vector2(-2.64,3.04),Vector2(0.32,3.43),Vector2(0.32,3.96),Vector2(2.64,3.09)]
const HUT_ROOF := [Vector2(-1.40,3.42),Vector2(1.40,3.08)]

## Extrude a convex section drawn in the Z/Y plane. Winding is explicit at
## both end caps so the same folded profiles work in the race and overview.
static func section(tool: SurfaceTool, x0: float, x1: float, profile: Array, color: Color) -> void:
	var left: Array[Vector3] = []
	var right: Array[Vector3] = []
	var center := Vector2.ZERO
	for p: Vector2 in profile:
		center += p
		left.append(Vector3(x0,p.y,p.x))
		right.append(Vector3(x1,p.y,p.x))
	center /= profile.size()
	PropGeometry.face(tool,left,color.darkened(0.06),Vector3.LEFT)
	PropGeometry.face(tool,right,color,Vector3.RIGHT)
	for i: int in range(profile.size()):
		var j := (i+1)%profile.size()
		var mid: Vector2 = (profile[i]+profile[j])*0.5-center
		PropGeometry.face(tool,[left[i],right[i],right[j],left[j]],color,Vector3(0,mid.y,mid.x))

static func roof_panel(tool: SurfaceTool, half_width: float, a: Vector2, b: Vector2, color: Color, bays: int) -> void:
	var edge := Vector2(0,0.085)
	section(tool,-half_width,half_width,[a-edge,b-edge,b,a],color)
	for i: int in range(bays+1):
		var x := lerpf(-half_width+0.025,half_width-0.025,float(i)/bays)
		PropGeometry.beam(tool,Vector3(x,a.y,a.x),Vector3(x,b.y,b.x),0.032,0.038,color.lightened(0.18))

static func window(tool: SurfaceTool, center: Vector3, across: Vector3, normal: Vector3, width: float, height: float) -> void:
	var dx := across*width*0.5
	var dy := Vector3.UP*height*0.5
	var panel := [center-dx-dy,center+dx-dy,center+dx+dy,center-dx+dy]
	PropGeometry.glazed_panel(tool,panel,FRAME,GLAZING,normal,Vector2(0.037,0.075))

static func garage(tool: SurfaceTool) -> void:
	var enamel := Color("adb8ae")
	# A recessed, closed service bay with a dark kick plate behind the shutter.
	PropGeometry.box(tool,Vector3(0,1.45,0.27),Vector3(7,2.9,4.46),enamel,0.045)
	for side: float in [-1.0,1.0]:
		PropGeometry.box(tool,Vector3(side*2.95,1.45,-2.22),Vector3(1.10,2.9,0.56),enamel,0.025)
		PropGeometry.box(tool,Vector3(side*2.43,1.20,-2.24),Vector3(0.13,2.4,0.48),STEEL,0.02)
		# Side-wall rebates, enamel waist band and three continuous daylight panes.
		var n := Vector3.RIGHT*side
		for bay: int in range(3):
			var z := -1.36+bay*1.42
			window(tool,Vector3(3.505*side,1.86,z),Vector3.BACK,n,1.34,0.74)
		PropGeometry.box(tool,Vector3(3.507*side,0.58,0),Vector3(0.025,0.16,4.93),G.VERMILION,0.009)
		PropGeometry.box(tool,Vector3(3.505*side,0.17,0),Vector3(0.03,0.32,4.97),STEEL,0.01)
		PropGeometry.box(tool,Vector3(side*2.95,0.58,-2.507),Vector3(1.06,0.16,0.024),G.VERMILION,0.008)
	PropGeometry.box(tool,Vector3(0,1.20,-1.99),Vector3(4.82,2.40,0.055),Color("283939"),0.018)
	for slat: int in range(8):
		var y := 0.52+slat*0.234
		section(tool,-2.34,2.34,[Vector2(-2.31,y),Vector2(-2.26,y+0.042),Vector2(-2.26,y+0.233),Vector2(-2.31,y+0.233)],Color("849996"))
	for pane: int in range(5):
		window(tool,Vector3(-1.80+pane*0.90,1.91,-2.314),Vector3.RIGHT,Vector3.FORWARD,0.71,0.245)
	PropGeometry.box(tool,Vector3(0,2.67,-2.27),Vector3(7.02,0.48,0.49),STEEL,0.035)
	var badge := Vector3(2.09,2.49,-2.521)
	for slash: int in range(3):
		G.stripe(tool,badge,-1,-slash*0.24,0.12,0.32,0.14,G.VERMILION)
	G.zero(tool,Vector3(-2.78,2.49,-2.521),-1,0.21,0.34,G.PAPER)
	G.one(tool,Vector3(-3.06,2.49,-2.521),-1,0.34,G.PAPER)
	# The vertical face between two roof pitches admits light along the whole bay.
	for i: int in [0,2]:
		var a: Vector2 = GARAGE_ROOF[i]
		var b: Vector2 = GARAGE_ROOF[i+1]
		section(tool,-3.49,3.49,[Vector2(a.x,2.89),Vector2(b.x,2.89),b-Vector2(0,0.07),a-Vector2(0,0.07)],enamel)
		roof_panel(tool,3.64,a,b,Color("526766"),12)
	for i: int in range(8):
		window(tool,Vector3(-3.08+i*0.88,3.64,0.31),Vector3.RIGHT,Vector3.FORWARD,0.88,0.45)
	PropGeometry.box(tool,Vector3(0,0.20,2.503),Vector3(6.98,0.40,0.035),STEEL,0.018)
	for x: float in [-2.25,0,2.25]:
		window(tool,Vector3(x,1.88,2.506),Vector3.RIGHT,Vector3.BACK,1.84,0.66)

static func hut(tool: SurfaceTool) -> void:
	var cream := Color("e1d8b9")
	PropGeometry.box(tool,Vector3(0,0.13,0),Vector3(2.47,0.26,2.47),STEEL,0.05)
	PropGeometry.box(tool,Vector3(0,1.34,0),Vector3(2.38,2.22,2.38),TIMBER,0.025)
	for side: float in [-1.0,1.0]:
		for i: int in range(9):
			var pos := -1.07+i*0.266
			var shade := TIMBER.lightened(0.035*(i%3))
			PropGeometry.beam(tool,Vector3(pos,0.28,side*1.195),Vector3(pos,1.58,side*1.195),0.044,0.035,shade)
			PropGeometry.beam(tool,Vector3(side*1.195,0.28,pos),Vector3(side*1.195,1.58,pos),0.035,0.044,shade)
		for i: int in range(2):
			var p := -0.59+i*1.18
			window(tool,Vector3(side*1.197,2.18,p),Vector3.BACK,Vector3.RIGHT*side,1.18,1.05)
			window(tool,Vector3(p,2.18,side*1.197),Vector3.RIGHT,Vector3.BACK*side,1.18,1.05)
		PropGeometry.box(tool,Vector3(0,1.63,side*1.20),Vector3(2.47,0.09,0.12),cream,0.015)
		PropGeometry.box(tool,Vector3(side*1.20,1.63,0),Vector3(0.12,0.09,2.47),cream,0.015)
		for x: float in [-1.16,1.16]:
			PropGeometry.beam(tool,Vector3(x,2.68,side*1.16),Vector3(x,3.14-side*0.14,side*1.16),0.12,0.12,cream)
	# Solid fascia closes the observation ribbon under a projecting metal visor.
	section(tool,-1.22,1.22,[Vector2(-1.22,2.69),Vector2(1.22,2.69),Vector2(1.22,3.05),Vector2(-1.22,3.34)],cream)
	roof_panel(tool,1.40,HUT_ROOF[0],HUT_ROOF[1],Color("9e4633"),6)
	PropGeometry.box(tool,Vector3(0,0.94,1.214),Vector3(0.83,1.85,0.065),STEEL,0.025)
	window(tool,Vector3(0,1.54,1.25),Vector3.RIGHT,Vector3.BACK,0.62,0.44)
	PropGeometry.box(tool,Vector3(0,0.073,1.27),Vector3(0.95,0.146,0.24),Color("8c8b76"),0.025)
	# A marshalling station is identifiable from across the road by its
	# stored yellow and blue signal flags and a chequered panel.
	for i: int in range(2):
		var staff := Vector3(-0.48+i*0.31,1.04,-1.245)
		var tip := staff+Vector3(-0.20,0.53,-0.035)
		PropGeometry.beam(tool,staff,tip,0.027,0.027,STEEL)
		var flag_color := Color("eeb351") if i == 0 else Color("5197a0")
		var fly := tip+Vector3(0.17,-0.16,-0.035)
		PropGeometry.face(tool,[tip,fly,staff.lerp(tip,0.42)],flag_color,Vector3.FORWARD)
		PropGeometry.face(tool,[fly,fly+Vector3(0.08,-0.17,0.03),staff.lerp(tip,0.42)],flag_color.darkened(0.12),Vector3.FORWARD)
	PropGeometry.box(tool,Vector3(0.67,1.13,-1.222),Vector3(0.60,0.40,0.035),cream,0.015)
	for col: int in range(3):
		for row: int in range(2):
			if (col+row)%2 == 0:
				G.stripe(tool,Vector3(0.67,0.95+row*0.18,-1.243),-1,-0.27+col*0.18,0.18,0.18,0,STEEL)
