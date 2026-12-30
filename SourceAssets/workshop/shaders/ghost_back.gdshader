shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled, cull_front;
// The far wall of the body behind the bones: near-black, so they stand out.
#include "res://shaders/xray.gdshaderinc"
#include "res://shaders/deform.gdshaderinc"
varying vec3 here;
void vertex() { VERTEX += deform(CUSTOM0.xyz, NORMAL, soaked_at(CUSTOM0.xyz));
	here = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	if (distance(here, xray_at.xyz) + xray_ragged(here) > xray_at.w) { discard; }
	ALBEDO = vec3(0.004, 0.009, 0.013);
	ALPHA = 0.94;
}
