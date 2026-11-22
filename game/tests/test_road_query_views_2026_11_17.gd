extends "res://tests/test_native_road_views.gd"
## Include this follow-up in the independently controlled scalar/native views.
func raw_packet(track: NativeTrack, theme: String) -> Dictionary:
	ACCEL.queries_enabled = ACCEL.roads_enabled
	return await super.raw_packet(track,theme)
