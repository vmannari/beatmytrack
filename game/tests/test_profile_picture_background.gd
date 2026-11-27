extends SceneTree
## PCB01-PCB03: restore before any UI frame and at the real App resume boundary.
const Icons = preload("res://ui/header_car_icons.gd")
var checks: int = 0
var failures: int = 0
var output: String
var timings: Array[float] = []
var app: Node
var first_header: bool = false
var app_script: String = "res://core/app.gd"

func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; printerr("FAIL: ",label)
func frames(count: int = 4) -> void:
	for _frame: int in range(count): await process_frame
func pixels_equal(texture: Texture2D, expected: Image) -> bool:
	if texture == null: return false
	var pixels: Image = texture.get_image()
	pixels.clear_mipmaps()
	return pixels.get_data() == expected.get_data()
func restore(cache: Node) -> void:
	var start: int = Time.get_ticks_usec()
	cache.restore_selected()
	timings.append(float(Time.get_ticks_usec()-start)/1000.0)
func watch_header(node: Node) -> void:
	if node.name != "MenuProfileCar" or first_header: return
	node.ready.connect(func() -> void:
		first_header = true
		check(node.preview.texture != null,"actual App header has its saved picture at ready, before its first draw")
		check(not is_instance_valid(node._placeholder) or not node._placeholder.visible,"actual App first header has no visible placeholder")
	,CONNECT_ONE_SHOT)

func batch_review(folder: String, expected: Image) -> void:
	var owner := LocalRecords.new(folder.path_join("batch/records.json"))
	var directory: String = owner.path.get_base_dir().path_join("header_appearance_icons")
	DirAccess.make_dir_recursive_absolute(directory)
	var ids: Array[String] = ["kart","compact","forklift","electric","hovercraft"]
	var paints: Dictionary = {}
	for id: String in ids:
		var paint: Dictionary = VehicleLivery.defaults(id)
		paint.colors.body = "3388aa"
		paints[id] = paint
	owner.settings.vehicle_liveries = paints
	for id: String in ids:
		var path: String = directory.path_join(Icons.appearance_key(id,owner)+".png")
		if id == "forklift": FileAccess.open(path,FileAccess.WRITE).store_string("broken PNG")
		else: check(expected.save_png(path)==OK,"seed cached peer "+id)
	var cache: Node = load("res://ui/header_car_appearance_cache.gd").new()
	var admit: Array[bool] = [true]
	cache.allowed = func() -> bool: return false
	cache.read_allowed = func() -> bool: return admit[0]
	root.add_child(cache)
	cache.bind_records(owner)
	cache._process(0.0)
	cache.set_process(false)
	check(cache._io_jobs.size()==ids.size() and cache._io_jobs[0].vehicle=="kart","one batch begins with selected car")
	# A direct focus restore takes the selected result without dropping its peers.
	cache.restore_selected()
	check(cache.disk_hits==1 and cache._io_jobs.size()==ids.size()-1,"immediate restore retires only the duplicate read")
	var deadline: int = Time.get_ticks_msec()+5000
	while not cache._io.done and Time.get_ticks_msec()<deadline: await process_frame
	admit[0] = false
	cache._process(0.0)
	check(cache.disk_hits==1 and cache._io_jobs.size()==ids.size()-1,"closed read policy holds all completed peers")
	admit[0] = true
	cache._process(0.0)
	check(cache.disk_hits>1 and cache.disk_hits<=3 and cache._io!=null,"a frame uploads at most two peers")
	cache._process(0.0)
	check(cache.disk_hits==4 and cache._io==null and cache.captures==0,"cached peers finish despite corrupt file and without duplicate publication")
	check(not Icons.ready("forklift",owner),"corrupt file never becomes a ready texture")
	for id: String in ["kart","compact","electric","hovercraft"]:
		check(pixels_equal(Icons.texture(id,owner),expected),"batch keeps exact pixels for "+id)
	cache.queue_free()
	await frames()

