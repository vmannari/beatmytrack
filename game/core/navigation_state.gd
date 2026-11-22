extends RefCounted
## Shared menu position and selection, independent of page/control lifetimes.
var screen: String = "tracks"
var generation: int = 0
var selected_track: NativeTrack
var browser: Dictionary = {}
var draft_return: String = "biome"
var pending_notice: String = ""
var race_area: String = "rivalry"

var queued_track_link: String = ""
