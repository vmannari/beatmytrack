extends "res://tests/bake_editor_default_thumbnails.gd"
## Bake the first visible object shelf and the four paint materials at native resolution.

const Surface = preload("res://editor/surface_thumbnail.gd")
var errors := 0
var images := 0

func _initialize() -> void:
	# Water and puddles use the renderer's clock. Capture the same instant in
	# every studio session, including verification on a fresh process.
	Engine.time_scale = 0.0
	super._initialize()

func run() -> void:
	await process_frame
	var method := RenderingServer.get_current_rendering_method()
	if DisplayServer.get_name() == "headless" or method not in ["gl_compatibility","mobile"]:
		quit(1)
		return
	for theme: String in TrackTheme.IDS:
		var world := EditorWorld.new()
		world.theme_id = theme
		root.add_child(world)
		for lighting: bool in ([false,true] if theme == "night_city" else [false]):
			world.set_race_lighting_preview(lighting)
			for index: int in [1,2,3,Surface.PUDDLE]:
				var preview := Surface.new()
				preview.biome = theme
				preview.surface = index
				preview.source_world = world
				root.add_child(preview)
				preview.set_process(false)
				var key := preview._key()
				await preview._capture(key)
				var texture := preview.texture
				texture.set_meta("provenance",preview.provenance)
				texture.set_meta("cache_bytes",Surface.cache[key].bytes)
				record(texture,key,preview.prepared_path())
				preview.free()
		world.free()
		var entries := CreatorCatalog.filtered("All","",[],theme)
		for entry: Array in entries.slice(0,ObjectBrowser.MAX_VISIBLE_CARDS):
			var kind := str(entry[0])
			if kind == ObjectThumbnail.default_kind(theme): continue
			var button := Button.new()
			root.add_child(button)
			var viewport := ObjectThumbnail._render_preview(button,kind,theme)
			viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			for frame: int in range(4): await RenderingServer.frame_post_draw
			var pixels := viewport.get_texture().get_image()
			pixels.generate_mipmaps()
			var texture := ImageTexture.create_from_image(pixels)
			texture.set_meta("object_preview_bounds",ObjectThumbnail._preview_bounds(pixels))
			record(texture,ObjectThumbnail.preview_key(kind,theme),ObjectThumbnail.shelf_path(kind,theme,method))
			button.free()
	print("EDITOR_SHELF_IMAGES ",images," images / ",errors," failures")
	quit(1 if errors else 0)

func record(texture: Texture2D, key: String, path: String) -> void:
	images += 1
	texture.set_meta("preview_key",key)
	if "--check" in OS.get_cmdline_user_args():
		var existing := load(path) as Texture2D
		var metadata_matches := existing != null and existing.get_meta("preview_key","") == key
		for field: String in ["provenance","cache_bytes","object_preview_bounds"]:
			if texture.has_meta(field) and (existing == null or not existing.has_meta(field) or existing.get_meta(field) != texture.get_meta(field)): metadata_matches = false
		if not metadata_matches or not matches_image(existing.get_image(),texture.get_image(),key):
			errors += 1
			printerr("Mismatch ",path)
	else:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
		if ResourceSaver.save(texture,path,ResourceSaver.FLAG_COMPRESS) != OK: errors += 1
