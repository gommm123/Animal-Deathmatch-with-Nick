shader_type spatial;
// An animal's skin under its coat, and the bare parts: hide, scales, gums, horn.
// Strokes follow the way the hair lies, so nothing swims or shows a seam.
#include "res://shaders/beast.gdshaderinc"
#include "res://shaders/xray.gdshaderinc"
uniform float enamel = 0.0;
uniform float bump = 1.0;
uniform sampler3D grain : filter_linear, repeat_enable;

varying vec3 paint;
varying float world_up;
varying float mark;
varying vec3 bind;
varying float cavity;
varying vec3 flow;
varying float hair;
varying float sheen;
varying vec3 here;

// White noise read with soft corners, so its cubes never show.
float grain_at(vec3 p) {
	vec3 q = p * 64.0 - 0.5;
	vec3 f = fract(q);
	return texture(grain, (floor(q) + f * f * (3.0 - 2.0 * f) + 0.5) / 64.0).r;
}

vec3 hash3(vec3 p) {
	return fract(sin(vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)))) * 43758.5453);
}

// Scales grown in the solid, so they wrap any shape without a seam.
// xyz = away from the middle of this scale, w = distance to its edge.
vec4 scales(vec3 p, out float id) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float a = 8.0;
	float b = 8.0;
	vec3 out_dir = vec3(0.0);
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 o = vec3(float(x), float(y), float(z));
				vec3 h = hash3(i + o);
				vec3 q = f - o - 0.5 - (h - 0.5) * 0.6;
				float d = length(q);
				if (d < a) { b = a; a = d; out_dir = q; id = h.x; } else if (d < b) { b = d; }
			}
		}
	}
	return vec4(out_dir, b - a);
}

// Smear solid noise along the hair: streaks that need no unwrapping.
float streaks(vec3 p, vec3 dir, float scale, float stride) {
	float s = 0.0;
	for (int i = 0; i < 8; i++) {
		s += texture(grain, (p + dir * (float(i) - 3.5) * stride) * scale).r;
	}
	return clamp((s / 8.0 - 0.5) * 3.6 + 0.5, 0.0, 1.0);
}

float coat_relief(vec3 p, vec3 dir) {
	return streaks(p, dir, 1.7, 0.0075) * 0.6 + streaks(p + 0.31, dir, 0.62, 0.020) * 0.4;
}

// Creased leather: soft folds crossed by fine pores.
float leather(vec3 p, vec3 dir) {
	float folds = streaks(p, dir, 0.9, 0.010);
	return folds * 0.62 + grain_at(p * 1.9) * 0.38;
}

// Tilt the normal by a height field, using how height changes across the pixel.
vec3 raise(vec3 n, vec3 p, float hx, float hy, float amount) {
	vec3 px = dFdx(p);
	vec3 py = dFdy(p);
	vec3 r1 = cross(py, n);
	vec3 r2 = cross(n, px);
	float det = dot(px, r1);
	return normalize(abs(det) * n - sign(det) * amount * (hx * r1 + hy * r2));
}

void vertex() {
	paint = pow(COLOR.rgb, vec3(2.2));
	mark = COLOR.a;
	bind = CUSTOM0.xyz;
	cavity = CUSTOM0.w;
	flow = CUSTOM1.xyz;
	hair = CUSTOM1.w;
	VERTEX += deform(bind, NORMAL, soaked_at(bind));
	here = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_up = (MODEL_MATRIX * vec4(NORMAL, 0.0)).y;
}

