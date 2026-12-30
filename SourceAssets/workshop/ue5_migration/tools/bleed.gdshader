shader_type canvas_item;
render_mode blend_disabled;
// Runs colour past the edge of every island so mip-maps never show a seam.
uniform vec4 back = vec4(0.5, 0.5, 1.0, 1.0);
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (c.a < 0.5) {
		c = back;
		for (int r = 1; r <= 14 && c == back; r++) {
			for (int i = 0; i < 16; i++) {
				float a = 6.28318 * float(i) / 16.0;
				vec4 q = texture(TEXTURE, UV + vec2(cos(a), sin(a)) * float(r) * TEXTURE_PIXEL_SIZE);
				if (q.a > 0.5) { c = q; break; }
			}
		}
	}
	COLOR = vec4(c.rgb, 1.0);
}
