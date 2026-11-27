extends Node
## One account-bound, optional studio. Asset reads precede idle-only native work.
var Studio: Script:
	get: return load("res://ui/garage_preloaded_studio.gd")
var Pictures: Script
const PICTURE_SCRIPT: String = "res://ui/garage_shared_pictures.gd"
const Assets = preload("res://ui/garage_studio_assets.gd")
const IDLE_MENUS: Array[String] = ["account","tracks","rivalry","challenges","settings","profile","biome","store"]
const MAX_PENDING: int=4
const STARTUP_STALL_MS := 15000
const GarageState = preload("res://core/garage_state.gd")
const RaceState = preload("res://core/race_state.gd")
const NavigationState = preload("res://core/navigation_state.gd")
var garage_state: GarageState
var race_state: RaceState
var navigation: NavigationState
var records: LocalRecords
var header_cache: Node
var achievements: Node
var profile_scope: Callable
var startup_ready: Callable
var menu_presented: Callable
var menu_content_size: Callable
var background_allowed: Callable
var foreground_allowed: Callable
var pressure_requested: Callable
var motion_running: Callable
var identity_busy: Callable
var studio: Control
var _menu_inset := Vector2(36,100)
var idle_ms: int=250
var last_input: int=0
var foreground: bool=true
var evicted: bool=false
var _touches: Dictionary={}
var _pin: Dictionary={}
var _wanted: Array[String]=[]
var _pending: Array[String]=[]
var _resources: Dictionary={}
var _failed: Dictionary={}
var _next_audit: int=0
var _tree_ref: WeakRef
var _menu_drawn: bool=false
var preparing_initial: bool=false
var picture_service: Node
var picture_records: LocalRecords
var _pictures_dirty: bool=true
var _picture_waiters: int=0

func _ready() -> void:
	_tree_ref=weakref(get_tree())
	preload("res://ui/preview_touch_input.gd").bind(self)
	last_input=Time.get_ticks_msec()
	if DisplayServer.get_name()=="headless": _menu_drawn=true
	else: RenderingServer.frame_post_draw.connect(_menu_presented,CONNECT_ONE_SHOT)

func _menu_presented() -> void:
	_menu_drawn=true

func prepare_initial_studio() -> void:
	# Prepare the camera and reflection pipelines during sign-in or restoration.
	# Keep the same view for the first Garage visit.
	if DisplayServer.get_name()=="headless" or navigation.screen not in ["account","restoring"]: return
	var owner := records
	var profile: String = profile_scope.call()
	var vehicle := VehicleCatalog.selected
	var input_time := last_input
	var last_progress := Time.get_ticks_msec()
	var previous: Array = []
	var unchanged_frames := 0
	var loading_car: Node3D
	var original_budget := 0
	preparing_initial=true
	while is_inside_tree() and not is_queued_for_deletion():
		if records!=owner or profile_scope.call()!=profile or VehicleCatalog.selected!=vehicle or navigation.screen not in ["account","restoring"]: break
		if evicted or not foreground or not foreground_allowed.call() or not background_allowed.call() or pressure_requested.call(): break
		if input_time!=last_input or not _touches.is_empty() or Input.is_anything_pressed(): break
		request_entry_assets()
		if not _failed.is_empty(): break
		_prepare_studio()
		if is_instance_valid(studio) and is_instance_valid(studio.car) and loading_car != studio.car:
			# The restoring screen can spend a full frame building the car.
			loading_car = studio.car
			original_budget = loading_car.build_budget_us
			loading_car.build_budget_us = 16000
		if is_instance_valid(studio) and studio.prepared: break
		var progress := _initial_progress()
		if progress != previous:
			previous = progress
			last_progress = Time.get_ticks_msec()
			unchanged_frames = 0
		else:
			unchanged_frames += 1
			# One expensive GPU draw or another startup script can occupy an
			# entire frame. Stop only after repeated polls without progress.
			if unchanged_frames >= 30 and Time.get_ticks_msec()-last_progress >= STARTUP_STALL_MS: break
		await get_tree().process_frame
	if is_instance_valid(loading_car): loading_car.build_budget_us = original_budget
	preparing_initial=false
	pause_studio_warmup()

