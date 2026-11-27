shader_type sky;

// A long ceiling bank sweeps along the coachwork as the turntable rotates.
// This environment is filtered once into the studio's existing radiance map.
void sky() {
	vec3 ray = normalize(EYEDIR);
	float ceiling = smoothstep(-0.06, 0.76, ray.y);
	vec3 room = mix(vec3(0.045, 0.055, 0.071), vec3(0.16, 0.18, 0.21), ceiling);
	vec3 centre = normalize(vec3(-0.64, 0.72, -0.25));
	vec3 along = normalize(cross(centre, vec3(0.0, 1.0, 0.0)));
	vec3 across = cross(centre, along);
	float front = max(dot(ray, centre), 0.001);
	vec2 panel = abs(vec2(dot(ray, along), dot(ray, across)) / front);
	float bank = (1.0 - smoothstep(0.61, 0.91, panel.x))
		* (1.0 - smoothstep(0.10, 0.24, panel.y)) * smoothstep(0.2, 0.5, front);
	float fill = pow(max(0.0, dot(ray, normalize(vec3(0.8, 0.35, 0.5)))), 10.0);
	COLOR = room + vec3(2.8, 2.68, 2.48) * bank + vec3(0.32, 0.40, 0.51) * fill;
}
