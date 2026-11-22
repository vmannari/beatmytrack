shader_type spatial;
render_mode unshaded;

// Opaque laminated glazing: one fixed analytic environment, with no scene
// capture or screen read. Shared-car glazing and production lights are intact.
uniform bool studio_mode = false;
uniform bool night_mode = false;
uniform bool mirror_surface = false;
uniform bool show_frit = true;
uniform bool competition_glazing = false;
uniform bool show_cabin = false;
uniform sampler2D cabin_atlas : filter_linear_mipmap, repeat_disable;
uniform vec3 cabin_center = vec3(0.0);
uniform vec3 cabin_extent = vec3(1.0);
uniform vec3 glass_tint_srgb = vec3(0.045, 0.074, 0.090);
varying vec3 reflection_point;
varying vec3 cabin_point;
varying vec3 cabin_ray;

void vertex() {
	reflection_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (show_cabin) {
		cabin_point = (VERTEX - cabin_center) / cabin_extent;
		vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
		cabin_ray = (VERTEX - eye) / cabin_extent;
	}
}

vec3 cabin_colour(vec3 point, vec3 ray) {
	vec3 direction = normalize(ray);
	vec3 side = mix(vec3(-1.0), vec3(1.0), step(vec3(0.0), direction));
	vec3 distances = (side - point) * side / max(abs(direction), vec3(0.0001));
	float t = min(distances.x, min(distances.y, distances.z));
	vec3 hit = clamp(point + direction * max(t, 0.0), vec3(-1.0), vec3(1.0));
	vec2 cell;
	vec2 uv;
	if (t == distances.y) {
		cell = vec2(direction.y < 0.0 ? 1.0 : 2.0, 1.0);
		uv = hit.xz;
	} else if (t == distances.x) {
		cell = direction.x > 0.0 ? vec2(2.0, 0.0) : vec2(0.0, 1.0);
		uv = hit.zy;
	} else {
		cell = vec2(direction.z > 0.0 ? 0.0 : 1.0, 0.0);
		uv = hit.xy;
	}
	uv = vec2(0.5 + 0.493 * uv.x, 0.5 - 0.493 * uv.y);
	return texture(cabin_atlas, (cell + uv) / vec2(3.0, 2.0)).rgb;
}

vec3 linear_from_display(vec3 value) {
	return mix(value/12.92,pow((value+0.055)/1.055,vec3(2.4)),step(vec3(0.04045),value));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 view = normalize(VIEW);
	vec3 direction = normalize((INV_VIEW_MATRIX * vec4(reflect(-view,n),0.0)).xyz);
	float fresnel = pow(1.0-clamp(dot(n,view),0.0,1.0),4.0);
	float sky = smoothstep(-0.20,0.55,direction.y);
	vec3 environment = mix(vec3(0.12,0.18,0.20),vec3(0.48,0.61,0.68),sky);
	float cloud = smoothstep(0.75,0.96,dot(direction,normalize(vec3(-0.55,0.78,0.30))));
	environment = mix(environment,vec3(0.78,0.83,0.83),cloud*0.55);
	if (studio_mode) {
		// A nearby studio reflection varies across even a nearly planar pane.
		// Position supplies bounded parallax; lights stay fixed as the car turns.
		vec3 studio_ray = normalize(direction + reflection_point * 0.45);
		float key = pow(max(0.0,dot(studio_ray,normalize(vec3(-0.65,0.8,-0.35)))),4.0);
		float fill = pow(max(0.0,dot(studio_ray,normalize(vec3(0.8,0.35,0.5)))),6.0);
		float ceiling = smoothstep(0.05,0.65,studio_ray.y);
		environment = mix(vec3(0.055,0.075,0.09),vec3(0.19,0.23,0.27),ceiling);
		environment += vec3(0.36,0.40,0.43)*key + vec3(0.20,0.24,0.28)*fill;
		if (competition_glazing) {
			// Two high softboxes rake the curved screen as the turntable rotates.
			float panel = smoothstep(0.40,0.51,studio_ray.y) * (1.0-smoothstep(0.60,0.72,studio_ray.y));
			float wall = 0.5+0.5*studio_ray.x;
			environment += vec3(0.27,0.31,0.32)*panel*wall + vec3(0.10,0.15,0.17)*ceiling;
		}
	} else if (night_mode) {
		// Moonlit glass retains its curved reflection without reflecting a
		// daytime sky as a pale panel against the dark body and road.
		environment = mix(vec3(0.025,0.035,0.050),vec3(0.10,0.14,0.20),sky);
	}
	// An explicitly display-space palette avoids implicit/default uniform
	// conversions. Compatibility writes sRGB; Mobile expects linear output.
	vec3 colour = mix(glass_tint_srgb*0.55,environment,0.38+0.42*fresnel);
	if (show_cabin) {
		vec3 interior = cabin_colour(cabin_point, cabin_ray);
		float glazing = (studio_mode ? 0.24 : 0.30) + 0.46*fresnel;
		if (night_mode && !studio_mode) { interior *= 0.29; }
		colour = mix(interior * vec3(0.86, 0.94, 0.98), environment, glazing);
	}
	if (night_mode && !studio_mode && !show_frit && !mirror_surface) {
		// The unfritted canopy faces the sky. Avoid a saturated, uniform sky
		// fill: its curved normals should reveal a quiet reflection instead.
		vec3 night_sky = mix(vec3(0.04,0.06,0.085),vec3(0.12,0.16,0.28),smoothstep(0.35,0.95,direction.y));
		// Matches the Night directional light (-58, -35 degrees).
		float moon = pow(max(0.0,dot(direction,normalize(vec3(-0.304,0.848,0.434)))),8.0);
		night_sky += vec3(0.10,0.12,0.15)*moon;
		colour = mix(glass_tint_srgb*0.55,night_sky,0.23+0.50*fresnel);
		float edge = min(min(UV.x,1.0-UV.x),min(UV.y,1.0-UV.y));
		colour = mix(vec3(0.006,0.010,0.013),colour,smoothstep(0.0,0.025,edge));
	}
	// One analytic reflection response in both renderers, with a fitted frit.
	// No extra scene capture, transparency sorting, or screen-reading pass.
	if (!mirror_surface && show_frit) {
		float edge = min(min(UV.x,1.0-UV.x),min(UV.y,1.0-UV.y));
		colour = mix(vec3(0.012,0.020,0.025),colour,smoothstep(0.006,0.027,edge));
	}
	ALBEDO = OUTPUT_IS_SRGB ? colour : linear_from_display(colour);
}
