extends SceneTree
## Write a renderer-specific scene while sharing byte-identical stored mesh data.
var shaders = preload("res://tests/pack_race_shader_programs.gd").new()
func _initialize() -> void: run.call_deferred()

func signature(item: Variant) -> String:
	if not item is ArrayMesh and not item is MultiMesh: return ""
	var fields: Array = [item.get_class()]
	for property: Dictionary in item.get_property_list():
		if not int(property.usage) & PROPERTY_USAGE_STORAGE or property.name in ["resource_path","resource_scene_unique_id"]: continue
		var value: Variant = item.get(property.name)
		if item is MultiMesh and property.name == &"mesh":
			var inner: String = signature(value)
			if inner.is_empty(): return ""
			value = inner
		if contains_object(value): return ""
		fields.append([property.name,value])
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes(fields))
	return digest.finish().hex_encode()

func contains_object(value: Variant) -> bool:
	if value is Object: return true
	if value is Dictionary:
		for key: Variant in value:
			if contains_object(key) or contains_object(value[key]): return true
	elif value is Array:
		for member: Variant in value:
			if contains_object(member): return true
	return false

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3: quit(1); return
	var base_dir: String = args[0]
	var mobile_dir: String = args[1]
	var output: String = args[2]
	DirAccess.make_dir_recursive_absolute(output)
	for filename: String in DirAccess.get_files_at(base_dir):
		if not filename.ends_with(".res"): continue
		var primary := ResourceLoader.load(base_dir.path_join(filename),"",ResourceLoader.CACHE_MODE_IGNORE)
		var mobile := ResourceLoader.load(mobile_dir.path_join(filename),"",ResourceLoader.CACHE_MODE_IGNORE)
		if primary == null or mobile == null or primary.cache_id != mobile.cache_id or primary.prop_indices != mobile.prop_indices or primary.tyre_index != mobile.tyre_index or primary.scenic_count != mobile.scenic_count or primary.world_metadata != mobile.world_metadata:
			printerr("Invalid world pair ",filename); quit(1); return
		var original: Array = primary.scene.get("_bundled").variants
		var mobile_values: Array = mobile.scene.get("_bundled").variants
		var mobile_keys: Array[String] = []
		var wanted: Dictionary = {}
		for value: Variant in mobile_values:
			var key: String = signature(value)
			mobile_keys.append(key)
			if not key.is_empty(): wanted[key] = true
		var indices: Dictionary = {}
		var common: Array[Resource] = []
		var primary_keys: Array[String] = []
		for value: Variant in original:
			var key: String = signature(value)
			primary_keys.append(key)
			if wanted.has(key) and not indices.has(key):
				indices[key] = common.size()
				common.append(value)
		var shared := Resource.new()
		shared.set_meta("cache_id",primary.cache_id)
		shared.set_meta("meshes",common)
		var prefix: String = output.path_join(filename.get_basename())
		if ResourceSaver.save(shared,prefix+".shared.res",ResourceSaver.FLAG_COMPRESS) != OK or not save_scene(primary,primary_keys,indices,prefix+".res") or not save_scene(mobile,mobile_keys,indices,prefix+".mobile.res"):
			quit(1)
			return
		print("VARIANT ",filename," ",common.size())
	quit()

func save_scene(artifact: Resource, keys: Array[String], indices: Dictionary, path: String) -> bool:
	if not shaders.externalize(artifact.scene,path.get_base_dir()): return false
	var data: Dictionary = artifact.scene.get("_bundled")
	var values: Array = data.variants.duplicate()
	var slots := PackedInt32Array()
	for i: int in range(values.size()):
		if indices.has(keys[i]):
			slots.append(i)
			slots.append(indices[keys[i]])
			values[i] = null
	data.variants = values
	artifact.scene = PackedScene.new()
	artifact.scene.set("_bundled",data)
	artifact.set_meta("shared_slots",slots)
	shaders.mark_synchronous_if_needed(artifact)
	return ResourceSaver.save(artifact,path,ResourceSaver.FLAG_COMPRESS) == OK
