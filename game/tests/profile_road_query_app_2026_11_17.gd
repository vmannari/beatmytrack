extends "res://tests/profile_loading_fixes.gd"
## Same actual App observer; choose this follow-up's feature after startup and
## fixture compilation, before either timed race-entry request.
var query_mode_selected: bool = false
func counter(path: String, name: String) -> int:
	if not query_mode_selected:
		load("res://track/geometry_acceleration.gd").queries_enabled = not "--queries-disabled" in OS.get_cmdline_user_args()
		query_mode_selected = true
	return super.counter(path,name)
