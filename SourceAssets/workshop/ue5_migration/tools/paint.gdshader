shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, shadows_disabled, fog_disabled;
// Lays the unwrapped skin out flat and paints on it what shaders/hide.gdshader
// works out live: same functions, same numbers, minus blood, wet and lighting.
#include "res://shaders/beast.gdshaderinc"
uniform int show = 0; // 0 base colour, 1 normal, 2 occlusion/roughness/metal, 3 masks
uniform sampler3D grain : filter_linear, repeat_enable;
varying vec3 paint;
varying float mark;
varying vec3 at;
varying float cavity;
varying vec3 flow;
varying float hair;
varying vec3 up;
varying vec2 place;
varying vec2 kind;

float grain_at(vec3 p) {
	vec3 q = p * 64.0 - 0.5;
	vec3 f = fract(q);
	return texture(grain, (floor(q) + f * f * (3.0 - 2.0 * f) + 0.5) / 64.0).r;
}
vec3 hash3(vec3 p) {
	return fract(sin(vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)))) * 43758.5453);
}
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
float streaks(vec3 p, vec3 dir, float scale, float stride) {
	float s = 0.0;
	for (int i = 0; i < 8; i++) { s += texture(grain, (p + dir * (float(i) - 3.5) * stride) * scale).r; }
	return clamp((s / 8.0 - 0.5) * 3.6 + 0.5, 0.0, 1.0);
}
// Longer brushstrokes, sampled closely enough that the lattice under them never shows.
float strands(vec3 p, vec3 dir, float scale, float stride, float sharp) {
	float s = 0.0;
	for (int i = 0; i < 24; i++) { s += texture(grain, (p + dir * (float(i) - 11.5) * stride) * scale).r; }
	return clamp((s / 24.0 - 0.5) * sharp + 0.5, 0.0, 1.0);
}
float plain_coat(vec3 p, vec3 dir, float mane) {
	if (mane < 0.02) { return strands(p, dir, 3.1, 0.0022, 4.2) * 0.55 + strands(p + 0.31, dir, 1.4, 0.0048, 4.2) * 0.45; }
	float fine = strands(p, dir, 2.9, 0.0036, 6.0) * 0.5 + strands(p + 0.31, dir, 1.15, 0.0085, 6.0) * 0.5;
	return mix(strands(p, dir, 3.1, 0.0022, 4.2) * 0.55 + strands(p + 0.31, dir, 1.4, 0.0048, 4.2) * 0.45, fine, mane);
}
float coat_relief(vec3 p, vec3 dir) { return streaks(p, dir, 1.7, 0.0075) * 0.6 + streaks(p + 0.31, dir, 0.62, 0.020) * 0.4; }
float leather(vec3 p, vec3 dir) { return streaks(p, dir, 0.9, 0.010) * 0.62 + grain_at(p * 1.9) * 0.38; }
// Feathers tiled over each other along the way they grow; the one on top is the one nearest its tip here.
// Gives (across -1..1, along 0..1, its own number, how far down between them we look).
vec4 plumes(vec3 p, vec3 up_, vec3 dir, float size) {
	vec3 side = cross(up_, dir);
	vec3 q = p / size;
	vec3 i = floor(q);
	vec4 best = vec4(0.0, -1.0, 0.0, 1.0);
	for (int z = -3; z <= 3; z++) {
		for (int y = -3; y <= 3; y++) {
			for (int x = -3; x <= 3; x++) {
				vec3 c = i + vec3(float(x), float(y), float(z));
				vec3 h = hash3(c);
				vec3 r = q - c - h;
				float s = dot(r, dir) / 2.5;
				if (s < 0.0 || s > 1.0 || s < best.y) { continue; }
				float wide = 0.80 * sqrt(1.0 - pow(s, 5.0)) * smoothstep(0.62, 0.42, abs(dot(r, up_)));
				float v = dot(r, side);
				if (abs(v) < wide) { best = vec4(v / wide, s, h.x, 0.0); }
			}
		}
	}
	return best;
}
vec3 raise(vec3 n, vec3 px, vec3 py, float hx, float hy, float amount) {
	vec3 r1 = cross(py, n);
	vec3 r2 = cross(n, px);
	float det = dot(px, r1);
	return normalize(abs(det) * n - sign(det) * amount * (hx * r1 + hy * r2));
}
// The picture is stored sRGB-encoded; undo that ahead of time for plain data.
vec3 data(vec3 v) {
	return mix(v / 12.92, pow((v + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), v));
}

