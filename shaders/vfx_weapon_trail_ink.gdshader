shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Two-layer anime weapon trail — hue-anchored dark ink backing (render_priority = -1).
// Uses Dave Hoskins hash (no sin-hash), smooth tapered ribbon edge, zero pure black.

uniform vec4 ink_color : source_color = vec4(0.06, 0.14, 0.28, 1.0);
uniform vec4 rim_tint : source_color = vec4(0.18, 0.42, 0.72, 1.0);
uniform float alpha_strength : hint_range(0.0, 1.0) = 0.86;
uniform float fade_all : hint_range(0.0, 1.0) = 1.0;

float dh_hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(dh_hash21(i), dh_hash21(i + vec2(1.0, 0.0)), f.x),
		mix(dh_hash21(i + vec2(0.0, 1.0)), dh_hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void fragment() {
	// UV.x: 0 = fresh tip edge, 1 = old tail; UV.y: 0 = blade hilt, 1 = blade tip
	float age = clamp(UV.x, 0.0, 1.0);
	float span = clamp(UV.y, 0.0, 1.0);
	float n = vnoise(vec2(age * 6.5 - TIME * 4.5, span * 4.0));
	float n2 = vnoise(vec2(age * 13.0 - TIME * 7.2, span * 9.0));
	float fbm = mix(n, n2, 0.35);

	float tail_taper = pow(1.0 - age, 1.25);
	float head_soft = smoothstep(0.0, 0.04, age);
	float width_mask = smoothstep(0.0, 0.18 + age * 0.25, span) * smoothstep(1.0, 0.88 - age * 0.06, span);
	float edge_erode = smoothstep(age * 0.58 - 0.08, age * 0.58 + 0.22, span * 0.55 + fbm * 0.55);

	float mask = width_mask * tail_taper * head_soft * (0.45 + 0.55 * edge_erode);
	float edge_band = smoothstep(0.65, 0.96, span) * (1.0 - age);
	vec3 col = mix(ink_color.rgb, rim_tint.rgb, edge_band * 0.55);
	ALBEDO = col;
	ALPHA = clamp(mask * alpha_strength * fade_all, 0.0, 0.92);
}
