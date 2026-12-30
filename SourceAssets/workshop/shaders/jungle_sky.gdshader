shader_type sky;
render_mode use_half_res_pass;
// A small atmosphere: blue scatters out of long paths, haze glows round the
// sun, two decks of cloud drift over, and lightning lights them from inside.
global uniform float storm_flash;
uniform vec3 sun_dir = vec3(-0.78, 0.58, -0.22);
uniform vec3 zenith : source_color = vec3(0.10, 0.30, 0.42);
uniform vec3 horizon : source_color = vec3(0.55, 0.70, 0.64);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.80, 0.52);
uniform float sun_strength = 1.0;
uniform float cover = 0.42;
uniform vec3 cloud_lit : source_color = vec3(0.95, 0.92, 0.84);
uniform vec3 cloud_dark : source_color = vec3(0.34, 0.45, 0.48);
uniform vec3 haze : source_color = vec3(0.35, 0.55, 0.5);
uniform vec3 flash_dir = vec3(0.0, 0.3, -1.0);
uniform sampler2D rough : repeat_enable, filter_linear_mipmap;

float deck(vec2 p) {
	float n = texture(rough, p).r * 0.55 + texture(rough, p * 2.7 + 0.37).r * 0.3 + texture(rough, p * 6.1 + 0.11).r * 0.15;
	return n;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 s = normalize(sun_dir);
	float up = max(d.y, 0.0);
	float mu = max(dot(d, s), 0.0);
	// Optical depth grows toward the horizon.
	float path = 1.0 / (up + 0.13);
	vec3 c = mix(zenith, horizon, 1.0 - exp(-path * 0.33));
	float rayleigh = 0.75 * (1.0 + mu * mu);
	c *= mix(0.85, 1.12, rayleigh - 0.75);
	float g = 0.76;
	float mie = (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * mu, 1.5) * 0.08;
	c += sun_tint * mie * sun_strength;
	if (d.y > 0.02) {
		if (AT_HALF_RES_PASS || AT_CUBEMAP_PASS) {
			vec2 p = d.xz / (d.y + 0.22);
			float n = deck(p * 0.055 + TIME * vec2(0.0011, 0.0006));
			float m = deck(p * 0.055 + s.xz * 0.018 + TIME * vec2(0.0011, 0.0006));
			float body = smoothstep(1.0 - cover - 0.13, 1.0 - cover + 0.22, n + 0.18);
			float shade = clamp(0.5 + (n - m) * 4.5, 0.0, 1.0);
			vec3 cloud = mix(cloud_dark, cloud_lit, shade) + sun_tint * pow(mu, 9.0) * 0.55 * sun_strength;
			float near_bolt = pow(max(dot(d, normalize(flash_dir)), 0.0), 5.0);
			cloud += vec3(0.62, 0.72, 1.0) * storm_flash * (0.18 + near_bolt * 1.5) * (0.5 + n);
			COLOR = cloud;
			ALPHA = body * smoothstep(0.02, 0.16, d.y);
		}
	}
	if (!AT_HALF_RES_PASS) {
		vec4 cl = AT_CUBEMAP_PASS ? vec4(COLOR, ALPHA) : HALF_RES_COLOR;
		float disc = smoothstep(0.99925, 0.99965, dot(d, s));
		c += sun_tint * disc * 9.0 * sun_strength;
		c = mix(c, cl.rgb, cl.a);
		c += vec3(0.30, 0.38, 0.60) * storm_flash * 0.35;
		// Below the horizon: the ground's own dim bounce.
		c = mix(c, haze * (1.0 + storm_flash * 0.6), smoothstep(0.16, 0.0, d.y) * 0.85);
		if (AT_CUBEMAP_PASS) { c = mix(c, vec3(0.055, 0.075, 0.050), smoothstep(0.0, -0.2, d.y)); }
		COLOR = c;
		ALPHA = 1.0;
	}
}
