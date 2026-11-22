extends SceneTree
const Jobs = preload("res://editor/work_job.gd")
var checks: int = 0
var failures: int = 0
func _initialize() -> void: run.call_deferred()
func check(value: bool, label: String) -> void:
	checks += 1
	if not value: failures += 1; printerr("FAIL: ",label)
func wait_for(job: RefCounted) -> void:
	var deadline: int = Time.get_ticks_msec()+5000
	while not job.done and Time.get_ticks_msec()<deadline: await process_frame
	check(job.done,"worker joins within deadline")
static func until_cancelled(cancelled: Callable) -> String:
	while not cancelled.call(): OS.delay_usec(100)
	return "cancelled work completed"
func run() -> void:
	var owner := Node.new()
	root.add_child(owner)
	var result: RefCounted = Jobs.start_owned(func(_cancelled: Callable) -> int: return 42,owner)
	await wait_for(result)
	check(result.outcome == Jobs.Outcome.SUCCEEDED and result.result == 42,"successful work publishes its value")
	var closing: RefCounted = Jobs.start_owned(until_cancelled,owner)
	owner.free()
	await wait_for(closing)
	check(closing.outcome == Jobs.Outcome.CANCELLED,"closing owner cancels optional work and reaps it")
	owner = Node.new(); root.add_child(owner)
	var epoch: Array = [1]
	var stale: RefCounted = Jobs.start_owned(until_cancelled,owner,func() -> bool: return epoch[0] == 1)
	epoch[0] = 2
	await wait_for(stale)
	check(stale.outcome == Jobs.Outcome.CANCELLED and is_instance_valid(owner),"new selection cancels obsolete work while owner remains alive")
	check(Jobs.pending.is_empty(),"all completed and cancelled jobs release tree ownership")
	owner.free()
	print("WORK_JOB_OWNERSHIP: %d checks, %d failures" % [checks,failures])
	quit(0 if failures == 0 else 1)
