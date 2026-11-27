extends RefCounted
## Each biome owns a complete edge section, load-bearing silhouette and
## approach treatment. Only the fitted road deck and clearance are shared.

const SECTION = preload("res://track/bridge_truss_bay.gd")

const CEDAR := Color("946747b2")
const CEDAR_EDGE := Color("ba8b5eb2")
const HEARTWOOD := Color("604736b2")
const IRON := Color("48565066")
const HARDWARE := Color("acada766")
const OXIDE := Color("853f3e66")
const BURGUNDY := Color("57303766")
const SNOW := Color("d8e1e74d")
const ICE_SHADOW := Color("aebfce4d")
const GRAPHITE := Color("333e5466")
const SILVER := Color("aebdcc66")
const BRONZE := Color("9d784966")
const LENS := Color("7bc3d826")
const AMBER_LENS := Color("deb47826")
const MARINE := Color("41666a66")
const PALE_MARINE := Color("78948f66")
const DARK_MARINE := Color("2e484e66")
const CONCRETE := Color("898c81")
const SANDSTONE := Color("bf9b70")
const SHALE := Color("947659")
const CORNICE := Color("d7b38b00")
const TERRACOTTA := Color("99644600")
const CUT_STONES: Array[Color] = [Color("cfa27a00"),Color("d7b48900"),Color("c49c7500"),Color("ddbd9600")]

static func append(tool: SurfaceTool, span: Dictionary, rails: Dictionary, style: String, steps: int, mouths: Dictionary) -> void:
	var left := SECTION.new(tool,span,-1.0,mouths,style == "desert")
	for side: float in [-1.0,1.0]:
		var section: SECTION = left if side < 0 else SECTION.new(tool,span,side,mouths,style == "desert")
		for run: Vector2 in rails[side]:
			_edge(section,section.stations(run,steps),style)
			var flat := Vector2(maxf(run.x,CreatorBridges.RAMP),minf(run.y,section.span_length-CreatorBridges.RAMP))
			if flat.y-flat.x >= 3.0: _structure(section,flat,style)
			_approaches(section,run,style)
	_soffit(left,steps,style)

static func _edge(s: SECTION, path: PackedVector2Array, style: String) -> void:
	match style:
		"pine":
			s.sweep(path,[Vector2(0,0.03),Vector2(0.11,0.11),Vector2(0.71,0.11),Vector2(0.71,-0.19),
				Vector2(0.60,-0.30),Vector2(0.25,-0.30),Vector2(0.25,-0.52),Vector2(0,-0.52)],
				[HEARTWOOD,CEDAR_EDGE,CEDAR,HEARTWOOD,IRON,HEARTWOOD,IRON,HEARTWOOD],true)
			s.sweep(path,[Vector2(0.08,0.64),Vector2(0.12,0.80),Vector2(0.62,0.80),
				Vector2(0.69,0.74),Vector2(0.65,0.61),Vector2(0.12,0.61)],
				[CEDAR,CEDAR_EDGE,CEDAR_EDGE,CEDAR,HEARTWOOD,HEARTWOOD],true)
			_posts(s,path[0].x,path[-1].x,2.18,0.72,0.22,0.39,0.35,CEDAR,IRON)
		"desert":
			s.sweep(path,[Vector2(0,0.02),Vector2(0.06,0.18),Vector2(0.07,0.60),Vector2(0.02,0.68),
				Vector2(0.10,0.78),Vector2(0.67,0.78),Vector2(0.74,0.70),Vector2(0.69,0.52),
				Vector2(0.70,-0.29),Vector2(0.55,-0.44),Vector2(0.42,-0.52),Vector2(0,-0.52)],
				[SHALE,SANDSTONE,SANDSTONE,CORNICE,CORNICE,CORNICE,SANDSTONE,SANDSTONE,TERRACOTTA,CORNICE,SHALE,SHALE],true)
		"night_city":
			s.sweep(path,[Vector2(0,0.018),Vector2(0.08,0.09),Vector2(0.63,0.09),Vector2(0.74,-0.08),
				Vector2(0.64,-0.34),Vector2(0.44,-0.49),Vector2(0.38,-0.52),Vector2(0,-0.52)],
				[GRAPHITE,SILVER,GRAPHITE,GRAPHITE,SILVER,BRONZE,GRAPHITE,GRAPHITE],true)
			s.sweep(path,[Vector2(0.09,0.69),Vector2(0.15,0.80),Vector2(0.21,0.80),Vector2(0.28,0.80),Vector2(0.47,0.80),
				Vector2(0.56,0.72),Vector2(0.49,0.63),Vector2(0.13,0.63)],
				[SILVER,SILVER,LENS,SILVER,GRAPHITE,GRAPHITE,GRAPHITE,GRAPHITE],true)
			_posts(s,path[0].x,path[-1].x,2.64,0.74,0.12,0.34,0.22,SILVER,GRAPHITE)
		"winter":
			s.sweep(path,[Vector2(0,0.02),Vector2(0.16,0.15),Vector2(0.13,0.58),Vector2(0.09,0.68),
				Vector2(0.15,0.73),Vector2(0.63,0.73),Vector2(0.70,0.64),Vector2(0.59,0.57),
				Vector2(0.71,-0.12),Vector2(0.61,-0.31),Vector2(0.38,-0.52),Vector2(0,-0.52)],
				[CONCRETE,BURGUNDY,OXIDE,ICE_SHADOW,SNOW,ICE_SHADOW,OXIDE,BURGUNDY,OXIDE,CONCRETE,CONCRETE,CONCRETE],true)
		"storm":
			s.sweep(path,[Vector2(0,0.02),Vector2(0.095,0.11),Vector2(0.13,0.68),Vector2(0.18,0.80),
				Vector2(0.60,0.80),Vector2(0.69,0.73),Vector2(0.64,0.64),Vector2(0.28,0.64),
				Vector2(0.29,0.15),Vector2(0.75,0.13),Vector2(0.73,-0.22),Vector2(0.69,-0.37),
				Vector2(0.56,-0.52),Vector2(0,-0.52)],
				[DARK_MARINE,DARK_MARINE,MARINE,PALE_MARINE,MARINE,DARK_MARINE,DARK_MARINE,DARK_MARINE,
				MARINE,PALE_MARINE,MARINE,DARK_MARINE,GRAPHITE,GRAPHITE],true)
			_posts(s,path[0].x,path[-1].x,2.85,0.78,0.20,0.50,0.19,DARK_MARINE,PALE_MARINE)

