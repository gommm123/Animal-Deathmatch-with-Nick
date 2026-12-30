shader_type spatial;
// A small wet animal eye, sunk in its socket; looks down its own -Z.
// Dark iris, bloodshot white only at the rim, one hard glint.
render_mode specular_disabled;
uniform vec3 iris : source_color = vec3(0.45, 0.20, 0.05);
uniform float slit = 0.0;
uniform float side = 1.0; // +1 on the animal's right
uniform int mood = 0; // 0 glare, 1 attack, 2 dazed, 3 out cold
uniform float daze = 0.0;  // 0..1: how badly the brain is rattled
uniform float droop = 0.0; // 0 wide awake .. 1 lids nearly shut
uniform vec3 lid : source_color = vec3(0.10, 0.08, 0.07);
#include "res://shaders/xray.gdshaderinc"
varying vec3 dir;
varying vec3 here;

void vertex() {
	dir = normalize(VERTEX);
	here = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (xray_open(here, CAMERA_POSITION_WORLD)) { discard; }
	vec2 p = dir.xy / max(-dir.z, 0.05);
	p.x *= side; // now negative x is always toward the nose
	float front = step(dir.z, 0.0);
	vec3 ink = vec3(0.006, 0.004, 0.004);
	vec2 look = p;
	if (mood < 3 && daze > 0.05) {
		// Rattled: the eyes drift apart, slip, snap back and slip again.
		float slip = fract(TIME * 0.9 + side * 0.13);
		float drift = mix(slip, 0.0, smoothstep(0.82, 0.95, slip));
		look -= vec2(drift * 0.55 - 0.18 + side * 0.10, 0.10 + 0.30 * sin(TIME * 1.3 + side) * daze) * daze;
	}
	if (mood == 3) {
		look -= vec2(0.05, 0.75);
	}
	float r = length(look);
	float a = atan(look.y, look.x);
	vec3 white = vec3(0.34, 0.26, 0.19);
	float vein = smoothstep(0.72, 0.95, sin(a * 23.0 + r * 9.0) * 0.5 + 0.5) * smoothstep(0.55, 1.1, r);
	white = mix(white, vec3(0.42, 0.03, 0.02), vein * 0.75);
	white *= 1.0 - 0.45 * smoothstep(0.7, 1.4, length(p));
	float size = mood == 1 ? 0.64 : 0.74;
	float fibre = 0.72 + 0.28 * sin(a * 31.0);
	vec3 iris_tone = iris * mix(0.15, 1.25, smoothstep(size, 0.30, r)) * fibre;
	vec3 c = mix(white, iris_tone, smoothstep(size + 0.04, size - 0.03, r));
	c = mix(c, ink, smoothstep(0.10, 0.0, abs(r - size)) * 0.85);
	vec2 q = vec2(look.x * mix(1.0, 3.6, slit), look.y * mix(1.0, 0.72, slit));
	// A blown pupil on one side only: the classic sign of a brain bleed.
	float open = 0.32 * (1.0 + daze * (side > 0.0 ? 0.75 : -0.35));
	c = mix(c, ink, smoothstep(open + 0.02, open - 0.03, length(q)));
	white = mix(white, vec3(0.30, 0.03, 0.02), daze * 0.55);
	float glow = mood == 1 ? 0.45 : 0.16;
	glow *= smoothstep(size + 0.05, size - 0.1, r) * (1.0 - droop);
	if (mood == 3) { glow = 0.0; c = mix(c, vec3(0.36, 0.34, 0.30), 0.55); }
	vec3 shine = vec3(1.5) * smoothstep(0.11, 0.06, length(p - vec2(-0.16 * side, 0.22))) * (mood == 3 ? 0.25 : 1.0);
	c += shine;
	// Lids: the upper one bears down toward the nose.
	float upper = mix(0.46 + p.x * 0.36, -0.10, droop) - p.x * p.x * 0.16;
	if (mood == 3) { upper = -0.02 - p.x * p.x * 0.1; }
	float lower = -0.80 + p.x * p.x * 0.25;
	float shut = max(smoothstep(upper - 0.03, upper + 0.03, p.y), smoothstep(lower + 0.03, lower - 0.03, p.y));
	c *= 1.0 - 0.6 * smoothstep(upper - 0.35, upper, p.y);
	glow *= 1.0 - shut;
	vec3 fold = lid * lid * (0.35 + 0.35 * smoothstep(0.9, 0.0, min(abs(p.y - upper), abs(p.y - lower))));
	c = mix(c, fold, shut);
	float rimline = min(abs(p.y - upper), abs(p.y - lower));
	c = mix(c, ink, smoothstep(0.14, 0.06, rimline));
	c = mix(ink, c, front);
	ALBEDO = c;
	EMISSION = c * glow + shine * (1.0 - shut) * 0.35 * front;
	ROUGHNESS = 0.2;
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * (0.40 + 0.60 * smoothstep(-0.1, 0.4, dot(NORMAL, LIGHT)));
}
