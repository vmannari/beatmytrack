shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;
#include "res://track/liquid_relief.gdshaderinc"

uniform sampler2D wet_mask : filter_linear, repeat_disable;
uniform vec2 extent;
varying vec2 metres;
varying float push;
varying float crest;

void vertex() {
	metres = (MODEL_MATRIX*vec4(VERTEX,1.0)).xz;
	vec2 outward = normalize((MODEL_MATRIX*vec4(COLOR.r*2.0-1.0,0.0,COLOR.g*2.0-1.0,0.0)).xz);
	float facing = dot(outward,water_car_flow.xy);
	push = water_car_flow.z*smoothstep(-0.68,0.74,facing);
	float chop = water_field(metres*4.1+TIME*vec2(0.36,-0.55)).x;
	float ridge = (UV.y-0.35-0.08*chop)/(0.19+0.06*push);
	crest = exp(-ridge*ridge);
	VERTEX.y += crest*push*(0.17+0.19*chop)+0.009;
}

void fragment() {
	float wet = smoothstep(0.42,0.73,texture(wet_mask,metres/(2.0*extent)+0.5).r);
	float edge = smoothstep(0.0,0.20,UV.y)*(1.0-smoothstep(0.53,1.0,UV.y));
	float air = water_field(metres*8.2+TIME*water_car_flow.xy*1.7).x;
	float froth = crest*smoothstep(0.24,0.74,air)*sqrt(max(push,0.0));
	vec3 pigment = mix(vec3(0.22,0.45,0.48),vec3(0.88,0.95,0.93),froth);
	ALBEDO = OUTPUT_IS_SRGB ? pigment : pow(pigment,vec3(2.2));
	vec3 n = normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	NORMAL = n.z < 0.0 ? -n : n;
	ROUGHNESS = mix(0.15,0.42,froth);
	SPECULAR = 0.55;
	ALPHA = wet*edge*sqrt(max(push,0.0))*(0.25+0.57*froth);
}
