extends SceneTree
## GRA01-GRA03: physical mirror projection, real selection framing and native views.
var checks: int = 0
var failures: int = 0
var output: String = "res://../docs/evidence/garage-reflection-alignment-2026-11-17/after"
var samples: Array[Dictionary] = []
var page: GaragePage

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ",label)

func settle() -> void:
	for frame: int in range(8):
		page.showroom.invalidate_render()
		await process_frame
	if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw

func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	check(root.get_texture().get_image().save_png(output.path_join(label+".png")) == OK,"capture "+label)

func alignment(label: String) -> void:
	var view: CarShowroom = page.showroom
	view.reflections.sync()
	var max_error: float = 0.0
	# A real mirror shows each point where the main camera would see its
	# virtual counterpart below the plane. This includes the contact plane.
	for index: int in range(2):
		var plane: float = -0.025 if index == 0 else GarageEnvironment.DECK_HEIGHT
		var mirror: Camera3D = view.reflections.cameras[index]
		var pixels: Vector2 = Vector2(view.reflections.views[index].size)
		for x: float in [-1.5,0.0,1.5]:
			for z: float in [-1.5,0.0,1.5]:
				for height: float in [0.0,0.5,1.5]:
					var point := Vector3(x,plane+height,z)
					var virtual_point := Vector3(x,plane-height,z)
					var expected: Vector2 = view.camera.unproject_position(virtual_point)
					var uv: Vector2 = mirror.unproject_position(point)/pixels
					var actual: Vector2 = Vector2(1.0-uv.x,uv.y)*Vector2(view.showroom_viewport.size)
					max_error = maxf(max_error,actual.distance_to(expected))
	check(max_error < 0.8,"physical mirror projection within 0.8 display pixels: "+label+" error="+str(max_error))
	samples.append({"label":label,"error_pixels":max_error,"h_offset":view.camera.h_offset,"v_offset":view.camera.v_offset,"viewport":var_to_str(view.showroom_viewport.size)})

func run() -> void:
	OS.set_environment("BMT_API_URL","")
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="): output = argument.trim_prefix("--output=")
	output = ProjectSettings.globalize_path(output)
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(1280,720)
	root.content_scale_size = root.size
	var directory: String = ProjectSettings.globalize_path("res://../build/garage-reflection-alignment/profile-"+TrackLibrary.unique_id())
	DirAccess.make_dir_recursive_absolute(directory)
	var records := LocalRecords.new(directory.path_join("records.json"))
	records.settings = {"music_enabled":false,"selected_car":"compact"}
	VehicleCatalog.selected = "compact"
	page = GaragePage.new()
	page.records = records
	page.cached_carousel = true
	page.preview_can_render = func() -> bool: return false
	root.add_child(page)
	MenuStyle.fill(page)
	while not page.showroom.showroom_ready: await process_frame
	page._finish_menu_move()
	await settle()
	var view: CarShowroom = page.showroom
	for dimensions: Vector2i in [Vector2i(1280,720),Vector2i(960,540)]:
		root.size = dimensions
		root.content_scale_size = dimensions
		await settle()
		check(not is_zero_approx(view.camera.h_offset),"selection has sideways framing "+str(dimensions))
		for index: int in range(VehicleCatalog.IDS.size()):
			page.preview_car(index)
			check(view.reflections.enabled,"reflection remains enabled during selection "+view.vehicle_id)
			view.finish_car_transition()
			await settle()
			alignment("selection-"+view.vehicle_id+"-"+str(dimensions.x))
			await capture("selection-"+view.vehicle_id+"-"+str(dimensions.x))
		# Updating only the optical offsets must invalidate the reflection state.
		var original_h: float = view.camera.h_offset
		view.camera.h_offset += 0.45
		view.camera.v_offset = 0.2
		alignment("offset-only-change-"+str(dimensions.x))
		view.camera.h_offset = original_h
		view.camera.v_offset = 0.0
		view.rotate_view(Vector2(35,-8))
		view.set_zoom(0.87)
		await settle()
		alignment("rotated-and-zoomed-"+str(dimensions.x))
		await capture("rotated-and-zoomed-"+str(dimensions.x))
		view.reset_view()
	page._show_section("care")
	page._finish_menu_move()
	await settle()
	check(is_zero_approx(view.camera.h_offset),"selected-car section clears sideways framing")
	alignment("selected-car")
	await capture("selected-car")
	page._show_section("cars")
	page._finish_menu_move()
	await settle()
	alignment("return-to-selection")
	page.hide()
	check(view.reflections.views.all(func(v: SubViewport) -> bool: return v.render_target_update_mode == SubViewport.UPDATE_DISABLED),"hidden Garage stops captures")
	page.show()
	await settle()
	alignment("reshown-selection")
	var report: Dictionary = {"checks":checks,"failures":failures,"renderer":RenderingServer.get_current_rendering_method(),"engine":Engine.get_version_info().string,"samples":samples}
	page.queue_free()
	for frame: int in range(6): await process_frame
	FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	print("GARAGE_REFLECTION_ALIGNMENT ",JSON.stringify(report))
	quit(1 if failures else 0)
