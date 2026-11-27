uniform bool graphics_enabled = false;
uniform bool pattern_enabled = false;
uniform bool volt_factory_finish = false;
uniform sampler2D livery_mask : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D sticker_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 sticker_atlas_size = vec2(1024.0,1536.0);
uniform vec4 livery_body : source_color;
uniform vec4 livery_accent : source_color;
uniform vec4 livery_detail : source_color;
uniform vec3 graphic_bounds = vec3(1.76,1.52,4.18);
uniform vec4 hood_panel;
uniform vec4 roof_panel;
uniform vec2 panel_levels;
uniform vec4 hood_sticker;
uniform vec4 roof_sticker;
uniform int hood_emblem = -1;
uniform int roof_emblem = -1;
uniform bool rear_sticker = false;

vec3 graphic_pigment(vec3 pigment, vec3 p, vec3 n) {
	if (!graphics_enabled) return pigment;
	if (volt_factory_finish && pigment.b > pigment.r * 1.5 && pigment.g > pigment.r) {
		// Paired sweeps follow the hood presses and fade before the lamp brow.
		float hood = smoothstep(-2.46,-2.32,p.z) * (1.0-smoothstep(-1.02,-0.90,p.z));
		float along = clamp((p.z+2.46)/1.45,0.0,1.0);
		float ridge = abs(p.x) - mix(0.24,0.68,along) + 0.072*sin(3.14159*along);
		float top = hood * smoothstep(0.35,0.8,n.y);
		float taper = smoothstep(0.0,0.74,along) * (1.0-0.18*along);
		float blade = ridge / (0.009 + 0.105*taper);
		float sweep = smoothstep(-1.05,-0.18,blade) * (1.0-smoothstep(0.76,1.06,blade)) * (0.62+0.34*along) * top;
		// A rising rocker scallop carries the violet into the rear haunch.
		float sill = 0.29 + 0.08*smoothstep(-1.0,-0.2,p.z) + 0.32*smoothstep(0.2,1.65,p.z);
		float flank = smoothstep(0.50,0.90,abs(n.x)) * smoothstep(-1.70,-0.58,p.z);
		float lower = (1.0-smoothstep(-0.02,0.035,p.y-sill)) * flank;
		float tail = smoothstep(1.15,2.05,p.z) * smoothstep(0.3,0.7,p.y);
		float violet = clamp(sweep + lower + 0.75*tail,0.0,0.98);
		float shadow = flank * exp(-pow((p.y-sill-0.105)/0.13,2.0));
		pigment *= 1.0 - 0.32*shadow;
		pigment = mix(pigment,livery_accent.rgb,violet);
		float flash = (1.0-smoothstep(0.002,0.011,abs(ridge+0.12*taper))) * top * taper;
		float slash = (p.z+0.33)/0.57;
		float line = 0.49 + 0.043*slash + 0.033*slash*slash;
		flash += flank * max(0.0,1.0-slash*slash) * (1.0-smoothstep(0.0,0.016,abs(p.y-line)));
		pigment = mix(pigment,mix(livery_accent.rgb,vec3(0.52,0.06,0.095),0.64),clamp(flash,0.0,0.9));
	}
	if (pattern_enabled) {
		// Body-space projection survives batching, suspension, turns and zoom.
		vec3 q = vec3(p.x / graphic_bounds.x + 0.5, p.y / graphic_bounds.y, p.z / graphic_bounds.z + 0.5);
		vec3 weights = pow(abs(n), vec3(8.0));
		weights /= max(dot(weights,vec3(1.0)),0.0001);
		vec2 masks = texture(livery_mask,q.xz).rg * weights.y;
		masks += texture(livery_mask,vec2(1.0-q.y,q.z)).rg * weights.x;
		masks += texture(livery_mask,vec2(q.x,1.0-q.y)).rg * weights.z;
		pigment = mix(livery_body.rgb,livery_accent.rgb,masks.r);
		pigment = mix(pigment,livery_detail.rgb,masks.g);
	}
	return pigment;
}

vec3 panel_emblem(vec3 pigment, vec3 p, vec3 n, vec4 panel, float level, vec4 placement, int emblem) {
	if (emblem < 0 || n.y < 0.65 || p.y < level) return pigment;
	vec2 uv = (p.xz-panel.xy)/panel.zw;
	if (any(lessThan(uv,vec2(0.0))) || any(greaterThan(uv,vec2(1.0)))) return pigment;
	vec2 delta = (uv-placement.xy)*panel.zw;
	float c = cos(placement.w), s = sin(placement.w);
	vec2 sticker_uv = vec2(c*delta.x+s*delta.y,-s*delta.x+c*delta.y)/placement.z + vec2(0.5);
	if (any(lessThan(sticker_uv,vec2(0.0))) || any(greaterThan(sticker_uv,vec2(1.0)))) return pigment;
	vec2 tile = vec2(float(emblem % 4),float(emblem / 4));
	vec2 atlas_uv = (tile*256.0+16.0+sticker_uv*224.0)/sticker_atlas_size;
	vec4 ink = texture(sticker_atlas,atlas_uv);
	return mix(pigment,ink.rgb,ink.a);
}

vec3 apply_graphics(vec3 pigment, vec3 p, vec3 n, float facing) {
	if (!graphics_enabled) return pigment;
	bool pearl = volt_factory_finish && pigment.b > pigment.r * 1.5 && pigment.g > pigment.r;
	pigment = graphic_pigment(pigment,p,n);
	if (pearl) {
		// Interference pigment rises from deep indigo to a cool metallic blue
		// with the viewing angle, beneath the engine's clearcoat reflection.
		float edge = pow(clamp(1.0-facing,0.0,1.0),1.4);
		float crown = smoothstep(0.12,0.80,abs(n.x))*smoothstep(0.25,0.76,n.y);
		pigment *= 0.82 + 0.46*edge;
		pigment += livery_body.rgb * (0.47*edge + 0.34*crown) * vec3(0.96,1.19,1.0);
	}
	// The Forklift has one rear-facing panel. Existing cars keep their X/Z mapping.
	vec3 panel_point = rear_sticker ? vec3(p.x,p.z,-p.y) : p;
	vec3 panel_normal = rear_sticker ? vec3(n.x,n.z,-n.y) : n;
	pigment = panel_emblem(pigment,panel_point,panel_normal,hood_panel,panel_levels.x,hood_sticker,hood_emblem);
	return panel_emblem(pigment,p,n,roof_panel,panel_levels.y,roof_sticker,roof_emblem);
}
