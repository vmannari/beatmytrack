extends RefCounted
## Original vertex-painted race graphics. Local X runs to the viewer's right.
const INK := Color("233438")
const PAPER := Color("f0e5cb")
const VERMILION := Color("c84b30")

static func patch(tool: SurfaceTool, origin: Vector3, side: float, points: Array, color: Color) -> void:
	var corners: Array[Vector3] = []
	for p: Vector2 in points:
		corners.append(origin + Vector3(p.x * side, p.y, 0))
	PropGeometry.face(tool, corners, color, Vector3.BACK * side)

static func stripe(tool: SurfaceTool, origin: Vector3, side: float, x: float, width: float, height: float, rake: float, color: Color) -> void:
	patch(tool, origin, side, [Vector2(x,0), Vector2(x+width,0), Vector2(x+width+rake,height), Vector2(x+rake,height)], color)

## The counters are actual openings through to the sign enamel.
static func zero(tool: SurfaceTool, origin: Vector3, side: float, width: float, height: float, color: Color) -> void:
	const OUTLINE := [Vector2(0.16,0),Vector2(0.82,0),Vector2(1,0.14),Vector2(1,0.86),
		Vector2(0.84,1),Vector2(0.18,1),Vector2(0,0.86),Vector2(0,0.14)]
	var size := Vector2(width,height)
	for i: int in range(8):
		var a: Vector2 = OUTLINE[i]
		var b: Vector2 = OUTLINE[(i+1)%8]
		var c := Vector2(0.5,0.5)+(b-Vector2(0.5,0.5))*Vector2(0.43,0.67)
		var d := Vector2(0.5,0.5)+(a-Vector2(0.5,0.5))*Vector2(0.43,0.67)
		patch(tool,origin,side,[a*size,b*size,c*size,d*size],color)

static func one(tool: SurfaceTool, origin: Vector3, side: float, height: float, color: Color) -> void:
	stripe(tool,origin,side,0.12*height,0.18*height,height,0,color)
	patch(tool,origin,side,[Vector2(0,0.71)*height,Vector2(0,0.88)*height,
		Vector2(0.12,1)*height,Vector2(0.12,0.81)*height],color)