static func _posts(s: SECTION, a: float, b: float, spacing: float, height: float, width: float, depth: float, thickness: float, color: Color, shoe: Color) -> void:
	var count: int = maxi(1,ceili((b-a)/spacing))
	for i: int in range(count):
		var x: float = lerpf(a,b,(i+0.5)/count)
		var radius: float = minf(width*0.5,(b-a)/(count*2.1))
		s.block(x-radius,x+radius,0.08,height,depth-thickness*0.5,depth+thickness*0.5,color)
		s.block(x-radius,x+radius,0.09,0.21,depth-thickness*0.54,depth+thickness*0.54,shoe)

static func _structure(s: SECTION, flat: Vector2, style: String) -> void:
	var spacing: float = {"pine":15.5,"desert":7.8,"night_city":38.0,"winter":9.2,"storm":30.0}[style]
	var bays: int = maxi(1,roundi((flat.y-flat.x)/spacing))
	if style == "desert" and bays > 2 and bays%2 == 0: bays -= 1
	var center: int = bays/2
	var crown_extra: float = 0.50 if style == "desert" and bays%2 == 1 and bays > 1 else 0.0
	for i: int in range(bays):
		var a: float = lerpf(flat.x,flat.y,(i+(crown_extra if i > center else 0.0))/(bays+crown_extra))
		var b: float = lerpf(flat.x,flat.y,(i+1+(crown_extra if i >= center else 0.0))/(bays+crown_extra))
		match style:
			"pine": _timber(s,a,b)
			"desert": _arcade(s,a,b,i)
			"night_city": _stays(s,a,b)
			"winter": _snow_screen(s,a,b)
			"storm": _arch(s,a,b)

