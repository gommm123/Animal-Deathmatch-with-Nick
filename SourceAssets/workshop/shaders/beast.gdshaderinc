#include "res://shaders/deform.gdshaderinc"
// Shared by an animal's skin and its hair: pen-and-ink on living flesh.
global uniform float wetness;
uniform int pattern = 0; // 0 fur, 1 stripes, 2 scales, 3 bare hide, 4 plain short coat and a mane
uniform vec3 stripe_color : source_color = vec3(0.035, 0.022, 0.018);
uniform vec3 shade_tint : source_color = vec3(0.30, 0.29, 0.33);
uniform vec3 rim_color : source_color = vec3(0.75, 0.84, 0.92);
uniform float rim_strength = 0.16;
uniform float flash = 0.0;
uniform vec3 flash_color : source_color = vec3(1.0, 0.95, 0.85);
uniform float pallor = 0.0;

uniform vec3 blood_tint : source_color = vec3(0.34, 0.018, 0.022);

varying float hatch;  // -0.5..0.5: pen strokes that break up the shadow edge
varying float flesh;  // bare skin, which lets a little light through
varying float gloss;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// uv = (along the body, up-facing), side = (kind of part, sideways-facing).
float stripes(vec2 uv, vec2 side) {
	float kind = side.x;
	float around = atan(uv.y, max(side.y, 0.02));
	float freq = kind < 0.5 ? 6.4 : (kind < 1.5 ? 8.5 : (kind < 2.5 ? 17.0 : 9.0));
	float wob = (noise(vec2(uv.x * 5.0, around * 2.4)) - 0.5) * 1.3 + around * (kind < 0.5 ? 0.30 : 0.0);
	float band = abs(fract(uv.x * freq + wob) - 0.5) * 2.0;
	float reach = kind < 0.5 ? smoothstep(-0.6, 0.7, uv.y) : (kind < 1.5 ? smoothstep(0.1, 0.8, side.y) : (kind < 2.5 ? smoothstep(0.15, 0.7, uv.y) * step(uv.x, 0.22) : 1.0));
	float edge = mix(1.02, 0.50, reach) + (noise(vec2(uv.x * 34.0, around * 7.0)) - 0.5) * 0.22;
	return smoothstep(edge, edge + 0.07, band);
}

// Blood loss: colour drains, and dark coats go ashen so it shows on them too.
vec3 drain(vec3 c) {
	float grey = dot(c, vec3(0.3, 0.6, 0.1));
	return mix(c, vec3(1.0, 0.97, 0.92) * (grey * 1.55 + 0.035), pallor * 1.25);
}

vec3 ink_diffuse(vec3 light_color, float nl, float shadow, bool sun) {
	if (sun) {
		float x = (nl * 0.5 + 0.5) * mix(0.5, 1.0, shadow) + hatch * 0.26;
		float lit = smoothstep(0.40, 0.66, x);
		float top = smoothstep(0.74, 0.98, x);
		vec3 d = mix(shade_tint * 0.55, vec3(0.78), lit) + top * 0.16;
		float edge = smoothstep(0.30, 0.48, x) * (1.0 - smoothstep(0.50, 0.70, x));
		return light_color / PI * (d + vec3(0.75, 0.16, 0.08) * edge * flesh * 0.20);
	}
	return light_color / PI * shadow * smoothstep(-0.05, 0.55, nl + hatch * 0.5);
}

// Energy-aware highlight: tight and bright when wet, broad and faint when dry.
float shine(vec3 n, vec3 l, vec3 v, float rough) {
	vec3 h = normalize(l + v);
	float a2 = rough * rough;
	float power = min(2.0 / max(a2 * a2, 0.004) - 1.0, 42.0);
	float s = pow(clamp(dot(n, h), 0.0, 1.0), power) * (power + 2.0) * 0.125;
	// Roll off softly: a hard ceiling cuts wet highlights into flat patches.
	return s / (1.0 + s * 0.55) * (0.04 + 0.96 * pow(1.0 - clamp(dot(l, h), 0.0, 1.0), 5.0)) * smoothstep(0.0, 0.2, dot(n, l));
}
