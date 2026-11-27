shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Red stores mineral luminance and occlusion. Green/blue store tangent-space
// normal X/Y. Each projection is expressed in the same world frame before blending.
uniform sampler2D minerals : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 rock_position;
varying vec3 rock_normal;
varying vec3 pigment;

void vertex() {
	rock_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	rock_normal = MODEL_NORMAL_MATRIX * NORMAL;
	pigment = COLOR.rgb;
}

void fragment() {
	vec3 n = normalize(rock_normal);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= max(dot(w, vec3(1.0)), 0.001);
	vec3 p = rock_position * 0.42;
	vec3 x = texture(minerals, p.zy).rgb;
	vec3 y = texture(minerals, p.xz + vec2(0.41, 0.13)).rgb;
	vec3 z = texture(minerals, p.xy + vec2(0.12, 0.57)).rgb;
	float exposed = 1.0 - smoothstep(0.61, 0.89, min(pigment.r, pigment.b));
	float tone = dot(vec3(x.r, y.r, z.r), w) * 2.0;
	vec3 color = pigment * mix(1.0, clamp(tone, 0.42, 1.64), mix(0.08, 0.83, exposed));
	vec2 sx = x.gb * 2.0 - 1.0;
	vec2 sy = y.gb * 2.0 - 1.0;
	vec2 sz = z.gb * 2.0 - 1.0;
	vec3 relief = vec3(0.0, -sx.y, sx.x) * w.x
		+ vec3(sy.x, 0.0, -sy.y) * w.y + vec3(sz.x, -sz.y, 0.0) * w.z;
	vec3 surface = normalize(n + (relief - n * dot(n, relief)) * mix(0.08, 0.78, exposed));
	NORMAL = normalize(mat3(VIEW_MATRIX) * surface);
	ALBEDO = OUTPUT_IS_SRGB ? color : pow(max(color, vec3(0.0)), vec3(2.2));
	ROUGHNESS = mix(0.96, 0.88, exposed);
	SPECULAR = 0.17;
}
