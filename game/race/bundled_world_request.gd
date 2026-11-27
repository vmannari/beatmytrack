extends Node
## Overlap immutable mesh and texture reads with race code and ground preparation.
## A cancelled cover releases completed reads and drains in-flight engine jobs.
const FIRST_RACE_TEXTURES: Array[String] = [
	"res://assets/hud/steering.png",
	"res://assets/hud/brake.png",
	"res://assets/hud/gas.png",
	"res://assets/hud/handbrake.png",
	"res://assets/hud/start_lights_atlas_v1.png",
	"res://assets/hud/race_complete_panel_v1.png",
	"res://assets/textures/impact_glass_v1.png"
]
static var pending: Dictionary = {}
var path: String
var cover: WeakRef
var result: Resource
var scene: Resource
var scene_requested: bool = false
var scene_in_flight: String = ""
var finished: bool = false
var textures_pending: Array[String] = []
var externals: Array[Resource] = []

# A shader's driver program can outlive a particular track. The packaged
# shaders are immutable; materials, uniforms and textures stay with the scene.
class Programs extends Node:
	const LIMIT := 64
	const SOURCE_LIMIT := 8 * 1024 * 1024
	var shaders: Dictionary[String, Dictionary] = {}
	var retained_bytes: int = 0

	func obtain(resource_path: String) -> Shader:
		if shaders.has(resource_path):
			var recent: Dictionary = shaders[resource_path]
			shaders.erase(resource_path)
			shaders[resource_path] = recent
			return recent.shader
		var shader := ResourceLoader.load(resource_path,"Shader") as Shader
		if shader == null: return null
		# Account for Godot's UTF-32 source and a resource allocation. The
		# renderer's native compilation allocations are driver-specific.
		var bytes: int = shader.code.length()*4+4096
		if bytes <= SOURCE_LIMIT:
			if shaders.size() >= LIMIT: evict_oldest()
			trim_to(SOURCE_LIMIT-bytes)
			shaders[resource_path] = {"shader":shader,"bytes":bytes}
			retained_bytes += bytes
		return shader

	func evict_oldest() -> void:
		var path: String = shaders.keys()[0]
		retained_bytes -= int(shaders[path].bytes)
		shaders.erase(path)

	func trim_to(allowance: int) -> void:
		while not shaders.is_empty() and retained_bytes > allowance: evict_oldest()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_OS_MEMORY_WARNING: trim_to(0)

static func start(resource_path: String, loading: Node, scene_path: String) -> void:
	if pending.has(resource_path):
		pending[resource_path].cover = weakref(loading)
		return
	if not pending.is_empty(): return
	var job = new()
	if ResourceLoader.load_threaded_request(resource_path,"",false,ResourceLoader.CACHE_MODE_IGNORE) != OK:
		job.free()
		return
	job.path = resource_path
	job.cover = weakref(loading)
	job.process_mode = Node.PROCESS_MODE_ALWAYS
	pending[resource_path] = job
	loading.get_tree().root.add_child(job)
	job.prepare_scene(scene_path)

static func allows_threaded_scene(dependencies: Array[String]) -> bool:
	var has_packaged_program := false
	for external: String in dependencies:
		if external == "res://race/synchronous_world_marker.tres":
			return false
		if external.begins_with("res://race/baked_worlds/program-"):
			has_packaged_program = true
	return has_packaged_program

func prepare_scene(scene_path: String) -> void:
	var main_dependencies: Array[String] = []
	for dependency: String in ResourceLoader.get_dependencies(scene_path):
		var external: String = dependency.rsplit("::",true,1)[-1]
		if external.get_extension() in ["png","webp"]:
			if ResourceLoader.load_threaded_request(external,"Texture2D",false,ResourceLoader.CACHE_MODE_REUSE) == OK:
				textures_pending.append(external)
		else:
			main_dependencies.append(external)
	# These immutable textures are shared by all races. Let the engine read
	# them while the main thread compiles the first coordinator and Game.
	if not ResourceLoader.has_cached("res://core/game.tscn"):
		for texture: String in FIRST_RACE_TEXTURES:
			if not ResourceLoader.has_cached(texture) and ResourceLoader.load_threaded_request(texture,"Texture2D") == OK:
				textures_pending.append(texture)
	var root := get_tree().root
	var programs := root.get_node_or_null("BundledRacePrograms") as Programs
	if programs == null:
		programs = Programs.new()
		programs.name = "BundledRacePrograms"
		root.add_child(programs)
	for external: String in main_dependencies:
		if external.get_extension() == "gdshader" or external.begins_with("res://race/baked_worlds/program-"):
			externals.append(programs.obtain(external))
		else:
			externals.append(ResourceLoader.load(external))
	# Hold script and shader dependencies from main before a worker reads
	# the scene alongside authorization, CPU geometry and the Game load.
	# Older packages predate shader externalization. Future scenes with a
	# shader that must stay local carry an explicit synchronous marker.
	if allows_threaded_scene(main_dependencies) and ResourceLoader.load_threaded_request(scene_path,"",false,ResourceLoader.CACHE_MODE_IGNORE) == OK:
		scene_requested = true
		scene_in_flight = scene_path

static func read_scene(resource_path: String, scene_path: String) -> Resource:
	var job = pending.get(resource_path)
	if job != null and job.scene_requested:
		job.collect_scene(true)
		return job.scene
	return ResourceLoader.load(scene_path,"",ResourceLoader.CACHE_MODE_IGNORE)

func collect_scene(wait: bool) -> void:
	if scene_in_flight.is_empty(): return
	if not wait and ResourceLoader.load_threaded_get_status(scene_in_flight) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return
	scene = ResourceLoader.load_threaded_get(scene_in_flight)
	scene_in_flight = ""

func collect_textures(wait: bool) -> void:
	for i: int in range(textures_pending.size()-1,-1,-1):
		var external: String = textures_pending[i]
		if not wait and ResourceLoader.load_threaded_get_status(external) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: continue
		externals.append(ResourceLoader.load_threaded_get(external))
		textures_pending.remove_at(i)

static func take(resource_path: String) -> Resource:
	if not pending.has(resource_path):
		return ResourceLoader.load(resource_path,"",ResourceLoader.CACHE_MODE_IGNORE)
	var job = pending[resource_path]
	job.collect_textures(true)
	if not job.finished: job.collect()
	var resource: Resource = job.result
	job.release()
	return resource

func collect() -> void:
	result = ResourceLoader.load_threaded_get(path)
	finished = true

func _process(_delta: float) -> void:
	collect_textures(false)
	collect_scene(false)
	if not finished and ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		collect()
	var loading: Node = cover.get_ref()
	if finished and textures_pending.is_empty() and scene_in_flight.is_empty() and (not is_instance_valid(loading) or not loading.is_inside_tree() or loading.is_queued_for_deletion()):
		release()

func release() -> void:
	if pending.get(path) == self: pending.erase(path)
	result = null
	scene = null
	externals.clear()
	set_process(false)
	queue_free()

func _exit_tree() -> void:
	collect_scene(true)
	collect_textures(true)
	if not finished: collect()
	if pending.get(path) == self: pending.erase(path)
