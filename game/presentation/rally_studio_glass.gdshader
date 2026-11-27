shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The ceiling bank is shared with the paint through the workshop radiance map.
// The broad reflected wall stays visible between the bright ceiling fixtures.
uniform bool studio_mode = true;
uniform vec4 glass_tint : source_color = vec4(0.09, 0.145, 0.18, 1.0);
uniform vec4 wall_tint : source_color = vec4(0.24, 0.33, 0.38, 1.0);

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	vec3 ray = (INV_VIEW_MATRIX * vec4(reflect(-v, n), 0.0)).xyz;
	float grazing = 1.0 - clamp(dot(n, v), 0.0, 1.0);
	float wall = smoothstep(-0.48, 0.34, ray.y + 0.24 * ray.x);
	float side_light = smoothstep(-0.40, 0.68, dot(ray, vec3(-0.78, 0.32, -0.53)));
	vec3 reflected = wall_tint.rgb * wall * (0.28 + 0.72 * side_light);
	ALBEDO = glass_tint.rgb;
	EMISSION = studio_mode ? reflected * (0.48 + 0.38 * grazing) : vec3(0.0);
	METALLIC = 0.10;
	SPECULAR = 0.56;
	ROUGHNESS = mix(0.19, 0.12, grazing);
}