func run() -> void:
	OS.set_environment("BMT_API_URL","")
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--evidence-root="): output=argument.trim_prefix("--evidence-root=")
		if argument.begins_with("--app-script="): app_script=argument.trim_prefix("--app-script=")
	DirAccess.make_dir_recursive_absolute(output)
	Icons.customized.clear()
	VehicleCatalog.selected = "kart"
	var folder: String = "user://background-pictures-"+TrackLibrary.unique_id()
	var records := LocalRecords.new(folder.path_join("records.json"))
	var paint: Dictionary = VehicleLivery.defaults("kart")
	paint.colors.body = "3388aa"
	records.settings = {"selected_car":"kart","vehicle_liveries":{"kart":paint},"music_enabled":false}
	var directory: String = folder.path_join("header_appearance_icons")
	DirAccess.make_dir_recursive_absolute(directory)
	var key: String = Icons.appearance_key("kart",records)
	# Real-sized PNG with distinctive exact pixels; this tests IO, not paint rendering.
	var expected: Image = load(Icons.DIRECTORY+"kart.png").get_image()
	expected.clear_mipmaps()
	expected.convert(Image.FORMAT_RGBA8)
	expected.set_pixel(0,0,Color("3388aa"))
	var path: String = directory.path_join(key+".png")
	check(expected.save_png(path)==OK,"save private correctly keyed PNG")
	var policy: Node = load("res://core/app.gd").new()
	policy.cloud_starting = true
	policy._publishing_slots_foreground = false
	var cache: Node = load("res://ui/header_car_appearance_cache.gd").new()
	cache.allowed = policy._header_car_work_allowed
	cache.read_allowed = policy._header_car_read_allowed
	cache.capture_allowed = func(_id: String) -> bool: return false
	root.add_child(cache)
	cache.bind_records(records)
	check(cache.disk_hits==0 and cache._io==null,"fixture begins before any worker-processing frame")
	paused = true
	restore(cache)
	check(pixels_equal(Icons.texture("kart",records),expected),"selected saved PNG restores exactly with the scene paused and no processing frame")
	check(cache.disk_hits==1 and cache.captures==0 and cache.canvas==null,"immediate restore performs one bounded read and creates no capture world")
	check(cache._jobs.is_empty(),"selected queued read is retired")
	restore(cache)
	check(cache.disk_hits==1,"repeated foreground/ready restore reuses RAM")
	paused = false
	# If a worker was already admitted, the eager result must publish only once.
	Icons.customized.clear()
	cache._scan()
	cache._process(0.0)
	check(cache._io!=null,"duplicate-read control admits a real worker")
	restore(cache)
	var deadline: int = Time.get_ticks_msec()+5000
	while not cache.idle() and Time.get_ticks_msec()<deadline: await process_frame
	check(cache.idle() and cache.disk_hits==2,"in-flight duplicate is reaped without a second publication")
	# Rendering/loading exclusions remain; a resumed race never does a PNG read.
	for blocker: String in ["game","race_loading","_feature_loading"]:
		Icons.customized.clear()
		var blocking: Node
		if blocker=="race_loading": blocking=load("res://ui/race_loading.gd").new()
		elif blocker=="_feature_loading": blocking=CanvasLayer.new()
		else: blocking=Node.new()
		policy.set(blocker,blocking)
		restore(cache)
		check(not Icons.customized.has(key) and cache.disk_hits==2,"no immediate PNG read during "+blocker)
		policy.set(blocker,null)
		blocking.free()
	# An account switch cannot pick up the previous owner's picture.
	var other := LocalRecords.new(folder.path_join("other/records.json"))
	other.settings=records.settings.duplicate(true)
	cache.bind_records(other)
	restore(cache)
	check(not Icons.ready("kart",other) and cache.disk_hits==2,"account replacement rejects previous owner's PNG")
	cache.bind_records(records)
	FileAccess.open(path,FileAccess.WRITE).store_string("broken PNG")
	restore(cache)
	check(not Icons.ready("kart",records) and cache.canvas==null,"corrupt PNG keeps the capture-free fallback")
	expected.save_png(path)
	cache.queue_free()
	await frames()
	policy.free()
	await batch_review(folder,expected)
	# Full App wiring: the selected saved PNG must precede the widget's ready.
	check(records.save_records()==OK,"save isolated App preferences")
	Icons.customized.clear()
	app=load(app_script).new()
	app.records=records
	app.library=TrackLibrary.new(folder.path_join("tracks"))
	app.cloud_root_override=folder.path_join("cloud")
	root.size=Vector2i(1280,720)
	root.content_scale_size=root.size
	node_added.connect(watch_header)
	root.add_child(app)
	deadline=Time.get_ticks_msec()+15000
	while not app.startup_complete and Time.get_ticks_msec()<deadline: await process_frame
	app.header_car_cache.set_process(false)
	Icons.customized.clear()
	app.race_area_mode="free"
	app._show_screen("tracks")
	deadline=Time.get_ticks_msec()+15000
	while not first_header and Time.get_ticks_msec()<deadline: await process_frame
	check(first_header and app.startup_complete,"actual App builds its first header")
	var header: Control=app.account_button.get_node("MenuProfileCar")
	check(pixels_equal(header.preview.texture,expected),"actual App header retains exact saved PNG pixels")
	app.header_car_cache.set_process(false)
	Icons.customized.clear()
	header.refresh()
	check(header.preview.texture==null,"resume control starts with an unloaded selected picture")
	# No process/draw occurs between focus/resume notifications and these checks.
	app.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	app.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(pixels_equal(header.preview.texture,expected),"App resume restores and refreshes the selected picture before another frame")
	var hits: int=app.header_car_cache.disk_hits
	app.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	check(app.header_car_cache.disk_hits==hits,"paired focus/resume notifications never duplicate the read")
	check(app.header_car_cache.captures==0 and app.header_car_cache.peak_worlds==0,"startup and resume create zero 3D picture studios")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(output.path_join("restored-profile.png"))==OK,"capture native profile after resume")
	app.queue_free()
	await frames(10)
	var report: Dictionary={"checks":checks,"failures":failures,"immediate_restore_ms":timings,"first_header_ready":first_header}
	FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	print("PROFILE_PICTURE_BACKGROUND ",JSON.stringify(report))
	quit(1 if failures else 0)
