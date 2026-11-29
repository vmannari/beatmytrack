extends RefCounted
## Debug probe only. Preserve mesh, masks, lighting and original material objects.
const PREVIOUS: ShaderInclude = preload("res://diagnostics/previous_surface.gdshaderinc")
var entries: Array[Dictionary] = []
var changed_count: int = 0
var grass_roots: Array[GrassTufts] = []

func collect(root: Node) -> void:
	for node: Node in root.find_children("*", "Node3D", true, false):
		if node is GrassTufts: grass_roots.append(node)
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var material: Material = mesh.material_override
		if material is not ShaderMaterial: continue
		var dynamic: ShaderMaterial = material.get_meta("surface_dynamic_material",material)
		var path: String = dynamic.shader.resource_path
		if path not in ["res://track/creator_road.gdshader", "res://track/terrain.gdshader", "res://track/ground.gdshader", "res://track/storm_creator_road.gdshader", "res://track/storm_terrain.gdshader"]: continue
		entries.append({"mesh":mesh,"original":material,"dynamic":dynamic,"path":path,"variants":{}})

func apply(mode: String) -> void:
	changed_count = 0
	for grass: GrassTufts in grass_roots:
		grass.visible = mode not in ["grass_original","grass_material"]
	for entry: Dictionary in entries:
		var material: ShaderMaterial = entry.dynamic
		if mode == "terrain_dynamic":
			entry.mesh.material_override = material if not entry.path.ends_with("creator_road.gdshader") else entry.original
			continue
		if mode in ["grass_original","desert_original"]:
			if not entry.variants.has(mode):
				var legacy: ShaderMaterial = material.duplicate()
				legacy.set_shader_parameter("hybrid_grass" if mode == "grass_original" else "desert_dunes",false)
				entry.variants[mode] = legacy
			entry.mesh.material_override = entry.variants[mode]
			changed_count += 1
			continue
		var creator: bool = entry.path.ends_with("creator_road.gdshader")
		var road: bool = creator and (material.get_shader_parameter("asphalt_surface") == true or material.get_shader_parameter("road_marking") == true or material.get_shader_parameter("edge_fringe") == true)
		var selected: bool = mode in ["asphalt_previous","directional_off"] or (mode == "road_flat" and road) or (mode == "terrain_flat" and not road)
		if not selected:
			entry.mesh.material_override = entry.original
			continue
		if not entry.variants.has(mode):
			var shader := Shader.new()
			var source: String = material.shader.code
			# Resolve the shared bodies before applying diagnostic substitutions.
			source = source.replace('#include "res://track/creator_road.gdshaderinc"',preload("res://track/creator_road.gdshaderinc").code)
			source = source.replace('#include "res://track/terrain.gdshaderinc"',preload("res://track/terrain.gdshaderinc").code)
			if mode == "asphalt_previous":
				# Historical shared detail predates packed sand and grass relief.
				# Adapt its interface explicitly; this mode restores historical grass too.
				var compatibility: String = "\nuniform bool packed_sand = false;\nuniform sampler2D surface_factors;\nvec3 winter_wear(vec3 base, vec2 uv) { return base; }\nvec3 packed_wear(vec3 base, vec2 uv) { return base; }\nvec3 desert_shoulder(vec3 base, vec2 p) { return base; }\nvec3 dune_relief(vec2 p, vec3 original, mat4 view, float weight) { return original; }\nvec3 grass_relief(vec2 p, vec3 original, mat4 view, float weight) { return original; }\nvec3 directional_asphalt(vec3 base, vec2 p, vec2 axis) { return base; }\n"
				compatibility += "\nfloat road_puddle(vec2 p) { return 0.0; }\nvec3 wet_road_relief(vec2 p, vec3 original, mat4 view, float weight) { return original; }\n"
				compatibility += "\nfloat wet_road_roughness(vec2 p) { return 0.7; }\n"
				compatibility += "\nfloat wet_road_specular(vec2 p) { return 0.16; }\n"
				compatibility += "\nuniform bool hybrid_grass = false;\nfloat shoulder_fringe(float coverage, vec2 p) { return grass_fringe(coverage,p); }\n"
				source = source.replace('#include "res://track/surface_detail.gdshaderinc"',PREVIOUS.code + compatibility)
			elif mode == "directional_off":
				source = source.replace("ALBEDO = directional_asphalt(ALBEDO,world_position.xz,UV2);", "ALBEDO = ALBEDO;")
			elif creator:
				var first: int = source.find("\tALBEDO = surface_detail(")
				var last: int = source.find("\tROUGHNESS = 1.0;",first)
				assert(first >= 0 and last > first)
				# Kerbs retain their tapered discard and stripe pattern.
				if material.get_shader_parameter("kerb") == true:
					entry.mesh.material_override = material
					continue
				source = source.substr(0,first) + "\tALBEDO = road_color.rgb;\n\tfloat wet_coverage = 0.0;\n" + source.substr(last)
			elif entry.path.ends_with("ground.gdshader"):
				source = source.replace("painted_grass(ground_color.rgb, world_position.xz)", "ground_color.rgb")
			else:
				var first: int = source.find("\tvec3 blended =")
				var last: int = source.find("\tALBEDO = blended;",first)
				assert(first >= 0 and last > first)
				var flat_layers := "vec3 blended = low.r*color_0.rgb + low.g*color_1.rgb + low.b*color_2.rgb + low.a*color_3.rgb + high.r*color_4.rgb + high.g*color_5.rgb + high.b*color_6.rgb + high.a*color_7.rgb;\n"
				flat_layers += "float liquid = low.a+high.b; vec3 hull = vec3(0.0); vec2 wind = vec2(0.0);\n"
				flat_layers += "if (liquid > 0.001) { hull = water_hull(world_position.xz,TIME); wind = water_slope(world_position.xz,TIME)+water_wake(world_position.xz)+hull.xy; }\n"
				source = source.substr(0,first) + flat_layers + source.substr(last)
			shader.code = source
			var replacement: ShaderMaterial = material.duplicate()
			replacement.shader = shader
			if mode in ["road_flat","terrain_flat"]: replacement.set_shader_parameter("hybrid_grass",false)
			if mode in ["road_flat","terrain_flat"]: replacement.set_shader_parameter("desert_dunes",false)
			entry.variants[mode] = replacement
		entry.mesh.material_override = entry.variants[mode]
		changed_count += 1

func restore() -> void:
	for grass: GrassTufts in grass_roots: grass.visible = true
	for entry: Dictionary in entries:
		entry.mesh.material_override = entry.original