func _initial_progress() -> Array:
	var progress := [_menu_drawn,_resources.size(),_pending.size()]
	for path: String in _pending:
		var value: Array = []
		ResourceLoader.load_threaded_get_status(path,value)
		progress.append(value.front() if not value.is_empty() else 0.0)
	if is_instance_valid(studio):
		progress.append_array([studio.showroom_ready,studio._warm_setup_ready,studio.warm_draws])
		if is_instance_valid(studio.car):
			progress.append_array([studio.car.model_yields,studio.car.model_ready])
	return progress

func _spec() -> Dictionary:
	var id: String=VehicleCatalog.selected
	return {"records":records,"profile":profile_scope.call(),"vehicle":id,"paint":VehicleLivery.for_car(records.settings,id),"parts":VehicleCustomisation.for_car(records.settings,id),"wear":VehicleCondition.read(records,id),"simple":true}

func invalidate() -> void:
	_next_audit=0
	_pictures_dirty=true
	if not evicted: set_process(true)

func _sync_pictures() -> void:
	if Pictures == null:
		Pictures = load(PICTURE_SCRIPT)
	if not is_instance_valid(picture_service) or picture_records!=records:
		if picture_records!=null and picture_records.appearance_committed.is_connected(invalidate): picture_records.appearance_committed.disconnect(invalidate)
		if is_instance_valid(picture_service):
			picture_service.ready_pictures.clear()
			remove_child(picture_service)
			picture_service.queue_free()
		picture_records=records
		picture_records.appearance_committed.connect(invalidate)
		_pictures_dirty=true
		picture_service=Pictures.new()
		picture_service.header_cache=header_cache
		picture_service.can_render=_pictures_allowed
		add_child(picture_service)
	if _pictures_dirty:
		picture_service.warm_records(picture_records,false)
		_pictures_dirty=false

func _pictures_allowed() -> bool:
	if not is_inside_tree() or not foreground_allowed.call() or not background_allowed.call() or pressure_requested.call(): return false
	if motion_running.call(): return false
	if is_instance_valid(header_cache) and header_cache.capture_active(): return false
	if not is_instance_valid(garage_state.page):
		return _picture_waiters>0 or (is_instance_valid(studio) and studio.prepared)
	if not garage_state.page.is_visible_in_tree(): return true
	var page: Control=garage_state.page
	if page.progressive_entry and page.showroom.preparing: return false
	return page.section!="cars" and is_instance_valid(page._preview_service) and page._preview_service.renderer==null and (page._menu_motion==null or not page._menu_motion.is_running())

func pictures_ready() -> bool:
	_pictures_dirty=true
	_sync_pictures()
	return is_instance_valid(picture_service) and picture_records==records and picture_service.pictures_ready()

func picture_pool() -> Dictionary:
	# This is an explicit Garage entry, including a requested capture screen.
	# Share ownership even when it is the initial destination.
	_sync_pictures()
	return picture_service.ready_pictures if is_instance_valid(picture_service) and picture_records==records else {}

func prepare_pictures(still_current: Callable=Callable()) -> bool:
	_pictures_dirty=true
	_sync_pictures()
	if DisplayServer.get_name()=="headless": return picture_service.pictures_ready()
	var current_service: Node=picture_service
	var current_records: LocalRecords=picture_records
	_picture_waiters+=1
	current_service.idle_ms=0
	var deadline: int=Time.get_ticks_msec()+45000
	while is_inside_tree() and is_instance_valid(current_service) and not current_service.pictures_ready():
		if records!=current_records or (still_current.is_valid() and not still_current.call()): break
		# Startup remains bounded. An explicit, cancellable navigation keeps its
		# request until the exact picture is ready rather than losing the click.
		if not still_current.is_valid() and Time.get_ticks_msec()>deadline: break
		await get_tree().process_frame
	_picture_waiters-=1
	if is_instance_valid(picture_service) and _picture_waiters==0: picture_service.idle_ms=750
	return is_instance_valid(current_service) and records==current_records and current_service.pictures_ready()

