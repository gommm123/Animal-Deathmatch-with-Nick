shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/clear_view.gdshaderinc"
#include "res://shaders/surface.gdshaderinc"
// Deep vertical furrows, moss climbing from the roots, streaks when it rains.
uniform vec3 tint : source_color = vec3(0.42, 0.31, 0.23);
instance uniform float fade = 1.0;
varying vec3 wp;
varying vec3 wn;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	if (in_the_way(wp, FRAGCOORD.xy)) { discard; }
	// Trees between the lens and the fight dissolve instead of blocking it.
	if (fade < 0.999 && hash(floor(FRAGCOORD.xy)) > fade) { discard; }
	vec3 n = normalize(wn);
	vec3 w = tri_weights(vec3(n.x, n.y * 0.4, n.z));
	vec3 q = wp * vec3(0.62, 0.12, 0.62);
	float furrow = tri(rough, q, w);
	float plate = tri(cell, wp * vec3(0.42, 0.15, 0.42), w);
	float fine = tri(rough, wp * 0.9, w);
	vec3 c = tint * 0.85;
	c *= mix(0.30, 1.35, smoothstep(0.30, 0.68, furrow)) * mix(0.55, 1.1, smoothstep(0.02, 0.22, plate));
	c = mix(c, vec3(0.26, 0.27, 0.23), smoothstep(0.66, 0.8, fine) * 0.35);
	vec3 bent = tri_normal(rough_n, q, w, n, 1.9);
	bent = tri_normal(cell_n, wp * vec3(0.42, 0.15, 0.42), w, bent, 1.1);
	float climb = smoothstep(3.6, 0.0, wp.y + (fine - 0.5) * 3.0);
	float moss = clamp(climb * 0.85 + smoothstep(0.3, 0.8, bent.y) * 0.8, 0.0, 1.0) * smoothstep(0.35, 0.6, tri(broad, wp * 0.11, w) + 0.12);
	c = mix(c, mix(vec3(0.028, 0.070, 0.020), vec3(0.095, 0.160, 0.040), fine), moss);
	float r = mix(0.93, 0.97, moss);
	float run = wetness * smoothstep(0.25, 0.6, tri(rough, wp * vec3(0.8, 0.03, 0.8), w));
	soak(c, r, max(run, wetness * 0.5), 0.85);
	ALBEDO = c;
	ROUGHNESS = r;
	SPECULAR = 0.35;
	AO = mix(0.45, 1.0, smoothstep(0.25, 0.6, furrow));
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
}
