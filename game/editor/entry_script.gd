extends Node
## Read native resources first. A dedicated GDScript thread can then finish
## without a renderer callback, including while the main loop is shutting down.
const ASSETS := "res://editor/entry_dependencies.tres"
signal completed
var done := false
var result: Script
var compiler: Script
var road_geometry: Script
var draft := false
var opening := false
var _retired := false
var _paths: PackedStringArray
var _native_assets: Array[Resource] = []
var _thread: Thread
var _guard := Mutex.new()

func _ready() -> void:
	_paths = ResourceLoader.get_dependencies(ASSETS)
	if _paths.is_empty(): _finish()

func cancel() -> void:
	_guard.lock()
	_retired = true
	_guard.unlock()

func cancelled() -> bool:
	_guard.lock()
	var value := _retired
	_guard.unlock()
	return value

func _process(_delta: float) -> void:
	if _thread == null:
		if _retired:
			_finish()
			return
		# Native shader resources resolve includes on the scene thread. Keep each
		# chooser slice small and use the larger budget only under the entry cover.
		var until := Time.get_ticks_usec() + (12000 if opening else 2000)
		while not _paths.is_empty():
			var path := _paths[-1].rsplit("::",true,1)[-1]
			_paths.resize(_paths.size()-1)
			var asset := ResourceLoader.load(path)
			if asset == null:
				_finish()
				return
			_native_assets.append(asset)
			if not _paths.is_empty() and Time.get_ticks_usec() >= until: return
		_thread = Thread.new()
		if _thread.start(_read.bind(draft),Thread.PRIORITY_LOW) != OK:
			_thread = null
			_finish()
			return
	if _thread != null and not _thread.is_alive():
		var script: Script = _thread.wait_to_finish()
		if not _retired: result = script
		_thread = null
		_finish()

func _read(prepare_roads: bool) -> Script:
	if cancelled(): return null
	var source: Script = load("res://editor/preview_compiler.gd")
	if source == null or cancelled(): return null
	# start_entry can now use both cached road scripts on the scene thread
	# while this thread finishes reading the controller and its controls.
	var road_preparation: Script = load("res://editor/road_preparation.gd") if prepare_roads else null
	var roads: Script = load("res://track/creator_road_geometry.gd") if prepare_roads else null
	if cancelled() or (prepare_roads and road_preparation == null): return null
	_compiler_ready.call_deferred(source,roads)
	return load("res://core/features/editor.gd")

func _compiler_ready(source: Script, roads: Script) -> void:
	compiler = source
	road_geometry = roads

func _finish() -> void:
	done = true
	_native_assets.clear()
	set_process(false)
	completed.emit()

func _exit_tree() -> void:
	cancel()
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
