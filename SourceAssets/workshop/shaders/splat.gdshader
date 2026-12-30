shader_type spatial;
render_mode depth_draw_never, specular_schlick_ggx;
// A drop that hit the floor: ragged edge, thick wet middle, thinned by rain.
global uniform float wetness;
varying vec2 at;
varying float seed;
void vertex() {
	seed = fract(MODEL_MATRIX[3].x * 7.13 + MODEL_MATRIX[3].z * 3.71) * 40.0;
	at = VERTEX.xz;
}
void fragment() {
	float a = atan(at.y, at.x);
	float r = length(at);
	float rag = 0.74 + 0.10 * sin(a * 2.0 + seed) + 0.06 * sin(a * 3.0 + seed * 2.3) + 0.035 * sin(a * 7.0 - seed * 1.7) + 0.02 * sin(a * 13.0 + seed);
	float body = smoothstep(rag, rag - 0.07, r);
	float lip = smoothstep(rag - 0.30, rag - 0.04, r);
	ALBEDO = COLOR.rgb * mix(0.62, 0.95, lip);
	ALPHA = body * mix(0.96, 0.72, wetness * lip);
	ROUGHNESS = 0.14;
	SPECULAR = 0.5;
	vec2 dir = at / max(r, 0.001);
	vec3 n = normalize(vec3(dir.x * lip * 0.55, 1.0, dir.y * lip * 0.55));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
