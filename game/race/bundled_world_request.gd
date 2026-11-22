extends Node
## Overlap immutable mesh and texture reads with race code and ground preparation.
## A cancelled cover releases completed reads and drains in-flight engine jobs.
static var pending: Dictionary = {}
var path: String
var cover: WeakRef
var result: Resource
var finished: bool = false
var textures_pending: Array[String] = []
var externals: Array[Resource] = []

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
	job.prepare_externals(scene_path)

func prepare_externals(scene_path: String) -> void:
	var shaders: Array[String] = []
	for dependency: String in ResourceLoader.get_dependencies(scene_path):
		var external: String = dependency.rsplit("::",true,1)[-1]
		if external.get_extension() in ["png","webp"]:
			if ResourceLoader.load_threaded_request(external,"Texture2D",false,ResourceLoader.CACHE_MODE_REUSE) == OK:
				textures_pending.append(external)
		elif external.get_extension() == "gdshader": shaders.append(external)
	# Shader setup stays on main while the engine loads their texture inputs.
	for shader_path: String in shaders: externals.append(ResourceLoader.load(shader_path))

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
	if not finished and ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		collect()
	var loading: Node = cover.get_ref()
	if finished and textures_pending.is_empty() and (not is_instance_valid(loading) or not loading.is_inside_tree() or loading.is_queued_for_deletion()):
		release()

func release() -> void:
	if pending.get(path) == self: pending.erase(path)
	result = null
	externals.clear()
	set_process(false)
	queue_free()

func _exit_tree() -> void:
	collect_textures(true)
	if not finished: collect()
	if pending.get(path) == self: pending.erase(path)
