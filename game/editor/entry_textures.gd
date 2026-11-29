extends Node
## Let Godot read the selected biome's immutable assets while its picker is open.
const COMMON := ["surface_factors_v1","painted_grass_v1","desert_apron_v1"]
const BIOME := {
	"winter":["winter_snow_v1","winter_ice_v1","winter_ice_seam_finish_v4"],
	"pine":["pine_meadow_quiet","grass_macro_mask","grass_normal","grass_runoff_v1"],
	"storm":["meadow_grass_v2","grass_macro_mask","grass_normal","grass_runoff_v1"],
	"desert":["desert_dunes_v1","desert_sand_v2","desert_compacted_road_v3"],
	"night_city":["night_industrial_ground_v1","night_asphalt_wear_v1"]
}
var pending: Array[String] = []
var held: Array[Resource] = []
var released := false

static func start(state: RefCounted, biome: String, owner: Node) -> void:
	if DisplayServer.get_name() == "headless": return
	var theme := TrackTheme.normalized(biome)
	if state.entry_reads != null and state.entry_theme == theme: return
	state.release_entry_reads()
	state.entry_theme = theme
	var job := new()
	state.entry_reads = job
	owner.add_child(job)
	job._request(theme)

func _request(theme: String) -> void:
	var paths: Array[String] = []
	for texture: String in COMMON + BIOME[theme]:
		paths.append("res://assets/textures/"+texture+".png")
	paths.append("res://race/baked_worlds/programs-"+RenderingServer.get_current_rendering_method()+".res")
	for path: String in paths:
		var cached := ResourceLoader.get_cached_ref(path)
		if cached != null: held.append(cached)
		elif ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK: pending.append(path)
	set_process(not pending.is_empty())

func cancel() -> void:
	released = true
	held.clear()
	if pending.is_empty(): queue_free()

func _process(_delta: float) -> void:
	for index: int in range(pending.size()-1,-1,-1):
		var path := pending[index]
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS: continue
		if status in [ResourceLoader.THREAD_LOAD_LOADED,ResourceLoader.THREAD_LOAD_FAILED]:
			var resource := ResourceLoader.load_threaded_get(path)
			if resource != null and not released: held.append(resource)
		pending.remove_at(index)
	if pending.is_empty():
		set_process(false)
		if released: queue_free()

func _exit_tree() -> void:
	for path: String in pending: ResourceLoader.load_threaded_get(path)
	pending.clear()
