extends SceneTree

var directory: String
var quality: String
var stage: String
var rows: Array = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	quality = args[0]
	stage = args[1]
	directory = ProjectSettings.globalize_path("res://../build/competition-models").path_join(stage).path_join(quality)
	DirAccess.make_dir_recursive_absolute(directory)
	root.size = Vector2i(1000, 740)
	Engine.time_scale = 0.0
	var base: Script = preload("res://vehicle/modular_car_base.gd")
	var prepared: Script = preload("res://vehicle/prepared_car_cache.gd")
	var garage: Script = preload("res://ui/garage_car_cache.gd")
	if "--source" in args:
		base.enabled = false
		prepared.enabled = false
		garage.enabled = false
	for id: String in VehicleCatalog.IDS:
		if args.size() > 2 and not id in args and not args[2].begins_with("--"):
			continue
		var view := CarShowroom.new()
		view.vehicle_id = id
		view.simple_model = quality == "simple"
		view.read_only = true
		view.size = Vector2(1000, 740)
		view.livery = VehicleLivery.defaults(id)
		view.customisation = VehicleCustomisation.defaults()
		var hits: int = base.hits
		root.add_child(view)
		while not view.showroom_ready or not view.car.model_ready:
			await process_frame
		var total: int = 0
		var pieces: Array = []
		for node: MeshInstance3D in view.car.find_children("*", "MeshInstance3D", true, false):
			if node.mesh == null or not node.is_visible_in_tree() or node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				continue
			var count: int = node.mesh.get_faces().size() / 3
			total += count
			pieces.append({"path": str(view.car.get_path_to(node)), "triangles": count, "mesh": node.mesh.resource_path, "aabb": str(node.mesh.get_aabb())})
		print("MODEL ", id, " ", total, " base hits ", base.hits - hits)
		rows.append({"vehicle": id, "triangles": total, "base_hits": base.hits - hits, "pieces": pieces})
		if not "--counts" in args:
			var key: DirectionalLight3D = view.car.get_parent().find_child("StudioKey",true,false)
			key.shadow_enabled = true
			view.car.get_parent().find_child("PreparedStudioShadow",true,false).hide()
			for shot: Array in [["front", -0.70, 0.31, 1.0], ["rear", 2.45, 0.31, 1.0], ["side", PI*0.5, 0.25, 1.0], ["top", -0.4, 1.20, 1.2], ["distance", -0.4, 1.02, 3.1]]:
				view.yaw = shot[1]
				view.elevation = shot[2]
				view.zoom = shot[3]
				view._orbit()
				view.showroom_viewport.size = Vector2i(1360,960)
				for frame: int in range(8):
					view.invalidate_render()
					await process_frame
					await RenderingServer.frame_post_draw
				var image: Image = view.showroom_viewport.get_texture().get_image()
				assert(image.save_png(directory.path_join(id+"-"+shot[0]+".png")) == OK)
		view.free()
		await process_frame
	FileAccess.open(directory.path_join("inventory.json"), FileAccess.WRITE).store_string(JSON.stringify(rows,"\t"))
	quit()
