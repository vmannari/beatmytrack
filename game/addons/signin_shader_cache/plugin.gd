@tool
extends EditorPlugin
## Godot reads this project cache before the main scene or autoloads exist.
const ARCHIVE := "res://addons/signin_shader_cache/godot-4.7.2-vulkan.zip"
const CACHE_DIR := "res://.godot/shader_cache/"

class ShaderExport extends EditorExportPlugin:
	var shaders: Dictionary = {}

	func _get_name() -> String:
		return "DesktopStartupShaders"

	func _export_begin(features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
		if "windows" not in features or get_option("shader_baker/enabled") == true: return
		for name: String in shaders:
			add_file(CACHE_DIR + name, shaders[name], false)

var _exporter: ShaderExport

func _enter_tree() -> void:
	if not str(Engine.get_version_info().hash).begins_with("ed1daf0bf"): return
	var archive := ZIPReader.new()
	if archive.open(ARCHIVE) != OK: return
	_exporter = ShaderExport.new()
	for name: String in archive.get_files():
		if name.is_absolute_path() or name != name.simplify_path() or name.begins_with("..") or not name.ends_with(".vulkan.cache"): continue
		var data := archive.read_file(name)
		_exporter.shaders[name] = data
		if OS.get_name() == "Windows": _install(CACHE_DIR + name, data)
	archive.close()
	add_export_plugin(_exporter)

func _install(path: String, data: PackedByteArray) -> void:
	if FileAccess.file_exists(path): return
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK: return
	var temporary := path + ".%d.tmp" % OS.get_process_id()
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null: return
	file.store_buffer(data)
	file.flush()
	var written := file.get_error() == OK
	file.close()
	if written and not FileAccess.file_exists(path) and DirAccess.rename_absolute(temporary, path) == OK: return
	DirAccess.remove_absolute(temporary)

func _exit_tree() -> void:
	if _exporter != null: remove_export_plugin(_exporter)
