shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

varying vec4 finish;
varying vec3 position_m;

vec3 working_color(vec3 color) {
	if (OUTPUT_IS_SRGB) { return color; }
	return mix(color/12.92,pow((color+0.055)/1.055,vec3(2.4)),step(vec3(0.04045),color));
}

void vertex() {
	finish = COLOR;
	position_m = VERTEX;
}

void fragment() {
	vec3 pigment = finish.rgb;
	float rough = 0.61;
	float spec = 0.32;
	if (finish.a > 0.60 && finish.a < 0.80) {
		// Grain runs along the length of sawn chords and fascia boards.
		float growth = UV.y*71.0+1.8*sin(UV.x*1.37+UV.y*7.0)+0.74*sin(UV.x*3.9+UV.y*11.0);
		float detail = 1.0-smoothstep(0.35,2.5,fwidth(growth));
		float fibre = sin(growth)+0.47*sin(2.71*growth);
		pigment *= 0.98+detail*(0.057*fibre-0.047*smoothstep(0.29,0.83,fibre));
		pigment *= 0.96+0.08*sin(UV.x*2.4+UV.y*29.7)*sin(UV.x*0.41+UV.y*13.6);
		rough = 0.94;
		spec = 0.14;
	} else if (finish.a > 0.35 && finish.a < 0.55) {
		float finish_wear = sin(position_m.x*8.1+position_m.y*24.3)*sin(position_m.z*7.8-position_m.y*14.4);
		pigment *= 0.99+0.028*finish_wear;
		rough = 0.58+0.12*finish_wear;
		spec = 0.43;
	} else if (finish.a > 0.24 && finish.a <= 0.35) {
		float crust = sin(position_m.x*10.6+position_m.z*12.8)*sin(position_m.y*19.0-position_m.z*11.3);
		pigment *= 0.99+0.030*crust*(1.0-smoothstep(0.08,0.22,length(fwidth(position_m))));
		rough = 0.92;
		spec = 0.24;
	} else if (finish.a < 0.20) {
		// Flush marker lenses read in night lighting without extra light nodes.
		EMISSION = working_color(pigment)*0.75;
		rough = 0.40;
	}
	ALBEDO = working_color(pigment);
	ROUGHNESS = rough;
	SPECULAR = spec;
}
