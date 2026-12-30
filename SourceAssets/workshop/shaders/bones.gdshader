shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
// Bone seen through flesh: cold and pale where the edge turns away, like a
// plate held to a lamp. Breaks are real gaps in it: long bones snap and hinge,
// flat bones star, cave in and come apart.
#include "res://shaders/xray.gdshaderinc"
const int MOST = 10;
uniform vec4 crack_at[10];    // place in the modelling pose; w = which part
uniform vec4 crack_axis[10];  // along a long bone, or zero for a flat one; w = how broken 0..2
uniform vec4 crack_push[10];  // which way the blow went
uniform mat4 crack_pose[10];  // modelling pose -> world, for that part
uniform int cracks = 0;
uniform sampler3D grain : filter_linear, repeat_enable;
uniform vec4 bruise_at = vec4(0.0); // world; w = how much blood is pooling 0..1
uniform float glow = 1.0;
uniform vec2 only = vec2(-1.0, 99.0); // which parts belong in this look
varying vec3 bind;
varying vec3 here;
varying float cavity;
varying float part;
varying float hollow;

vec3 hash3(vec3 p) {
	return fract(sin(vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)))) * 43758.5453);
}

float grain_at(vec3 p) {
	vec3 q = p * 64.0 - 0.5;
	vec3 f = fract(q);
	return texture(grain, (floor(q) + f * f * (3.0 - 2.0 * f) + 0.5) / 64.0).r;
}

// Distance to the nearest edge between shards.
float shards(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float a = 8.0;
	float b = 8.0;
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 o = vec3(float(x), float(y), float(z));
				vec3 q = f - o - 0.5 - (hash3(i + o) - 0.5) * 0.85;
				float d = length(q);
				if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
			}
		}
	}
	return b - a;
}

vec3 spin(vec3 v, vec3 k, float a) {
	return v * cos(a) + cross(k, v) * sin(a) + k * dot(k, v) * (1.0 - cos(a));
}

void vertex() {
	bind = CUSTOM0.xyz;
	cavity = CUSTOM0.w;
	part = CUSTOM1.w;
	hollow = 1.0 - smoothstep(0.12, 0.5, COLOR.r);
	for (int i = 0; i < min(cracks, MOST); i++) {
		float how = crack_axis[i].w;
		if (abs(crack_at[i].w - part) > 0.5 || how <= 0.001) { continue; }
		vec3 r = bind - crack_at[i].xyz;
		vec3 push = crack_push[i].xyz;
		vec3 move;
		if (dot(crack_axis[i].xyz, crack_axis[i].xyz) > 0.5) {
			vec3 axis = crack_axis[i].xyz;
			float beyond = smoothstep(-0.006, 0.006, dot(r, axis));
			vec3 hinge = normalize(cross(axis, push) + vec3(1e-5));
			move = beyond * (spin(r, hinge, how * 0.30) - r + push * how * 0.020 + axis * how * 0.007);
			// Splinters lift around the break.
			move += (hash3(floor(bind * 45.0)) - 0.5) * exp(-dot(r, r) * 420.0) * how * 0.016;
		} else {
			float wide = crack_push[i].w;
			float near = exp(-dot(r, r) / ((0.006 + 0.007 * how) * wide));
			move = push * near * how * 0.026 * wide + (hash3(floor(bind * mix(24.0, 12.0, step(1.5, wide)))) - 0.5) * near * how * 0.020 * wide;
		}
		VERTEX += mat3(crack_pose[i]) * move;
	}
	here = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (part < only.x - 0.5 || part > only.y + 0.5) { discard; }
	float away = distance(here, xray_at.xyz) + xray_ragged(here);
	if (away > xray_at.w) { discard; }
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float pores = grain_at(bind * 1.5) * 0.6 + grain_at(bind * 0.5) * 0.4;
	// Dense at the rim, cloudy in the middle.
	float edge = pow(1.0 - facing, 1.6);
	vec3 c = mix(vec3(0.085, 0.150, 0.185), vec3(0.50, 0.66, 0.72), pow(facing, 2.2) * 0.55 + edge * 0.75);
	vec3 key = normalize((VIEW_MATRIX * vec4(-0.45, 0.85, 0.30, 0.0)).xyz);
	float lit = clamp(dot(NORMAL, key), 0.0, 1.0);
	c *= 0.42 + 0.80 * lit;
	c += vec3(0.75, 0.90, 0.95) * pow(clamp(dot(reflect(-VIEW, NORMAL), key), 0.0, 1.0), 26.0) * 0.55;
	c *= 0.70 + 0.55 * pores;
	c *= 1.0 - 0.72 * smoothstep(0.15, 0.9, cavity);
	c = mix(c, vec3(0.004, 0.010, 0.014), hollow * 0.95);
	float marrow = 0.0;
	for (int i = 0; i < min(cracks, MOST); i++) {
		float how = crack_axis[i].w;
		if (abs(crack_at[i].w - part) > 0.5 || how <= 0.001) { continue; }
		vec3 r = bind - crack_at[i].xyz;
		float gap = 1.0;
		float size = 0.0;
		if (dot(crack_axis[i].xyz, crack_axis[i].xyz) > 0.5) {
			vec3 axis = crack_axis[i].xyz;
			float jag = (grain_at(bind * 1.05) - 0.5) * 0.055 + (grain_at(bind * 2.6) - 0.5) * 0.020;
			gap = abs(dot(r, axis) + jag);
			size = 0.0045 * how;
			// A shattered shaft also splits lengthwise into splinters.
			float split = shards(bind * mix(vec3(34.0), vec3(11.0), abs(axis)));
			float reach = exp(-dot(r, r) / (0.0035 * how * how));
			if (reach > 0.12) { gap = min(gap, split * 0.055 / reach); }
		} else {
			float wide = crack_push[i].w; // ribs give over a broad front, a skull in one spot
			float reach = exp(-dot(r, r) / ((0.010 + 0.012 * how) * wide));
			if (reach > 0.10) { gap = shards(bind * mix(21.0, 13.0, step(1.5, wide))) * 0.050 / reach; }
			size = 0.0034 * how * (wide > 1.5 ? 1.7 : 1.0);
		}
		if (gap < size) { discard; }
		float lip = smoothstep(size + 0.009, size, gap);
		c = mix(c, vec3(0.16, 0.010, 0.012), lip * 0.92);
		marrow = max(marrow, exp(-dot(r, r) * mix(130.0, 60.0, how * 0.5)) * min(how, 1.0));
	}
	// Blood gathering where it broke, or where the brain hit the wall.
	c = mix(c, c * vec3(1.5, 0.20, 0.17) + vec3(0.075, 0.003, 0.003), marrow * 0.68);
	float pool = bruise_at.w * smoothstep(xray_at.w * 0.62, 0.02, distance(here, bruise_at.xyz) + (pores - 0.5) * 0.12);
	c = mix(c, c * vec3(1.45, 0.26, 0.22) + vec3(0.05, 0.002, 0.002), pool * 0.7);
	ALBEDO = c * glow * smoothstep(xray_at.w, xray_at.w * 0.86, away);
}
