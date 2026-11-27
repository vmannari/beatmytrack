extends RefCounted
## One selected-track CPU job. Scope validation and publication stay on main.
const DISK = preload("res://track/road_mesh_disk_cache.gd")
static var discarded: Array = []
static var cleanup_tree: SceneTree

static func start(track: NativeTrack, entry: Dictionary, document: Dictionary, owner_tree: SceneTree, owner: Node = null, current: Callable = Callable()) -> RefCounted:
	var bundle = preload("res://race/bundled_race_world.gd")
	var method: String = bundle.renderer() if track.metadata.get("metadata_only",false) else bundle.renderer_for_track(track)
	var lookup: Dictionary = {}
	var roads: Script
	var prepared: Dictionary = {}
	if not bundle.available(track,method):
		roads = load("res://editor/road_preparation.gd")
		prepared = roads.prepare_worker(track,false,lookup)
	var jobs = preload("res://editor/work_job.gd")
	var work: Callable = run.bind(track,entry,document,prepared,str(lookup.get("miss_key","")),method,roads)
	var job: RefCounted = jobs.start_owned(work,owner,current) if owner != null else jobs.start(work,owner_tree)
	ensure_cleanup(owner_tree)
	return job

static func ensure_cleanup(owner_tree: SceneTree) -> void:
	if cleanup_tree == null:
		cleanup_tree = owner_tree
		owner_tree.process_frame.connect(reap_discarded)
		owner_tree.root.tree_exiting.connect(finish)

static func run(cancelled: Callable, selected: NativeTrack, entry: Dictionary, document: Dictionary, prepared: Dictionary = {}, miss_key: String = "", method: String = "", roads: Script = null) -> Dictionary:
	var track: NativeTrack = selected
	if track.metadata.get("metadata_only",false):
		track = preload("res://backend/cloud_tracks.gd").compile_document(entry,document,cancelled)
	if track == null or cancelled.call(): return {}
	var receipt: Dictionary = {}
	var bundled: bool = preload("res://race/bundled_race_world.gd").available(track,method)
	var packet: Dictionary = prepared
	var disk_key: Array = []
	if not bundled:
		# Owned jobs receive the provider from main. Standalone synchronous
		# callers can prepare the same unbundled packet directly.
		if roads == null: roads = load("res://editor/road_preparation.gd")
		disk_key = roads.disk_key_for(track)
		if packet.is_empty(): packet = roads.prepare(track,false,false,cancelled,false,{},miss_key,null,null,false)
		packet = roads.with_winter_cover(packet,track,cancelled)
	if cancelled.call(): return {}
	# Prime existing query/gate data and the bounded numeric support cache in
	# this same worker. Do not construct another bridge/Desert field or repeat
	# the Winter cover bake, and retain no extra presenter/track owner.
	track._creator_query()
	if cancelled.call(): return {}
	preload("res://track/road_surface_height.gd").new(track)
	if cancelled.call(): return {}
	var session := TrackSession.new()
	if bundled: load("res://race/bundled_checkpoints.gd").restore(track)
	session.prepare_cached(track,cancelled)
	if cancelled.call(): return {}
	if not bundled: receipt = DISK.stage_arrays(disk_key,packet,cancelled)
	if cancelled.call(): DISK.discard_arrays(receipt); return {}
	# Oversized packets are released here; only the existing road LRU can keep
	# CPU arrays. The bounded disk artifact supplies a later active race.
	return {"track":track,"receipt":receipt,"winter_cover":packet.get("winter_cover",{})}

static func request_cancelled(owner: WeakRef, generation: int) -> bool:
	var controller: Node = owner.get_ref()
	return not is_instance_valid(controller) or controller.obsolete(generation)

static func download(owner: WeakRef, generation: int, cloud: Node, entry: Dictionary) -> void:
	var document: Dictionary = await cloud.download_document(entry,request_cancelled.bind(owner,generation))
	if request_cancelled(owner,generation): return
	var controller: Node = owner.get_ref()
	controller.begin_geometry(generation,entry,document)

static func cancel(job: RefCounted, owner_tree: SceneTree = null) -> void:
	if owner_tree != null: ensure_cleanup(owner_tree)
	if job == null: return
	job.cancel()
	if job.done:
		_discard(job)
	else:
		discarded.append(job)

static func _discard(job: RefCounted) -> void:
	if job.result is Dictionary: DISK.discard_arrays(job.result.get("receipt",{}))
	job.result = null

static func reap_discarded() -> void:
	for i: int in range(discarded.size()-1,-1,-1):
		if not discarded[i].done: continue
		_discard(discarded[i]); discarded.remove_at(i)

static func ready_for_job() -> bool:
	reap_discarded()
	return discarded.is_empty()

static func finish() -> void:
	# WorkJob's earlier tree-exit handler joins workers before this callback.
	reap_discarded()
	discarded.clear()
	cleanup_tree = null
