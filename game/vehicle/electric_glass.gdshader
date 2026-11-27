shader_type spatial;
render_mode unshaded;

// Opaque laminated glazing: one fixed analytic environment, with no scene
// capture or screen read. Shared-car glazing and production lights are intact.
uniform bool studio_mode = false;
uniform bool night_mode = false;
uniform bool mirror_surface = false;
uniform bool show_frit = true;
// 0 retains the original glazing for mirrors and other vehicles.
// 1 is laminated glass, 2 is the darker panoramic roof.
uniform int pane_type = 0;
// Model-space placement of the seat and dashboard group inside each body.
uniform vec3 cabin_offset = vec3(0.0);
uniform vec3 glass_tint_srgb = vec3(0.045, 0.074, 0.090);
varying vec3 reflection_point;
varying vec3 cabin_position;
varying vec3 cabin_eye;

void vertex() {
	reflection_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	cabin_position = VERTEX;
	cabin_eye = inverse(MODELVIEW_MATRIX)[3].xyz;
}

vec3 linear_from_display(vec3 value) {
	return mix(value/12.92,pow((value+0.055)/1.055,vec3(2.4)),step(vec3(0.04045),value));
}

// Opaque, view-dependent interior. Sample the first visible upholstery surface
// behind the glass in body coordinates, so it has depth during a camera orbit.
void upholstery(vec3 origin, vec3 ray, vec3 inv_ray, vec3 center, vec3 half_size, float bevel, inout float depth, inout float value) {
	vec3 rel = origin - center;
	vec3 a = (-half_size-rel)*inv_ray;
	vec3 b = (half_size-rel)*inv_ray;
	vec3 near_faces = min(a,b);
	vec3 far_faces = max(a,b);
	float hit = max(0.0,max(near_faces.x,max(near_faces.y,near_faces.z)));
	float exit_hit = min(far_faces.x,min(far_faces.y,far_faces.z));
	if (hit < exit_hit && hit < depth) {
		vec3 core = half_size - vec3(bevel);
		vec3 point = rel + hit*ray;
		for (int i=0; i<3; i++) {
			vec3 gap = max(abs(point)-core,vec3(0.0));
			hit += max(0.0,length(gap)-bevel);
			point = rel+hit*ray;
		}
		vec3 edge = point-clamp(point,-core,core);
		if (length(edge) <= bevel+0.002 && hit < depth) {
			depth = hit;
			vec3 normal = normalize(edge);
			value = 0.040 + 0.065 * max(0.0,dot(normal,vec3(-0.42,0.78,-0.46)));
		}
	}
}

float passenger_compartment(vec3 origin, vec3 ray) {
	float value = 0.041;
	float depth = 10.0;
	vec3 inv_ray = 1.0 / (sign(ray) * max(abs(ray), vec3(0.0001)) + vec3(0.000001));
	for (int i = 0; i < 2; i++) {
		float x = (float(i) - 0.5) * 0.75;
		upholstery(origin,ray,inv_ray,vec3(x,0.77,0.12),vec3(0.185,0.204,0.072),0.060,depth,value);
		upholstery(origin,ray,inv_ray,vec3(x,1.015,0.15),vec3(0.092,0.067,0.058),0.035,depth,value);
		upholstery(origin,ray,inv_ray,vec3(x,0.940,0.96),vec3(0.10,0.061,0.062),0.033,depth,value);
	}
	// Dash top behind the scuttle. Its rear edge bows across the cabin.
	float dash_z = -0.64 + 0.055*pow(clamp(abs(origin.x)/0.7,0.0,1.0),2.0);
	float hit = (0.739-origin.y) / min(ray.y,-0.0001);
	vec3 pos = origin + hit*ray;
	if (ray.y < 0.0 && hit > 0.0 && hit < depth && abs(pos.x) < 0.72 && pos.z < dash_z && pos.z > -1.06) {
		value = 0.060 + 0.013*smoothstep(dash_z-0.038,dash_z-0.015,pos.z);
	}
	return value;
}

float studio_glazing(vec3 direction, vec3 position) {
	// Two rows of high workshop glazing, reflected at different heights.
	// A broad softbox and its narrower rim remain coherent across all panes.
	vec3 r = normalize(direction + 0.042 * position);
	float level = r.y - 0.34*r.x;
	float key_offset = (level - 0.44) / 0.073;
	float rim_offset = (level - 0.352) / 0.011;
	float fill_offset = (r.y + 0.23*r.x - 0.70) / 0.19;
	float key = exp(-key_offset*key_offset);
	float rim = exp(-rim_offset*rim_offset);
	float fill = exp(-fill_offset*fill_offset);
	return 0.055 + 0.115*smoothstep(-0.55,0.85,r.y) + 0.35*key + 0.24*rim + 0.16*fill;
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
	} else if (night_mode) {
		// Moonlit glass retains its curved reflection without reflecting a
		// daytime sky as a pale panel against the dark body and road.
		environment = mix(vec3(0.025,0.035,0.050),vec3(0.10,0.14,0.20),sky);
	}
	// An explicitly display-space palette avoids implicit/default uniform
	// conversions. Compatibility writes sRGB; Mobile expects linear output.
	vec3 colour = mix(glass_tint_srgb*0.55,environment,0.38+0.42*fresnel);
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
	if (pane_type > 0 && (studio_mode || !night_mode)) {
		vec3 ray = normalize(cabin_position - cabin_eye);
		float interior = passenger_compartment(cabin_position - cabin_offset, ray);
		float response = studio_mode ? studio_glazing(direction, reflection_point) : dot(environment, vec3(0.26,0.57,0.17)) * 0.52;
		float reflectance = 0.27 + 0.54 * pow(1.0-clamp(dot(n,view),0.0,1.0),2.0);
		if (pane_type == 2) {
			interior *= 0.36;
			reflectance += 0.07;
		}
		colour = mix(interior * vec3(0.83,0.86,0.96), response * vec3(0.90,0.95,1.05), reflectance);
		float side_edge = min(UV.x,1.0-UV.x);
		float end_edge = min(UV.y,1.0-UV.y);
		float ceramic = smoothstep(0.002,0.012,min(side_edge,end_edge));
		colour *= mix(0.66,1.0,ceramic);
	}
	ALBEDO = OUTPUT_IS_SRGB ? colour : linear_from_display(colour);
}
