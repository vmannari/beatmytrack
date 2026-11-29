extends RefCounted
## Compressed straw flakes. The bands pinch the cross-section at each tie,
## and the same folded surfaces carry the streaks through the damage states.
const HONEY := Color("bb9557")
const CUT := Color("d3b477")
const CORD := Color("71674d")
# Z/Y around a flake of pressed straw, measured from the ground.
const PROFILE := [Vector2(-0.42,0.025),Vector2(-0.55,0.12),Vector2(-0.58,0.37),
	Vector2(-0.57,0.72),Vector2(-0.49,0.90),Vector2(-0.28,0.965),Vector2(0.17,0.98),
	Vector2(0.46,0.92),Vector2(0.57,0.75),Vector2(0.58,0.36),Vector2(0.54,0.13),Vector2(0.42,0.025)]

static func sculpt(tool: SurfaceTool, phase: int) -> void:
	if phase == 2:
		for i: int in range(3):
			_flake(tool,-0.94+i*0.64,0.58,0.73+0.12*(i%2),phase,i)
	else:
		_flake(tool,-0.96,1.92,1.0 if phase == 0 else 0.89,phase,0)

static func _flake(tool: SurfaceTool, start: float, length: float, height: float, phase: int, seed_index: int) -> void:
	var rings: Array = []
	var count := 12 if phase < 2 else 4
	for i: int in range(count+1):
		var ring: Array[Vector3] = []
		var u := float(i)/count
		var bound := phase < 2 and i in [3,9]
		var squeeze := 0.94 if bound else 1.0
		for j: int in range(PROFILE.size()):
			var p: Vector2 = PROFILE[j]
			var noise := sin(i*4.13+j*7.31+seed_index*2.68)
			var end_wave := (0.032+0.024*phase)*noise if i in [0,count] else 0.012*noise
			var y := p.y*height*squeeze
			if p.y > 0.1: y += noise*(0.013+phase*0.014)
			ring.append(Vector3(start+length*u+end_wave,y,p.x*(squeeze+0.028*noise)+seed_index*0.022))
		rings.append(ring)
		if bound and (phase == 0 or i == 3):
			for j: int in range(ring.size()-1):
				var a: Vector3 = ring[j]
				var b: Vector3 = ring[j+1]
				var n := Vector3(0,(a.y+b.y)*0.5-0.45*height,(a.z+b.z)*0.5).normalized()
				var dx := Vector3.RIGHT*0.012
				PropGeometry.face(tool,[a-dx+n*0.013,b-dx+n*0.013,b+dx+n*0.013,a+dx+n*0.013],CORD,n)
	for i: int in range(count):
		for j: int in range(PROFILE.size()):
			var next := (j+1)%PROFILE.size()
			var a: Vector3 = rings[i][j]
			var b: Vector3 = rings[i+1][j]
			var c: Vector3 = rings[i+1][next]
			var d: Vector3 = rings[i][next]
			var n := (d-a).cross(b-a).normalized()
			if n.dot((a+d)*0.5-Vector3(a.x,height*0.5,0)) < 0: n = -n
			var tone := HONEY.lerp(CUT,0.30+0.14*sin(4.1*i+1.3*j))
			PropGeometry.face(tool,[a,b,c,d],tone,n)
			if next == 0: continue
			# Narrow, tapering blades follow the surface between adjacent flakes.
			for blade: int in range(3):
				var t := 0.17+blade*0.29+0.06*sin(i+j*5.2)
				var root := a.lerp(b,0.12+0.11*cos(j)).lerp(d.lerp(c,0.12+0.11*cos(j)),t)
				var tip := b.lerp(c,clampf(t+0.20*sin(i*2.3+j),0.03,0.98))
				var mid := root.lerp(tip,0.58)+(d-a)*0.060
				PropGeometry.face(tool,[root+n*0.004,mid+n*0.006,tip+n*0.004],tone.lightened(0.15) if blade%2 == 0 else tone.darkened(0.20),n)
	for i: int in [0,count]:
		var cap: Array = rings[i]
		var n := Vector3.LEFT if i == 0 else Vector3.RIGHT
		var center := Vector3(start if i == 0 else start+length,height*0.48,seed_index*0.022)
		center += n*0.028
		for j: int in range(cap.size()):
			var a: Vector3 = cap[j]
			var b: Vector3 = cap[(j+1)%cap.size()]
			PropGeometry.face(tool,[center,a,b],CUT.darkened(0.025*(j%3)),n)
			for k: int in range(3):
				var p := center.lerp(a,0.24+k*0.22)
				var q := center.lerp(b,0.34+k*0.21)
				PropGeometry.face(tool,[p+n*0.004,q+n*0.004,q.lerp(center,0.05)+n*0.004],HONEY,n)
