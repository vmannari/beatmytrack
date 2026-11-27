shader_type spatial;
render_mode diffuse_burley, specular_disabled, cull_disabled;

varying vec4 tint;
varying vec3 position_m;

float hash(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
}

void vertex() {
	tint = COLOR;
	position_m = VERTEX;
}

void fragment() {
	vec2 p = UV;
	float row = floor(p.y/0.31);
	float x = p.x/0.88+mod(row,2.0)*0.5;
	vec2 cell = vec2(floor(x),row);
	float distance_fade = 1.0-smoothstep(0.025,0.14,length(fwidth(p)));
	float strata = sin(p.y*31.0+1.12*sin(p.x*1.16))+0.43*sin(p.y*73.0+p.x*3.2);
	float grain = hash(floor(p*49.0));
	float edge = min(min(fract(x),1.0-fract(x))*0.88,min(fract(p.y/0.31),1.0-fract(p.y/0.31))*0.31);
	float mortar = smoothstep(0.009,0.025,edge+(grain-0.5)*0.013);
	float bedding = mix(1.0,mix(0.76,0.95+hash(cell)*0.12,mortar),tint.a*distance_fade);
	float weather = 0.985+0.039*sin(position_m.x*1.23+position_m.z*1.57)*sin(position_m.y*1.87+position_m.z*0.3);
	vec3 pigment = tint.rgb*weather*bedding*(0.97+distance_fade*(0.027*strata+(grain-0.5)*0.081));
	if (!OUTPUT_IS_SRGB) {
		pigment = mix(pigment/12.92,pow((pigment+0.055)/1.055,vec3(2.4)),step(vec3(0.04045),pigment));
	}
	ALBEDO = pigment;
	ROUGHNESS = 0.94;
}
