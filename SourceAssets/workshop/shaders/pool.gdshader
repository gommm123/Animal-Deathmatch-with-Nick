shader_type spatial;
render_mode specular_schlick_ggx;
global uniform float rainfall;
uniform sampler2D rough_n : repeat_enable, filter_linear_mipmap, hint_normal;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 a = texture(rough_n, wp.xz * 0.16 + TIME * vec2(0.02, 0.045)).xy * 2.0 - 1.0;
	vec2 b = texture(rough_n, wp.xz * 0.41 - TIME * vec2(0.03, 0.02)).xy * 2.0 - 1.0;
	vec3 n = normalize(vec3((a.x + b.x) * 0.16, 1.0, (a.y + b.y) * 0.16));
	NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;
	ALBEDO = vec3(0.012, 0.050, 0.048);
	ROUGHNESS = 0.06 + rainfall * 0.1;
	SPECULAR = 0.6;
}
