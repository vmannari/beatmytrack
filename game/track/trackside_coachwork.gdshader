shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

void fragment() {
	vec3 paint = COLOR.rgb;
	ALBEDO = OUTPUT_IS_SRGB ? paint : mix(paint/12.92,pow((paint+0.055)/1.055,vec3(2.4)),step(vec3(0.04045),paint));
	ROUGHNESS = 0.64;
	SPECULAR = 0.24;
	// Bias the receiver on this small coachwork only. The mesh still casts its
	// full unmodified silhouette onto the ground and receives crossing shadows.
	LIGHT_VERTEX = VERTEX + NORMAL * 0.055;
}
