#include "res://track/surface_detail.gdshaderinc"
#include "res://track/liquid_relief.gdshaderinc"

uniform sampler2D surface_low : filter_linear, repeat_disable;
uniform sampler2D surface_high : filter_linear, repeat_disable;
uniform bool terrain_high_present = true;
uniform bool terrain_packed = false;
uniform bool terrain_uniform_enabled = false;
uniform int terrain_region_channel = -1;
uniform bool terrain_region_low = false;
uniform bool raised_road_edge = false;
uniform ivec4 terrain_slots = ivec4(0,1,2,3);
uniform vec2 map_texel;
uniform vec4 color_0 : source_color;
uniform vec4 color_1 : source_color;
uniform vec4 color_2 : source_color;
uniform vec4 color_3 : source_color;
uniform vec4 color_4 : source_color;
uniform vec4 color_5 : source_color;
uniform vec4 color_6 : source_color;
uniform vec4 color_7 : source_color;
varying vec3 world_position;
varying float asphalt_edge_shade;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	asphalt_edge_shade = COLOR.a;
}

vec4 feather(sampler2D source, vec2 uv) {
	vec2 offset = map_texel * 0.65;
	vec4 value = texture(source,uv) * 4.0;
	value += texture(source,uv+vec2(offset.x,0.0))*2.0;
	value += texture(source,uv-vec2(offset.x,0.0))*2.0;
	value += texture(source,uv+vec2(0.0,offset.y))*2.0;
	value += texture(source,uv-vec2(0.0,offset.y))*2.0;
	value += texture(source,uv+offset);
	value += texture(source,uv-offset);
	value += texture(source,uv+vec2(offset.x,-offset.y));
	value += texture(source,uv+vec2(-offset.x,offset.y));
	return value / 16.0;
}
// Estimate water depth across a wider footprint than the anti-aliased
// shoreline. Four samples of the existing mask reveal the submerged bank
// without another texture on the mobile renderers.
float pond_mask(vec2 uv) {
	vec4 channels = texture(surface_low,uv);
	if (!terrain_packed) return channels.a;
	if (terrain_slots.x == 3) return channels.r;
	if (terrain_slots.y == 3) return channels.g;
	if (terrain_slots.z == 3) return channels.b;
	return terrain_slots.w == 3 ? channels.a : 0.0;
}

float pond_interior(vec2 uv) {
	vec2 reach = map_texel*4.5;
	float shore = pond_mask(uv+vec2(reach.x,0.0))+pond_mask(uv-vec2(reach.x,0.0));
	shore += pond_mask(uv+vec2(0.0,reach.y))+pond_mask(uv-vec2(0.0,reach.y));
	return smoothstep(0.42,1.0,shore*0.25);
}

vec3 water_pigment(vec2 p, vec2 wind, float depth, float sediment, vec3 sky, float fresnel, float foam, float clock) {
	vec2 bed_uv = p+wind*(0.13+0.23*depth);
	float grains = water_field(bed_uv*5.6).x;
	vec3 bed = mix(color_2.rgb*0.74,color_6.rgb,0.14+0.33*sediment)*(0.71+0.49*grains);
	bed *= 1.0+0.27*water_caustic(bed_uv,clock)*(1.0-depth);
	vec3 transmission = exp(-depth*vec3(4.8,2.2,1.55));
	vec3 body = mix(color_3.rgb*vec3(0.41,0.91,0.88),bed,transmission);
	vec3 layer = mix(body,sky,fresnel+0.065*depth);
	return mix(layer,OUTPUT_IS_SRGB ? vec3(0.78,0.86,0.85) : vec3(0.58,0.72,0.70),foam);
}

