// Shared by every hard surface: world-space triplanar maps, moss and wetness.
global uniform float wetness;
global uniform float rainfall;
uniform sampler2D rough : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rough_n : repeat_enable, filter_linear_mipmap_anisotropic, hint_normal;
uniform sampler2D cell : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cell_n : repeat_enable, filter_linear_mipmap_anisotropic, hint_normal;
uniform sampler2D broad : repeat_enable, filter_linear_mipmap_anisotropic;

vec3 tri_weights(vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	return w / (w.x + w.y + w.z);
}

float tri(sampler2D t, vec3 p, vec3 w) {
	return texture(t, p.zy).r * w.x + texture(t, p.xz).r * w.y + texture(t, p.xy).r * w.z;
}

// World-space normal after bending by a triplanar normal map (whiteout blend).
vec3 tri_normal(sampler2D t, vec3 p, vec3 w, vec3 n, float strength) {
	vec3 x = texture(t, p.zy).xyz * 2.0 - 1.0;
	vec3 y = texture(t, p.xz).xyz * 2.0 - 1.0;
	vec3 z = texture(t, p.xy).xyz * 2.0 - 1.0;
	x = vec3(x.xy * strength + n.zy, n.x);
	y = vec3(y.xy * strength + n.xz, n.y);
	z = vec3(z.xy * strength + n.xy, n.z);
	return normalize(x.zyx * w.x + y.xzy * w.y + z.xyz * w.z);
}

// Water soaks in: darker, richer, shinier.
void soak(inout vec3 albedo, inout float roughness, float wet, float porous) {
	albedo = mix(albedo, albedo * albedo * 0.9 + albedo * 0.28, wet * porous);
	roughness = mix(roughness, mix(0.22, 0.42, porous), wet);
}
