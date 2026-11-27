shader_type spatial;
render_mode diffuse_toon, specular_schlick_ggx, cull_disabled;
#include "res://track/bridge_road.gdshaderinc"

#ifdef BMT_NIGHT_ASPHALT
void light() {
	float incidence = dot(NORMAL,LIGHT);
	// At road level the beam uses the same response as the approach.
	// On the raised span, local lights cannot wrap up through the deck.
	float road_diffuse = smoothstep(-1.0,1.0,incidence);
	float diffuse = LIGHT_IS_DIRECTIONAL ? road_diffuse : mix(road_diffuse,max(incidence,0.0),raised_deck);
	DIFFUSE_LIGHT += LIGHT_COLOR*(diffuse*ATTENUATION/PI);
}
#endif
