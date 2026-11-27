extends SceneTree
## Reblock the pinned Godot RSCC resources for shipping. Larger Zstandard
## blocks share repeated mesh attributes across the engine writer's 4 KiB blocks.
const BLOCK: int = 256 * 1024
const MAGIC: String = "RSCC"
func _initialize() -> void: run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2: quit(1); return
	var input: String = args[0]
	var output: String = args[1]
	var checking: bool = output == "--check"
	if not checking: DirAccess.make_dir_recursive_absolute(output)
	ProjectSettings.set_setting("compression/formats/zstd/compression_level",15)
	var count: int = 0
	var programs: Dictionary = {}
	var required: Dictionary = {}
	for filename: String in DirAccess.get_files_at(input):
		if not filename.ends_with(".res"): continue
		var target: String = "" if checking else output.path_join(filename)
		var path: String = input.path_join(filename)
		if not reblock(path,target):
			printerr("Invalid compressed resource ",filename)
			quit(1)
			return
		count += 1
		if not checking: continue
		if filename.begins_with("program-"):
			var shader := ResourceLoader.load(path,"Shader",ResourceLoader.CACHE_MODE_IGNORE) as Shader
			if shader == null or filename != "program-"+shader.code.sha256_text()+".res":
				printerr("Invalid race shader ",filename)
				quit(1)
				return
			programs[filename] = true
		elif filename.get_slice(".",0).length() == 64 and not filename.ends_with(".shared.res") and not filename.ends_with(".gates.res"):
			for dependency: String in ResourceLoader.get_dependencies(path):
				var resource_path: String = dependency.rsplit("::",true,1)[-1]
				if resource_path.begins_with("res://race/baked_worlds/program-"): required[resource_path.get_file()] = true
	if count == 0: quit(1); return
	if checking and (required.is_empty() or required != programs):
		printerr("External shader resources do not match the installed scene dependencies")
		quit(1)
		return
	print("RACE_WORLD_COMPRESSION ",count," resources")
	quit()

func reblock(source_path: String, target_path: String) -> bool:
	var source := FileAccess.open(source_path,FileAccess.READ)
	if source == null or source.get_buffer(4).get_string_from_ascii() != MAGIC: return false
	var codec: int = source.get_32()
	var old_block: int = source.get_32()
	var length: int = source.get_32()
	if codec != FileAccess.COMPRESSION_ZSTD or old_block < 1024 or old_block > 1024*1024 or length <= 0 or length > 96*1024*1024: return false
	var old_sizes := PackedInt32Array()
	for i: int in range(length/old_block+1): old_sizes.append(source.get_32())
	var raw := PackedByteArray()
	for size: int in old_sizes:
		if size <= 0 or size > source.get_length()-source.get_position()-4: return false
		var expected: int = mini(old_block,length-raw.size())
		var bytes := source.get_buffer(size)
		if bytes.size() != size: return false
		if expected == 0: continue
		var decoded := bytes.decompress(expected,FileAccess.COMPRESSION_ZSTD)
		if decoded.size() != expected: return false
		raw.append_array(decoded)
	if raw.size() != length or source.get_buffer(4).get_string_from_ascii() != MAGIC or source.get_position() != source.get_length(): return false
	if target_path.is_empty(): return true
	var target := FileAccess.open(target_path,FileAccess.WRITE)
	if target == null: return false
	target.store_buffer(MAGIC.to_ascii_buffer())
	target.store_32(codec); target.store_32(BLOCK); target.store_32(length)
	var blocks: Array[PackedByteArray] = []
	for i: int in range(length/BLOCK+1):
		var block := raw.slice(i*BLOCK,(i+1)*BLOCK).compress(FileAccess.COMPRESSION_ZSTD)
		if block.is_empty(): return false
		blocks.append(block); target.store_32(block.size())
	for block: PackedByteArray in blocks: target.store_buffer(block)
	target.store_buffer(MAGIC.to_ascii_buffer()); target.flush()
	return target.get_error() == OK
