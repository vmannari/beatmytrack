/* Smooth wind patches drift across the surface. The derivative of each
   noise field tilts the reflection without repeating parallel wave crests. */
float water_hash(vec2 cell) {
	vec3 q = fract(cell.xyx*0.1031);
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}

vec3 water_field(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 fade = f*f*(3.0-2.0*f);
	vec2 df = 6.0*f*(1.0-f);
	float a = water_hash(cell);
	float b = water_hash(cell+vec2(1,0));
	float c = water_hash(cell+vec2(0,1));
	float d = water_hash(cell+vec2(1,1));
	float cross_term = a-b-c+d;
	return vec3(a+(b-a)*fade.x+(c-a)*fade.y+cross_term*fade.x*fade.y,
		df*vec2(b-a+fade.y*cross_term,c-a+fade.x*cross_term));
}

global uniform sampler2D water_cloud_density : filter_linear, repeat_disable;
global uniform vec4 water_pulse_a;
global uniform vec4 water_pulse_b;
global uniform vec4 water_pulse_c;
global uniform vec4 water_pulse_d;

global uniform vec4 water_car_pose;   // centre XZ and body forward
global uniform vec4 water_car_flow;   // travel XZ, pressure, metres/second
global uniform vec4 water_car_extent; // half length and half width

// Signed distance to the rounded waterline and its outward normal. Pressure
// follows the face meeting the flow, including during a slide or in reverse.
vec3 water_hull(vec2 p, float clock) {
	float pressure = water_car_flow.z;
	vec2 delta = p-water_car_pose.xy;
	if (pressure < 0.001 || dot(delta,delta) > 144.0) return vec3(0.0);
	vec2 along = water_car_pose.zw;
	vec2 side = vec2(-along.y,along.x);
	vec2 travel = water_car_flow.xy;
	vec2 local = vec2(dot(delta,side),dot(delta,along));
	vec2 half_size = water_car_extent.yx;
	float rounding = half_size.x*0.58;
	vec2 q = abs(local)-half_size+rounding;
	vec2 corner = max(q,vec2(0.0));
	float d = length(corner)+min(max(q.x,q.y),0.0)-rounding;
	vec2 outward = corner*sign(local);
	if (dot(outward,outward) < 0.0001) outward = q.x > q.y ? vec2(sign(local.x),0.0) : vec2(0.0,sign(local.y));
	vec2 n = (side*outward.x+along*outward.y)/max(length(outward),0.001);
	float incident = dot(n,travel);
	float facing = smoothstep(-0.64,0.65,incident);
	float crest_width = 0.075+0.055*pressure;
	float runup = (d-0.035-pressure*0.055)/crest_width;
	float bow = exp(-runup*runup)*facing;
	vec2 slope = n*runup*bow*pressure*1.30;

	// Aeration stays against the moving body. Detached disturbances use the
	// travelling ripple normals below and carry no foam colour.
	float band = 1.0-smoothstep(0.085,0.21,d);
	if (band*bow < 0.003) return vec3(slope,0.0);
	float bubbles = water_field(local*6.8+vec2(0.0,clock*(0.75+pressure))).x;
	float foam = pressure*bow*band*smoothstep(0.30,0.76,bubbles)*0.52;
	return vec3(slope,foam);
}

// Each displacement propagates from a fixed world position after the car
// moves on. The two lobes tilt the reflection either side of the crest.
vec2 water_pulse(vec2 p, vec4 impulse) {
	vec2 delta = p-impulse.xy;
	float r2 = dot(delta,delta);
	if (impulse.w <= 0.0 || r2 > 25.0) return vec2(0.0);
	float r = sqrt(max(r2,0.0001));
	float crest = r-(0.46+3.25*impulse.z);
	float envelope = exp(-crest*crest*4.8)*(1.0-smoothstep(0.35,1.05,impulse.z));
	return delta/r*(sin(crest*9.4)*envelope*impulse.w)/(1.0+0.4*r);
}

vec2 water_wake(vec2 p) {
	return water_pulse(p,water_pulse_a)+water_pulse(p,water_pulse_b)
		+water_pulse(p,water_pulse_c)+water_pulse(p,water_pulse_d);
}

vec2 water_slope(vec2 p, float clock) {
	vec3 swell = water_field(p*0.31+vec2(-clock*0.07,clock*0.026));
	vec2 drift = p+0.52*swell.yz;
	vec3 folds = water_field(vec2(dot(drift,vec2(0.85,0.53))*1.1,
		dot(drift,vec2(-0.53,0.85))*2.6-clock*0.50));
	float resolved = 1.0-smoothstep(0.04,0.22,length(fwidth(p)));
	vec2 coarse = swell.yz*0.046+vec2(0.85*folds.y-0.53*folds.z,0.53*folds.y+0.85*folds.z)*0.076;
	if (resolved == 0.0) return coarse;
	vec3 crossing = water_field(vec2(drift.x*2.7+drift.y*1.1+clock*0.40,
		drift.y*4.2-drift.x*1.6-clock*0.61)+folds.yz*0.27);
	return coarse+crossing.yz*(0.023+0.038*swell.x)*resolved;
}

vec3 water_normal(vec3 normal, vec2 slope, mat4 view) {
	return normalize(normal + (view*vec4(slope.x,0.0,slope.y,0.0)).xyz);
}

// Sky seen in the reflection direction. Broad cloud masses have a second,
// softer broken edge, so moving the camera changes the reflected scenery.
vec3 water_skylight(vec3 ray) {
	vec2 dome = ray.xz/(0.30+max(0.0,ray.y));
	// The projected unit ray lies in [-3.334,3.334] on both axes.
	float cloud = texture(water_cloud_density,dome/6.68+0.5).r;
	vec3 clear_sky = mix(vec3(0.70,0.80,0.83),vec3(0.24,0.47,0.61),smoothstep(0.0,0.86,ray.y));
	return mix(clear_sky,vec3(0.85,0.90,0.88),cloud);
}

float water_caustic(vec2 p, float clock) {
	float resolved = 1.0-smoothstep(0.055,0.18,length(fwidth(p)));
	if (resolved == 0.0) return 0.0;
	vec2 q = p*3.8+0.78*sin(p.yx*2.3+vec2(clock*0.49,-clock*0.38));
	float contour = abs(sin(q.x+0.61*sin(q.y))+0.85*cos(q.y+0.38*sin(q.x)));
	return (1.0-smoothstep(0.015,0.18,contour))*resolved;
}