void fragment() {
	int uniform_code = 0;
	if (terrain_uniform_enabled) {
		ivec2 grid = textureSize(surface_low,0);
		ivec2 cell = clamp(ivec2(floor(UV*vec2(grid))),ivec2(0),grid-ivec2(1));
		vec4 regions = terrain_region_low ? texelFetch(surface_low,cell,0) : texelFetch(surface_high,cell,0);
		uniform_code = regions[terrain_region_channel] > 0.5 ? 1 : 0;
	}
	vec4 low = vec4(0.0);
	vec4 high = vec4(0.0);
	if (uniform_code > 0) {
		// Retain texture-derived mask values and the original shading dataflow.
		// The conservative region guarantees all nine original taps agree.
		low = texture(surface_low,UV);
		high = terrain_high_present ? texture(surface_high,UV) : vec4(0.0);
	} else {
		low = feather(surface_low,UV);
		high = terrain_high_present ? feather(surface_high,UV) : vec4(0.0);
	}
	if (terrain_uniform_enabled) {
		if (terrain_region_low) low[terrain_region_channel] = 0.0;
		else high[terrain_region_channel] = 0.0;
	}
	// packed_terrain_begin
	if (terrain_packed) {
		vec4 packed = low;
		low = vec4(0.0);
		high = vec4(0.0);
		if (terrain_slots.x >= 0 && terrain_slots.x < 4) low[terrain_slots.x] = packed.r;
		else if (terrain_slots.x >= 4) high[terrain_slots.x-4] = packed.r;
		if (terrain_slots.y >= 0 && terrain_slots.y < 4) low[terrain_slots.y] = packed.g;
		else if (terrain_slots.y >= 4) high[terrain_slots.y-4] = packed.g;
		if (terrain_slots.z >= 0 && terrain_slots.z < 4) low[terrain_slots.z] = packed.b;
		else if (terrain_slots.z >= 4) high[terrain_slots.z-4] = packed.b;
		if (terrain_slots.w >= 0 && terrain_slots.w < 4) low[terrain_slots.w] = packed.a;
		else if (terrain_slots.w >= 4) high[terrain_slots.w-4] = packed.a;
	}
	// packed_terrain_end
	// Keep a short, irregular grass fringe matching the road shoulder instead
	// of a broad airbrushed halo. Preserve relative weights of other materials.
	float bank = low.a+high.b;
	float coverage = bank;
	if (bank > 0.001 && bank < 0.999) {
		// A wet margin follows the terrain mask while finer irregularities
		// break the straight cell edge. Keep the bank under the shallow water.
		float silt = water_field(world_position.xz*2.7).x-0.5;
		coverage = smoothstep(0.28,0.66,bank+silt*0.095);
		float shore_scale = (1.0-coverage)/(1.0-bank);
		float wet_low = low.a*coverage/bank;
		float wet_high = high.b*coverage/bank;
		low *= shore_scale;
		high *= shore_scale;
		low.a = wet_low;
		high.b = wet_high;
	}
	float grass_weight = low.g;
	if (bank < 0.001 && grass_weight > 0.001 && grass_weight < 0.999) {
		float broken_grass = grass_fringe(mix(0.55,0.98,grass_weight),world_position.xz);
		float rest = (1.0-broken_grass)/(1.0-grass_weight);
		low *= rest;
		high *= rest;
		low.g = broken_grass;
	}
	// Fixed channels let packed terrain variants discard absent surfaces at compile time.
	vec3 blended = high.r*color_4.rgb+high.g*color_5.rgb;
	if (low.r > 0.0) blended += low.r*surface_detail(color_0.rgb,world_position.xz,true);
	if (high.a > 0.0) blended += high.a*surface_detail(color_7.rgb,world_position.xz,false);
	if (winter_snow || desert_dunes) {
		if (low.g+low.b > 0.0) blended += (low.g+low.b)*painted_grass(color_1.rgb,world_position.xz);
	} else {
		if (low.g > 0.0) blended += low.g*painted_grass(color_1.rgb,world_position.xz);
		if (low.b > 0.0) blended += low.b*sand_detail(color_2.rgb,world_position.xz);
	}
	vec2 wind = vec2(0.0);
	float liquid = low.a+high.b;
	vec3 hull = vec3(0.0);
	if (liquid > 0.001) {
		hull = water_hull(world_position.xz,TIME);
		wind = water_slope(world_position.xz,TIME)+water_wake(world_position.xz)+hull.xy;
		vec2 p = world_position.xz;
		float sediment = water_field(p*0.36+wind*0.6).x;
		float interior = low.a > 0.0 ? pond_interior(UV+wind*map_texel*0.4) : 0.0;
		vec3 n = water_normal(NORMAL,wind,VIEW_MATRIX);
		vec3 ray = (INV_VIEW_MATRIX*vec4(reflect(-VIEW,n),0.0)).xyz;
		float grazing = 1.0-clamp(dot(n,VIEW),0.0,1.0);
		float fresnel = 0.075+0.82*pow(grazing,3.0);
		vec3 sky = water_skylight(ray);
		sky = OUTPUT_IS_SRGB ? sky : pow(sky,vec3(2.2));
		float absorption = smoothstep(0.26,1.0,bank)*(0.68+0.32*sediment);
		if (low.a > 0.0) blended += low.a*water_pigment(p,wind,(0.16+0.88*interior)*absorption,sediment,sky,fresnel,hull.z,TIME);
		if (high.b > 0.0) blended += high.b*water_pigment(p,wind,0.16*absorption,sediment,sky,fresnel,hull.z,TIME);
	}
	ALBEDO = blended;
	if (raised_road_edge) ALBEDO *= asphalt_edge_shade;
	NORMAL = grass_relief(world_position.xz,NORMAL,VIEW_MATRIX,low.g);
	NORMAL = sand_relief(world_position.xz,NORMAL,VIEW_MATRIX,low.b);
	NORMAL = winter_snow_relief(world_position.xz,NORMAL,VIEW_MATRIX,low.g+low.b);
	NORMAL = dune_relief(world_position.xz,NORMAL,VIEW_MATRIX,low.g+low.b);
	ROUGHNESS = 1.0;
 SPECULAR = 0.0;
 if (desert_dunes && low.g+low.b > 0.0) {
  vec3 mineral = texture(surface_factors,world_position.xz/24.0,0.65).rgb;
  float footprint = length(fwidth(world_position.xz));
  vec2 finish = mineral_sun_finish(mineral,footprint,low.g+low.b);
  ROUGHNESS = finish.x;
  SPECULAR = finish.y;
  NORMAL = mineral_terrain_normal(mineral,footprint,low.g+low.b,NORMAL,VIEW_MATRIX);
 }
 if (icy_road && low.r > 0.0) {
  vec4 finish = texture(ice_finish,world_position.xz/6.0);
  ROUGHNESS = mix(1.0,max(0.18,finish.a*0.65),low.r);
  SPECULAR = mix(0.55,0.25,finish.b*0.6)*low.r;
  NORMAL = winter_ice_normal(finish.rg,NORMAL,VIEW_MATRIX,world_position.xz,low.r);
 }
 if (wet_road && low.r > 0.0) {
  ROUGHNESS = mix(1.0,wet_road_roughness(world_position.xz),low.r);
  SPECULAR = wet_road_specular(world_position.xz)*low.r;
 }
 if (wet_road) NORMAL = wet_road_relief(world_position.xz,NORMAL,VIEW_MATRIX,low.r);
	if (winter_snow) {
		float powder = winter_ground_powder(world_position.xz,low.r+(low.g+low.b)*0.22);
		ALBEDO = mix(ALBEDO,vec3(0.92,0.945,0.97),powder);
		ROUGHNESS = mix(ROUGHNESS,1.0,powder);
		SPECULAR *= 1.0-powder;
		NORMAL = normalize(mix(NORMAL,(VIEW_MATRIX*vec4(0.0,1.0,0.0,0.0)).xyz,powder));
	}
	if (liquid > 0.001) {
		NORMAL = water_normal(NORMAL,wind*liquid,VIEW_MATRIX);
		ROUGHNESS = mix(ROUGHNESS,mix(0.12,0.21,clamp(length(wind)*2.0,0.0,1.0)),liquid);
		ROUGHNESS = mix(ROUGHNESS,0.51,hull.z*liquid);
		SPECULAR = mix(SPECULAR,0.55,liquid);
	}
}
