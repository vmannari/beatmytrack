extends "res://race/road_ticket_overlap.gd"
## The loading overlay owns this CPU job until the game takes its result.
const Ground = preload("res://race/race_ground_preparation.gd")
const WorldDisk = preload("res://track/prepared_world_disk_cache.gd")

class RoadInputs extends RefCounted:
	var ready := Semaphore.new()
	var roads: Script
	var packet: Dictionary
	var miss_key: String

var ground_only: bool = false
var track: NativeTrack

func begin(selected: NativeTrack, overlay: Node, current: Callable) -> bool:
	if not current.call(): return false
	var bakes: Script = ResourceLoader.get_cached_ref("res://track/road_cache_bakes.gd")
	if bakes != null and (bakes.job != null or bakes.pending_track != null): return false
	var selection: Script = ResourceLoader.get_cached_ref("res://race/selected_track_preparation.gd")
	if selection != null and not selection.ready_for_job(): return false
	var bundle = preload("res://race/bundled_race_world.gd")
	ground_only = bundle.available(selected,bundle.renderer_for_track(selected))
	if not ground_only:
		var identity: Script = ResourceLoader.get_cached_ref("res://track/track_visual_identity.gd")
		if identity != null and not identity.race_roads_need_preparation(selected): return false
		if WorldDisk._enabled() and WorldDisk.has_manifests(): return false
	track = selected
	var owner_tree: SceneTree = overlay.get_tree()
	if ground_only:
		var ground_job: RefCounted = preload("res://editor/work_job.gd").start(_prepare_ground.bind(track),owner_tree)
		if ground_job.done: return false
		attach(ground_job,owner_tree,overlay)
		return true
	var inputs := RoadInputs.new()
	var worker: RefCounted = preload("res://editor/work_job.gd").start(_prepare.bind(track,inputs),owner_tree)
	if worker.done: return false
	attach(worker,owner_tree,overlay)
	# Prepare the script graph and read the cache on main. Only the worker
	# waits if ground finishes first. Both halves retire under one owner.
	inputs.roads = load("res://editor/road_preparation.gd")
	if inputs.roads == null:
		cancel()
		inputs.ready.post()
		return false
	var lookup: Dictionary = {}
	inputs.packet = inputs.roads.prepare_worker(track,false,lookup)
	inputs.miss_key = str(lookup.get("miss_key",""))
	inputs.ready.post()
	return true

static func _prepare(cancelled: Callable, selected: NativeTrack, inputs: RoadInputs) -> Dictionary:
	var ground: Dictionary = Ground.run(cancelled,selected,false)
	if ground.is_empty(): return {}
	inputs.ready.wait()
	if cancelled.call(): return {}
	var bridge: BridgePresentation = ground.bridge
	var packet: Dictionary = inputs.roads.run(cancelled,selected,inputs.packet,inputs.miss_key,bridge.road_surface,bridge.visual_relief)
	var receipt: Dictionary = packet.get("receipt",{})
	packet.erase("receipt")
	ground.winter_cover = packet.get("winter_cover",{})
	return {"ground":ground,"roads":packet,"receipt":receipt}


static func _prepare_ground(cancelled: Callable, selected: NativeTrack) -> Dictionary:
	return {"ground":Ground.run(cancelled,selected,false,true)}
