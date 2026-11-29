shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
#include "res://track/liquid_relief.gdshaderinc"

uniform bool water = false;
varying vec2 metres;

// Transparent shallow margins leave road grain visible up to the meniscus.
void vertex() {
	metres = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
}

void fragment() {
	vec2 uv = UV*2.0-1.0;
	float rim = 1.0-UV2.x;
	float grit = 0.014*sin(uv.x*25.0+sin(uv.y*19.0))+0.011*sin(uv.y*39.0+uv.x*16.0);
	float shoreline = rim+grit-0.065*(0.5+0.5*sin(uv.y*14.0+2.2*sin(uv.x*8.0)));
	float shore = smoothstep(0.005,0.065,shoreline);
	vec2 slope = water_slope(metres,TIME);
	float view_angle = 1.0-max(dot(NORMAL,VIEW),0.0);
	float fresnel = 0.12+0.88*pow(view_angle,3.0);
	vec3 pigment;
	if (water) {
		vec3 hull = water_hull(metres,TIME);
		slope = slope*0.48+water_wake(metres)+hull.xy;
		NORMAL = water_normal(NORMAL,slope,VIEW_MATRIX);
		vec3 ray = (INV_VIEW_MATRIX*vec4(reflect(-VIEW,NORMAL),0.0)).xyz;
		float grazing = 1.0-clamp(dot(NORMAL,VIEW),0.0,1.0);
		fresnel = 0.06+0.84*pow(grazing,3.0);
		pigment = mix(vec3(0.14,0.23,0.23),water_skylight(ray),0.42+0.58*fresnel);
		pigment = mix(pigment,vec3(0.79,0.87,0.86),hull.z);
		ROUGHNESS = mix(mix(0.19,0.085,shore),0.51,hull.z);
		ALPHA = shore*min(0.96,0.23+0.71*fresnel+0.60*hull.z);

	} else {
		// Broad interference islands gather in the thinnest lobes of the film.
		vec2 flow = uv+0.19*vec2(sin(uv.y*4.1+uv.x),sin(uv.x*3.6-uv.y));
		float thickness = water_field(flow*2.7+vec2(6.3,1.4)).x+0.15*water_field(flow*5.3).x;
		float phase = 18.0*thickness+view_angle*2.0+0.9*sin(flow.y*11.0);
		float film = 0.5+0.5*cos(phase);
		float copper = smoothstep(0.48,0.92,cos(phase+2.2));
		float islands = smoothstep(0.08,0.81,uv.x*0.56-uv.y*0.62+0.34*sin(flow.y*5.1));
		vec3 interference = mix(vec3(0.24,0.18,0.26),vec3(0.20,0.33,0.33),film);
		interference = mix(interference,vec3(0.36,0.27,0.20),copper*0.61);
		pigment = mix(vec3(0.075,0.093,0.105),interference,islands*0.74+0.04);
		NORMAL = water_normal(NORMAL,slope*0.14,VIEW_MATRIX);
		ROUGHNESS = 0.22;
		ALPHA = shore*(0.76-0.12*islands);
	}
	ALBEDO = OUTPUT_IS_SRGB ? pigment : pow(pigment,vec3(2.2));
	SPECULAR = 0.46;
}
