extends SceneTree
## Recreate the first object shown in each biome from the live thumbnail studio.

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	await process_frame
	var method: String = RenderingServer.get_current_rendering_method()
	if DisplayServer.get_name() == "headless" or method not in ["mobile","gl_compatibility"]:
		printerr("Run with the desktop Mobile or Compatibility renderer.")
		quit(1)
		return
	var checking: bool = "--check" in OS.get_cmdline_user_args()
	var failures := 0
	for theme: String in TrackTheme.IDS:
		var kind: String = ObjectThumbnail.default_kind(theme)
		var button := Button.new()
		root.add_child(button)
		var viewport: SubViewport = ObjectThumbnail._render_preview(button,kind,theme)
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		for frame: int in range(4): await RenderingServer.frame_post_draw
		var pixels: Image = viewport.get_texture().get_image()
		pixels.generate_mipmaps()
		var texture := ImageTexture.create_from_image(pixels)
		texture.set_meta("preview_key",ObjectThumbnail.preview_key(kind,theme))
		var path: String = ObjectThumbnail.default_path(theme,method)
		if checking:
			var installed: Texture2D = load(path)
			if installed == null or installed.get_meta("preview_key","") != texture.get_meta("preview_key") or not matches_image(installed.get_image(),pixels,theme):
				failures += 1
				printerr("Thumbnail differs for ",theme)
		else:
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
			if ResourceSaver.save(texture,path,ResourceSaver.FLAG_COMPRESS) != OK: failures += 1
		button.free()
	print("EDITOR_DEFAULT_THUMBNAILS ",TrackTheme.IDS.size()," biomes, ",failures," failures")
	quit(1 if failures else 0)

func matches_image(installed: Image, rendered: Image, theme: String) -> bool:
	if installed == null or installed.get_size() != rendered.get_size() or installed.get_format() != rendered.get_format() or installed.get_mipmap_count() != rendered.get_mipmap_count(): return false
	var before: PackedByteArray = installed.get_data()
	var after: PackedByteArray = rendered.get_data()
	if before == after: return true
	# GPU resolves can round a few antialiased channels differently across runs.
	var changed := 0
	var maximum := 0
	for index: int in range(before.size()):
		var delta: int = absi(before[index]-after[index])
		if delta > 0: changed += 1
		maximum = maxi(maximum,delta)
	print("THUMBNAIL_CHANNELS ",theme," changed=",changed," of ",before.size()," maximum=",maximum)
	return maximum <= 2 and changed*200 <= before.size()
