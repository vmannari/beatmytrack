extends RefCounted
## Share the immutable Shader behind the baked surface materials. Each world
## keeps its own materials, textures, parameter overrides and instance buffers.
const ROOT := "res://race/baked_worlds/"
var programs: Dictionary[String, Shader] = {}

func mark_synchronous_if_needed(artifact: Resource) -> void:
	if contains_embedded_shader(artifact.scene):
		# This external resource is visible in the binary dependency table
		# before any embedded resource is deserialized.
		artifact.set_meta("synchronous_scene", preload("res://race/synchronous_world_marker.tres"))

func contains_embedded_shader(scene: PackedScene) -> bool:
	return _contains_embedded_shader(scene.get("_bundled").variants, {})

func _contains_embedded_shader(value: Variant, seen: Dictionary) -> bool:
	if value is Array:
		for item: Variant in value:
			if _contains_embedded_shader(item, seen): return true
	elif value is Dictionary:
		for key: Variant in value:
			if _contains_embedded_shader(key, seen) or _contains_embedded_shader(value[key], seen): return true
	elif value is Resource:
		if seen.has(value): return false
		seen[value] = true
		# External resources and their transitive dependencies load on main.
		if not value.resource_path.is_empty() and not "::" in value.resource_path: return false
		if value is Shader: return true
		for property: Dictionary in value.get_property_list():
			if not int(property.usage) & PROPERTY_USAGE_STORAGE: continue
			if property.type in [TYPE_OBJECT, TYPE_ARRAY, TYPE_DICTIONARY, TYPE_NIL]:
				if _contains_embedded_shader(value.get(property.name), seen): return true
	return false

func externalize(scene: PackedScene, output: String) -> bool:
	var seen: Dictionary = {}
	for value: Variant in scene.get("_bundled").variants:
		var mesh: Mesh = value if value is Mesh else value.mesh if value is MultiMesh else null
		if mesh != null:
			for surface: int in mesh.get_surface_count():
				if not _share(mesh.surface_get_material(surface),output,seen): return false
		if value is Material and not _share(value,output,seen): return false
	return true

func _share(material: Material, output: String, seen: Dictionary) -> bool:
	if material == null or seen.has(material): return true
	seen[material] = true
	if not _share(material.next_pass,output,seen): return false
	if not material is ShaderMaterial or not material.has_meta("surface_dynamic_material"): return true
	var shader: Shader = material.shader
	if shader == null or shader.resource_local_to_scene or shader.get_script() != null or not shader.get_meta_list().is_empty() or not shader.resource_name.is_empty(): return true
	if not shader.resource_path.is_empty() and not "::" in shader.resource_path: return true
	# A source-only program has no stored default texture parameters.
	for property: Dictionary in shader.get_property_list():
		if int(property.usage) & PROPERTY_USAGE_STORAGE and property.name not in [&"resource_local_to_scene",&"resource_name",&"code",&"script"]: return true
	var name := "program-"+shader.code.sha256_text()+".res"
	if programs.has(name):
		if programs[name].code != shader.code: return false
		material.shader = programs[name]
		return true
	if ResourceSaver.save(shader,output.path_join(name),ResourceSaver.FLAG_COMPRESS) != OK: return false
	shader.take_over_path(ROOT+name)
	programs[name] = shader
	return true
