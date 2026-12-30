// What damage does to the shape of a body. Skin, hair, ink line and the ghost
// flesh of an X-ray all include this, so they can never disagree.
// The map is a small 3D picture of the animal as modelled:
// r = blood, g = bruise, b = flesh torn away, a = swelling.
uniform sampler3D blood : filter_linear, repeat_disable;
uniform vec3 blood_lo;
uniform vec3 blood_size = vec3(1.0);
uniform float bloody = 0.0;
// A blow travelling through the flesh: where (modelling pose) and how hard,
// which way in the world, and seconds since.
uniform vec4 recoil_at = vec4(0.0);
uniform vec4 recoil_push = vec4(0.0);
// Limbs that healed crooked mid-fight, because nobody healed them:
// place and half-length; axis and how far out of line (m); way, in the world.
uniform int bends = 0;
uniform vec4 bend_at[6];
uniform vec4 bend_axis[6];
uniform vec4 bend_push[6];

vec4 soaked_at(vec3 at) {
	return bloody > 0.5 ? textureLod(blood, (at - blood_lo) / blood_size, 0.0) : vec4(0.0);
}

vec3 recoil(vec3 at) {
	if (recoil_at.w <= 0.001) { return vec3(0.0); }
	float d = distance(at, recoil_at.xyz);
	float t = recoil_push.w;
	float dent = exp(-d * d * 22.0) * exp(-t * 11.0);
	float ring = sin(clamp(t * 34.0 - d * 17.0, 0.0, 12.57)) * exp(-d * 3.2 - t * 7.5) * 0.42;
	return recoil_push.xyz * recoil_at.w * (dent + ring);
}

vec3 crooked(vec3 at) {
	vec3 sum = vec3(0.0);
	for (int i = 0; i < min(bends, 6); i++) {
		vec3 r = at - bend_at[i].xyz;
		float t = dot(r, bend_axis[i].xyz);
		float off = length(r - bend_axis[i].xyz * t);
		sum += bend_push[i].xyz * bend_axis[i].w * max(0.0, 1.0 - abs(t) / bend_at[i].w) * smoothstep(0.38, 0.24, off);
	}
	return sum;
}

float opened(float torn) { return smoothstep(0.34, 0.80, torn); }

// `at` in the modelling pose, `n` as posed now.
vec3 deform(vec3 at, vec3 n, vec4 gore) {
	return recoil(at) + crooked(at) + n * (gore.a * 0.050 - opened(gore.b) * 0.034);
}
