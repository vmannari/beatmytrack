extends RefCounted
## A wind-thrown birch with buckled bark plates and a torn heartwood end.
const SIDES := 20
const LENGTHS := [-1.92,-1.55,-1.14,-0.68,-0.23,0.18,0.55,0.93,1.31,1.63,1.84]
const BARK := Color("c9c1a8")
const CAMBIUM := Color("9a6e4b")
const HEART := Color("b88d60")

static func center(x: float) -> Vector3:
	var t := (x+1.92)/3.76
	return Vector3(x,0.36-0.15*t+0.085*sin(t*PI),0.12*sin(4.7*t)-0.045)

static func shell(station: int, sector: int) -> Vector3:
	var j := posmod(sector,SIDES)
	var t := float(station)/(LENGTHS.size()-1)
	var angle := TAU*j/SIDES+0.13*sin(t*4.5)+0.028*sin(station*1.5+j)
	var radius := lerpf(0.37,0.22,t)*(1+0.07*sin(3*angle+t)+0.04*cos(5*angle-t))
	var point := center(LENGTHS[station])+Vector3(0,cos(angle),sin(angle))*radius
	point.x += 0.034*sin(j*2.47+station*3.1)
	if station == LENGTHS.size()-1:
		point.x += 0.12*pow(maxf(0,cos(3*angle+0.7)),4)+0.038*sin(5*angle)
	point.y = maxf(0.018,point.y)
	return point

static func build(tool: SurfaceTool) -> void:
	for i: int in range(LENGTHS.size()-1):
		for j: int in range(SIDES):
			var a := shell(i,j)
			var b := shell(i,j+1)
			var c := shell(i+1,j+1)
			var d := shell(i+1,j)
			var normal := (a+b)*0.5-center(LENGTHS[i])
			normal.x = 0
			normal = normal.normalized()
			var weather := 0.17+0.09*sin(j*1.21+i*0.43)
			var color := BARK.lerp(Color("676456"),weather+0.23*maxf(0,-normal.y))
			var stripped := i in [6,7,8] and j == 4
			var patch := 0.5+0.5*sin(i*3.91+j*6.71)
			var corners := [a,b,c,d]
			var coords := [Vector2(a.x,j),Vector2(b.x,j+1),Vector2(c.x,j+1),Vector2(d.x,j)]
			tool.set_uv2(Vector2.RIGHT)
			tool.set_smooth_group(-1)
			for k: int in [0,2,1,0,3,2]:
				var uv: Vector2 = coords[k]
				tool.set_uv(Vector2(uv.x,uv.y*TAU*0.30/SIDES))
				tool.set_color(color)
				tool.add_vertex(corners[k])
			tool.set_uv2(Vector2.ZERO)
			var u := 0.22+0.47*patch
			var p := a.lerp(d,u).lerp(b.lerp(c,u),0.15)
			var q := b.lerp(c,u+0.03)
			var lift := normal*0.005
			if stripped:
				var tongue := a.lerp(b,0.31+0.24*patch)
				var far := d.lerp(c,0.46+0.21*patch)
				PropGeometry.face(tool,[tongue+lift,far+lift,c.lerp(d,0.12)+lift,b.lerp(a,0.18)+lift],CAMBIUM,normal)
			if (i*7+j*3)%23 == 2 and normal.y > -0.4:
				var lip := p.lerp(q,0.50)+normal*0.032+Vector3.RIGHT*0.038
				PropGeometry.face(tool,[p+lift,lip,q+lift],BARK.lightened(0.07),normal)
				PropGeometry.face(tool,[p+lift,q+lift,lip-Vector3.RIGHT*0.008],CAMBIUM,-normal)
	for index: int in [0,LENGTHS.size()-1]:
		var side := -1.0 if index == 0 else 1.0
		var pith := center(LENGTHS[index])+Vector3(-0.035 if side>0 else 0.0,0.012,0.043)
		for j: int in range(SIDES):
			var a := shell(index,j)
			var b := shell(index,j+1)
			var normal := Vector3.RIGHT*side
			var last := 0.0
			for r: float in [0.31,0.36,0.59,0.63,0.82,0.86,0.94,1.0]:
				var tone := HEART if r in [0.36,0.63,0.86] else Color("d2ad78")
				if r == 1.0: tone = CAMBIUM
				if side > 0 and j%4 == 1: tone = tone.darkened(0.13)
				if last == 0:
					PropGeometry.face(tool,[pith,pith.lerp(a,r),pith.lerp(b,r)],tone,normal)
				else:
					PropGeometry.face(tool,[pith.lerp(a,last),pith.lerp(a,r),pith.lerp(b,r),pith.lerp(b,last)],tone,normal)
				last = r
	# An elbow with a broken fork and one low spur change the trunk outline.
	limb(tool,Vector3(-0.86,0.49,-0.14),Vector3(-0.67,0.68,-0.34),Vector3(-0.37,0.80,-0.45),0.118)
	limb(tool,Vector3(-0.66,0.67,-0.33),Vector3(-0.71,0.76,-0.36),Vector3(-0.68,0.91,-0.39),0.049)
	limb(tool,Vector3(0.66,0.40,0.20),Vector3(0.83,0.50,0.37),Vector3(1.08,0.48,0.45),0.09)

static func limb(tool: SurfaceTool, root: Vector3, elbow: Vector3, tip: Vector3, radius: float) -> void:
	PropGeometry.tube(tool,root,elbow,radius,radius*0.65,BARK.darkened(0.23),9)
	PropGeometry.tube(tool,elbow,tip,radius*0.65,radius*0.47,BARK.darkened(0.09),9)
	PropGeometry.tube(tool,tip,tip+(tip-elbow).normalized()*0.023,radius*0.47,radius*0.34,HEART,8)

static func snow(tool: SurfaceTool) -> void:
	# One asymmetric drift sits on the upper bark and tapers at both ends.
	for i: int in range(LENGTHS.size()-1):
		for j: int in range(-3,3):
			var corners: Array[Vector3] = []
			for pair: Vector2i in [Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j+1),Vector2i(i+1,j)]:
				var p := shell(pair.x,pair.y)
				var t := float(pair.x)/(LENGTHS.size()-1)
				var interior := sin(PI*t)*cos(pair.y*PI/6)
				p.y += 0.007+maxf(0,interior)*0.085
				corners.append(p)
			PropGeometry.face(tool,corners,Color("dce7eb"),Vector3.UP)
