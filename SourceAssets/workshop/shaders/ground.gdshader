shader_type spatial;
// The clearing floor. Temple slabs under dirt, damp soil, mud and standing
// water, all physically based; puddles use a true mirrored view of the scene.
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/surface.gdshaderinc"

uniform sampler2D mirror : source_color, filter_linear, repeat_disable;
uniform float mirror_on = 0.0;
uniform float ring = 10.5;
varying vec3 wp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

// Rings of slabs. Returns height of the stone top; id and gap come out too.
float slab(vec2 p, out float id, out float gap) {
	float r = length(p);
	float a = atan(p.y, p.x);
	float band = floor(r / 1.55);
	float count = 6.0 + band * 6.0;
	float turn = a / TAU * count + band * 0.37;
	float across = fract(turn);
	float arc = r * TAU / count;
	float inward = fract(r / 1.55);
	gap = min(min(across, 1.0 - across) * arc, min(inward, 1.0 - inward) * 1.55);
	id = hash(vec2(floor(turn), band));
	return smoothstep(0.018, 0.085, gap) + id * 0.35;
}

// Rings spreading from raindrops, as a slope.
vec2 ripples(vec2 p, float t) {
	vec2 sum = vec2(0.0);
	for (int i = 0; i < 2; i++) {
		vec2 q = p * (2.3 + float(i) * 1.4) + float(i) * 17.3;
		vec2 cell_id = floor(q);
		float seed = hash(cell_id);
		float life = fract(t * (0.8 + seed * 0.5) + seed * 7.0);
		vec2 d = fract(q) - 0.5 - (vec2(hash(cell_id + 2.0), hash(cell_id + 5.0)) - 0.5) * 0.5;
		float dist = length(d);
		float wave = sin((dist - life * 0.55) * 46.0) * smoothstep(0.10, 0.0, abs(dist - life * 0.5)) * (1.0 - life);
		sum += d / max(dist, 0.01) * wave;
	}
	return sum;
}

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 p = wp.xz;
	float r = length(p);
	float far = smoothstep(9.0, 34.0, length(VERTEX));

	// Three scales of variation, none a multiple of another.
	float big = texture(broad, p * 0.031).r;
	float mid = texture(rough, p * 0.113 + 0.31).r;
	float fine = texture(rough, p * 0.47).r;
	float grit = texture(cell, p * 0.83).r;

	// Soil
	vec3 soil = mix(vec3(0.125, 0.074, 0.043), vec3(0.265, 0.172, 0.105), smoothstep(0.25, 0.75, mid * 0.6 + fine * 0.4));
	soil = mix(soil, vec3(0.335, 0.250, 0.175), smoothstep(0.55, 0.85, grit) * 0.35);
	float soil_rough = mix(0.96, 0.82, grit);
	vec3 sn = texture(rough_n, p * 0.47).xyz * 2.0 - 1.0;
	vec3 gn = texture(cell_n, p * 0.83).xyz * 2.0 - 1.0;
	vec3 mn = texture(rough_n, p * 1.9).xyz * 2.0 - 1.0;
	vec2 slope = sn.xy * 0.85 + gn.xy * 0.55 + mn.xy * 0.35;
	float height = mid * 0.5 + fine * 0.3 + grit * 0.12;

	// Worn paving
	float id;
	float gap;
	float top = slab(p, id, gap);
	float idx; float gx; float idz; float gz;
	const float STEP = 0.022;
	vec2 bevel = vec2(slab(p + vec2(STEP, 0.0), idx, gx) - top, slab(p + vec2(0.0, STEP), idz, gz) - top);
	bevel *= step(abs(idx - id) + abs(idz - id), 0.001) * 0.75;
	vec3 stone = mix(vec3(0.120, 0.150, 0.140), vec3(0.255, 0.275, 0.235), id);
	stone *= 0.72 + 0.55 * fine;
	stone = mix(stone, vec3(0.30, 0.31, 0.26), smoothstep(0.62, 0.8, mid) * 0.45); // lichen bleach
	stone = mix(stone, stone * 0.35, smoothstep(0.075, 0.015, gap));
	float crack = smoothstep(0.055, 0.015, texture(cell, p * 0.21 + id * 3.0).r) * step(0.45, id);
	stone *= 1.0 - crack * 0.6;
	vec2 stone_slope = bevel * -1.0 + sn.xy * 0.28 + mn.xy * 0.22 + gn.xy * crack * 0.7;
	float stone_height = 0.42 + id * 0.16 + fine * 0.12 - smoothstep(0.08, 0.01, gap) * 0.4;

	// Stone shows where the dirt has been scuffed away; the heavier layer wins.
	float cover = big * 1.1 + mid * 0.35 - 0.14;
	float bare = smoothstep(0.02, 0.14, stone_height + 0.42 - cover - height * 0.35) * smoothstep(ring * 1.0, ring * 0.82, r);
	vec3 albedo = mix(soil, stone, bare);
	float rough_v = mix(soil_rough, 0.70 + fine * 0.18, bare);
	slope = mix(slope, stone_slope, bare);
	height = mix(height * 0.8 + 0.1, stone_height, bare);

	// Moss and leaf mould outside the ring, creeping in along the joints.
	float moss = smoothstep(ring * 0.86, ring * 1.10, r + (mid - 0.5) * 4.0);
	moss = max(moss, smoothstep(0.10, 0.02, gap) * bare * smoothstep(0.42, 0.6, big) * 0.85);
	vec3 green = mix(vec3(0.035, 0.085, 0.030), vec3(0.105, 0.175, 0.050), fine);
	albedo = mix(albedo, green, moss * 0.92);
	rough_v = mix(rough_v, 0.95, moss);
	slope = mix(slope, sn.xy * 0.9 + mn.xy * 0.8, moss * 0.8);

	// Water: finds the low ground, rises with the rain.
	float level = mix(0.15, 0.475, wetness);
	float basin = height * 0.62 + smoothstep(0.30, 0.68, big) * 0.36;
	float water = smoothstep(0.035, 0.0, basin - level) * (1.0 - moss * 0.75);
	float shore = smoothstep(0.17, 0.0, basin - level);
	float damp = clamp(max(shore, wetness * 0.85), 0.0, 1.0);
	soak(albedo, rough_v, damp * (1.0 - water), mix(0.9, 0.55, bare));
	// Mud: soil that has been standing at the waterline.
	albedo = mix(albedo, vec3(0.070, 0.045, 0.030), shore * (1.0 - bare) * (1.0 - water) * 0.6);
	rough_v = mix(rough_v, 0.30, shore * (1.0 - water) * 0.6);
	slope *= mix(1.0, 0.55, damp);

	vec2 wave = (texture(rough_n, p * 0.35 + TIME * vec2(0.012, 0.007)).xy * 2.0 - 1.0) * 0.045;
	wave += ripples(p, TIME) * 0.30 * rainfall;
	albedo = mix(albedo, albedo * 0.32 + vec3(0.006, 0.014, 0.013), water);
	rough_v = mix(rough_v, 0.05, water);
	slope = mix(slope * (1.0 - far * 0.7), wave, water);

	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = albedo;
	ROUGHNESS = rough_v;
	SPECULAR = mix(0.35, 0.5, damp);
	AO = mix(1.0, smoothstep(-0.1, 0.10, gap) * 0.6 + 0.4, bare * (1.0 - water));

	if (mirror_on > 0.5) {
		float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float fresnel = 0.025 + 0.975 * pow(1.0 - facing, 5.0);
		vec2 uv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y);
		vec2 bend = (VIEW_MATRIX * vec4(n.x, 0.0, n.z, 0.0)).xy;
		vec3 sharp = texture(mirror, uv + bend * 0.10).rgb;
		// Damp ground reflects too, but smeared out vertically.
		vec3 smear = vec3(0.0);
		for (int i = 0; i < 5; i++) {
			smear += texture(mirror, uv + bend * 0.16 + vec2((hash(p * 31.0 + float(i)) - 0.5) * 0.012, (float(i) - 1.5) * 0.022)).rgb;
		}
		smear *= 0.2;
		vec3 seen = sharp * fresnel * water + smear * fresnel * (1.0 - water) * (1.0 - moss) * smoothstep(0.45, 1.0, damp) * 0.55;
		// A mirror nobody has drawn into yet holds whatever was in memory. One
		// infinite pixel of that, caught by the arena's light probe, would
		// light the whole match white.
		if (any(isnan(seen)) || any(isinf(seen))) { seen = vec3(0.0); }
		EMISSION = clamp(seen, vec3(0.0), vec3(2.5)) * mirror_on;
		SPECULAR *= 1.0 - water * 0.55;
	}
}
