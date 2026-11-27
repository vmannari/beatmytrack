extends SceneTree
## Explicit offline original-asset bake. Runtime loads these immutable meshes.
func _initialize() -> void: _bake.call_deferred()
func _bake() -> void:
	preload("res://vehicle/modular_car_base.gd").enabled = false
	preload("res://vehicle/prepared_car_cache.gd").enabled = false
	CompactCoachwork.use_baked = false
	CompactCoachwork.meshes.clear()
	var glazing=preload("res://vehicle/compact_glazing.gd")
	glazing.use_baked=false
	glazing.sheets.clear()
	var car := CarVisual.new()
	car.simple_model = true
	car.batch_parts = false
	root.add_child(car)
	while not car.model_ready: await process_frame
	var destination := RacingCarModels.COACH_ROOT
	var panels_only := "--panels-only" in OS.get_cmdline_user_args()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--dest="): destination = arg.trim_prefix("--dest=")
	var directory: String = ProjectSettings.globalize_path(destination)
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		push_error("Could not prepare the owned Compact mesh directory")
		quit(1)
		return
	var bytes: int = 0
	var resources: Dictionary=CompactCoachwork.meshes.duplicate()
	resources.merge(glazing.sheets)
	var count := 0
	for key: String in resources:
		if panels_only and not (key.begins_with("curved_body_") or key.begins_with("rolled_wheel_arch_") or key.begins_with("arch_rubber_seal_") or (key.begins_with("mirror_") and key.ends_with("_glass_simple"))): continue
		var path: String = destination.path_join(key+".res")
		if ResourceSaver.save(resources[key],path,ResourceSaver.FLAG_COMPRESS) != OK:
			push_error("Could not bake "+key)
			quit(1)
			return
		var file := FileAccess.open(path,FileAccess.READ)
		bytes += file.get_length()
		file.close()
		count += 1
	print("COMPACT_COACHWORK_BAKE: ",count," original meshes, ",bytes," bytes")
	car.queue_free()
	await process_frame
	quit(1 if count==0 or (panels_only and count!=12) else 0)
