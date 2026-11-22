extends SceneTree
## Recover shared shader recipes from the exact materials of installed tracks.
func _initialize() -> void: run.call_deferred()
var sources: Dictionary = {}
var include_digest: String
var conflicting: bool = false
func collect(mat: Resource) -> void:
	if not mat is ShaderMaterial or not mat.has_meta("surface_dynamic_material"): return
	var dynamic: ShaderMaterial = mat.get_meta("surface_dynamic_material")
	var source: String = dynamic.shader.code
	if dynamic.get_shader_parameter("industrial_asphalt") == true: source = "#define BMT_NIGHT_ASPHALT\n"+source
	var opts: Array = [source.sha256_text(),1,not mat.get_meta("surface_preserve_branches",false)]
	for flag: String in SurfaceShaderVariants.FLAGS+SurfaceShaderVariants.MATERIAL_FLAGS: opts.append(dynamic.get_shader_parameter(flag))
	opts.append(dynamic.get_shader_parameter("terrain_region_channel"))
	opts.append(dynamic.get_shader_parameter("terrain_slots"))
	var key: String = str(opts)
	if sources.has(key) and sources[key] != mat.shader.code:
		printerr("Conflicting source for recipe ",key)
		conflicting = true
		return
	sources[key] = mat.shader.code

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2: quit(1); return
	var folder: String=args[0]; var output: String=args[1]
	var includes: Array[String] = []
	for inc: ShaderInclude in SurfaceShaderVariants.INCLUDES.values(): includes.append(inc.code)
	include_digest = "\n".join(includes).sha256_text()
	for file: String in DirAccess.get_files_at(folder):
		if not file.ends_with(".res"): continue
		var a: Resource = ResourceLoader.load(folder.path_join(file),"",ResourceLoader.CACHE_MODE_IGNORE)
		if a == null or a.scene == null: quit(1); return
		var vals: Array = a.scene.get("_bundled").variants
		for v: Variant in vals:
			if v is Material: collect(v)
			var mesh: Mesh = v if v is Mesh else v.mesh if v is MultiMesh else null
			if mesh != null:
				for s: int in range(mesh.get_surface_count()): collect(mesh.surface_get_material(s))
	if conflicting or sources.is_empty(): quit(1); return
	var bank := Resource.new()
	bank.set_meta("includes",include_digest)
	bank.set_meta("sources",sources)
	if ResourceSaver.save(bank,output,ResourceSaver.FLAG_COMPRESS) != OK: quit(1); return
	print("SURFACE BANK ",sources.size()," keys")
	quit()
