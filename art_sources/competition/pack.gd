extends SceneTree
## Bake the offline surface streams into native immutable Godot mesh libraries.

func _initialize() -> void:
	var destination := "res://assets/vehicles/competition_v1"
	DirAccess.make_dir_recursive_absolute(destination)
	var markings := Image.load_from_file("res://../build/competition-models/markings.png")
	if markings.is_empty():
		quit(1)
		return
	markings.generate_mipmaps()
	if ResourceSaver.save(ImageTexture.create_from_image(markings),destination+"/markings.res",ResourceSaver.FLAG_COMPRESS) != OK:
		quit(1)
		return
	const id := "hovercraft"
	var cabin := Image.load_from_file("res://../build/competition-models/"+id+"_cabin.png")
	if cabin.is_empty():
		quit(1)
		return
	cabin.generate_mipmaps()
	DirAccess.make_dir_recursive_absolute(destination.path_join(id))
	if ResourceSaver.save(ImageTexture.create_from_image(cabin),destination.path_join(id)+"/cockpit.res",ResourceSaver.FLAG_COMPRESS) != OK:
		quit(1)
		return
	if "--cabins-only" in OS.get_cmdline_user_args():
		quit()
		return
	for quality: String in ["race","full"]:
		var stem := id+"_"+quality
		var file := FileAccess.open("res://../build/competition-models/"+stem+".bin",FileAccess.READ)
		if file == null or file.get_buffer(4).get_string_from_ascii() != "BMC1":
			push_error("Missing source bank "+stem)
			quit(1)
			return
		var directory := destination.path_join(id).path_join(quality)
		DirAccess.make_dir_recursive_absolute(directory)
		var lamps: Dictionary = {}
		for group_index: int in file.get_32():
			var group := Node3D.new()
			group.name = file.get_pascal_string()
			for surface: int in file.get_32():
				var role := file.get_pascal_string()
				var vertices := file.get_32()
				var indices := file.get_32()
				var arrays := []
				arrays.resize(Mesh.ARRAY_MAX)
				# Godot's decode helpers use the same little-endian packed floats.
				var positions := PackedVector3Array()
				var normals := PackedVector3Array()
				var uv := PackedVector2Array()
				positions.resize(vertices)
				normals.resize(vertices)
				uv.resize(vertices)
				var points := file.get_buffer(vertices*12).to_float32_array()
				var directions := file.get_buffer(vertices*12).to_float32_array()
				var texture := file.get_buffer(vertices*8).to_float32_array()
				for i in vertices:
					positions[i] = Vector3(points[3*i],points[3*i+1],points[3*i+2])
					normals[i] = Vector3(directions[3*i],directions[3*i+1],directions[3*i+2])
					uv[i] = Vector2(texture[2*i],texture[2*i+1])
				arrays[Mesh.ARRAY_VERTEX] = positions
				arrays[Mesh.ARRAY_NORMAL] = normals
				arrays[Mesh.ARRAY_TEX_UV] = uv
				arrays[Mesh.ARRAY_INDEX] = file.get_buffer(indices*4).to_int32_array()
				var mesh := ArrayMesh.new()
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
				mesh.surface_set_name(0,role)
				var part := MeshInstance3D.new()
				part.name = role
				part.mesh = mesh
				group.add_child(part)
				part.owner = group
				if role=="lamp": lamps[str(group.name)] = mesh
			var scene := PackedScene.new()
			if group.name!="Night" and (scene.pack(group) != OK or ResourceSaver.save(scene,directory.path_join(str(group.name)+".scn"),ResourceSaver.FLAG_COMPRESS) != OK):
				push_error("Cannot save "+str(group.name))
				group.free()
				quit(1)
				return
			group.free()
		for label: String in ["Night","Chassis","body_stock","hood_stock"]:
			if lamps.has(label):
				if ResourceSaver.save(lamps[label],directory+"/NightOptics.res",ResourceSaver.FLAG_COMPRESS) != OK:
					quit(1)
					return
				break
		if file.get_position() != file.get_length():
			push_error("Invalid bank "+stem)
			quit(1)
			return
		print("PACKED ",stem)
	quit()
