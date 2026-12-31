// Floor 1 look-dev shared helpers (included by f1_*.gdshader). Owned by look-dev.
// noise_tex: RGBA seamless noise baked in code by f1_materials.gd (R,G = fbm perlin, B = cellular, A = fine grain).
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

float f1_hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 f1_hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float f1_hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

// Sample the baked noise at world-ish coordinates `p` with feature size `size_m` (metres).
vec4 f1_noise(vec2 p, float size_m) {
	return texture(noise_tex, p / size_m);
}

vec3 f1_sat(vec3 c, float s) {
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	return max(mix(vec3(l), c, s), vec3(0.0));
}