func _process(_delta: float) -> void:
	_poll_loads()
	if evicted:
		set_process(not _pending.is_empty())
		return
	# The first menu stays independent. Missing header pictures have priority;
	# the live Garage then prepares before unrelated carousel cache misses.
	if not is_inside_tree() or not startup_ready.call() or not menu_presented.call(): return
	if is_instance_valid(race_state.game) or is_instance_valid(race_state.loading) or race_state.starting:
		if is_instance_valid(picture_service): picture_service.suspend_previews()
		_reset()
		# Poll remaining owned reads, then sleep until navigation wakes us.
		set_process(not _pending.is_empty())
		return
	if motion_running.call():
		pause_studio_warmup()
		return
	# Worker reads can overlap header work and the wait before compiling native
	# presentation code. They use public scene paths without constructing a view.
	if navigation.screen in IDLE_MENUS and not identity_busy.call() and presentation_idle(0):
		request_entry_assets()
	if Pictures == null and (not foreground or not foreground_allowed.call() or not background_allowed.call() or pressure_requested.call()): return
	if is_instance_valid(header_cache) and header_cache.captures_pending() and not is_instance_valid(garage_state.page) and (navigation.screen not in ["biome","store"] or header_cache.capture_active()):
		# A save can queue a header while an optional carousel render is active.
		# Retire that render before granting the header its exclusive opportunity.
		if is_instance_valid(picture_service) and picture_service.renderer!=null: picture_service.suspend_previews()
		if is_instance_valid(studio) and not studio.prepared: _discard_studio()
		return
	if not _picture_script_ready(): return
	if _pictures_dirty or picture_records!=records: _sync_pictures()
	if is_instance_valid(picture_service):
		var allowed: bool=background_allowed.call() and foreground_allowed.call() and not pressure_requested.call()
		if not allowed: picture_service.suspend_previews()
		picture_service.set_process(allowed)
	if is_instance_valid(picture_service) and picture_service.renderer!=null: return
	if is_instance_valid(garage_state.page):
		_reset()
		set_process(not _pending.is_empty())
		return
	_prepare_studio()

func _prepare_studio() -> void:
	if not _allowed(false): return
	if studio==null:
		for path: String in _wanted:
			if not _resources.has(path): return
		studio=Studio.new()
		studio.name="PreloadedGarageStudio"
		studio.vehicle_id=_pin.vehicle
		studio.simple_model=_pin.simple
		studio.garage_mode=true
		studio.framing_scale=0.84
		studio.livery=_pin.paint.duplicate(true)
		studio.customisation=_pin.parts.duplicate(true)
		studio.condition=_pin.wear.duplicate(true)
		studio.record_settings={"music_record":records.settings.get("music_record",preload("res://soundtrack/record_library.gd").DEFAULT_ID)}
		studio.achievement_service=achievements
		studio.permitted=_allowed
		studio.can_begin_studio=_allowed.bind(false)
		studio.position=Vector2(-16384,-16384)
		studio.size=_studio_size()
		add_child(studio)
	else:
		studio.fit_for_window(_studio_size())
	if studio.showroom_ready and not studio.warming and not studio.prepared: studio.warm()

func request_entry_assets() -> void:
	if evicted or not foreground or not foreground_allowed.call() or pressure_requested.call() or not background_allowed.call(): return
	if is_instance_valid(garage_state.page) or is_instance_valid(race_state.game) or is_instance_valid(race_state.loading) or race_state.starting: return
	var now: int = Time.get_ticks_msec()
	if now>=_next_audit or _pin.get("records")!=records or _pin.get("vehicle")!=VehicleCatalog.selected or _pin.get("profile")!=profile_scope.call():
		_next_audit=now+250
		var current: Dictionary = _spec()
		if current!=_pin:
			_reset()
			_pin=current
			_wanted=Assets.paths(current.vehicle,current.simple,current.parts)
			if current.paint.pattern!="plain": _wanted.append(LiveryCatalog.ROOT+current.paint.pattern+".svg")
			if current.paint.stickers.hood.id!="none" or current.paint.stickers.roof.id!="none": _wanted.append(LiveryCatalog.ROOT+"stickers.svg")
	for path: String in _wanted:
		if _pending.size()>=MAX_PENDING: break
		if _resources.has(path) or _pending.has(path) or _failed.has(path): continue
		if not ResourceLoader.exists(path):
			_failed[path]=true
			continue
		# The headless mesh RID allocator must finish reading before construction.
		if DisplayServer.get_name()=="headless": _resources[path]=load(path)
		elif ResourceLoader.load_threaded_request(path)==OK: _pending.append(path)

