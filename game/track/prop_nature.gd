class_name PropNature
extends RefCounted
## Authored deterministic silhouettes and broad leaf/stone planes, no alpha cards.
const LEAVES = preload("res://track/leaf_geometry.gd")
const OUTCROP = preload("res://track/outcrop_geometry.gd")
const STONES: Array[String] = ["rock","boulder","pebbles","slate","cliff"]

static func append(tool: SurfaceTool, kit: Node, kind: String, center: Vector3, scale: float, turn: float, optimize: bool = true) -> bool:
	if kind not in STONES and kind not in ["broadleaf","bush","grass_clump","flowers","log"]: return false
	var local: SurfaceTool = PropGeometry.model(0.045 if optimize else -1.0)
	var leaf: Color = TrackTheme.foliage(kit.theme_id)
	match kind:
		"broadleaf": LEAVES.broadleaf(local,leaf)
		"bush": LEAVES.shrub(local,leaf)
		"grass_clump","flowers": LEAVES.meadow(local,leaf,kind == "flowers")
		"log": _log(local)
		_: OUTCROP.build(local,kind,kit.theme_id)
	PropGeometry.append_transformed(tool,local,center,scale,turn)
	return true

static func _log(tool: SurfaceTool) -> void:
	const SEGMENTS: int = 14
	const PITH_Y: float = 0.40
	var rings: Array = []
	for station: int in range(6):
		var t: float = station/5.0
		var ring: Array[Vector3] = []
		for i: int in range(SEGMENTS):
			var a: float = TAU*i/SEGMENTS+0.08*sin(t*4.8)
			var radius: float = lerpf(0.39,0.295,t)+0.025*sin(i*2.1+t*2.0)
			var x: float = lerpf(-1.97,1.97,t)+0.035*sin(i*1.81+station*1.32)
			ring.append(Vector3(x,PITH_Y+cos(a)*radius-0.065*t,sin(a)*radius+0.043*sin(t*4.0)))
		rings.append(ring)
	for station: int in range(rings.size()-1):
		for i: int in range(SEGMENTS):
			var next: int = (i+1)%SEGMENTS
			var a: Vector3 = rings[station][i]
			var b: Vector3 = rings[station][next]
			var c: Vector3 = rings[station+1][next]
			var d: Vector3 = rings[station+1][i]
			var outward := Vector3(0,(a.y+b.y)*0.5-PITH_Y,(a.z+b.z)*0.5).normalized()
			var ridge: Vector3 = a.lerp(b,0.44+0.12*sin(i+station))+outward*0.017
			var end: Vector3 = d.lerp(c,0.44+0.12*sin(i+station+1))+outward*0.017
			var bark: Color = Color("725941").darkened(0.055*(i%4))
			if station in [2,3] and i in [1,2,3]: bark = Color("af8d65")
			PropGeometry.face(tool,[a,ridge,end,d],bark,outward)
			PropGeometry.face(tool,[ridge,b,c,end],bark.darkened(0.14),outward)
	var ends: Array = [rings.front(),rings.back()]
	# Growth rings are bands of the cut face. There are no raised rims to
	# cast little shadows or shimmer as the camera moves away.
	var radii: Array[float] = [0.35,0.41,0.65,0.71,0.87,0.92,1.0]
	var colors: Array[Color] = [Color("b49266"),Color("967451"),Color("bda579"),Color("a08058"),Color("c4a77b"),Color("a78c62"),Color("6e5844")]
	for end: int in range(2):
		var side: float = -1.0 if end == 0 else 1.0
		var pith := Vector3(side*1.97,PITH_Y+0.017-0.065*end,-0.025)
		for i: int in range(SEGMENTS):
			var next: int = (i+1)%SEGMENTS
			var a: Vector3 = ends[end][i]
			var b: Vector3 = ends[end][next]
			PropGeometry.face(tool,[pith,pith.lerp(a,radii[0]),pith.lerp(b,radii[0])],colors[0],Vector3.RIGHT*side)
			for row: int in range(1,radii.size()):
				var inner: float = radii[row-1]
				var outer: float = radii[row]
				var shade: Color = colors[row].darkened(0.10 if i == 5 and row >= 4 else 0.0)
				PropGeometry.face(tool,[pith.lerp(a,inner),pith.lerp(a,outer),pith.lerp(b,outer),pith.lerp(b,inner)],shade,Vector3.RIGHT*side)
	for i: int in range(3):
		var x: float = [-1.06,0.18,1.09][i]
		var z: float = -1.0 if i%2 == 0 else 1.0
		var base := Vector3(x,0.55,z*0.17)
		var joint: Vector3 = base+Vector3(0.19,0.15,z*0.06)
		var end: Vector3 = joint+Vector3(0.12,0.09,z*0.08)
		PropGeometry.tube(tool,base,joint,0.11,0.068,Color("65513f"),7)
		PropGeometry.tube(tool,joint,end,0.070,0.046,Color("786043"),7)
		PropGeometry.tube(tool,end,end+(end-joint).normalized()*0.010,0.045,0.041,Color("b99663"),7)