static func _timber(s: SECTION, a: float, b: float) -> void:
	var length: float = b-a
	var rise: float = minf(2.65,length*0.22)
	var feet := PackedVector2Array([Vector2(a+0.23,0.18),Vector2(lerpf(a,b,0.5),0.21),Vector2(b-0.23,0.18)])
	var crowns := PackedVector2Array([Vector2(lerpf(a,b,0.21),0.83+rise),Vector2(lerpf(a,b,0.79),0.83+rise)])
	for i: int in range(2):
		var lo: Vector2 = feet[i]
		var hi: Vector2 = crowns[i]
		var next: Vector2 = feet[i+1]
		s.member(lo,hi,0.34,0.46,0.43,CEDAR,0.27)
		s.member(next,hi,0.29,0.46,0.39,HEARTWOOD,0.25)
		s.member(Vector2(hi.x,0.68),hi,0.17,0.44,0.22,CEDAR_EDGE)
		_joint(s,hi-Vector2(0,0.09),0.23,IRON)
	for joint: Vector2 in feet:
		s.block(joint.x-0.16,joint.x+0.16,0.10,0.55,0.195,0.71,IRON)
	s.member(crowns[0],crowns[1],0.42,0.46,0.47,CEDAR_EDGE,0.37)
	s.member(crowns[0]+Vector2(0,0.22),crowns[1]+Vector2(0,0.22),0.064,0.46,0.50,HEARTWOOD)
	for direction: float in [-1.0,1.0]:
		s.rivet(feet[1]+Vector2(0.09*direction,0.16),0.193,0.044,HARDWARE)

static func _joint(s: SECTION, center: Vector2, radius: float, pigment: Color) -> void:
	var panel := PackedVector2Array()
	for v: Vector2 in [Vector2(-1,0),Vector2(-0.44,-0.63),Vector2(0.46,-0.58),Vector2(1,0),Vector2(0.46,0.70),Vector2(-0.44,0.64)]:
		panel.append(center+v*radius)
	s.prism(panel,0.204,0.263,pigment)
	for sign_x: float in [-1.0,1.0]:
		s.rivet(center+Vector2(sign_x*radius*0.48,0),0.202,0.043,HARDWARE)

static func _arcade(s: SECTION, a: float, b: float, bay: int) -> void:
	var width: float = b-a
	var pier: float = minf(width*0.15,0.58)
	var middle: float = (a+b)*0.5
	var opening: float = width*0.5-pier
	var spring: float = 1.36
	var rise: float = minf(1.59,opening*0.83)
	var radius: float = (opening*opening+rise*rise)/(2.0*rise)
	var angle: float = asin(opening/radius)
	var center := Vector2(middle,spring+rise-radius)
	var crown: float = spring+rise+0.43
	var count: int = 11
	for i: int in range(count):
		var t: float = lerpf(-angle,angle,float(i)/count)
		var next_t: float = lerpf(-angle,angle,float(i+1)/count)
		var low_a: Vector2 = center+Vector2(sin(t),cos(t))*radius
		var low_b: Vector2 = center+Vector2(sin(next_t),cos(next_t))*radius
		s.prism(PackedVector2Array([low_a,low_b,Vector2(low_b.x,crown),Vector2(low_a.x,crown)]),0.18,0.61,SANDSTONE)
		var key: bool = i == count/2
		var edge: float = 0.017 if key else 0.008
		var unit_a := Vector2(sin(t+edge),cos(t+edge))
		var unit_b := Vector2(sin(next_t-edge),cos(next_t-edge))
		var near: float = radius-0.045
		var far: float = radius+(0.35 if key else 0.24)
		s.prism(PackedVector2Array([center+unit_a*near,center+unit_b*near,center+unit_b*far,center+unit_a*far]),
			0.075 if key else 0.115,0.714 if key else 0.68,CUT_STONES[(i*7+bay*3)%CUT_STONES.size()])
	for end: float in [a,b]:
		var sign_u: float = 1.0 if end == a else -1.0
		var edge: float = end+sign_u*0.012
		var inner: float = end+sign_u*(pier+0.11)
		var x0: float = minf(edge,inner)
		var x1: float = maxf(edge,inner)
		s.block(x0,x1,0.74,crown,0.16,0.64,SANDSTONE)
		s.block(x0,x1,0.77,0.94,0.035,0.736,CORNICE)
		s.block(x0,x1,spring-0.15,spring+0.045,0.058,0.727,CORNICE)
		s.block(x0,x1,0.94,spring-0.15,0.087,0.694,SHALE)
	s.block(a+0.007,b-0.007,crown-0.03,crown+0.10,0.12,0.66,TERRACOTTA)
	s.sweep(PackedVector2Array([Vector2(a+0.01,0),Vector2(b-0.01,0)]),[
		Vector2(0.073,crown+0.10),Vector2(0.073,crown+0.20),Vector2(0.128,crown+0.25),Vector2(0.654,crown+0.25),
		Vector2(0.722,crown+0.20),Vector2(0.722,crown+0.10)],[CORNICE])

