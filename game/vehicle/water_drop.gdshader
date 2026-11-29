shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

global uniform vec4 water_car_pose;
global uniform vec4 water_car_extent;
global uniform vec4 water_car_flow;
varying float body_contact;

void vertex() {
	body_contact = 1.0;
	if (water_car_flow.z > 0.0) {
		vec2 offset = MODEL_MATRIX[3].xz-water_car_pose.xy;
		vec2 forward = water_car_pose.zw;
		vec2 local = abs(vec2(dot(offset,forward),dot(offset,vec2(-forward.y,forward.x))));
		float gap = length(max(local-water_car_extent.xy,vec2(0.0)));
		body_contact = 1.0-smoothstep(0.12,0.30,gap);
	}
	vec3 scale = vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	vec2 travel = (VIEW_MATRIX*vec4(MODEL_MATRIX[1].xyz,0.0)).xy;
	vec2 along = length(travel) > 0.001 ? normalize(travel) : vec2(0.0,1.0);
	vec2 across = vec2(along.y,-along.x);
	MODELVIEW_MATRIX = mat4(vec4(across*scale.x,0.0,0.0),vec4(along*scale.y,0.0,0.0),
		vec4(0.0,0.0,scale.z,0.0),VIEW_MATRIX*MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	// A bright rounded head and a narrow tail follow the ballistic arc.
	p.x *= 1.08+0.55*smoothstep(-0.5,0.85,-p.y);
	float radius = dot(p,p);
	float aa = max(fwidth(radius),0.05);
	// Small, bounded beads with a filtered edge; no expanding haze profile.
	ALBEDO = COLOR.rgb*mix(0.73,1.10,smoothstep(-0.45,0.65,p.y-p.x*0.5));
	ALPHA = body_contact*COLOR.a*(1.0-smoothstep(0.65-aa,0.9+aa,radius));
}
