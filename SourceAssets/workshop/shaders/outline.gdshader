shader_type spatial;
// The ink line: the same model drawn inside-out, a fixed number of pixels fatter.
render_mode unshaded, cull_front, shadows_disabled;
uniform vec3 ink : source_color = vec3(0.07, 0.035, 0.05);
uniform float width = 3.2;
#include "res://shaders/xray.gdshaderinc"
#include "res://shaders/deform.gdshaderinc"
varying vec3 here;

void vertex() {
	VERTEX += deform(CUSTOM0.xyz, NORMAL, soaked_at(CUSTOM0.xyz));
	here = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 n = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	vec2 dir = normalize((PROJECTION_MATRIX * vec4(n, 0.0)).xy + vec2(0.00001));
	// Thinner in the distance, never hairline.
	float px = width * clamp(7.5 / clip.w, 0.45, 1.5) * VIEWPORT_SIZE.y / 900.0;
	clip.xy += dir * px * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
}

void fragment() {
	if (xray_open(here, CAMERA_POSITION_WORLD)) { discard; }
	ALBEDO = ink;
}
