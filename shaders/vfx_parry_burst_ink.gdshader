shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never;

uniform vec4 ink_color : source_color = vec4(0.08, 0.04, 0.02, 1.0);
uniform vec4 rim_tint : source_color = vec4(0.32, 0.16, 0.04, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float alpha_strength : hint_range(0.0, 1.0) = 0.78;
uniform float seed_v : hint_range(0.0, 6.283) = 0.7;

// Dave Hoskins artifact-free hash
float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 3; i++) {
		v += amp * vnoise(p);
		p *= 2.07;
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 p = UV * 2.0 - vec2(1.0);
	float r = length(p);
	float ang = atan(p.y, p.x);

	// Smooth circular fade well inside quad edge (zero square border)
	float disc_guard = 1.0 - smoothstep(0.72, 0.96, r);
	float t = clamp(progress, 0.0, 1.0);
	float ease = 1.0 - pow(1.0 - t, 2.4);

	// Expanding dark ink shockwave halo behind the gold energy ring
	float ring_r = mix(0.14, 0.78, ease);
	float n = fbm(vec2(ang * 3.0 + seed_v, r * 6.0 - t * 2.5));
	float wobble = (n - 0.5) * 0.065;
	float ring_w = mix(0.14, 0.075, t);
	float ring = exp(-pow((r + wobble - ring_r) / max(0.02, ring_w), 2.0));

	// Dark radial anime speed-streak backing around the clash center
	float rays_n = vnoise(vec2(ang * 9.5 + seed_v * 1.3, 2.4));
	float rays = smoothstep(0.45, 0.85, rays_n) * smoothstep(0.78, 0.14, r) * (1.0 - smoothstep(0.0, 0.12, r));
	rays *= (1.0 - smoothstep(0.20, 0.85, t));

	// Dark backing behind the 4-point anime diamond cross flash
	vec2 ap = abs(p);
	float cross_h = exp(-ap.y * 14.0) * exp(-ap.x * mix(3.2, 2.2, ease));
	float cross_v = exp(-ap.x * 14.0) * exp(-ap.y * mix(3.2, 2.2, ease));
	float cross_mask = clamp(cross_h + cross_v, 0.0, 1.0) * (1.0 - smoothstep(0.18, 0.72, t));

	// Soft smoky center anchor that clears quickly
	float core = exp(-r * r * 14.0) * (1.0 - smoothstep(0.15, 0.65, t));

	float mask = clamp(ring * 0.90 + rays * 0.48 + cross_mask * 0.65 + core * 0.55, 0.0, 1.0);
	float fade = (1.0 - smoothstep(0.50, 1.0, t)) * smoothstep(0.0, 0.06, t + 0.05);
	float a = mask * disc_guard * fade * alpha_strength;
	if (a < 0.008) {
		discard;
	}

	ALBEDO = mix(ink_color.rgb, rim_tint.rgb, clamp(ring * 0.6 + n * 0.35, 0.0, 1.0));
	ALPHA = a;
}
