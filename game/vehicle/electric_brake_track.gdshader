shader_type spatial;

// UV.x runs around the friction track; UV.y runs from the bell to the rim.
uniform vec4 track_steel : source_color = vec4(0.28, 0.285, 0.295, 1.0);
uniform vec4 bell_steel : source_color = vec4(0.17, 0.175, 0.18, 1.0);

void fragment() {
	float radius = mix(0.115, 0.232, UV.y);
	float sector = UV.x * 12.0 - UV.y * 0.42;
	vec2 pitch = vec2(6.283185 * radius / 12.0, 0.117 / 3.54);
	vec2 cell = vec2(fract(sector + 0.5) - 0.5, fract((UV.y - 0.12) * 3.54 + 0.5) - 0.5) * pitch;
	float aa = max(0.0004, length(fwidth(UV)) * 0.14);
	float drilled = (1.0 - smoothstep(0.0034 - aa, 0.0034 + aa, length(cell))) *
		smoothstep(0.04, 0.08, UV.y) * (1.0 - smoothstep(0.94, 1.0, UV.y));
	float outer = smoothstep(0.08, 0.11, UV.y);
	float tracks = 0.5 + 0.5 * cos(76.0 * UV.y);
	vec3 steel = mix(bell_steel.rgb, track_steel.rgb, outer);
	ALBEDO = steel * (1.0 - drilled * 0.91);
	METALLIC = 0.49;
	ROUGHNESS = mix(0.54 - 0.055 * tracks, 0.81, drilled);
}
