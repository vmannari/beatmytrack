extends RefCounted
## Flat symbols used by the floating road and object controls.

const INK := Color("142331")
const WIDTH_FILL := Color("76ddeb")
const ROTATION_FILL := Color("f6bf69")
const DELETE_FILL := Color("c63e48")
const OBJECT_ADJUST_FILL := Color("f3c644")

static func draw_extent(target: CanvasItem, center: Vector2, axis: Vector2, reach: float, ink: Color, head: float = 3.0, stroke: float = 2.0) -> void:
	var normal: Vector2 = axis.orthogonal()
	target.draw_line(center-axis*reach,center+axis*reach,ink,stroke,true)
	for side: float in [-1.0,1.0]:
		var tip: Vector2 = center+axis*reach*side
		target.draw_polyline(PackedVector2Array([tip-axis*head*side+normal*head,tip,tip-axis*head*side-normal*head]),ink,stroke,true)

static func draw_rotation(target: CanvasItem, center: Vector2, ink: Color) -> void:
	target.draw_arc(center,10,-PI*0.8,PI*0.15,16,ink,2,true)
	var tip: Vector2 = center+Vector2.from_angle(PI*0.15)*10
	target.draw_polyline(PackedVector2Array([tip+Vector2(-5,-1),tip,tip+Vector2(1,-5)]),ink,2,true)

static func draw_turn(target: CanvasItem, center: Vector2, ink: Color) -> void:
	const REACH: float = 9.5
	const FINISH: float = PI * 0.08
	target.draw_arc(center,REACH,-PI*1.42,FINISH,24,ink,2.8,true)
	var normal: Vector2 = Vector2.from_angle(FINISH)
	var tangent := Vector2(-normal.y,normal.x)
	var arc_end: Vector2 = center+normal*REACH
	var tip: Vector2 = arc_end+tangent*1.8
	var base: Vector2 = tip-tangent*5.3
	target.draw_line(arc_end,tip,ink,2.8,true)
	target.draw_polyline(PackedVector2Array([base+normal*4.2,tip,base-normal*4.2]),ink,2.8,true)

static func draw_delete(target: CanvasItem, center: Vector2) -> void:
	target.draw_polyline(PackedVector2Array([center+Vector2(-9,-5),center+Vector2(-8,12),center+Vector2(8,12),center+Vector2(9,-5)]),Color.WHITE,3.5,true)
	target.draw_line(center+Vector2(-13,-8),center+Vector2(13,-8),Color.WHITE,3.5,true)
	target.draw_line(center+Vector2(-5,-13),center+Vector2(5,-13),Color.WHITE,3.5,true)
	for x: int in [-3,3]: target.draw_line(center+Vector2(x,-3),center+Vector2(x,7),Color.WHITE,2,true)