void vertex() {
	paint = pow(COLOR.rgb, vec3(2.2));
	mark = COLOR.a;
	at = CUSTOM0.xyz;
	cavity = CUSTOM0.w;
	flow = CUSTOM1.xyz;
	hair = CUSTOM1.w;
	place = CUSTOM2.xy;
	kind = UV2;
	up = NORMAL;
	POSITION = vec4(UV * 2.0 - 1.0, 0.5, 1.0);
}

void fragment() {
	vec3 c = paint;
	vec3 n = normalize(up);
	vec3 bent = n;
	float relief = 0.5;
	float rough = 0.34;
	float bare = 0.0;
	vec3 along = normalize(flow);
	vec3 bx = dFdx(at) * sign(dFdx(UV.x));
	vec3 by = dFdy(at) * sign(dFdy(UV.y));
	bool horn = kind.x > 8.5;
	if (horn) {
		float scratch = streaks(at, along, 1.3, 0.007);
		relief = scratch;
		c *= 0.48 + 0.72 * scratch;
		c = mix(c, c * vec3(0.55, 0.42, 0.28), smoothstep(0.52, 0.75, grain_at(at * 0.7)));
		rough = 0.42;
	} else {
		float furry = 0.0;
		bool gum = pattern == 2 && paint.r > paint.g * 1.75;
		if (pattern == 2 && !gum) {
			bool skull = kind.x > 1.5 && kind.x < 2.5;
			vec3 size = skull ? vec3(38.0, 40.0, 27.0) : vec3(15.0, 17.0, 9.5);
			float id;
			vec4 s = scales(at * size, id);
			float rise = smoothstep(0.0, 0.20, s.w);
			relief = rise * 0.75 + 0.25 * grain_at(at * 1.6);
			vec3 slope = -s.xyz * size * mix(1.0, 0.45, rise);
			bent = raise(n, bx, by, dot(slope, bx), dot(slope, by), skull ? 0.013 : 0.030);
			c *= mix(1.0, 0.24, smoothstep(0.17, 0.02, s.w));
			c *= 0.66 + 0.62 * id;
			c *= 0.55 + 0.9 * grain_at(at * 0.42);
			c = mix(c, c * vec3(0.55, 0.52, 0.44), smoothstep(0.52, 0.66, grain_at(at * 0.16 + 0.4)));
			rough = 0.72 - relief * 0.16;
		} else {
			furry = smoothstep(0.4, 2.2, hair);
			if (pattern == 3) {
				// Hippopotamus hide: no hair, thick, cracked into small plates, blotched, always damp.
				float id;
				vec4 s = scales(at * vec3(34.0, 40.0, 34.0), id);
				float rise = smoothstep(0.0, 0.16, s.w);
				float id2;
				vec4 w = scales(at * vec3(9.0, 13.0, 9.0) + grain_at(at * 0.5), id2);
				float fold = smoothstep(0.0, 0.10, w.w);
				relief = rise * 0.34 + fold * 0.26 + 0.40 * grain_at(at * 1.7);
				vec3 slope = -s.xyz * 36.0 * mix(1.0, 0.25, rise);
				bent = raise(n, bx, by, dot(slope, bx), dot(slope, by), 0.0026);
				bent = normalize(bent + (raise(n, bx, by, grain_at((at + bx) * 1.7) - grain_at(at * 1.7), grain_at((at + by) * 1.7) - grain_at(at * 1.7), 0.0036) - n));
				c *= mix(1.0, 0.62, smoothstep(0.12, 0.0, s.w));
				c *= mix(1.0, 0.62, smoothstep(0.08, 0.0, w.w));
				c *= 0.70 + 0.30 * id + 0.42 * (grain_at(at * 0.62) - 0.2);
				c = mix(c, c * vec3(0.52, 0.50, 0.54), smoothstep(0.50, 0.66, grain_at(at * 0.21 + 0.3)) * 0.8);
				rough = 0.46 + 0.16 * (1.0 - relief);
				bare = 1.0;
			} else if (pattern == 4 && furry > 0.5) {
				// A lion: a short plain coat without gaps to read as spots, and a mane of long fine strands.
				float mane = smoothstep(7.0, 11.0, hair);
				relief = plain_coat(at, along, mane);
				bent = raise(n, bx, by, plain_coat(at + bx, along, mane) - relief, plain_coat(at + by, along, mane) - relief, mix(0.005, 0.012, mane));
				c *= mix(0.70 + 0.56 * relief, 0.26 + 1.42 * relief, mane);
				c *= 0.84 + 0.32 * grain_at(at * 0.13);
				c = mix(c, c * 0.30, smoothstep(0.38, 0.20, relief) * mane * 0.85);
				c = mix(c, c * 1.7 + 0.010, smoothstep(0.62, 0.86, relief) * mix(0.25, 0.75, mane));
				rough = 0.80 - relief * 0.2;
			} else if (pattern == 5 && hair > 0.5) {
				// A bird of prey: contour feathers, each dark at the root with a worn pale rim, a shaft and fine barbs.
				float size = hair < 1.4 ? 0.0085 : (hair < 3.4 ? 0.0140 : 0.0250);
				vec4 f = plumes(at, n, along, size);
				float rim = smoothstep(0.72, 0.97, max(abs(f.x), f.y));
				float barb = 0.5 + 0.5 * sin((f.y * 2.5 - abs(f.x) * 0.55) * 46.0 + f.z * 40.0);
				float shaft = smoothstep(0.10, 0.03, abs(f.x)) * step(0.0, f.y);
				relief = f.w > 0.5 ? 0.12 : clamp(0.25 + 0.60 * f.y + 0.12 * barb - 0.25 * f.x * f.x, 0.0, 1.0);
				if (f.w < 0.5) { bent = normalize(n + cross(n, along) * f.x * 0.55 - along * (0.10 + 0.5 * rim) + along * (barb - 0.5) * 0.12); }
				c *= 0.52 + 0.72 * smoothstep(0.35, 0.95, f.y) + (barb - 0.5) * 0.10;
				c *= 0.74 + 0.56 * f.z;
				c = mix(c, c * 1.5 + vec3(0.012, 0.008, 0.005), rim * 0.55 * step(0.0, f.y));
				c = mix(c, c * 0.45, shaft * 0.6);
				c = mix(c, c * 0.30, f.w);
				c *= 0.86 + 0.28 * grain_at(at * 0.16);
				rough = 0.90 - 0.08 * f.y;
			} else if (pattern == 6) {
				// A terror bird: loose plumes, horn, scale, and a wet red mouth.
				bool wet = paint.r > paint.g * 2.6 && paint.r > 0.05;
				if (hair >= 1.2) {
					relief = plain_coat(at, along, 1.0);
					bent = raise(n, bx, by, plain_coat(at + bx, along, 1.0) - relief, plain_coat(at + by, along, 1.0) - relief, 0.013);
					c *= 0.34 + 1.30 * relief;
					c = mix(c, c * 0.32, smoothstep(0.38, 0.18, relief) * 0.8);
					c *= 0.82 + 0.36 * grain_at(at * 0.15);
					rough = 0.82 - relief * 0.16;
				} else if (wet) {
					relief = leather(at, along);
					bent = raise(n, bx, by, leather(at + bx, along) - relief, leather(at + by, along) - relief, 0.004);
					c *= 0.62 + 0.7 * relief;
					rough = 0.36;
					bare = 1.0;
				} else if (kind.x > 1.5 && kind.x < 2.5) {
					// Horn: grown forward in layers, scored lengthwise, chipped and stained.
					float score = strands(at, along, 2.2, 0.0045, 4.6);
					float layer = grain_at(vec3(place.x * 0.55 + (grain_at(at * 0.11) - 0.5) * 0.05, 0.3, 0.7));
					relief = score * 0.55 + layer * 0.30 + 0.15 * grain_at(at * 1.7);
					bent = raise(n, bx, by, strands(at + bx, along, 2.2, 0.0045, 4.6) - score, strands(at + by, along, 2.2, 0.0045, 4.6) - score, 0.0011);
					c *= 0.74 + 0.30 * score + 0.26 * (layer - 0.4);
					c = mix(c, c * vec3(0.60, 0.50, 0.38), smoothstep(0.50, 0.72, grain_at(at * 0.13 + 0.2)) * 0.75);
					c = mix(c, c * vec3(0.44, 0.36, 0.29), smoothstep(0.30, 0.14, score) * 0.6);
					rough = 0.50 - score * 0.14;
				} else {
					// Shank and toes: small thick plates, dirt between them.
					float id;
					vec3 size = vec3(34.0, 58.0, 40.0);
					vec4 s = scales(at * size + (grain_at(at * 0.7) - 0.5) * 0.5, id);
					float rise = smoothstep(0.0, 0.26, s.w);
					relief = rise * 0.6 + 0.4 * grain_at(at * 1.8);
					vec3 slope = -s.xyz * size * mix(1.0, 0.4, rise);
					bent = raise(n, bx, by, dot(slope, bx), dot(slope, by), 0.0042);
					bent = normalize(bent + (raise(n, bx, by, grain_at((at + bx) * 1.8) - grain_at(at * 1.8), grain_at((at + by) * 1.8) - grain_at(at * 1.8), 0.003) - n));
					c *= mix(1.0, 0.50, smoothstep(0.16, 0.0, s.w));
					c *= 0.70 + 0.26 * id + 0.55 * (grain_at(at * 0.45) - 0.28);
					c = mix(c, c * vec3(0.46, 0.41, 0.36), smoothstep(0.44, 0.64, grain_at(at * 0.17 + 0.6)) * 0.85);
					rough = 0.62 - relief * 0.10;
					bare = 0.35;
				}
			} else if (furry > 0.5) {
				relief = coat_relief(at, along);
				bent = raise(n, bx, by, coat_relief(at + bx, along) - relief, coat_relief(at + by, along) - relief, 0.010);
				c *= 0.42 + 1.12 * relief;
				c = mix(c, c * 0.25, smoothstep(0.36, 0.22, relief));
				c = mix(c, c * 1.7 + 0.012, smoothstep(0.66, 0.84, relief) * 0.8);
				rough = 0.80 - relief * 0.2;
			} else {
				relief = leather(at, along);
				bent = raise(n, bx, by, leather(at + bx, along) - relief, leather(at + by, along) - relief, 0.007);
				c *= 0.50 + 1.0 * relief;
				c = mix(c, c * 0.35, smoothstep(0.34, 0.20, relief) * 0.8);
				rough = 0.62 + relief * 0.12;
				bare = 1.0;
				if (pattern == 5) { // Horn is polished, the yellow scale of cere and foot clean of the grime other hides carry.
					bent = normalize(mix(n, bent, 0.35));
					float horn = 1.0 - smoothstep(0.020, 0.050, max(paint.r, paint.g));
					c = mix(paint * (0.62 + 0.66 * relief), paint * (0.55 + 0.9 * relief), horn);
					rough = mix(0.58, 0.44, horn);
				}
			}
		}
		if (pattern == 1) {
			float orange = smoothstep(0.10, 0.24, paint.r - paint.b);
			c = mix(c, stripe_color * (0.5 + relief), stripes(place, kind) * orange * furry * smoothstep(0.05, 0.4, mark));
		}
		c *= mix(0.55, 1.0, smoothstep(-1.0, 0.30, place.y));
	}
	c *= 0.72;
	if (show == 0) {
		ALBEDO = c;
	} else if (show == 1) {
		vec3 t = normalize(bx - n * dot(n, bx));
		vec3 b = by - n * dot(n, by);
		b = normalize(b - t * dot(t, b));
		// Green points down the picture, the DirectX way Unreal reads it.
		ALBEDO = data(clamp(vec3(dot(bent, t), dot(bent, b), dot(bent, n)) * 0.5 + 0.5, 0.0, 1.0));
	} else if (show == 2) {
		ALBEDO = data(vec3(1.0 - clamp(cavity, 0.0, 1.0), clamp(rough, 0.0, 1.0), 0.0));
	} else {
		ALBEDO = data(vec3(clamp(relief, 0.0, 1.0), clamp(hair / 20.0, 0.0, 1.0), bare));
	}
}
