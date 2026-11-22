extends RefCounted
## Active attempt ownership. Heavy driving resources are installed after loading feedback.
signal work_policy_changed
var game: Node
var loading: CanvasLayer
var ticket: Dictionary = {}
var result_game_id: int = 0
var starting: bool = false:
	set(value):
		if starting == value: return
		starting = value
		work_policy_changed.emit()

var returning_to_editor: bool = false

var practice_editor: Dictionary = {}

var telemetry_finished: bool = false

var telemetry_started: bool = false

var profile_enabled: bool = false

var touch_scale: float = 1.0

var left_handed: bool = false
