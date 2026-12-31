// Stratum D (Amber Sand Crypts): soft wrapped light and cool dusk shade, shared by every d_* surface.
global uniform vec3 depths_fill;      // shade level of the floor being played (crypt_light.gd)
uniform float light_gain : hint_range(0.0, 3.0) = 1.18;
uniform vec4 shade_tint : source_color = vec4(0.72, 0.82, 0.96, 1.0);

float d_luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
vec3 d_sat(vec3 c, float s) { return max(mix(vec3(d_luma(c)), c, s), vec3(0.0)); }

// What a surface shows without any lamp: blue dusk from above, a little warmer low down where the sand throws light back.
vec3 d_bounce(vec3 n, float y) {
	vec3 up = vec3(0.112, 0.150, 0.200);
	vec3 low = vec3(0.134, 0.148, 0.172);
	return mix(low * mix(1.0, 0.55, smoothstep(0.0, 6.5, y)), up, n.y * 0.5 + 0.5);
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float wrap = clamp((nl + 0.34) / 1.34, 0.0, 1.0);
	wrap = wrap * wrap * (3.0 - 2.0 * wrap);
	vec3 warm = mix(shade_tint.rgb, vec3(1.0), smoothstep(0.06, 0.68, wrap));
	vec3 lc = LIGHT_COLOR / (vec3(1.0) + LIGHT_COLOR * 0.16);
	DIFFUSE_LIGHT += lc * ATTENUATION * (0.06 + 0.94 * wrap) * warm * light_gain / PI;
}
