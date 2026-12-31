shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_prepass_alpha;
// Threshold and extraction vortex membrane. Swirling arms around a deep core with
// a hot rim and drifting motes; drawn as an opaque disc inside the portal ring opening
// so the wall behind never shows through. Values > 1 feed HDR bloom.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float t = 0.0;
uniform vec4 deep_color : source_color = vec4(0.010, 0.040, 0.115, 1.0);
uniform vec4 mid_color : source_color = vec4(0.030, 0.330, 0.500, 1.0);
uniform vec4 bright_color : source_color = vec4(0.30, 0.92, 1.0, 1.0);
uniform vec4 white_color : source_color = vec4(0.86, 1.0, 1.0, 1.0);
uniform float energy = 2.05;
uniform float swirl_speed = 0.62;
uniform float core_dark = 0.55;
uniform vec2 stretch = vec2(1.0, 1.0);
uniform bool unbound = false;

float hash21(vec2 p) {
	vec3 p3 = fract(p.xyx * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * stretch;
	float r = length(p);
	if (unbound) {
		// Leave room on the canvas for the escaping ribbons of the extraction gate.
		r /= 0.71;
	}
	if (r > (unbound ? 1.14 : 1.0)) {
		discard;
	}
	float a = atan(p.y, p.x);
	// Polar swirl with constant spatial pitch (bounded phase, never r*t shear which causes moire stripes over time).
	float phase_a = mod(t * swirl_speed * 1.35, 6.2831853);
	float phase_b = mod(t * swirl_speed * 0.68, 6.2831853);
	float drift = mod(t, 1000.0);
	float tw = a + r * 3.1 - phase_a;
	float tw2 = a - r * 2.0 + phase_b;
	vec2 q1 = vec2(cos(tw), sin(tw)) * (0.28 + r * 0.85) + vec2(0.0, drift * 0.04);
	vec2 q2 = vec2(cos(tw2), sin(tw2)) * (0.50 + r * 0.60) - vec2(drift * 0.025, 0.0);
	float n1 = texture(noise_tex, q1 * 0.58).r;
	float n2 = texture(noise_tex, q1 * 0.78 + vec2(0.37, 0.11) + drift * 0.03).g;
	float n3 = texture(noise_tex, q2 * 0.52 + vec2(0.13, 0.71)).b;
	if (unbound) {
		r += smoothstep(0.72, 1.0, r) * ((n1 - 0.5) * 0.09 + sin(tw * 5.0) * 0.015);
	}

	// Two counter-rotating spiral arm systems, smoothly anti-aliased against fwidth(r) at steep/far angles.
	float fw_r = clamp(fwidth(r), 0.002, 0.12);
	float arm_aa = smoothstep(0.03, 0.22, r) * (1.0 - smoothstep(0.038, 0.11, fw_r));
	float arm_a = sin(tw * 2.0 + n1 * 4.4 + r * 1.8) * 0.5 + 0.5;
	float arm_b = sin(tw2 * 3.0 - n2 * 3.8) * 0.5 + 0.5;
	float arms = smoothstep(0.42, 0.92, arm_a) * (0.50 + 0.50 * smoothstep(0.18, 0.78, r));
	arms = max(arms, smoothstep(0.54, 0.96, arm_b) * 0.52);
	arms *= arm_aa;
	float wisp = smoothstep(0.36, 0.86, n1 * 0.55 + n2 * 0.35 + n3 * 0.25 + arms * 0.35);

	// Core: dark navy throat near centre, luminous turquoise mantle outside.
	float centre = smoothstep(0.02, 0.26, r);
	float outward = smoothstep(0.08, 0.90, r);
	vec3 col = mix(deep_color.rgb, mid_color.rgb, clamp(outward * 0.82 + wisp * 0.38, 0.0, 1.0));
	col *= mix(1.0 - core_dark, 1.0, smoothstep(0.0, 0.44, r));
	// Swirling bright water-colour strokes.
	col += bright_color.rgb * (arms * (0.28 + 0.72 * outward) * 0.92 + wisp * 0.24);
	if (unbound) {
		col *= smoothstep(0.035, 0.38, r) * 0.94 + 0.06;
	}
	// Luminous cyan inner lip of the ring, smoothly feathered inside r < 0.96 so the rim stays crisp and clean.
	float rim = smoothstep(0.76, 0.90, r) * (1.0 - smoothstep(0.945, 0.985, r));
	col += bright_color.rgb * rim * 1.15;
	col += white_color.rgb * smoothstep(0.84, 0.915, r) * (1.0 - smoothstep(0.935, 0.975, r)) * 0.62;
	// Soft outer cyan falloff at the disc edge.
	col *= mix(1.0, 0.38, smoothstep(0.90, 0.99, r));

	// Drifting motes pulled toward the throat.
	float mote_t = mod(t * swirl_speed * 1.35, 256.0);
	float ang_i = floor((a / 6.2831853 + 0.5) * 30.0);
	float ca = (a / 6.2831853 + 0.5) * 30.0 - ang_i;
	float rr = r * 8.0 + mote_t + ang_i * 0.61;
	float cr = floor(rr);
	float cf = fract(rr);
	float h = hash21(vec2(ang_i, cr));
	float d = length(vec2((ca - (0.25 + 0.5 * fract(h * 7.3))) * 0.85, (cf - (0.25 + 0.5 * fract(h * 3.1))) * 0.62));
	float spark = step(0.86, h) * (1.0 - smoothstep(0.02, 0.13, d));
	spark *= 0.55 + 0.45 * sin(mod(t * 2.6, 6.2831853) + h * 40.0);
	col += white_color.rgb * max(spark, 0.0) * 1.9 * smoothstep(0.12, 0.5, r) * centre * (1.0 - smoothstep(0.88, 0.96, r));

	// Circular mask with smooth antialiased radial feathering.
	float aa = clamp(fw_r * 1.8, 0.015, 0.065);
	float alpha = 1.0 - smoothstep(0.985 - aa, 0.995, r);
	if (unbound) {
		alpha = (1.0 - smoothstep(0.90, 1.055, r)) * smoothstep(1.0, 2.8, -VERTEX.z);
	}
	ALBEDO = col * energy;
	ALPHA = alpha;
}
