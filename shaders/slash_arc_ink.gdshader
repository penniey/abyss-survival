shader_type spatial;
render_mode cull_disabled, unshaded, blend_mix, depth_draw_never;

// Dark sumi-e ink / smoky backing crescent inspired directly by UE5 anime slash VFX:
// - bianca_03.png: bold obsidian-indigo brush wake with softly feathered inner plumes
// - ue5peak_02.png: thick charred crimson-black smoke body underneath incandescent flames
// Drawn at render_priority = -1 underneath the additive elemental ribbon so bright energy
// pops with dramatic contrast even across bright stone floors.

uniform vec4 ink_color : source_color = vec4(0.015, 0.018, 0.04, 1.0);
uniform int element_style = 0; // 0=physical, 1=fire, 2=frost, 3=lightning, 4=poison, 5=arcane
uniform float progress : hint_range(0.0, 1.0) = 0.5;
uniform float seed_v = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 0.94;

// Dave Hoskins artifact-free hash (zero sin-hash precision squares!)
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
	float a = 0.5;
	mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.04 + vec2(1.7, 3.1);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	// UV.x = 0 (tail) -> 1 (head), UV.y = 0 (inner radius) -> 1 (outer radius)
	float u = UV.x;
	float v = UV.y;

	// Wide lingering wake so dark ink/smoke frames the entire glowing slash arc.
	// Curve the leading head forward along the outer blade edge for a razor-sharp crescent tip!
	float u_lead = u + (1.0 - v) * 0.14;
	float trail_head = min(1.06, progress * 1.22);
	float trail_tail = max(0.0, trail_head - 1.16);
	float along = smoothstep(trail_tail, max(trail_tail + 0.04, trail_head - 0.10), u)
		* (1.0 - smoothstep(trail_head - 0.03, trail_head + 0.04, u_lead));
	float taper = pow(max(sin(clamp(u, 0.0, 1.0) * 3.14159265), 0.0), 0.42);

	vec2 flow = vec2(u * 4.2 - progress * 1.5 + seed_v * 3.7, v * 2.6 + seed_v * 1.9);
	float n_broad = fbm(flow);
	float n_fine = fbm(flow * 2.4 + vec2(n_broad * 1.3, -progress * 2.0));
	float n_streak = fbm(vec2(u * 6.0 - progress * 1.8 + seed_v, v * 10.5));

	float outer_cut = 1.0 - smoothstep(0.92, 0.998, v);
	float alpha_shape = 0.0;
	vec3 col = ink_color.rgb;

	if (element_style == 1) {
		// Fire (ue5peak_02.png!): rich charred crimson-black smoke body with torn trailing licks
		float smoke_warp = fbm(vec2(u * 5.2 - progress * 2.4 + seed_v, v * 3.8 + n_broad * 1.5));
		float edge_lick = smoothstep(0.04 + (smoke_warp - 0.42) * 0.28, 0.34, v);
		float torn = smoothstep(0.16, 0.62, n_fine * 0.72 + n_broad * 0.46);
		alpha_shape = edge_lick * outer_cut * mix(0.65, 1.0, torn);
		// Deep dark burgundy-crimson smoke tint so it reads charred-hot instead of flat gray
		float smolder = smoothstep(0.42, 0.85, smoke_warp) * smoothstep(0.18, 0.84, v);
		col = mix(ink_color.rgb, vec3(0.24, 0.015, 0.008), smolder * 0.78);
	} else if (element_style == 2) {
		// Frost: deep midnight-indigo ice bed with jagged angular shard fringes
		float shard_n = abs(fbm(vec2(u * 9.0 + seed_v, v * 4.4)) - 0.5) * 2.0;
		float shard_cut = smoothstep(0.06 + shard_n * 0.22, 0.36, v);
		alpha_shape = shard_cut * outer_cut * (0.82 + 0.18 * n_streak);
		col = mix(ink_color.rgb, vec3(0.015, 0.075, 0.18), smoothstep(0.42, 0.92, v) * 0.55);
	} else if (element_style == 3) {
		// Lightning: dense dark storm-indigo ink bed notched by crackling electric edges
		float bolt_notch = abs(fbm(vec2(u * 14.0 - floor(progress * 14.0) * 0.31 + seed_v, v * 6.0)) - 0.5);
		float inner_jag = smoothstep(0.06 + bolt_notch * 0.36, 0.36, v);
		alpha_shape = inner_jag * outer_cut * mix(0.72, 1.0, n_fine);
		col = mix(ink_color.rgb, vec3(0.06, 0.02, 0.17), smoothstep(0.38, 0.92, v) * 0.55);
	} else if (element_style == 4) {
		// Poison: thick dark murky emerald-black oil wake with subtle violet spore pockets
		float blob = fbm(vec2(u * 5.8 + seed_v * 2.1, v * 3.8 + n_broad * 1.2));
		float oil_inner = smoothstep(0.04 + (1.0 - blob) * 0.22, 0.34, v);
		alpha_shape = oil_inner * outer_cut * mix(0.72, 1.0, smoothstep(0.20, 0.60, blob));
		float spore = smoothstep(0.58, 0.84, fbm(vec2(u * 7.2 - seed_v, v * 5.4)));
		col = mix(ink_color.rgb, vec3(0.11, 0.015, 0.13), spore * 0.55);
	} else if (element_style == 5) {
		// Arcane (bianca_03.png!): bold obsidian-indigo brush wake framing the luminous turquoise curls!
		float feather = fbm(vec2(u * 4.6 + seed_v, v * 11.0));
		float inner_arc = smoothstep(0.04 + (feather - 0.5) * 0.18, 0.28, v);
		alpha_shape = inner_arc * outer_cut * (0.88 + 0.12 * n_broad);
		col = mix(ink_color.rgb, vec3(0.012, 0.085, 0.15), smoothstep(0.52, 0.92, v) * 0.45);
	} else {
		// Physical: crisp sumi-e charcoal brush wake with fine speed-line feathering
		float brush_in = smoothstep(0.08 + (n_streak - 0.5) * 0.24, 0.38, v);
		alpha_shape = brush_in * outer_cut * mix(0.68, 1.0, n_streak);
	}

	float life_fade = 1.0 - smoothstep(0.74, 1.0, progress);
	float alpha = along * alpha_shape * taper * life_fade * opacity;

	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 0.95);
}
