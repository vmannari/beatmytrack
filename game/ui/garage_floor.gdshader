shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D reflection_image : source_color, filter_linear, repeat_disable;
uniform bool reflection_enabled = false;
varying vec3 position_world;
float grain(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float concrete_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(grain(cell),grain(cell+vec2(1.0,0.0)),f.x),mix(grain(cell+vec2(0.0,1.0)),grain(cell+vec2(1.0,1.0)),f.x),f.y);
}
void vertex() { position_world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment() {
	vec2 p = position_world.xz;
	// A real opening exposes the grate's below-floor channel.
	if (abs(p.x + 6.5) < 0.335 && abs(p.y + 1.45) < 1.63) { discard; }
	float mottling = concrete_noise(p*1.7);
	vec2 pixel = max(fwidth(p), vec2(0.001));
	vec2 joint_distance = abs(fract((p+vec2(1.5,0.0))/3.0 + 0.5)-0.5)*3.0;
	vec2 joints = (1.0 - smoothstep(vec2(0.0), pixel, joint_distance)) * min(vec2(1.0), 0.014 / pixel);
	float join = max(joints.x, joints.y);
	float apron = 1.0-smoothstep(4.2,14.0,length(p));
	vec2 display_offset = (p-vec2(-9.2,2.8))/vec2(1.15,4.5);
	vec2 wall_offset = vec2(abs(p.x)-5.0,p.y-7.3)/vec2(1.4,1.7);
	float display_pool = exp(-dot(display_offset,display_offset));
	float wall_pool = exp(-dot(wall_offset,wall_offset));
	vec3 slab = mix(vec3(0.13,0.16,0.18),vec3(0.22,0.24,0.25),apron);
	ALBEDO = slab * (0.97+0.06*mottling) * (1.0-join*0.24);
	ALBEDO += vec3(0.10,0.065,0.016)*display_pool + vec3(0.035,0.025,0.011)*wall_pool;
	ROUGHNESS = 0.54 + mottling*0.045;
	METALLIC = 0.02;
	SPECULAR = 0.42;
	// Soft analytic reflections of the two actual ceiling luminaires.
	// No screen reads or renderer-specific reflection buffers.
	vec3 reflected = reflect(normalize(position_world-CAMERA_POSITION_WORLD),vec3(0.0,1.0,0.0));
	vec2 ceiling = p + reflected.xz * (5.04-position_world.y) / max(reflected.y,0.02);
	float strip_x = 1.0-smoothstep(2.7,3.6,abs(ceiling.x));
	vec2 strip_offset = (ceiling.y-vec2(-2.0,3.5))/0.48;
	vec2 strips = exp(-strip_offset*strip_offset);
	float strip_z = strips.x + strips.y;
	EMISSION = vec3(0.18,0.15,0.095)*strip_x*strip_z*(0.75+0.25*mottling)*(1.0-join*0.3);
	if (reflection_enabled) {
		vec2 uv = vec2(1.0-SCREEN_UV.x,SCREEN_UV.y);
		vec2 texel = 1.0/vec2(textureSize(reflection_image,0));
		vec4 reflection = texture(reflection_image,uv)*0.32;
		reflection += texture(reflection_image,uv+vec2(texel.x,0.0)*2.5)*0.17;
		reflection += texture(reflection_image,uv-vec2(texel.x,0.0)*2.5)*0.17;
		reflection += texture(reflection_image,uv+vec2(0.0,texel.y)*2.5)*0.17;
		reflection += texture(reflection_image,uv-vec2(0.0,texel.y)*2.5)*0.17;
		vec3 reflected_color = reflection.rgb / max(reflection.a,0.001);
		float weight = (0.13+pow(1.0-clamp(dot(normalize(NORMAL),normalize(VIEW)),0.0,1.0),4.0)*0.25)*(1.0-join*0.50)*reflection.a;
		ALBEDO *= 1.0-weight;
		EMISSION += reflected_color*weight;
	}
}
