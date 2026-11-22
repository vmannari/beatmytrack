extends "res://ui/garage_opening_showroom.gd"
## The original live studio, warmed offscreen and transferred without rebuilding.
var permitted: Callable
var record_settings: Dictionary={}
var prepared: bool=false
var adopted: bool=false
var warming: bool=false
var warm_draws: int=0
var max_draw_ms: float=0.0
var _warm_setup_ready: bool=false
var _prepared_window_size: Vector2i
var _prepared_target_size: Vector2i
var _selection_framing = preload("res://ui/garage_selection_camera.gd").new()

func _ready() -> void:
	preparing=false
	interaction_ready=true
	await _build_world()
	if not is_inside_tree() or is_queued_for_deletion(): return
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	super.update_records(record_settings)
	preload("res://ui/achievement_display.gd").update(self,achievement_service)
	_frame_selection()
	resized.connect(_frame_selection)
	_stop_draws()
	_warm_setup_ready=true

func _frame_selection() -> void:
	if adopted: return
	prepared = false
	var panel_width: float = preload("res://ui/garage_car_stats.gd").selection_width(size)
	_selection_framing.sync(self,true,panel_width/maxf(1.0,size.x))

func fit_for_window(dimensions: Vector2) -> void:
	size = dimensions
	# Screen scaling can change the render pixels without changing logical size.
	if prepared and (get_window().size != _prepared_window_size or showroom_viewport.size != _prepared_target_size):
		prepared = false
		refresh_thumbnail()

func invalidate_render() -> void:
	if adopted: super.invalidate_render()
	else: _render_dirty=true

func _process(delta: float) -> void:
	if adopted: super._process(delta)

func _allowed() -> bool:
	return not adopted and is_inside_tree() and not is_queued_for_deletion() and permitted.is_valid() and permitted.call()

func warm() -> void:
	if warming or prepared or not _warm_setup_ready or not _allowed(): return
	warming=true
	var graphics: Script = preload("res://rendering/graphics_preparation.gd")
	var ticket: Dictionary = graphics.begin_capture(camera.get_parent(),showroom_viewport,camera)
	# Settle the complete starting view and both reflections at their real size.
	# An interrupted or resized capture starts a fresh sequence on the next idle.
	var dimensions: Vector2i = showroom_viewport.size
	var window_size: Vector2i = get_window().size
	var draws: int = _settle_draw_count()
	for frame: int in range(draws):
		if not _allowed() or dimensions != showroom_viewport.size or window_size != get_window().size: break
		var began: int = Time.get_ticks_usec()
		_submit_render()
		warm_draws += 1
		if DisplayServer.get_name() == "headless": await get_tree().process_frame
		else: await RenderingServer.frame_post_draw
		if not _allowed() or dimensions != showroom_viewport.size or window_size != get_window().size: break
		max_draw_ms=maxf(max_draw_ms,(Time.get_ticks_usec()-began)/1000.0)
		if frame + 1 == draws:
			graphics.finish_capture(ticket,camera.get_parent(),showroom_viewport,camera)
			_prepared_window_size = window_size
			_prepared_target_size = dimensions
			prepared = true
	warming=false
	if not adopted: _stop_draws()

func adopt() -> void:
	adopted=true
	permitted=Callable()
	achievement_service=null
	customisation_orbit=Callable()
	_selection_framing=null
	mouse_filter=Control.MOUSE_FILTER_STOP
	if prepared:
		invalidate_render()
	else:
		studio_prepared.connect(func() -> void: prepared=true,CONNECT_ONE_SHOT)
		_start_opening()

func _stop_draws() -> void:
	_settle_draws=0
	_reflection_settle_draws=0
	if RenderingServer.frame_post_draw.is_connected(_finish_render): RenderingServer.frame_post_draw.disconnect(_finish_render)
	if is_instance_valid(showroom_viewport): showroom_viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	if reflections!=null:
		for view: SubViewport in reflections.views: view.render_target_update_mode=SubViewport.UPDATE_DISABLED
