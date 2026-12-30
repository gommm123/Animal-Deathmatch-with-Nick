// Scenery that stands between the lens and the fight dissolves. World-space, so
// it behaves the same in the main view, the mirror and the shadow maps.
global uniform vec4 lens;   // where the camera is; w = metres to the fighters
global uniform vec4 fight;  // the point between the fighters

float cv_hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

bool in_the_way(vec3 at, vec2 pixel) {
	vec2 ahead = normalize(fight.xz - lens.xz + vec2(0.0001));
	float along = dot(at.xz - lens.xz, ahead) / max(lens.w, 0.1);
	// Anything under the line from the lens to the fighters' feet hides nothing.
	float sill = mix(lens.y * 0.55, 0.12, clamp(along * 1.15, 0.0, 1.0));
	float block = smoothstep(0.86, 0.70, along) * smoothstep(sill - 0.05, sill + 0.25, at.y) * step(0.5, lens.w);
	return cv_hash(floor(pixel)) < block;
}
