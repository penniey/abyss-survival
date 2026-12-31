shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Two-layer anime weapon trail — ACES-safe additive core ribbon (peak <= 1.30).
// Uses Dave Hoskins hash (no sin-hash), crisp hot leading edge, elemental tint.

uniform vec4 core_color : source_color = vec4(0.88, 0.97, 1.0, 1.0);
uniform vec4 edge_color : source_color = vec4(0.24, 0.80, 1.0, 1.0);
uniform float intensity : hint_range(0.0, 1.35) = 1.24;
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
	float age = clamp(UV.x, 0.0, 1.0);
	float span = clamp(UV.y, 0.0, 1.0);
	float n = vnoise(vec2(age * 7.5 - TIME * 5.2, span * 5.0));
	float n2 = vnoise(vec2(age * 16.0 - TIME * 9.0, span * 10.0));
	float streaks = mix(n, n2, 0.42);

	float tail_fade = pow(1.0 - age, 1.65);
	float head_soft = smoothstep(0.0, 0.03, age);
	float tip_hot = smoothstep(0.55, 0.96, span) * (1.0 - smoothstep(0.96, 1.0, span));
	float body = smoothstep(0.18 + age * 0.30, 0.92, span) * tail_fade * head_soft;
	float lead = exp(-pow((span - 0.88) / 0.09, 2.0)) * pow(1.0 - age, 1.15) * head_soft;
	float slash_noise = 0.62 + 0.38 * streaks;

	float alpha = clamp((body * slash_noise * 0.72 + lead * 0.95 + tip_hot * tail_fade * 0.35) * fade_all, 0.0, 1.0);
	float core_w = clamp(lead * 0.85 + tip_hot * 0.35 * (1.0 - age), 0.0, 1.0);
	vec3 col = mix(edge_color.rgb, core_color.rgb, core_w) * min(intensity, 1.30);
	ALBEDO = col;
	ALPHA = alpha;
}
