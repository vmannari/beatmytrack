extends Node
## Prepare the first menu artwork, fonts and registered translations together.
var _files: PackedStringArray
var _menu_textures: Array[Texture2D] = []
var _resources: Array[Resource] = []
var _read_group := -1

func _init() -> void:
	# Only native resources run on these workers. Scripts and registration
	# remain on the scene thread, including when another host embeds the App.
	if DisplayServer.get_name() != "headless":
		_files = PackedStringArray(["res://assets/menu/sign_in_alpine_v1.png", "res://assets/menu/logo.svg"])
	_files.append_array(PackedStringArray([GameFonts.JAPANESE_PATH, GameFonts.KOREAN_PATH] + GameFonts.LATIN_PATHS))
	_files.append_array(ProjectSettings.get_setting("internationalization/locale/packaged_translations", PackedStringArray()))
	_resources.resize(_files.size())
	_read_group = WorkerThreadPool.add_group_task(_read_resource, _files.size(), 4)

func _read_resource(index: int) -> void:
	_resources[index] = load(_files[index])

func _enter_tree() -> void:
	_finish_reads()
	for index: int in _resources.size():
		var resource := _resources[index]
		if resource is Translation: TranslationServer.add_translation(resource)
		elif resource is FontFile: GameFonts.cache_font(_files[index], resource)
		elif resource is Texture2D: _menu_textures.append(resource)
	_resources.clear()
	_files.clear()
	if not _menu_textures.is_empty():
		RenderingServer.frame_post_draw.connect(_menu_textures.clear, CONNECT_ONE_SHOT)

func _finish_reads() -> void:
	if _read_group >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_read_group)
		_read_group = -1

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE: _finish_reads()
