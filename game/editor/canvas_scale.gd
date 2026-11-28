extends RefCounted
## The ruler and the major grid lines share one distance in world metres.

const TARGET_LENGTH: float = 88.0
const RULE_INK := Color("edf4f4")
const RULER_PADDING: float = 9.0
static var _ruler_panel: StyleBoxFlat

static func interval_metres(pixels_per_metre: float) -> float:
	var target: float = TARGET_LENGTH / pixels_per_metre
	var decade: float = pow(10.0, floorf(log(target) / log(10.0)))
	var fraction: float = target / decade
	# Geometric midpoints choose the nearest 1, 2, 5 or 10 on a zoom scale.
	if fraction < sqrt(2.0): return decade
	if fraction < sqrt(10.0): return 2.0 * decade
	if fraction < sqrt(50.0): return 5.0 * decade
	return 10.0 * decade

static func draw_grid(canvas: Control, origin: Vector2, major_step: Vector2, ink: Color) -> void:
	var divisions: int = 5 if major_step.y >= 100.0 else 2
	var step: Vector2 = major_step / float(divisions)
	var major := Color(ink, 0.17)
	var minor := Color(ink, 0.065)
	for column: int in range(ceili(-origin.x / step.x), floori((canvas.size.x - origin.x) / step.x) + 1):
		var x: float = roundf(origin.x + column * step.x)
		canvas.draw_line(Vector2(x, 0), Vector2(x, canvas.size.y), major if column % divisions == 0 else minor)
	for row: int in range(ceili(-origin.y / step.y), floori((canvas.size.y - origin.y) / step.y) + 1):
		var y: float = roundf(origin.y + row * step.y)
		canvas.draw_line(Vector2(0, y), Vector2(canvas.size.x, y), major if row % divisions == 0 else minor)

static func ruler_rect(area: Rect2, length: float) -> Rect2:
	var extent := Vector2(length + 2.0 * RULER_PADDING, 33.0)
	if area.size.x < extent.x or area.size.y < extent.y: return Rect2()
	return Rect2((area.end - extent).floor(), extent)

static func draw_ruler(canvas: Control, area: Rect2, metres: float, length: float) -> void:
	var rect: Rect2 = ruler_rect(area,length)
	if not rect.has_area(): return
	if _ruler_panel == null:
		_ruler_panel = MenuStyle.box(Color(EditorStyle.SHELL, 0.88))
	canvas.draw_style_box(_ruler_panel, rect)
	var start := rect.position + Vector2(RULER_PADDING, 25)
	var end := start + Vector2(length, 0)
	canvas.draw_line(start, end, RULE_INK, 2.0)
	for tick: Vector2 in [start, end]:
		canvas.draw_line(tick - Vector2(0, 5), tick + Vector2(0, 1), RULE_INK, 2.0)
	var label: String = ("%d m" % roundi(metres)) if metres >= 1.0 else String.num(metres, 3) + " m"
	canvas.draw_string(EditorStyle.FONT, rect.position + Vector2(0, 16), label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 14, RULE_INK)
