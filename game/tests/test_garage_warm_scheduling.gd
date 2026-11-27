extends SceneTree
## Regression: CanvasItem redraw/resize must never dispatch optional GPU warming.
var checks: int=0
var failures: int=0
var output: String="res://../build/native-shader-preparation-2026-10-28/warm-scheduling"
var studio: Node
var permission: Dictionary={"allowed":true,"limit":-1}
func _initialize() -> void: run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok: failures+=1;print("FAIL: ",label)
func frames(count: int=4) -> void:
	for index: int in range(count): await process_frame
func allowed() -> bool:
	return permission.allowed and (permission.limit<0 or studio.warm_draws<permission.limit)
func targets_paused() -> bool:
	if studio.showroom_viewport.render_target_update_mode != SubViewport.UPDATE_DISABLED: return false
	for view: SubViewport in studio.reflections.views:
		if view.render_target_update_mode != SubViewport.UPDATE_DISABLED: return false
	return true
func stopped() -> void:
	var deadline: int=Time.get_ticks_msec()+120000
	while studio.warming and Time.get_ticks_msec()<deadline: await process_frame
	check(not studio.warming,"an explicit warming invocation returns after preparation or permission loss")
func run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="): output=argument.trim_prefix("--output=")
	var config:=ConfigFile.new();config.set_value("backend","url","");assert(config.save("user://backend.cfg")==OK)
	OS.unset_environment("BMT_API_URL")
	root.size=Vector2i(1280,720)
	Engine.max_fps=60
	studio=load("res://ui/garage_preloaded_studio.gd").new()
	studio.vehicle_id="compact";studio.garage_mode=true;studio.framing_scale=0.84
	studio.size=Vector2(1168,360);studio.permitted=allowed
	studio.warm()
	check(studio.warm_draws==0 and not studio.warming,"pre-tree warming request does no work")
	root.add_child(studio)
	var deadline: int=Time.get_ticks_msec()+120000
	while not studio.showroom_ready and Time.get_ticks_msec()<deadline: await process_frame
	check(studio.showroom_ready,"original cooperative construction completes")
	await frames(8)
	check(studio.warm_draws==0,"construction does not schedule optional warming through CanvasItem._draw")
	var before: int=studio.warm_draws
	studio.queue_redraw();studio.size=Vector2(1200,368)
	await frames(6)
	check(studio.warm_draws==before,"redraw and resize do not submit optional warm frames")
	permission.allowed=false
	studio.warm()
	await frames(3)
	check(studio.warm_draws==before and not studio.warming,"permission loss prevents explicit warming")
	permission.allowed=true
	studio.warm()
	studio.pause_warmup()
	check(targets_paused(),"navigation cancels an already armed optional draw on all three targets")
	await stopped()
	check(not studio.prepared,"a retracted draw cannot mark the live image ready")
	before=studio.warm_draws
	permission.limit=studio.warm_draws+2
	studio.warm();studio.warm()
	await stopped()
	check(studio.warm_draws==before+2,"one explicit invocation submits exactly two frames before its gate closes")
	check(not studio.prepared and studio.showroom_ready,"interrupted warming retains the assembled studio for another draw")
	before=studio.warm_draws
	studio.queue_redraw();studio.size=Vector2(1168,360)
	await frames(6)
	check(studio.warm_draws==before,"paused preparation stays paused through another canvas redraw")
	permission.limit=-1
	studio.warm()
	await stopped()
	check(studio.prepared,"explicit resume prepares the exact live view")
	check(not studio.read_only and studio.camera.fov==40.0,"live preparation never switches to the carousel camera")
	before=studio.warm_draws
	studio.queue_redraw()
	await frames(4)
	check(studio.warm_draws==before,"prepared studios do not restart warming on canvas redraw")
	var geometry: Dictionary = {}
	for node: GeometryInstance3D in studio.camera.get_parent().find_children("*","GeometryInstance3D",true,false):
		geometry[node] = [node.visible,node.extra_cull_margin]
	var prepared_size: Vector2i=studio.showroom_viewport.size
	var prepared_image: Image
	if DisplayServer.get_name()!="headless": prepared_image=studio.showroom_viewport.get_texture().get_image()
	studio.set_menu_departing(true)
	studio.adopt()
	var destination:=Control.new()
	root.add_child(destination)
	studio.reparent(destination,false)
	studio.size+=Vector2(32,8)
	await frames(3)
	check(targets_paused() and studio.showroom_viewport.size==prepared_size,"moving a prepared showroom preserves its texture and keeps all three native targets paused during layout")
	if prepared_image!=null:
		var held_image: Image=studio.showroom_viewport.get_texture().get_image()
		check(held_image.get_data()==prepared_image.get_data(),"the full prepared frame survives reparenting and resizing during the slide")
	studio.set_menu_departing(false)
	check(not targets_paused() and studio.showroom_viewport.size!=prepared_size,"the destination applies its final size and resumes native drawing on arrival")
	check(studio.adopted and not studio.permitted.is_valid(),"live adoption releases optional preparation")
	var restored: bool=not geometry.is_empty()
	for node: GeometryInstance3D in geometry:
		restored = restored and geometry[node] == [node.visible,node.extra_cull_margin]
	check(restored,"live adoption preserves all geometry visibility and culling margins")
	check(studio.reflections.views.size()==2 and studio.showroom_viewport.msaa_3d==Viewport.MSAA_4X,"both original reflections and live sampling remain")
	await frames(8)
	var target: String=ProjectSettings.globalize_path(output)
	DirAccess.make_dir_recursive_absolute(target)
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		studio.showroom_viewport.get_texture().get_image().save_png(target.path_join("studio.png"))
	var report: Dictionary={"checks":checks,"failures":failures,"warm_draws":studio.warm_draws,"max_draw_ms":studio.max_draw_ms}
	FileAccess.open(target.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	destination.queue_free();studio=null
	await frames(32)
	print("GARAGE_WARM_SCHEDULING ",JSON.stringify(report))
	quit(1 if failures else 0)
