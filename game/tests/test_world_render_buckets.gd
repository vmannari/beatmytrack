extends SceneTree

const PREPARATION = preload("res://race/world_render_preparation.gd")
var checks: int = 0
var failures: int = 0

class Stage extends Node3D:
	var camera: Camera3D

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ",label)

func run() -> void:
	var stage := Stage.new()
	root.add_child(stage)
	stage.camera = Camera3D.new()
	stage.add_child(stage.camera)
	var preparation = PREPARATION.new()
	# Keep the single-program retry/order contract, alongside the new bounded
	# multi-program and cross-view native fixture.
	preparation.programs_per_draw = 1
	stage.add_child(preparation)
	PREPARATION.warmed.clear()
	var groups: Array = [[],[],[]]
	# Interleave three render programs. Two need more than one bounded batch
	# when the draw reports failure; their last members must be shown first.
	for index: int in range(30):
		var mesh := MeshInstance3D.new()
		mesh.mesh = BoxMesh.new()
		mesh.layers = 1 << (index % 3)
		mesh.extra_cull_margin = float(index) / 10.0
		stage.add_child(mesh)
		groups[index % 3].append(mesh)
	preparation.hold(stage)
	var visits: Array = []
	var draw: Callable = func() -> bool:
		var visible: Array = []
		for group: Array in groups:
			var indices: Array = []
			for i: int in range(group.size()):
				if group[i].visible: indices.append(i)
			visible.append(indices)
		visits.append(visible)
		await process_frame
		return visits.size() != 1
	check(await preparation.prepare(draw,func() -> bool: return true),"preparation completes")
	check(visits.size() == 4,"failed first draw retries and other programs each draw once")
	check(visits[0] == [[2,3,4,5,6,7,8,9],[],[]],"first program draws last eight in reverse-scan order")
	check(visits[1] == [[0,1,2,3,4,5,6,7,8,9],[],[]],"failed draw retries remaining geometry")
	check(visits[2] == [[0,1,2,3,4,5,6,7,8,9],[2,3,4,5,6,7,8,9],[]],"first-seen program order survives interleaving")
	check(preparation.pending.is_empty() and PREPARATION.warmed.size() == 3,"all buckets complete and successful programs warm")
	for index: int in range(30):
		var node: MeshInstance3D = groups[index % 3][index / 3]
		check(node.visible and is_equal_approx(node.extra_cull_margin,float(index) / 10.0),"visibility and cull margin restored")
	PREPARATION.warmed.clear()
	preparation.hold(stage)
	var calls: Array = []
	var cancel_draw: Callable = func() -> bool:
		calls.append(true)
		await process_frame
		return true
	check(not await preparation.prepare(cancel_draw,func() -> bool: return calls.is_empty()),"cancellation after draw stops preparation")
	check(not preparation.pending.is_empty(),"unsubmitted nodes remain held for teardown")
	preparation.queue_free()
	await process_frame
	for group: Array in groups:
		check(group.all(func(node: MeshInstance3D) -> bool: return node.visible),"teardown reveals cancelled program")
	await check_distant_groups()
	await check_covered_batches()
	check_effect_cover()
	stage.queue_free()
	await process_frame
	print("WORLD_RENDER_BUCKETS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func check_distant_groups() -> void:
	var stage := Stage.new()
	root.add_child(stage)
	stage.camera = Camera3D.new()
	stage.add_child(stage.camera)
	var prep = PREPARATION.new()
	stage.add_child(prep)
	PREPARATION.warmed.clear()
	var near := MeshInstance3D.new()
	near.mesh = BoxMesh.new()
	var far := MeshInstance3D.new()
	far.mesh = BoxMesh.new()
	far.layers = 2
	stage.add_child(near)
	stage.add_child(far)
	near.position = Vector3(0,0,-5)
	far.position = Vector3(200,0,80)
	prep.hold(stage)
	var distant: Node = prep.split_distant(stage.camera,Vector3.ZERO)
	check(distant != null and prep.pending.size() == 1 and distant.pending.size() == 1,"only the exclusively distant static group can overlap effects")
	if distant != null:
		var drawn: Callable = func() -> bool: await process_frame; return true
		check(await prep.prepare(drawn,func() -> bool: return true),"opening group completes")
		check(near.visible and not far.visible,"nearby material warms first")
		await distant.prepare_distant(drawn,func() -> bool: return true)
		check(distant.distant_complete and distant.distant_ok and far.visible,"distant material completes before reveal")
	stage.free()

func check_effect_cover() -> void:
	var ground := Node3D.new()
	root.add_child(ground)
	var prep = PREPARATION.new()
	ground.add_child(prep)
	var meshes: Array[MeshInstance3D] = []
	for label in ["Road","BridgeAsphalt","Hazard","GroupedBridge","Lamp","Hidden"]:
		var mesh := MeshInstance3D.new()
		mesh.name = label
		mesh.mesh = BoxMesh.new()
		ground.add_child(mesh)
		meshes.append(mesh)
	meshes[2].add_to_group("race_hazard_rendering")
	meshes[3].add_to_group(BridgeRenderPreparation.GROUP)
	meshes[4].add_child(OmniLight3D.new())
	meshes[5].hide()
	prep.cover_finished_ground(ground)
	check(not meshes[0].visible and not meshes[5].visible,"static road leaves stop drawing under the effect cover")
	check(meshes.slice(1,5).all(func(mesh: MeshInstance3D) -> bool: return mesh.visible),"bridge, hazard and light owners keep their draw context")
	prep.release()
	check(meshes[0].visible and not meshes[5].visible,"release restores only borrowed visibility")
	ground.free()

func check_covered_batches() -> void:
	var stage := Stage.new()
	root.add_child(stage)
	stage.camera = Camera3D.new()
	stage.add_child(stage.camera)
	var geometry: Array[MeshInstance3D] = []
	for index: int in range(3):
		var node := MeshInstance3D.new()
		node.mesh = BoxMesh.new()
		node.layers = 1 << index
		stage.add_child(node)
		geometry.append(node)
	for cancel: bool in [false,true]:
		PREPARATION.warmed.clear()
		var prep := PREPARATION.new()
		stage.add_child(prep)
		prep.programs_per_draw = 1
		prep.isolate_draws = true
		prep.hold(stage)
		var visible_counts: Array[int] = []
		var draw: Callable = func() -> bool:
			visible_counts.append(geometry.filter(func(node: MeshInstance3D) -> bool: return node.visible).size())
			await process_frame
			return true
		var finished: bool = await prep.prepare(draw,func() -> bool: return not cancel or visible_counts.size() < 2)
		check(finished != cancel,"covered batch completion follows the active request")
		check(visible_counts == ([1,1] if cancel else [1,1,1]),"each covered draw submits only its outstanding program")
		prep.free()
		check(geometry.all(func(node: MeshInstance3D) -> bool: return node.visible),"complete and cancelled covered draws both restore all leaves")
	stage.free()