void fragment() {
	if (xray_open(here, CAMERA_POSITION_WORLD)) { discard; }
	vec3 c = paint;
	vec4 gore = soaked_at(bind);
	float relief = 0.5;
	float furry = 0.0;
	flesh = 0.0;
	hatch = 0.0;
	float wet = wetness * smoothstep(0.3, 0.9, wetness);
	float rough = 0.34;
	if (enamel > 0.5) {
		// Teeth and claws: stained, scratched lengthwise, never clean.
		float scratch = streaks(bind, normalize(flow), 1.3, 0.007);
		c *= 0.48 + 0.72 * scratch;
		c = mix(c, c * vec3(0.55, 0.42, 0.28), smoothstep(0.52, 0.75, grain_at(bind * 0.7)));
		hatch = (scratch - 0.5) * 0.6;
		rough = 0.42;
	} else {
		vec3 along = normalize(flow);
		vec3 bx = dFdx(bind);
		vec3 by = dFdy(bind);
		// Strokes thinner than a pixel would only shimmer.
		float near = 1.0 - smoothstep(0.005, pattern == 2 ? 0.034 : 0.016, length(bx) + length(by));
		bool gum = pattern == 2 && paint.r > paint.g * 1.75;
		if (pattern == 2 && !gum) {
			// Rows of plates on the body, a fine mosaic on the head.
			vec3 size = UV2.x > 1.5 && UV2.x < 2.5 ? vec3(38.0, 40.0, 27.0) : vec3(15.0, 17.0, 9.5);
			float id;
			vec4 s = scales(bind * size, id);
			float rise = smoothstep(0.0, 0.20, s.w);
			relief = rise * 0.75 + 0.25 * grain_at(bind * 1.6);
			// Each scale is domed: lean the normal away from its middle.
			vec3 slope = -s.xyz * size * mix(1.0, 0.45, rise);
			NORMAL = raise(NORMAL, VERTEX, dot(slope, bx), dot(slope, by), (UV2.x > 1.5 && UV2.x < 2.5 ? 0.013 : 0.030) * bump * near);
			// Mud and algae settle between the plates.
			c *= mix(1.0, 0.24, smoothstep(0.17, 0.02, s.w) * (0.4 + 0.6 * near));
			c *= 0.66 + 0.62 * id;
			c *= 0.55 + 0.9 * grain_at(bind * 0.42);
			c = mix(c, c * vec3(0.55, 0.52, 0.44), smoothstep(0.52, 0.66, grain_at(bind * 0.16 + 0.4)));
			rough = 0.72 - relief * 0.16;
			hatch = (relief - 0.6) * 0.8;
		} else {
			furry = smoothstep(0.4, 2.2, hair);
			if (furry > 0.5) {
				relief = coat_relief(bind, along);
				NORMAL = raise(NORMAL, VERTEX, coat_relief(bind + bx, along) - relief, coat_relief(bind + by, along) - relief, 0.010 * bump * near);
				c *= mix(1.0, 0.42 + 1.12 * relief, 0.55 + 0.45 * near);
				c = mix(c, c * 0.25, smoothstep(0.36, 0.22, relief));
				c = mix(c, c * 1.7 + 0.012, smoothstep(0.66, 0.84, relief) * 0.8);
				rough = 0.80 - relief * 0.2;
				hatch = relief - 0.5;
			} else {
				relief = leather(bind, along);
				NORMAL = raise(NORMAL, VERTEX, leather(bind + bx, along) - relief, leather(bind + by, along) - relief, 0.007 * bump * near);
				c *= 0.50 + 1.0 * relief;
				c = mix(c, c * 0.35, smoothstep(0.34, 0.20, relief) * 0.8);
				rough = 0.62 + relief * 0.12;
				hatch = (relief - 0.5) * 0.7;
				flesh = 1.0;
			}
		}
		if (pattern == 1) {
			float orange = smoothstep(0.10, 0.24, paint.r - paint.b);
			c = mix(c, stripe_color * (0.5 + relief), stripes(UV, UV2) * orange * furry * smoothstep(0.05, 0.4, mark));
		}
		c *= mix(0.55, 1.0, smoothstep(-1.0, 0.30, UV.y));
		c *= mix(1.0, 0.16, smoothstep(0.12, 0.95, cavity));
	}
	c = drain(c * 0.72);
	// Bruises darken and swell under the skin; blood lies on top, ragged along
	// the hair, thick and wet in the middle, drying dark at the edge.
	c = mix(c, c * vec3(0.52, 0.22, 0.28) + vec3(0.016, 0.001, 0.005) * (1.0 - furry), clamp(gore.g, 0.0, 1.0) * 0.85);
	float wetblood = 0.0;
	if (gore.r > 0.02) {
		float k = gore.r + (relief - 0.5) * 0.75 + (grain_at(bind * 0.42) - 0.5) * 0.60 + (grain_at(bind * 1.3) - 0.5) * 0.25;
		float cover = smoothstep(0.30, 0.44, k);
		wetblood = smoothstep(0.46, 0.85, k);
		vec3 red = blood_tint * mix(0.30, 1.0, wetblood) * (0.72 + 0.5 * relief);
		c = mix(c, red, cover * mix(0.94, 0.55, enamel));
	}
	// Torn open: wet muscle in strands, pale sheath between them, and at the
	// worst of it the dull ivory underneath. Ragged at the lip.
	if (gore.b > 0.12 && enamel < 0.5) {
		float ragged = gore.b + (grain_at(bind * 0.50) - 0.5) * 0.42 + (relief - 0.5) * 0.22;
		float open = smoothstep(0.40, 0.52, ragged);
		float lip = smoothstep(0.27, 0.40, ragged) * (1.0 - open);
		float strand = streaks(bind, normalize(flow), 0.62, 0.020);
		vec3 meat = mix(vec3(0.075, 0.005, 0.006), vec3(0.36, 0.040, 0.030), smoothstep(0.25, 0.75, strand));
		meat = mix(meat, vec3(0.50, 0.28, 0.21), smoothstep(0.68, 0.84, strand) * 0.8);
		float deep = smoothstep(0.78, 0.98, ragged) * smoothstep(0.38, 0.62, streaks(bind + 0.4, normalize(flow), 0.45, 0.02));
		meat = mix(meat, vec3(0.62, 0.55, 0.42), deep * 0.9);
		c = mix(c, vec3(0.030, 0.004, 0.004), lip * 0.9);
		c = mix(c, meat, open);
		furry *= 1.0 - open;
		wetblood = max(wetblood * (1.0 - open), open * 0.55);
	}
	c = mix(c, c * (0.62 + 0.25 * c), wet * (1.0 - enamel) * 0.75);
	ALBEDO = c;
	AO = 1.0 - 0.8 * smoothstep(0.1, 0.9, cavity) * (1.0 - enamel);
	AO_LIGHT_AFFECT = 0.25;
	gloss = mix(rough, mix(0.30, 0.58, furry), wet);
	sheen = pattern == 2 && enamel < 0.5 ? 0.38 : mix(0.7, 0.28, furry);
	gloss = mix(gloss, 0.24, wetblood);
	sheen = mix(sheen, 0.85, wetblood);
	ROUGHNESS = gloss;
	SPECULAR = mix(0.20, 0.34, max(wet, 1.0 - furry));
	SSS_STRENGTH = flesh * 0.18;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.4);
	EMISSION = rim_color * fres * rim_strength * smoothstep(-0.25, 0.7, world_up) * (0.2 + c * 2.0);
	EMISSION += flash_color * flash * 1.6;
}

void light() {
	DIFFUSE_LIGHT += ink_diffuse(LIGHT_COLOR, dot(NORMAL, LIGHT), ATTENUATION, LIGHT_IS_DIRECTIONAL);
	SPECULAR_LIGHT += LIGHT_COLOR * shine(NORMAL, LIGHT, VIEW, gloss) * ATTENUATION * sheen * (1.0 - smoothstep(0.15, 0.7, cavity));
}