func _studio_size() -> Vector2:
	var screen_size: Vector2 = get_viewport().get_visible_rect().size
	var body: Vector2 = menu_content_size.call() if menu_content_size.is_valid() else Vector2.ZERO
	if body.x <= 0.0 or body.y <= 0.0:
		body = screen_size - _menu_inset
	else:
		_menu_inset = screen_size - body
	# The selection page has a 60-unit rail, 12-unit gutter, three 8-unit
	# row gaps and a standard 58-unit action row. The carousel scales by height.
	var carousel: float = preload("res://ui/garage_studio_style.gd").carousel_height(screen_size.y)
	return Vector2(maxf(1.0,body.x-72.0),maxf(160.0,body.y-carousel-82.0))

func _allowed(for_render: bool=true) -> bool:
	if evicted or not foreground or not is_inside_tree() or is_queued_for_deletion() or _pin.is_empty(): return false
	if (not preparing_initial and not startup_ready.call()) or not background_allowed.call(): return false
	if records!=_pin.records or profile_scope.call()!=_pin.profile or VehicleCatalog.selected!=_pin.vehicle: return false
	# Restoring has already selected the owner. A guest bootstrap may still
	# be checking the service. The pin above rejects an actual owner change.
	if is_instance_valid(race_state.game) or is_instance_valid(garage_state.page) or (not preparing_initial and identity_busy.call()): return false
	if navigation.screen not in IDLE_MENUS and not (preparing_initial and navigation.screen=="restoring"): return false
	if motion_running.call(): return false
	if pressure_requested.call() or not _touches.is_empty() or Input.is_anything_pressed(): return false
	var focus: Control=get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit: return false
	# Decode/build ahead of an early Garage click; expensive first draws still
	# wait for the full deliberate-input idle window after the menu is visible.
	return _menu_drawn and (preparing_initial or Time.get_ticks_msec()-last_input>=(idle_ms if for_render else mini(idle_ms,150)))

func presentation_idle(quiet_ms: int = -1) -> bool:
	if not foreground or not _menu_drawn or not _touches.is_empty() or Input.is_anything_pressed(): return false
	var quiet: int = maxi(750,idle_ms) if quiet_ms < 0 else quiet_ms
	if Time.get_ticks_msec()-last_input<quiet: return false
	var focus: Control=get_viewport().gui_get_focus_owner()
	return not focus is LineEdit and not focus is TextEdit

func take() -> Control:
	if studio==null or not studio.showroom_ready or _pin!=_spec():
		# The foreground constructor can still reuse the decoded public assets.
		_reset(true)
		return null
	# A tap can arrive after a window resize and before the next preload tick.
	studio.fit_for_window(_studio_size())
	var result: Control=studio
	studio=null
	if motion_running.call(): result.set_menu_departing(true)
	result.adopt()
	remove_child(result)
	_resources.clear()
	_pin.clear()
	_wanted.clear()
	return result

func evict() -> void:
	evicted=true
	if is_instance_valid(picture_service):
		picture_service.ready_pictures.clear()
		remove_child(picture_service)
		picture_service.queue_free()
		picture_service=null
	_pictures_dirty=true
	_reset()
	set_process(not _pending.is_empty())

func _discard_studio() -> void:
	if is_instance_valid(studio):
		studio.permitted=Callable()
		remove_child(studio)
		studio.queue_free()
	studio=null

func _reset(retain_assets_for_entry: bool=false) -> void:
	_discard_studio()
	_pin.clear()
	_wanted.clear()
	if not retain_assets_for_entry: _resources.clear()
	_failed.clear()

func has_work() -> bool:
	return studio!=null or not _resources.is_empty() or not _pending.is_empty() or is_instance_valid(picture_service)

