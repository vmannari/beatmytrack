shader_type spatial;
render_mode diffuse_burley, specular_disabled, cull_disabled;
#include "res://track/surface_detail.gdshaderinc"

void fragment() {
	vec3 color = COLOR.rgb;
	if (UV2.x > 0.5) {
		// UVs measure length and distance around the trunk. Scales break
		// across its axis; birch lenticels run around the circumference.
		vec2 p = UV;
		float coarse = pigment(p*vec2(2.7,3.4));
		float warped = p.x+0.047*(coarse-0.5);
		float lamina = pigment(vec2(warped*48.0,p.y*8.0));
		float pore = pigment(vec2(warped*94.0,p.y*9.0)+vec2(1.2,3.6));
		float resolved = 1.0-smoothstep(0.008,0.055,length(fwidth(p)));
		float lenticel = smoothstep(0.67,0.83,pore)*(0.40+0.60*resolved);
		color *= 0.85+coarse*0.20 + resolved*(lamina-0.5)*0.16;
		color = mix(color,vec3(0.27,0.245,0.20),lenticel*0.69);
	}
	ALBEDO = OUTPUT_IS_SRGB ? color : pow(color,vec3(2.2));
	ROUGHNESS = 0.96;
}
