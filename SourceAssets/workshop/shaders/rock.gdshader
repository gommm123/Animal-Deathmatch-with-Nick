shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/clear_view.gdshaderinc"
#include "res://shaders/surface.gdshaderinc"
// Carved and natural stone: cracks, lichen, moss on whatever faces the sky.
uniform vec3 tint : source_color = vec3(0.42, 0.47, 0.42);
uniform float blocks = 0.0;   // courses of masonry, metres high (0 = boulder)
uniform float moss_amount = 0.6;
uniform float glow = 0.0;
varying vec3 wp;
varying vec3 wn;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	if (in_the_way(wp, FRAGCOORD.xy)) { discard; }
	vec3 n = normalize(wn);
	vec3 w = tri_weights(n);
	float broad_v = tri(broad, wp * 0.06, w);
	float fine = tri(rough, wp * 0.33, w);
	float crack = tri(cell, wp * 0.24, w);
	vec3 c = tint * (0.42 + 0.60 * fine);
	c = mix(c, c * vec3(1.35, 1.25, 1.0), smoothstep(0.5, 0.75, broad_v) * 0.5);
	c *= mix(0.45, 1.0, smoothstep(0.02, 0.14, crack));
	vec3 bent = tri_normal(rough_n, wp * 0.33, w, n, 1.1);
	bent = tri_normal(cell_n, wp * 0.24, w, bent, 0.8);
	float ao = smoothstep(0.0, 0.2, crack) * 0.5 + 0.5;
	if (blocks > 0.0) {
		float row = floor(wp.y / blocks);
		float along = (abs(n.x) > abs(n.z) ? wp.z : wp.x) / (blocks * 2.1) + hash(vec2(row, 3.0));
		float gap = min(min(fract(along), 1.0 - fract(along)) * blocks * 2.1, min(fract(wp.y / blocks), 1.0 - fract(wp.y / blocks)) * blocks);
		float joint = smoothstep(0.09, 0.02, gap) * (1.0 - smoothstep(0.5, 0.9, abs(n.y)));
		c *= mix(0.75 + 0.5 * hash(vec2(floor(along), row)), 0.25, joint);
		ao *= 1.0 - joint * 0.5;
	}
	float moss = smoothstep(0.35, 0.85, bent.y + (fine - 0.5) * 0.9 + (broad_v - 0.5) * 0.7) * moss_amount;
	c = mix(c, mix(vec3(0.030, 0.075, 0.025), vec3(0.10, 0.165, 0.045), fine), moss);
	float r = mix(0.80 + 0.15 * fine, 0.97, moss);
	soak(c, r, wetness * mix(1.0, 0.55, moss), 0.7);
	ALBEDO = c;
	ROUGHNESS = r;
	SPECULAR = 0.4;
	AO = ao;
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
	EMISSION = tint * glow;
}
