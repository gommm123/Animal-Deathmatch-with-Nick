shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// Sunbeams through gaps in the canopy. Each card turns about the sun's axis to
// face the lens, melts into whatever it touches, and is gone well before it
// could come between the lens and the fighters.
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 tint : source_color = vec3(1.0, 0.85, 0.6);
uniform float strength = 0.0;
varying float seed;
varying float dist;
void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 axis = normalize(MODEL_MATRIX[1].xyz);
	vec3 side = normalize(cross(axis, CAMERA_POSITION_WORLD - origin));
	float wide = length(MODEL_MATRIX[0].xyz);
	vec3 w = origin + MODEL_MATRIX[1].xyz * VERTEX.y + side * VERTEX.x * wide;
	seed = fract(origin.x * 3.7 + origin.z * 5.3);
	dist = distance(CAMERA_POSITION_WORLD, w);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}
void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float band = 0.62 + 0.38 * sin(x * 9.0 + seed * 40.0 + TIME * 0.10) * sin(x * 21.0 + seed * 90.0 - TIME * 0.07);
	float edge = pow(1.0 - x * x, 2.0);
	float ends = smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.45, UV.y);
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float room = length(p.xyz / p.w) - dist;
	float soft = smoothstep(0.0, 2.5, room);
	float breathe = 0.7 + 0.3 * sin(TIME * 0.35 + seed * 30.0);
	ALBEDO = tint * strength * band * edge * ends * soft * breathe * smoothstep(9.5, 14.0, dist);
}
