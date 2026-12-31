// Stratum E: Blue Slime ("Luminous Genshin / Ghibli Painted") light shared by every e_* surface, plus light that
// passes through thin flesh (BACKLIGHT). Smooth luminous wrap-lit S-curve, rich sea-teal shadows, crisp graphic glints.
uniform float light_gain : hint_range(0.0, 3.0) = 1.22;
uniform vec4 shade_tint : source_color = vec4(0.82, 0.89, 0.90, 1.0);

float e_luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

vec3 e_sat(vec3 c, float s) {
	return max(mix(vec3(e_luma(c)), c, s), vec3(0.0));
}

// Air under the vault: a breath of teal, so the dark above the light stays deep instead of black.
vec3 e_vault_haze(float y) {
	return vec3(0.0072, 0.0120, 0.0135) * smoothstep(2.6, 8.0, y);
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float wrap = clamp((nl + 0.46) / 1.46, 0.0, 1.0);
	wrap = wrap * wrap * (3.0 - 2.0 * wrap);
	vec3 cool = mix(shade_tint.rgb, vec3(1.0), smoothstep(0.06, 0.68, wrap));
	vec3 lc = LIGHT_COLOR / (vec3(1.0) + LIGHT_COLOR * 0.20);
	float back = pow(clamp(dot(-NORMAL, LIGHT) * 0.5 + 0.5, 0.0, 1.0), 2.0);
	DIFFUSE_LIGHT += lc * ATTENUATION * ((0.10 + 0.90 * wrap) * cool + BACKLIGHT * (0.35 + 0.65 * back)) * light_gain / PI;
	float gloss = 1.0 - ROUGHNESS;
	float sp = pow(max(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0), mix(6.0, 200.0, gloss * gloss)) * gloss * step(0.0, nl);
	SPECULAR_LIGHT += lc * ATTENUATION * smoothstep(0.32, 0.50, sp) * 0.18;
}
