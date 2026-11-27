extends SceneTree
## Check the serialized dependency table used to admit a scene to worker loading.
const BUNDLE = preload("res://race/bundled_race_world.gd")
const PACKER = preload("res://tests/pack_race_shader_programs.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		printerr(label)

func dependencies(path: String) -> Array[String]:
	var result: Array[String] = []
	for dependency: String in ResourceLoader.get_dependencies(path):
		result.append(dependency.rsplit("::", true, 1)[-1])
	return result

func run() -> void:
	var packer := PACKER.new()
	var program: Shader
	var threaded_scenes := 0
	for id: String in BUNDLE.CATALOG.TRACKS:
		for method: String in ["gl_compatibility", "mobile"]:
			var path := BUNDLE.scene_path(id, method)
			var scene_dependencies := dependencies(path)
			var installed := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
			var embedded := packer.contains_embedded_shader(installed.scene)
			var threaded: bool = BUNDLE.READS.allows_threaded_scene(scene_dependencies)
			var has_program := false
			for external: String in scene_dependencies:
				if external.begins_with(BUNDLE.ROOT + "program-"):
					has_program = true
					if program == null: program = load(external)
					break
			check(installed.has_meta("synchronous_scene") == embedded and threaded == (has_program and not embedded), "Scene dispatch differs from its stored shaders in " + path)
			if threaded: threaded_scenes += 1
	check(not BUNDLE.READS.allows_threaded_scene([]), "A legacy package must use synchronous deserialization")

	var local_shader := Shader.new()
	local_shader.code = "shader_type spatial;"
	local_shader.resource_local_to_scene = true
	var material := ShaderMaterial.new()
	material.resource_local_to_scene = true
	material.shader = local_shader
	material.set_meta("surface_dynamic_material", true)
	var node := MeshInstance3D.new()
	node.material_override = material
	node.set_meta("qualified_program", program)
	var artifact := BUNDLE.ARTIFACT.new()
	artifact.scene = PackedScene.new()
	artifact.scene.pack(node)
	node.free()
	var path := "user://sync-scene-%d.res" % Time.get_ticks_usec()
	check(packer.externalize(artifact.scene, "user://") and material.shader == local_shader, "The local Shader must remain embedded")
	packer.mark_synchronous_if_needed(artifact)
	check(artifact.has_meta("synchronous_scene") and ResourceSaver.save(artifact, path) == OK, "Could not save the marked synthetic scene")
	var mixed_dependencies := dependencies(path)
	check(program != null and program.resource_path in mixed_dependencies and not BUNDLE.READS.allows_threaded_scene(mixed_dependencies), "An embedded shader must take precedence over a valid external program")
	var loaded: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	var first: MeshInstance3D = loaded.scene.instantiate()
	var second: MeshInstance3D = loaded.scene.instantiate()
	check(first.material_override.shader.resource_local_to_scene and first.material_override.shader.code == local_shader.code and first.material_override.shader != second.material_override.shader, "Each instance must retain its own copy of the original Shader")
	first.free()
	second.free()
	DirAccess.remove_absolute(path)
	print("BUNDLED_SCENE_DISPATCH ", checks, " checks, ", threaded_scenes, " threaded scenes, ", failures, " failures")
	quit(1 if failures else 0)