static func _stays(s: SECTION, a: float, b: float) -> void:
	var width: float = b-a
	var height: float = minf(4.7,minf(width*0.25,s.half_width*0.92))
	var foot := Vector2(lerpf(a,b,0.36 if s.side < 0.0 else 0.64),0.27)
	var rake: float = minf(width*0.15,2.9)*s.side
	var apex := foot+Vector2(rake,height)
	var heel := foot-Vector2(rake*0.75,0)
	var shoulder: Vector2 = foot.lerp(apex,0.74)
	s.member(foot,apex,0.88,0.46,0.51,SILVER,0.28)
	s.member(heel,shoulder,0.52,0.46,0.47,GRAPHITE,0.25)
	s.member(foot.lerp(apex,0.46),apex-Vector2(0,0.12),0.16,0.192,0.04,BRONZE,0.07)
	s.member(apex-Vector2(0,0.28),apex,0.107,0.167,0.035,LENS)
	for base: Vector2 in [foot,heel]:
		s.block(base.x-0.32,base.x+0.32,0.08,0.55,0.16,0.739,GRAPHITE)
	var cables: int = clampi(roundi(width/5.0),2,6)
	for i: int in range(cables):
		var t: float = float(i)/cables
		for end: float in [a+0.22,b-0.22]:
			var anchor := Vector2(lerpf(end,foot.x,t*0.74),0.82)
			var mount: Vector2 = apex.lerp(shoulder,t*0.91)
			var start: Vector3 = s.point(anchor,0.40)
			var finish: Vector3 = s.point(mount,0.41)
			var sleeve: Vector3 = start.move_toward(finish,0.35)
			PropGeometry.tube(s.tool,start,sleeve,0.088,0.054,BRONZE,6)
			PropGeometry.tube(s.tool,sleeve,finish,0.037,0.037,SILVER,6)

static func _snow_screen(s: SECTION, a: float, b: float) -> void:
	var span: float = b-a
	var peak := Vector2((a+b)*0.5,0.73+minf(3.55,span*0.43))
	var feet := PackedVector2Array([Vector2(a+0.26,0.36),Vector2(b-0.26,0.36)])
	for foot: Vector2 in feet:
		s.member(foot,peak,0.43,0.49,0.40,OXIDE,0.28)
		var slope: Vector2 = (peak-foot).normalized().orthogonal()
		if slope.y < 0.0: slope = -slope
		# Drifts overhang the uphill flange, leaving red steel on the inner face.
		var snow_start: Vector2 = foot.lerp(peak,0.24)+slope*0.21
		var snow_end: Vector2 = peak+slope*0.14
		s.member(snow_start,snow_end,0.088,0.485,0.46,SNOW,0.11)
		s.block(foot.x-0.17,foot.x+0.17,0.18,0.63,0.242,0.738,BURGUNDY)
	var left: Vector2 = feet[0].lerp(peak,0.43)
	var right: Vector2 = feet[1].lerp(peak,0.43)
	s.member(left,right,0.24,0.49,0.37,OXIDE)
	s.member(left+Vector2(0,0.13),right+Vector2(0,0.13),0.075,0.49,0.42,ICE_SHADOW)
	var base := Vector2(peak.x,0.55)
	s.member(base,peak-Vector2(0,0.06),0.18,0.483,0.28,BURGUNDY)
	for join: Vector2 in [left,right]:
		s.member(join,base,0.13,0.484,0.20,OXIDE)
	_joint(s,peak-Vector2(0,0.14),0.19,BURGUNDY)