func residency(seen: Dictionary={}) -> Dictionary:
	var result: Dictionary={"preload_asset_bytes":32*1024*1024 if not _resources.is_empty() or not _pending.is_empty() else 0,"preload_scene_bytes":0,"preload_viewport_gpu_bytes":0}
	if is_instance_valid(picture_service):
		result.preload_picture_gpu_bytes=picture_service.picture_bytes(seen)
		result.preload_picture_io_cpu_bytes=16*1024*1024 if picture_service.worker!=null or not picture_service.pending_writes.is_empty() else 0
		if picture_service.renderer!=null:
			result.preload_picture_scene_bytes=load("res://track/prepared_world_cache.gd")._resource_bytes(picture_service.renderer,{})
			var pixels: int=0
			for viewport: SubViewport in picture_service.renderer.find_children("*","SubViewport",true,false): pixels+=viewport.size.x*viewport.size.y*16
			result.preload_picture_viewport_gpu_bytes=pixels
	if is_instance_valid(studio):
		result.preload_asset_bytes=4*1024*1024
		result.preload_scene_bytes=load("res://track/prepared_world_cache.gd")._resource_bytes(studio,{})
		for view: SubViewport in studio.find_children("*","SubViewport",true,false): result.preload_viewport_gpu_bytes+=view.size.x*view.size.y*16
	return result

func _poll_loads() -> void:
	for index: int in range(_pending.size()-1,-1,-1):
		var path: String=_pending[index]
		var status: int=ResourceLoader.load_threaded_get_status(path)
		if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS: continue
		if status==ResourceLoader.THREAD_LOAD_LOADED:
			var resource: Resource=ResourceLoader.load_threaded_get(path)
			if not evicted and _wanted.has(path): _resources[path]=resource
		else:
			# A failed threaded request still owns an engine request token.
			# Consume its terminal result so a later retry can actually reload.
			if status==ResourceLoader.THREAD_LOAD_FAILED: ResourceLoader.load_threaded_get(path)
			_failed[path]=true
		_pending.remove_at(index)

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled: _touches[event.index]=true
		else: _touches.erase(event.index)
	var active: bool=event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventKey or event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value)>0.2) or (event is InputEventMouseMotion and event.button_mask!=0)
	if active:
		last_input=Time.get_ticks_msec()
		pause_studio_warmup()

func pause_studio_warmup() -> void:
	if is_instance_valid(studio): studio.pause_warmup()

func _release_preview_touch(index: int) -> void:
	if _touches.has(index):
		_touches.erase(index)
		last_input=Time.get_ticks_msec()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:
		foreground=false
		_touches.clear()
	if what in [NOTIFICATION_APPLICATION_FOCUS_IN,NOTIFICATION_APPLICATION_RESUMED]:
		foreground=true
		last_input=Time.get_ticks_msec()
		invalidate()
	if what==NOTIFICATION_PREDELETE and not _pending.is_empty():
		_retire(_pending.duplicate(),_tree_ref)
		_pending.clear()

static func _retire(paths: Array[String],tree_ref: WeakRef) -> void:
	var pending: Array[String]=[]
	for path: String in paths:
		var status: int=ResourceLoader.load_threaded_get_status(path)
		if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS: pending.append(path)
		elif status in [ResourceLoader.THREAD_LOAD_LOADED,ResourceLoader.THREAD_LOAD_FAILED]: ResourceLoader.load_threaded_get(path)
	var tree: Object=tree_ref.get_ref() if tree_ref!=null else null
	if not pending.is_empty() and is_instance_valid(tree): tree.process_frame.connect(_retire.bind(pending,tree_ref),CONNECT_ONE_SHOT)

func _picture_script_ready() -> bool:
	if Pictures != null: return true
	# Daily has no Garage preview consumer. Keep first-use picture/model
	# imports for an explicit Garage entry or another eligible menu page.
	if is_inside_tree() and navigation.screen == "daily" and _picture_waiters == 0: return false
	# Wait until the first menu has drawn and deliberate input has settled.
	# Requiring another screen to load CarVisual first left initial-menu idle
	# preparation permanently disabled after the menu-shell split.
	# Script compilation stays on the owner thread; public scene/PNG reads keep
	# their existing workers after the presentation types are available.
	if motion_running.call() or identity_busy.call(): return false
	var quiet_ms: int = idle_ms if navigation.screen in IDLE_MENUS else -1
	if not presentation_idle(quiet_ms): return false
	Pictures = load(PICTURE_SCRIPT)
	return true
