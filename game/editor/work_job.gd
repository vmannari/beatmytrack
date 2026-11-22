extends RefCounted
## CPU job lifetime belongs to the tree, independently of a closing editor panel.
static var pending: Array = []
static var tree: SceneTree
enum Outcome { RUNNING, SUCCEEDED, CANCELLED, START_FAILED }
var outcome: Outcome = Outcome.RUNNING
var start_error: Error = OK
var thread: Thread
var result: Variant
var done: bool = false
var aborted: bool = false
var _guard := Mutex.new()
var _work: Callable
var _owner: WeakRef
var _current: Callable

static func start(work: Callable, owner_tree: SceneTree) -> RefCounted:
	var job = load("res://editor/work_job.gd").new()
	job._work = work; job.thread = Thread.new()
	job.start_error = job.thread.start(job.run,Thread.PRIORITY_LOW)
	if job.start_error != OK:
		job.thread = null; job.done = true; job.outcome = Outcome.START_FAILED; job._work = Callable()
		return job
	pending.append(job)
	if tree == null:
		tree = owner_tree; tree.process_frame.connect(reap); tree.root.tree_exiting.connect(finish)
	return job

static func start_owned(work: Callable, owner: Node, current: Callable = Callable()) -> RefCounted:
	assert(is_instance_valid(owner) and owner.is_inside_tree())
	var job: RefCounted = start(work,owner.get_tree())
	if job.done: return job
	job._owner = weakref(owner)
	job._current = current
	owner.tree_exiting.connect(job.cancel,CONNECT_ONE_SHOT)
	return job

func _owner_current() -> bool:
	if _owner != null:
		var owner: Node = _owner.get_ref()
		if not is_instance_valid(owner) or not owner.is_inside_tree() or owner.is_queued_for_deletion(): return false
	return not _current.is_valid() or bool(_current.call())

func _complete() -> void:
	result = thread.wait_to_finish()
	thread = null
	_work = Callable()
	outcome = Outcome.CANCELLED if cancelled() else Outcome.SUCCEEDED
	if _owner != null:
		var owner: Node = _owner.get_ref()
		if is_instance_valid(owner) and owner.tree_exiting.is_connected(cancel): owner.tree_exiting.disconnect(cancel)
	_owner = null
	_current = Callable()
	done = true

func run() -> Variant: return _work.call(cancelled)
func cancel() -> void:
	_guard.lock(); aborted = true; _guard.unlock()
func cancelled() -> bool:
	_guard.lock(); var value: bool = aborted; _guard.unlock(); return value

static func reap() -> void:
	for index: int in range(pending.size()-1,-1,-1):
		var job = pending[index]
		if not job._owner_current(): job.cancel()
		if job.thread.is_alive(): continue
		job._complete()
		pending.remove_at(index)

static func finish() -> void:
	for job in pending: job.cancel()
	for job in pending: job._complete()
	pending.clear(); tree = null
