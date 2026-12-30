shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;
// Dust kicked up and blood turned to mist: soft lit cards, never discs.
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
varying vec4 tone;
varying vec2 at;
varying float seed;
varying float gone;
varying float depth;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	tone = COLOR;
	gone = INSTANCE_CUSTOM.x;
	seed = INSTANCE_CUSTOM.y;
	at = VERTEX.xy * 2.0;
	float size = length(MODEL_MATRIX[0].xyz);
	float turn = seed * 6.28 + gone * (seed - 0.5) * 1.6;
	vec2 q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy;
	vec4 v = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	v.xy += q * size;
	depth = -v.z;
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	float n = noise(at * 1.7 + seed * 31.0) * 0.55 + noise(at * 4.1 + seed * 57.0) * 0.30 + noise(at * 9.0 + seed * 13.0) * 0.15;
	float body = smoothstep(1.0, 0.15, length(at)) * smoothstep(0.22 + gone * 0.42, 0.75, n + (1.0 - length(at)) * 0.4);
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float soft = clamp((-p.z / p.w - depth) * 5.0, 0.0, 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = tone.rgb;
	ROUGHNESS = 1.0;
	ALPHA = clamp(body * soft * tone.a * (1.0 - gone), 0.0, 1.0);
}
