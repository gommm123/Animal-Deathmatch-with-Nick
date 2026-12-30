shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#include "res://shaders/clear_view.gdshaderinc"
// Every plant. Sunlight comes through the blade, rain makes it shine, and each
// instance picks its own shade so no two clumps match.
global uniform float wetness;
global uniform float wind;
uniform vec3 tint : source_color = vec3(0.25, 0.55, 0.28);
uniform vec3 tint_b : source_color = vec3(0.42, 0.62, 0.22);
uniform float sway = 1.0;
uniform float through = 0.55;
uniform float glow = 0.0;
uniform float shine = 0.66;
instance uniform float fade = 1.0;
varying float pick;
varying float rib;
varying float height;
varying vec3 wp;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	pick = hash(floor(root.xz * 7.0) + floor(root.y * 3.0));
	float gust = sin(TIME * 0.7 + root.x * 0.25 + root.z * 0.2) * 0.5 + 0.7;
	float s = sin(TIME * 1.7 + w.x * 0.8 + w.z * 0.6 + pick * 6.0) + 0.45 * sin(TIME * 4.3 + w.x * 2.3 + pick * 9.0);
	vec3 push = vec3(s, 0.0, s * 0.6) * sway * wind * gust * 0.045 * max(length(VERTEX), 0.0);
	VERTEX += (inverse(MODEL_MATRIX) * vec4(push, 0.0)).xyz;
	wp = w;
	height = COLOR.r;
	rib = UV.x;
}
void fragment() {
	if (in_the_way(wp, FRAGCOORD.xy)) { discard; }
	if (fade < 0.999 && hash(floor(FRAGCOORD.xy)) > fade) { discard; }
	vec3 c = mix(tint, tint_b, pick * 0.7) * 0.85;
	c *= mix(0.42, 1.12, height);
	float vein = smoothstep(0.10, 0.0, abs(rib)) ;
	c = mix(c, c * 1.5 + 0.01, vein * 0.5);
	float side = 1.0 - smoothstep(0.02, 0.12, abs(fract(UV.y * 9.0 + abs(rib) * 0.8) - 0.5)) ;
	c *= 1.0 - side * 0.16;
	ALBEDO = mix(c, c * 0.78, wetness);
	ROUGHNESS = mix(shine, 0.40, wetness);
	SPECULAR = mix(0.12, 0.22, wetness);
	BACKLIGHT = tint_b * through;
	EMISSION = c * glow;
	AO = mix(0.5, 1.0, height);
	AO_LIGHT_AFFECT = 0.25;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// A folded blade catches the light on one half and loses it on the other.
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(0.0, 0.35, 0.0, 0.0)).xyz + vec3(rib * 0.35, 0.0, 0.0));
}
