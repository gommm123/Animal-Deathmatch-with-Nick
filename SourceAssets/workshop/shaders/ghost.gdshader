shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled, cull_back;
// What is left of the flesh while the bones show: a dark film, denser where it
// turns edge-on, so the animal keeps its shape.
#include "res://shaders/xray.gdshaderinc"
#include "res://shaders/deform.gdshaderinc"
varying vec3 here;

void vertex() {
	VERTEX += deform(CUSTOM0.xyz, NORMAL, soaked_at(CUSTOM0.xyz));
	here = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float away = distance(here, xray_at.xyz) + xray_ragged(here);
	if (away > xray_at.w) { discard; }
	float edge = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 2.4);
	float rimline = smoothstep(xray_at.w * 0.90, xray_at.w, away);
	ALBEDO = mix(vec3(0.006, 0.012, 0.018), vec3(0.16, 0.25, 0.30), edge * 0.55) + vec3(0.10, 0.012, 0.010) * rimline;
	ALPHA = mix(0.14, 0.72, edge);
}
