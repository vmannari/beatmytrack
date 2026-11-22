extends RefCounted
## Read the existing numeric gate schema only for the matching simulation build.
const FORMAT = preload("res://race/checkpoint_layout_artifact.gd")
const CACHE = preload("res://race/checkpoint_layout_cache.gd")
const ROOT: String = "res://race/baked_worlds/"

static func restore(track: NativeTrack) -> bool:
	if not track._race_gates.is_empty(): return false
	var versions: Array = [RaceRules.KEY,TrackSession.NOTICE_LAYOUT_VERSION,RaceRules.CHECKPOINT_LAYOUT_VERSION]
	var name: String = ROOT+track.compiled_content_hash+".gates.res"
	if not ResourceLoader.exists(name): return false
	var data: Resource = ResourceLoader.load(name,"",ResourceLoader.CACHE_MODE_IGNORE)
	if data == null or data.get_meta("platform","") != OS.get_name()+"/"+Engine.get_architecture_name(): return false
	var key: String = CACHE.key_for(track,versions,true)
	if key.is_empty() or data.get_meta("identity","") != key: return false
	var decoded: Dictionary = FORMAT.new().decode(data.get_meta("payload",PackedByteArray()),track,versions)
	if decoded.is_empty(): return false
	track._race_gates = decoded
	return true
