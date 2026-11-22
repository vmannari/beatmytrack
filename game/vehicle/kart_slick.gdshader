shader_type spatial;
// Red is diffuse variation and green is roughness. Mipmaps average the
// mould profile as the wheel rotates or recedes from the camera.
uniform sampler2D rubber_profile : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 compound : source_color = vec4(0.158, 0.164, 0.168, 1.0);

void fragment() {
	vec2 finish = texture(rubber_profile, UV).rg;
	ALBEDO = compound.rgb * finish.r;
	ROUGHNESS = finish.g;
	SPECULAR = 0.20;
}
