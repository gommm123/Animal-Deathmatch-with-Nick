shader_type spatial;
render_mode blend_mix, cull_disabled, specular_schlick_ggx;
// Falling water: ropes of foam sliding down over a darker sheet.
uniform sampler2D rough : repeat_enable, filter_linear_mipmap;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	vec2 p = vec2(lp.x * 0.35, lp.y * 0.055 + TIME * 0.42);
	float a = texture(rough, p).r;
	float b = texture(rough, p * vec2(2.3, 1.6) + vec2(0.4, TIME * 0.25)).r;
	float foam = smoothstep(0.42, 0.72, a * 0.6 + b * 0.5);
	float edge = smoothstep(1.35, 1.0, abs(lp.x) + (b - 0.5) * 0.5);
	ALBEDO = mix(vec3(0.10, 0.22, 0.22), vec3(0.82, 0.93, 0.92), foam);
	ROUGHNESS = mix(0.08, 0.6, foam);
	EMISSION = vec3(0.10, 0.16, 0.16) * foam;
	ALPHA = edge * mix(0.75, 0.98, foam);
}
