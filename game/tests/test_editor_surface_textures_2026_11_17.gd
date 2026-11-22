extends "res://tests/test_editor_finish_2026_11_17.gd"
const Preview = preload("res://editor/surface_thumbnail.gd")

func wait_previews() -> Array:
	var deadline: int = Time.get_ticks_msec()+30000
	var previews: Array = []
	while Time.get_ticks_msec()<deadline:
		previews = app.root_ui.find_children("SurfaceTexturePreview","TextureRect",true,false)
		var complete: bool = previews.size() == 4
		for preview: TextureRect in previews: complete = complete and preview.texture is ImageTexture
		if complete: await frames(3); return previews
		await frames(2)
	check(false,"four production surface previews become ready")
	return previews

func surface_reviews() -> void:
	for dimensions: Vector2i in [Vector2i(1280,720),Vector2i(960,540)]:
		root.size = dimensions; root.content_scale_size = dimensions
		for biome: String in TrackTheme.IDS:
			await fixture()
			app.document.erase("biome"); app.document.theme = biome
			app.document.objects = []
			check(TrackDocument.validate(app.document).is_empty(),"biome fixture is a valid authored document")
			app._queue_editor_preview(); await settle()
			check(app.editor_world.theme_id == biome,"fixture presents the actual biome before capture")
			app._editor_category("paint"); await frames(6)
			var previews: Array = await wait_previews()
			bounds()
			var textures: Dictionary = {}
			for preview: TextureRect in previews:
				check(preview.texture is ImageTexture,"card uses a baked production material: "+biome+"/"+str(preview.surface))
				check(not preview.provenance.is_empty() and preview.provenance.get("biome","") == biome,"preview uses the current biome")
				textures[preview.surface] = preview.texture
				if preview.surface == Preview.PUDDLE:
					check(preview.provenance.get("puddle",false),"Puddle uses the real water hazard shader")
				else:
					var uniforms: Dictionary = preview.provenance.get("textures",{})
					check(uniforms.get("surface_factors","") == NativeTrackVisual.SURFACE_FACTORS.resource_path,"shared production surface detail is bound")
					var name: String = {"pine":"grass_albedo","storm":"grass_albedo","winter":"snow_albedo","desert":"dune_albedo","night_city":"night_ground_albedo"}[biome]
					var expected: Texture2D = {"pine":NativeTrackVisual.GRASS_ALBEDO,"storm":NativeTrackVisual.GRASS_ALBEDO,"winter":NativeTrackVisual.WINTER_SNOW,"desert":NativeTrackVisual.DUNE_ALBEDO,"night_city":NativeTrackVisual.NIGHT_GROUND_ALBEDO}[biome]
					check(uniforms.get(name,"") == expected.resource_path,"actual biome artwork is bound: "+name)
			check(app.root_ui.find_children("*","SubViewport",true,false).size() <= 2,"temporary thumbnail viewports have been released")
			check(Preview.cache.size() <= Preview.LIMIT and Preview.cache_bytes <= Preview.BUDGET,"surface cache stays within its bounds")
			await shot("surfaces-"+biome+"-"+str(dimensions.x))
			var before: int = Preview.captures
			app.canvas.paint_mode = "line"; app._build_editor_tools(); await frames(6)
			previews = await wait_previews()
			for preview: TextureRect in previews: check(preview.texture == textures[preview.surface],"tool rebuild reuses the same cached preview")
			check(Preview.captures == before,"changing paint mode does not render new previews")
			app.canvas.paint_mode = "free"; app._build_editor_tools(); await frames(4)

func run() -> void:
	out = ProjectSettings.globalize_path("res://../docs/evidence/editor-surface-textures-2026-11-17/"+("before" if "--before" in OS.get_cmdline_user_args() else RenderingServer.get_current_rendering_method()))
	DirAccess.make_dir_recursive_absolute(out)
	OS.set_environment("BMT_API_URL",""); OS.set_environment("BMT_DEV_AUTH_KEY","")
	root.size=Vector2i(1280,720); root.content_scale_size=root.size; root.gui_embed_subwindows=true
	app=load("res://core/app.tscn").instantiate()
	var storage: String = ProjectSettings.globalize_path("res://../build/editor-surface-textures-2026-11-17/"+str(OS.get_process_id()))
	app.library=TrackLibrary.new(storage.path_join("tracks")); app.records=LocalRecords.new(storage.path_join("records.json")); app.cloud_root_override=storage.path_join("cloud")
	root.add_child(app)
	var deadline: int = Time.get_ticks_msec()+90000
	while not app.startup_complete and Time.get_ticks_msec()<deadline: await process_frame
	check(app.startup_complete,"isolated offline App starts")
	if app.startup_complete: await surface_reviews()
	await settle(); app.queue_free(); await frames(8)
	if is_instance_valid(GameSoundtrack.instance()): GameSoundtrack.instance().queue_free()
	await frames(3); await create_timer(0.3).timeout
	var file := FileAccess.open(out.path_join("report.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":fixture_checks,"failures":fixture_failures,"renderer":RenderingServer.get_current_rendering_method(),"measurements":measurements,"captures":Preview.captures,"cache_hits":Preview.hits,"cache_bytes":Preview.cache_bytes},"\t")); file.close()
	print("EDITOR_SURFACE_TEXTURES ",fixture_checks," checks / ",fixture_failures," failures")
	quit(0 if fixture_failures == 0 else 1)