static func _arch(s: SECTION, a: float, b: float) -> void:
	var length: float = b-a
	var rise: float = minf(3.8,minf(length*0.205,s.half_width*0.85))
	var stations: int = clampi(ceili(length/1.8),8,28)
	var arch := PackedVector2Array()
	for i: int in range(stations+1):
		var t: float = float(i)/stations
		arch.append(Vector2(lerpf(a+0.21,b-0.21,t),0.54+4.0*rise*t*(1.0-t)))
	s.sweep(arch,[Vector2(0.12,-0.21),Vector2(0.18,-0.27),Vector2(0.66,-0.27),Vector2(0.724,-0.21),
		Vector2(0.724,0.16),Vector2(0.647,0.275),Vector2(0.199,0.275),Vector2(0.12,0.19)],
		[DARK_MARINE,DARK_MARINE,MARINE,MARINE,PALE_MARINE,PALE_MARINE,MARINE,MARINE],true)
	var hangers: int = clampi(roundi(length/2.35),3,13)
	for i: int in range(1,hangers):
		var t: float = float(i)/hangers
		var x: float = lerpf(a+0.21,b-0.21,t)
		var flow: float = minf(length*0.068,1.07)*(1.0 if i%2 == 0 else -1.0)
		var roof := Vector2(x,0.48+4.0*rise*t*(1.0-t))
		var toe := Vector2(clampf(x+flow,a+0.17,b-0.17),0.38)
		s.member(toe,roof,0.102,0.42,0.16,HARDWARE)
		s.member(toe,toe.lerp(roof,0.19),0.18,0.42,0.26,MARINE)
	for x: float in [a+0.21,b-0.21]:
		s.block(x-0.20,x+0.20,-0.17,0.75,0.10,0.742,DARK_MARINE)
		s.rivet(Vector2(x,0.43),0.097,0.069,BRONZE)
	for i: int in range(1,4):
		var index: int = roundi(stations*i/4.0)
		var joint: Vector2 = arch[index]
		s.sweep(arch.slice(index-1,index+2),[Vector2(0.093,-0.14),Vector2(0.12,-0.14),
			Vector2(0.12,0.14),Vector2(0.093,0.14)],[DARK_MARINE],true)
		for y: float in [-0.085,0.085]: s.rivet(joint+Vector2(0,y),0.093,0.044,HARDWARE)

static func _approaches(s: SECTION, run: Vector2, style: String) -> void:
	for end: float in [0.0,s.span_length]:
		var dir: float = 1.0 if end == 0.0 else -1.0
		var center: float = end+dir*0.48
		if center-0.21 >= run.x and center+0.21 <= run.y:
			match style:
				"pine": s.block(center-0.20,center+0.20,0.08,0.92,0.07,0.71,CEDAR)
				"desert": s.block(center-0.21,center+0.21,0.01,0.98,0.022,0.745,SANDSTONE)
				"night_city": s.block(center-0.13,center+0.13,0.09,0.79,0.09,0.51,GRAPHITE)
				"winter": s.block(center-0.16,center+0.16,-0.11,0.83,0.10,0.72,OXIDE)
				"storm": s.block(center-0.19,center+0.19,-0.09,0.87,0.093,0.71,DARK_MARINE)
			if style in ["pine","winter","storm"]: s.rivet(Vector2(center,0.63),0.072 if style == "pine" else 0.09,0.069,AMBER_LENS)
		var a: float = minf(end+dir*2.22,end+dir*4.38)
		var b: float = maxf(end+dir*2.22,end+dir*4.38)
		if a < run.x or b > run.y: continue
		var heel: Color = {"pine":CONCRETE,"desert":SHALE,"night_city":GRAPHITE,"winter":CONCRETE,"storm":DARK_MARINE}[style]
		# These bearing walls are entirely within the blocked portion of the ramps.
		var stations: PackedVector2Array = s.stations(Vector2(a,b),ceili(s.span_length/0.5))
		for i: int in range(stations.size()-1):
			var low_a: Vector3 = s.point(stations[i]-Vector2(0,0.50),0.32)
			var low_b: Vector3 = s.point(stations[i+1]-Vector2(0,0.50),0.32)
			var foot_a := Vector3(low_a.x,-0.06,low_a.z)
			var foot_b := Vector3(low_b.x,-0.06,low_b.z)
			s.face([foot_a,foot_b,low_b,low_a],s.across*s.side,heel)
			if i == (stations.size()-2 if dir > 0.0 else 0):
				var top: Vector3 = low_b if dir > 0.0 else low_a
				var base: Vector3 = foot_b if dir > 0.0 else foot_a
				var across_span: Vector3 = s.across*s.side*(s.half_width+0.32)
				s.face([base,base-across_span,top-across_span,top],s.forward*dir,heel.darkened(0.08))

static func _soffit(s: SECTION, steps: int, style: String) -> void:
	var color: Color = {"pine":HEARTWOOD,"desert":SHALE,"night_city":GRAPHITE,"winter":CONCRETE,"storm":DARK_MARINE}[style]
	var stations: PackedVector2Array = s.stations(Vector2(0,s.span_length),steps)
	for i: int in range(stations.size()-1):
		var a: Vector2 = stations[i]-Vector2(0,0.52)
		var b: Vector2 = stations[i+1]-Vector2(0,0.52)
		s.face([s.point(a,0),s.point(b,0),s.point(b,-2.0*s.half_width),s.point(a,-2.0*s.half_width)],Vector3.DOWN,color)
