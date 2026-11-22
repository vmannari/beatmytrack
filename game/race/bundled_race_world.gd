extends RefCounted
## Install authored race scenery from the application package.
const CATALOG = preload("res://race/bundled_world_catalog.gd")
const ARTIFACT = preload("res://track/prepared_world_artifact.gd")
const VARIANT = preload("res://race/bundled_world_variant.gd")
const READS = preload("res://race/bundled_world_request.gd")
const ROOT: String = "res://race/baked_worlds/"
const VISUAL_VERSION: String = CATALOG.VISUAL
const PROP_VERSION: String = CATALOG.PROPS
const CONTACT_VERSION: String = CATALOG.CONTACT
const ENGINE_HASH: String = CATALOG.ENGINE

static var qualified_sources: Variant

static func sources_current() -> bool:
	if qualified_sources != null: return qualified_sources
	if OS.has_feature("template") or not FileAccess.file_exists("res://track/native_track_visual.gd"):
		var identity: Script = load("res://core/build_identity.gd")
		qualified_sources = identity != null and identity.get_script_constant_map().get("RACE_WORLD_SOURCE_SHA256","") == CATALOG.SOURCE_HASH
		return qualified_sources
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	for relative: String in CATALOG.SOURCE_FILES:
		var path: String = "res://"+relative
		if not FileAccess.file_exists(path):
			qualified_sources = false
			return false
		var checksum: String
		if path.get_extension() in ["png","webp","res","dll","so"]:
			checksum = FileAccess.get_sha256(path)
		else:
			checksum = FileAccess.get_file_as_string(path).trim_prefix("\ufeff").replace("\r\n","\n").sha256_text()
		hash.update((relative+"\n"+checksum+"\n").to_utf8_buffer())
	qualified_sources = hash.finish().hex_encode() == CATALOG.SOURCE_HASH
	return qualified_sources

static func native_renderer() -> String:
	if DisplayServer.get_name() == "headless" or OS.has_feature("double") or Engine.get_version_info().hash != ENGINE_HASH: return ""
	var method: String = RenderingServer.get_current_rendering_method()
	return method if method in ["gl_compatibility","mobile"] else ""

static func renderer() -> String:
	var method: String = native_renderer()
	return method if not method.is_empty() and sources_current() else ""

static func renderer_for_track(track: NativeTrack) -> String:
	return renderer() if track != null and CATALOG.TRACKS.has(track.compiled_content_hash) else ""

static func available(track: NativeTrack, method: String) -> bool:
	if method not in ["gl_compatibility","mobile"] or track == null or not CATALOG.TRACKS.has(track.compiled_content_hash): return false
	if track.get_script().resource_path != "res://track/native_track.gd": return false
	if CATALOG.TRACKS[track.compiled_content_hash][0] != track.metadata.get("theme","pine"): return false
	return preload("res://track/track_visual_identity.gd").VERSION == VISUAL_VERSION and ResourceLoader.exists(ROOT+track.compiled_content_hash+".shared.res") and ResourceLoader.exists(scene_path(track.compiled_content_hash,method))

static func scene_path(id: String, method: String) -> String:
	return ROOT+id+(".mobile.res" if method == "mobile" else ".res")

static func prefetch(track: NativeTrack, loading: Node) -> void:
	if loading.has_meta("bundled_world_requested"): return
	var method: String = renderer_for_track(track)
	if not available(track,method): return
	for entry: Dictionary in preload("res://track/prepared_world_cache.gd").entries:
		if entry.key[0] == track.content_hash: return
	loading.set_meta("bundled_world_requested",true)
	READS.start(ROOT+track.compiled_content_hash+".shared.res",loading,scene_path(track.compiled_content_hash,method))

static func read(track: NativeTrack, key: Array) -> Dictionary:
	var method: String = renderer_for_track(track)
	if key.size() != 8 or not available(track,method) or key[0] != track.content_hash: return {}
	if key[1] != VISUAL_VERSION or key[2] != CONTACT_VERSION or key[3] != PROP_VERSION: return {}
	if key[4] != track.metadata.get("theme","pine") or key[5] != TrackTheme.palette(key[4]): return {}
	if not key[6] or key[7] != [true,false,true,false,true]: return {}
	var id: String = track.compiled_content_hash
	if preload("res://race/bundled_world_geometry.gd").digest(track) != CATALOG.TRACKS[id][1]: return {}
	# The pinned engine leaks RefCounted shader objects when scene materials
	# deserialize on a worker. Keep native materials on main and hold their
	# external resources until the scene has taken its references.
	var world: Resource = ResourceLoader.load(scene_path(id,method),"",ResourceLoader.CACHE_MODE_IGNORE)
	var shared: Resource = READS.take(ROOT+id+".shared.res")
	if shared == null or shared.get_meta("cache_id","") != id: return {}
	if world == null or world.get_script() != ARTIFACT or world.cache_id != id: return {}
	var slots: Variant = world.get_meta("shared_slots",[])
	var meshes: Variant = shared.get_meta("meshes",PackedByteArray())
	if not slots is PackedInt32Array or not meshes is Array: return {}
	world.scene = VARIANT.install(world.scene,meshes,slots)
	return preload("res://track/prepared_world_disk_cache.gd").decode_entry(world,id)
