shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

uniform vec4 core_color : source_color = vec4(1.0, 0.96, 0.82, 1.0);
uniform vec4 edge_color : source_color = vec4(1.0, 0.72, 0.16, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 3.0) = 1.45;
uniform float ring_only : hint_range(0.0, 1.0) = 0.0;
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
		p *= 2.05;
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
	float ease = 1.0 - pow(1.0 - t, 2.8);
	float ease2 = 1.0 - pow(1.0 - t, 1.9);

	float n = fbm(vec2(ang * 3.8 + seed_v, r * 6.5 - t * 3.2));
	float wobble = (n - 0.5) * 0.055;
	// Organic broken-arc modulation so the shockwave reads as painted combat energy, never a rigid geometric hoop!
	float arc_break = smoothstep(0.24, 0.72, fbm(vec2(ang * 2.6 - seed_v, t * 1.4 + 2.1)));

	// 1. Tapered asymmetric expanding shockwave arc
	float ring1_r = mix(0.14, 0.80, ease);
	float ring1_w = mix(0.048, 0.016, t);
	float ring1 = exp(-pow((r + wobble - ring1_r) / max(0.010, ring1_w), 2.0)) * (0.48 + 0.52 * arc_break);
	float ring1_hot = exp(-pow((r + wobble * 0.5 - ring1_r) / max(0.006, ring1_w * 0.42), 2.0)) * (0.35 + 0.65 * arc_break);

	// 2. Subtle inner harmonic echo arc
	float ring2_r = mix(0.06, 0.54, ease2);
	float ring2_w = mix(0.032, 0.012, t);
	float ring2 = exp(-pow((r - wobble * 0.6 - ring2_r) / max(0.009, ring2_w), 2.0)) * 0.42 * (0.45 + 0.55 * (1.0 - arc_break));

	// 3. Asymmetric Sekiro-style anime clash star-cross (long horizontal gleam + crisp vertical + slight tilt, suppressed on floor ripple!)
	float star_scale = 1.0 - ring_only;
	vec2 ap = abs(p);
	float cross_stretch = mix(2.0, 1.25, ease);
	float cross_thin = mix(22.0, 42.0, t);
	float star_h = exp(-ap.y * cross_thin) * exp(-ap.x * (cross_stretch * 0.85));
	float star_v = exp(-ap.x * (cross_thin * 1.15)) * exp(-ap.y * (cross_stretch * 1.45));
	vec2 dp = abs(vec2(p.x * 0.7071 - p.y * 0.7071, p.x * 0.7071 + p.y * 0.7071));
	float diag = (exp(-dp.y * (cross_thin * 1.45)) * exp(-dp.x * (cross_stretch * 1.9)) + exp(-dp.x * (cross_thin * 1.45)) * exp(-dp.y * (cross_stretch * 1.9))) * 0.55;
	float star_fade = (1.0 - smoothstep(0.14, 0.76, t)) * star_scale;
	float star_core = clamp(star_h * 1.15 + star_v * 0.85 + diag, 0.0, 1.35) * star_fade;

	// 4. Controlled ACES-safe center clash glint (never a giant white blob!)
	float core_flash = exp(-r * r * mix(46.0, 82.0, t)) * (1.0 - smoothstep(0.05, 0.34, t)) * 0.62 * star_scale;

	float hot_mix = clamp(ring1_hot * 0.65 + star_core * 0.55 + core_flash * 0.85, 0.0, 0.82);
	float total = (ring1 * 0.92 + ring2 + star_core * 0.82 + core_flash) * disc_guard;
	float global_fade = (1.0 - smoothstep(0.50, 1.0, t)) * smoothstep(0.0, 0.04, t + 0.04);
	float energy = total * global_fade;
	if (energy < 0.01) {
		discard;
	}

	// Keep color richly saturated under ACES tonemapper (avoid clipping to flat #ffffff)
	vec3 col = mix(edge_color.rgb, core_color.rgb, hot_mix);
	ALBEDO = col * energy * intensity;
	ALPHA = clamp(energy, 0.0, 1.0);
}
