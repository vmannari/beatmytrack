extends SceneTree
## Exercise ownership before the game mounts and after a road write has staged.
const Cold = preload("res://race/cold_race_preparation.gd")
const Jobs = preload("res://editor/work_job.gd")
const Disk = preload("res://track/prepared_world_disk_cache.gd")
const Roads = preload("res://track/road_mesh_disk_cache.gd")
const Bakes = preload("res://track/road_cache_bakes.gd")
const Selected = preload("res://race/selected_track_preparation.gd")
var failures: int = 0
var checks: int = 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",message)

func run() -> void:
	var track := TrackCompiler.compile(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/over_and_under.json")))
	var folder := "user://cold-race-probe-"+str(OS.get_process_id())+"-"+str(Time.get_ticks_usec())
	Disk.directory = folder+"/world"
	Roads.directory = folder+"/roads"
	Disk.allow_headless = true
	Disk.allow_unqualified_renderer = true
	DirAccess.make_dir_recursive_absolute(Disk.directory)
	var overlay := Node.new()
	root.add_child(overlay)
	var current: Callable = func() -> bool: return is_instance_valid(overlay) and overlay.is_inside_tree() and not overlay.is_queued_for_deletion()
	var cold := Cold.new()
	var manifest_path: String = Disk.directory+"/other.json"
	var file := FileAccess.open(manifest_path,FileAccess.WRITE)
	file.store_string("{}")
	file.close()
	check(not cold.begin(track,overlay,current),"a possible disk world gets the normal restore path")
	DirAccess.remove_absolute(manifest_path)
	Bakes.pending_track = track
	check(not cold.begin(track,overlay,current),"pending save keeps its CPU work")
	Bakes.pending_track = null

	var rejected := Cold.new()
	check(not rejected.begin(track,overlay,func() -> bool: return false),"stale admission cannot launch a road job")
	check(rejected.job == null,"stale admission owns no receipt")
	var abandoned := Node.new()
	root.add_child(abandoned)
	var active := Cold.new()
	check(active.begin(track,abandoned,current),"active work is owned before begin returns")
	abandoned.free()
	check(active.job == null and not Selected.ready_for_job(),"retry waits for the abandoned worker")
	while not Jobs.pending.is_empty(): await process_frame
	check(Selected.ready_for_job(),"abandoned worker retires before retry")
	var started: bool = cold.begin(track,overlay,current)
	check(started,"fresh creator track starts the covered CPU job")
	if started:
		while not cold.job.done: await process_frame
		check(cold.job.result.ground.get("bridge") != null,"the same ground data is available at handoff")
		var receipt: Dictionary = cold.job.result.get("receipt",{})
		var pending_path: String = receipt.get("path","")
		check(not pending_path.is_empty() and FileAccess.file_exists(pending_path),"road bytes staged before install")
		overlay.free()
		check(cold.job == null and not FileAccess.file_exists(pending_path),"closing the cover discards completed work before publication")
	else: overlay.free()
	var next_overlay := Node.new()
	root.add_child(next_overlay)
	var retry := Cold.new()
	started = retry.begin(track,next_overlay,func() -> bool: return true)
	check(started,"retry can claim the same track")
	if started:
		var claimed: RefCounted = retry.take()
		next_overlay.free()
		while not claimed.done: await process_frame
		check(not claimed.aborted and not claimed.result.roads.get("parts",[]).is_empty(),"handoff preserves the road work across overlay teardown")
		check(Roads.publish_arrays(claimed.result.get("receipt",{})),"the claimed result publishes once")
	else: next_overlay.free()
	check(Selected.ready_for_job(),"cancelled work is fully reaped")
	var masks: Dictionary = CreatorPreviewMasks.race_masks(func() -> bool: return false,track)
	check(masks.overlay.get_data() == CreatorPreviewMasks.overlay(track,track.metadata.creator_document.paint).get_data(),"worker overlay pixels match")
	check(masks.road.get_data() == CreatorPreviewMasks.road(track).get_data(),"worker road pixels match")
	check(CreatorPreviewMasks.race_masks(func() -> bool: return true,track).is_empty(),"cancelled mask work returns no data")
	print("COLD_RACE_PREPARATION ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
