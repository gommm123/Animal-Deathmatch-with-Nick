shader_type canvas_item;
// What the player's own battered head does to the picture. Mostly at the
// edges, so the fight in the middle can still be read.
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float daze = 0.0;   // 0..1
uniform float inside = 0.0; // 0..1 while a bone is on show

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float rim = smoothstep(0.24, 0.72, length(c * vec2(1.0, 0.85)));
	float beat = 0.5 + 0.5 * sin(TIME * 5.2);
	vec2 swim = vec2(sin(TIME * 1.1 + uv.y * 5.0), cos(TIME * 0.9 + uv.x * 4.0)) * 0.004 * daze * rim;
	vec2 twin = vec2(sin(TIME * 0.8), cos(TIME * 0.63) * 0.5) * 0.0095 * daze * (0.35 + rim);
	vec3 a = textureLod(screen, uv + swim, daze * rim * 1.3).rgb;
	vec3 b = textureLod(screen, uv + swim + twin, daze * rim * 1.6).rgb;
	vec3 col = mix(a, b, 0.34 * clamp(daze * 1.6, 0.0, 1.0));
	float grey = dot(col, vec3(0.3, 0.59, 0.11));
	col = mix(col, vec3(grey), daze * (0.12 + 0.40 * rim));
	col *= 1.0 - daze * rim * (0.40 + 0.20 * beat);
	col *= 1.0 - inside * smoothstep(0.28, 0.78, length(c)) * 0.75;
	COLOR = vec4(col, 1.0);
}
