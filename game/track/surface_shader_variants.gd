class_name SurfaceShaderVariants
extends RefCounted
## Fixed visual-material flags become constants; samples and lighting stay intact.
const FLAGS: Array[String] = ["hybrid_grass","desert_dunes","winter_snow","packed_sand","icy_road","wet_road","industrial_ground","industrial_asphalt","grass_runoff"]
const MATERIAL_FLAGS: Array[String] = ["gravel","grass_shoulder","grass","kerb","asphalt_surface","edge_fringe","road_marking","winter_width_data","winter_bridge_width_data","desert_bridge_width_data","smooth_road_bank","terrain_high_present","terrain_packed","terrain_uniform_enabled","terrain_region_low","raised_road_edge","piece_materials","bridge_material_blend"]
const INCLUDES: Dictionary = {
	"res://track/night_ground.gdshaderinc":preload("res://track/night_ground.gdshaderinc"),
	"res://track/winter_ground_snow.gdshaderinc":preload("res://track/winter_ground_snow.gdshaderinc"),
	"res://track/winter_wind_variation.gdshaderinc":preload("res://track/winter_wind_variation.gdshaderinc"),
	"res://track/desert_sun_finish.gdshaderinc":preload("res://track/desert_sun_finish.gdshaderinc"),
	"res://track/bridge_road.gdshaderinc":preload("res://track/bridge_road.gdshaderinc"),
	"res://track/creator_road.gdshaderinc":preload("res://track/creator_road.gdshaderinc"),
	"res://track/liquid_relief.gdshaderinc":preload("res://track/liquid_relief.gdshaderinc"),
	"res://track/terrain.gdshaderinc":preload("res://track/terrain.gdshaderinc"),
	"res://track/surface_detail.gdshaderinc":preload("res://track/surface_detail.gdshaderinc"),
	"res://track/winter_ice.gdshaderinc":preload("res://track/winter_ice.gdshaderinc")
}
static var cache: Dictionary = {}
static var prepared_keys: Dictionary = {}
static var _include_sources: Array[String] = []
static var _include_revision: int = 0
static var _packaged_sources: Dictionary = {}
static var _checked_program_bank: bool = false

static func use_race_programs() -> void:
	if _checked_program_bank: return
	_checked_program_bank = true
	var bundle = preload("res://race/bundled_race_world.gd")
	var method: String = bundle.native_renderer()
	if method.is_empty(): return
	var own_source: String = "res://track/surface_shader_variants.gd"
	if FileAccess.file_exists(own_source):
		if FileAccess.get_file_as_string(own_source).trim_prefix("\ufeff").replace("\r\n","\n").sha256_text() != bundle.CATALOG.SPECIALIZER_HASH: return
	elif not bundle.sources_current(): return
	var path: String = "res://race/baked_worlds/programs-"+method+".res"
	if not ResourceLoader.exists(path): return
	var bank: Resource = load(path)
	if bank == null: return
	var includes: Array[String] = []
	for include: ShaderInclude in INCLUDES.values(): includes.append(include.code)
	if bank.get_meta("includes","") == "\n".join(includes).sha256_text():
		_packaged_sources = bank.get_meta("sources",{})

static var preparations: int = 0
static var prepared_hits: int = 0

