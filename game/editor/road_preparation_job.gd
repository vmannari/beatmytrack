extends RefCounted
static func start(track: NativeTrack, owner_tree: SceneTree, planning: bool = false, previous: NativeTrack = null, support: RefCounted = null, relief: RefCounted = null, owner: Node = null) -> RefCounted:
	var lookup: Dictionary = {}
	var prepared: Dictionary = preload("res://editor/road_preparation.gd").prepare_worker(track,planning,lookup)
	if planning:
		var worker: Callable = preload("res://editor/road_preparation.gd").run_editor.bind(track,previous,support)
		var jobs = preload("res://editor/work_job.gd")
		return jobs.start_owned(worker,owner) if owner != null else jobs.start(worker,owner_tree)
	return preload("res://editor/work_job.gd").start(preload("res://editor/road_preparation.gd").run.bind(track,prepared,str(lookup.get("miss_key","")),support,relief.fork_field() if relief != null and prepared.is_empty() else null),owner_tree)
