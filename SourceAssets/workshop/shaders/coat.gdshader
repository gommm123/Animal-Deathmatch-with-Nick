shader_type spatial;
render_mode cull_disabled;
// Hair as pen strokes: each is a line that turns its flat side to the viewer.
#include "res://shaders/beast.gdshaderinc"
#include "res://shaders/xray.gdshaderinc"
uniform vec3 grizzle : source_color = vec3(0.6, 0.55, 0.48);
uniform float grizzle_share = 0.14;
uniform float ink_share = 0.22;

varying vec3 tone;
varying float reach;
varying float world_up;
varying vec3 here;
varying float matted;

void vertex() {
	vec3 eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float wet = wetness * smoothstep(0.3, 0.9, wetness);
	vec4 gore = soaked_at(CUSTOM1.yzw);
	matted = smoothstep(0.22, 0.55, gore.r + (UV2.y - 0.5) * 0.3);
	VERTEX += deform(CUSTOM1.yzw, NORMAL, gore);
	float bald = smoothstep(0.24, 0.40, gore.b + (fract(UV2.y * 71.0) - 0.5) * 0.22);
	VERTEX -= NORMAL * UV.y * bald * 0.05;
	VERTEX -= NORMAL * UV.y * matted * 0.012;
	// Rain drags the coat flat and gathers it into heavier locks.
	VERTEX -= NORMAL * UV.y * wet * 0.006;
	vec3 across = normalize(cross(TANGENT, eye - VERTEX) + vec3(1e-6));
	float width = UV2.x * mix(1.0, 1.35, max(wet, matted)) * (1.0 - bald);
	// Never thinner than most of a pixel, or distant hair would sparkle.
	float pixel = 1.3 * length(eye - VERTEX) / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	VERTEX += across * UV.x * max(width, pixel * 0.55 * step(0.0001, UV2.x) * step(bald, 0.9));
	NORMAL = normalize(NORMAL + across * UV.x * 0.35);
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	float r = UV2.y;
	if (pattern == 1) {
		float orange = smoothstep(0.10, 0.24, c.r - c.b);
		c = mix(c, stripe_color, stripes(CUSTOM0.xy, CUSTOM0.zw) * orange * smoothstep(0.05, 0.4, COLOR.a));
	}
	float lum = 0.70 + 0.65 * fract(r * 37.0);
	float inked = step(r, ink_share);
	c *= mix(lum, 0.22, inked);
	float up = smoothstep(-0.2, 0.7, CUSTOM0.y);
	c = mix(c, grizzle * (0.4 + dot(c, vec3(1.6))), step(1.0 - grizzle_share, r) * up * 0.8);
	c *= mix(1.0, 0.25, smoothstep(0.15, 0.95, CUSTOM1.x));
	c *= mix(0.55, 1.0, smoothstep(-1.0, 0.30, CUSTOM0.y));
	c = mix(c, c * vec3(0.5, 0.24, 0.28), clamp(gore.g, 0.0, 1.0) * 0.8);
	tone = mix(c, blood_tint * mix(0.5, 1.3, fract(r * 53.0)), matted * 0.93);
	here = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	reach = UV.y;
	hatch = (fract(r * 91.0) - 0.5) * 1.1;
	world_up = (MODEL_MATRIX * vec4(NORMAL, 0.0)).y;
}

void fragment() {
	if (xray_open(here, CAMERA_POSITION_WORLD)) { discard; }
	float wet = wetness * smoothstep(0.3, 0.9, wetness);
	vec3 c = drain(tone * mix(0.24, 1.0, reach));
	c *= mix(1.0, 0.62, wet);
	flesh = 0.0;
	gloss = mix(mix(0.72, 0.50, wet), 0.30, matted);
	NORMAL = normalize(NORMAL) * (FRONT_FACING ? 1.0 : -1.0);
	NORMAL = dot(NORMAL, VIEW) < -0.2 ? -NORMAL : NORMAL;
	ALBEDO = c;
	ROUGHNESS = gloss;
	SPECULAR = 0.2;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = rim_color * fres * rim_strength * smoothstep(-0.2, 0.7, world_up) * (0.15 + c * 2.0) * reach;
	EMISSION += flash_color * flash * 1.6;
}

void light() {
	DIFFUSE_LIGHT += ink_diffuse(LIGHT_COLOR, dot(NORMAL, LIGHT), ATTENUATION, LIGHT_IS_DIRECTIONAL);
	SPECULAR_LIGHT += LIGHT_COLOR * shine(NORMAL, LIGHT, VIEW, gloss) * ATTENUATION * 0.45;
}