static func specialize(material: ShaderMaterial, use_prepared: bool = true, fold_flags: bool = true) -> void:
	# Previously dynamic bridges need sampler pruning without changing their
	# branch arithmetic. Carry that choice through duplication and cache reuse.
	fold_flags = fold_flags and not material.get_meta("surface_preserve_branches",false)
	if not fold_flags: material.set_meta("surface_preserve_branches",true)
	# The raw shader hides this sampler from non-Night dynamic materials. Keep
	# its binding through ShaderMaterial.duplicate(), which drops undeclared
	# parameters, so retained/prepared Night worlds restore the same texture.
	var night_wear: Texture2D = (material.get_meta("surface_night_asphalt_wear") if material.has_meta("surface_night_asphalt_wear") else material.get_shader_parameter("night_asphalt_wear")) as Texture2D
	var dynamic: ShaderMaterial = material.duplicate()
	if night_wear != null:
		material.set_meta("surface_night_asphalt_wear",night_wear)
		dynamic.set_meta("surface_night_asphalt_wear",night_wear)
	var source: String = material.shader.code
	var creator_road: bool = source.contains('#include "res://track/creator_road.gdshaderinc"')
	if material.get_shader_parameter("industrial_asphalt") == true:
		source = "#define BMT_NIGHT_ASPHALT\n"+source
	# Reuse the completed compiler result before expanding includes/regexes.
	# Include/source edits and every immutable role/remap value fence the key.
	var include_sources: Array[String] = []
	for include: ShaderInclude in INCLUDES.values(): include_sources.append(include.code)
	if include_sources != _include_sources:
		if not _include_sources.is_empty(): _packaged_sources.clear()
		_include_sources = include_sources
		_include_revision += 1
		prepared_keys.clear()
	var signature: Array = [source.sha256_text(),_include_revision,fold_flags]
	for flag: String in FLAGS+MATERIAL_FLAGS: signature.append(material.get_shader_parameter(flag))
	signature.append(material.get_shader_parameter("terrain_region_channel"))
	signature.append(material.get_shader_parameter("terrain_slots"))
	var prepared_key: String = str(signature)
	if use_prepared and not prepared_keys.has(prepared_key) and _packaged_sources.has(prepared_key):
		_remember_source(prepared_key,_packaged_sources[prepared_key])
	if use_prepared and prepared_keys.has(prepared_key) and cache.has(prepared_keys[prepared_key]):
		material.set_meta("surface_dynamic_material",dynamic)
		material.shader = cache[prepared_keys[prepared_key]] as Shader
		if night_wear != null: material.set_shader_parameter("night_asphalt_wear",night_wear)
		prepared_hits += 1
		return
	preparations += 1
	# Shallow snow/sand banks need continuous light, with matching terrain/skirt lighting.
	if (material.get_shader_parameter("winter_snow") == true) or (material.get_shader_parameter("desert_dunes") == true):
		source = source.replace("diffuse_toon","diffuse_burley")
	for pass_index: int in range(3):
		for path: String in INCLUDES:
			source = source.replace('#include "'+path+'"',(INCLUDES[path] as ShaderInclude).code)
	for flag: String in (FLAGS if fold_flags else []):
		var pattern := RegEx.new()
		pattern.compile("uniform bool "+flag+"\\s*=\\s*(true|false)\\s*;")
		var found: RegExMatch = pattern.search(source)
		if found == null: continue
		var value: Variant = material.get_shader_parameter(flag)
		var enabled: bool = found.get_string(1)=="true" if value==null else bool(value)
		source = pattern.sub(source,"const bool "+flag+" = "+("true" if enabled else "false")+";",true)
	# Keep road/fringe draws on one source where their render modes and biome
	# bindings already match. These uniform branches avoid another cold program;
	# biome/sampler choices and unrelated surface roles still fold to constants.
	# Sharing did not pass Mobile's pixel/stability checks; retain its original
	# specialized sources. This targets the Compatibility cold delay.
	var compatibility: bool = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var shared_road_roles: bool = compatibility and (material.get_shader_parameter("wet_road") == true or material.get_shader_parameter("industrial_asphalt") == true)
	# Keep public uniforms for inspection/cache serialization, folding other reads.
	for flag: String in MATERIAL_FLAGS:
		if not fold_flags: continue
		if compatibility and flag == "edge_fringe" and material.get_shader_parameter("packed_sand") == true: continue
		if shared_road_roles and flag in ["asphalt_surface","raised_road_edge","edge_fringe","road_marking"]: continue
		# Keep the snow-bank branch form: Mobile reassociates its filtered toe
		# lighting when constant-folded, changing a sparse MSAA edge pixel.
		if flag == "smooth_road_bank" and material.get_shader_parameter("winter_snow") == true: continue
		var declaration := RegEx.new()
		declaration.compile("uniform bool " + flag + "\\s*=\\s*(true|false)\\s*;")
		var found: RegExMatch = declaration.search(source)
		if found == null: continue
		var value: Variant = material.get_shader_parameter(flag)
		var enabled: bool = found.get_string(1) == "true" if value == null else bool(value)
		var reads := RegEx.new()
		reads.compile("\\b" + flag + "\\b")
		source = reads.sub(source,"fixed_" + flag,true)
		source = source.replace(reads.sub(found.get_string(),"fixed_" + flag,true),found.get_string() + "\nconst bool fixed_" + flag + " = " + ("true" if enabled else "false") + ";")
	if fold_flags and source.contains("uniform int terrain_region_channel"):
		var channel_value: Variant = material.get_shader_parameter("terrain_region_channel")
		var channel: int = maxi(0,int(channel_value) if channel_value != null else -1)
		var reads := RegEx.new()
		reads.compile("\\bterrain_region_channel\\b")
		source = reads.sub(source,"fixed_terrain_region_channel",true)
		source = source.replace("uniform int fixed_terrain_region_channel = -1;","uniform int terrain_region_channel = -1;\nconst int fixed_terrain_region_channel = "+str(channel)+";")
	if fold_flags and material.get_shader_parameter("terrain_packed") == true:
		var slots: Vector4i = material.get_shader_parameter("terrain_slots")
		var assignments: String = "vec4 packed = low;\n\tlow = vec4(0.0);\n\thigh = vec4(0.0);"
		var channels: Array[String] = ["r","g","b","a"]
		for channel: int in range(4):
			var kind: int = slots[channel]
			if kind < 0: continue
			assignments += "\n\t%s.%s = packed.%s;" % ["low" if kind < 4 else "high",channels[kind % 4],channels[channel]]
		var remap := RegEx.new()
		remap.compile("(?s)// packed_terrain_begin.*?// packed_terrain_end")
		source = remap.sub(source,assignments,true)
	# GLES drivers count declared samplers even in constant-disabled branches.
	# Alias unreachable biome samples to the shared factor sampler so those
	# declarations cannot consume phone texture units. Active artwork is untouched.
	var inactive: Array[String] = []
	# painted_grass returns before its fallback texture in these fixed biomes.
	# Keep Mobile's original sampler layout: its Winter pixels change when these
	# aliases alter compilation. The eight-sampler reservation targets GLES.
	# Prune only the over-budget families; Night's existing layout already fits.
	if compatibility and (material.get_shader_parameter("winter_snow") == true or material.get_shader_parameter("desert_dunes") == true or (material.get_shader_parameter("hybrid_grass") == true and material.get_shader_parameter("grass_shoulder") == true)):
		inactive.append("painted_grass_texture")
	# Only the creator-road include gates road_mask entirely on piece_materials.
	# Winter banks use that name for a different, active mask and must retain it.
	if compatibility and creator_road and material.get_shader_parameter("winter_snow") == true and not (material.get_shader_parameter("piece_materials") == true): inactive.append("road_mask")
	if not (material.get_shader_parameter("industrial_asphalt") == true): inactive.append("night_asphalt_wear")
	if not (material.get_shader_parameter("industrial_ground") == true): inactive.append("night_ground_albedo")
	if not (material.get_shader_parameter("winter_snow") == true) and not (material.get_shader_parameter("icy_road") == true):
		inactive.append_array(["snow_albedo","ice_albedo","ice_finish","wind_surface_flow"])
		if compatibility and not (material.get_shader_parameter("industrial_ground") == true) and not (material.get_shader_parameter("industrial_asphalt") == true): inactive.append("snow_road_sources")
	if not (material.get_shader_parameter("desert_dunes") == true) and not (material.get_shader_parameter("packed_sand") == true):
		inactive.append_array(["desert_road_albedo","dune_factors","dune_albedo","desert_apron"])
	if not (material.get_shader_parameter("grass_runoff") == true): inactive.append("grass_runoff_albedo")
	if not (material.get_shader_parameter("hybrid_grass") == true):
		inactive.append_array(["grass_albedo","grass_macro_mask","grass_normal"])
	for sampler: String in inactive:
		var declaration := RegEx.new()
		declaration.compile("uniform sampler2D " + sampler + "\\s*[^;]*;")
		source = declaration.sub(source,"#define " + sampler + " surface_factors",true)
	# Aliases in early helper bodies require the shared sampler declared first.
	var factors := RegEx.new()
	factors.compile("uniform sampler2D surface_factors\\s*[^;]*;")
	var factor_declaration: RegExMatch = factors.search(source)
	if factor_declaration != null:
		source = factors.sub(source,"",true)
		var header_end: int = source.find(";",source.find("render_mode")) + 1
		source = source.insert(header_end,"\n" + factor_declaration.get_string())
	if compatibility and fold_flags:
		var fixed_names: Array[String] = FLAGS.duplicate()
		for flag: String in MATERIAL_FLAGS: fixed_names.append("fixed_"+flag)
		source = preload("res://track/surface_shader_pruning.gd").reduce(source,fixed_names)
	var key: String = _remember_source(prepared_key,source)
	material.set_meta("surface_dynamic_material",dynamic)
	material.shader = cache[key] as Shader
	if night_wear != null: material.set_shader_parameter("night_asphalt_wear",night_wear)

static func _remember_source(prepared_key: String, source: String) -> String:
	var key: String = source.sha256_text()
	if not cache.has(key):
		var shader := Shader.new()
		shader.code = source
		if cache.size()>=64:
			cache.erase(cache.keys()[0])
			prepared_keys.clear()
		cache[key] = shader
	if prepared_keys.size() >= 64: prepared_keys.erase(prepared_keys.keys()[0])
	prepared_keys[prepared_key] = key
	return key
