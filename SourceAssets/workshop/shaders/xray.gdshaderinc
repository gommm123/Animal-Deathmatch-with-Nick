// The moment a blow lights up what is underneath. Flesh near the impact opens;
// anything of either animal that stands between it and the lens gets out of
// the way. World-space, so skin, hair, ink line and eyes agree exactly.
global uniform vec4 xray_at;      // where, and how wide (m); w = 0 is off
uniform float xray_role = 0.0;    // 1 the one being hit, 2 the other animal, 3 the other, with its teeth in

float xray_ragged(vec3 w) {
	return (sin(w.x * 31.0 + w.y * 17.0) * sin(w.y * 41.0 - w.z * 23.0) + sin(w.z * 67.0 + w.x * 53.0) * 0.5) * 0.024;
}

bool xray_open(vec3 w, vec3 cam) {
	if (xray_at.w <= 0.001 || xray_role < 0.5) { return false; }
	float edge = xray_ragged(w);
	if (xray_role < 1.5 && distance(w, xray_at.xyz) + edge < xray_at.w) { return true; }
	vec3 to = xray_at.xyz - cam;
	float len = max(length(to), 0.01);
	to /= len;
	float along = dot(w - cam, to);
	float off = length(w - cam - to * along);
	// A biter's head is wrapped round the very thing we came to see: its flesh
	// goes too, and its teeth are left standing in the bone.
	if (xray_role > 2.5) {
		return distance(w, xray_at.xyz) + edge < xray_at.w * 0.72 || (along < len && off + edge < xray_at.w * mix(0.6, 1.1, clamp(along / len, 0.0, 1.0)));
	}
	// The striking limb stays: only what is well in front of the wound goes.
	float slack = xray_role < 1.5 ? xray_at.w * 0.5 : xray_at.w * 0.95;
	return along < len - slack && off + edge < xray_at.w * mix(0.55, 1.05, clamp(along / len, 0.0, 1.0));
}
