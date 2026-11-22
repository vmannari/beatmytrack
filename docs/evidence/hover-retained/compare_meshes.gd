extends SceneTree
const REF := "res://../build/hover-only/reference/"
var files: Array[String] = []
var mismatches: Array[Dictionary] = []
var parts := 0
var automatic_name := RegEx.new()

func _initialize() -> void:
	run.call_deferred()

func collect(directory: String) -> void:
	var folder := ProjectSettings.globalize_path(REF + directory).simplify_path()
	for f: String in DirAccess.get_files_at(folder):
		if f.ends_with(".scn"): files.append(directory.path_join(f))
	for child: String in DirAccess.get_directories_at(folder):
		collect(directory.path_join(child))

func digest(value: Variant) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(var_to_bytes(value))
	return context.finish().hex_encode()

func meshes(path: String) -> Dictionary:
	var scene := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	assert(scene != null)
	var holder := scene.instantiate()
	var records := {}
	var signatures := {}
	for part: MeshInstance3D in holder.find_children("*","MeshInstance3D",true,false):
		var mesh := part.mesh
		if mesh == null: continue
		if not signatures.has(mesh):
			var master := []
			var levels := []
			var shapes := []
			if mesh is ArrayMesh:
				for packet: Dictionary in mesh.get("_surfaces"):
					var streams := []
					for field: String in ["primitive","format","vertex_count","index_count","aabb","uv_scale","vertex_data","attribute_data","skin_data","index_data","blend_shapes"]:
						streams.append(packet.get(field))
					master.append(streams)
					levels.append(packet.get("lods",[]))
				for shape: int in mesh.get_blend_shape_count():
					shapes.append(mesh.get_blend_shape_name(shape))
			else:
				for surf: int in mesh.get_surface_count():
					master.append(mesh.surface_get_arrays(surf))
			signatures[mesh] = {"master":digest([master,shapes]),"lod":digest(levels)}
		var data: Dictionary = signatures[mesh].duplicate()
		var pose: Transform3D = part.transform
		var ancestor := part.get_parent()
		while ancestor != holder:
			if ancestor is Node3D: pose = ancestor.transform * pose
			ancestor = ancestor.get_parent()
		data.placement = digest([pose,part.visible,part.cast_shadow,part.lod_bias])
		var components := PackedStringArray()
		var item: Node = part
		while item != holder:
			var label := str(item.name)
			if automatic_name.search(label):
				label = "%s[%d]" % [item.get_class(), item.get_index()]
			components.insert(0, label)
			item = item.get_parent()
		var key := "/".join(components)
		assert(not records.has(key))
		records[key] = data
	holder.free()
	return records

func run() -> void:
	automatic_name.compile("^_(Node3D|MeshInstance3D)_[0-9]+$")
	var bases_only := "--bases" in OS.get_cmdline_user_args()
	collect("assets/vehicles/modular_car_bases_v1" if bases_only else "assets")
	files.sort()
	for file: String in files:
		var expected := meshes(REF+file)
		var found := meshes("res://"+file)
		parts += expected.size()
		if expected != found:
			var changes := {}
			for name: String in expected:
				if not found.has(name):
					changes[name] = ["missing"]
				else:
					var fields := []
					for key: String in expected[name]:
						if expected[name][key] != found[name][key]: fields.append(key)
					if not fields.is_empty(): changes[name] = fields
			for name: String in found:
				if not expected.has(name): changes[name] = ["extra"]
			mismatches.append({"file":file,"changes":changes})
	print("REFERENCE_GEOMETRY ",files.size()," resources, ",parts," mesh instances, ",mismatches.size()," differences")
	FileAccess.open("res://../build/hover-only/"+("base-geometry.json" if bases_only else "geometry.json"),FileAccess.WRITE).store_string(JSON.stringify({"resources":files.size(),"mesh_instances":parts,"mismatches":mismatches},"\t"))
	quit(0 if mismatches.is_empty() and files.size()==(24 if bases_only else 551) else 1)
