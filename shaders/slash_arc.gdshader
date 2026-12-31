shader_type spatial;
render_mode cull_disabled, unshaded, blend_add, depth_draw_never;

// Elemental Anime Slash Ribbon Shader (backward-compatible uniforms + 6 distinct silhouettes).
// element_style: 0=physical, 1=fire, 2=frost, 3=lightning, 4=poison, 5=arcane
// Tuned for ACES tonemapping so saturated flame/frost/lightning/venom/arcane colors NEVER wash out to white!
// Uses Dave Hoskins artifact-free hash throughout (zero sin-hash square artifacts!).

uniform vec4 core_color : source_color = vec4(0.95, 0.99, 1.0, 1.0);
uniform vec4 edge_color : source_color = vec4(0.12, 0.82, 1.0, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.5;
uniform float intensity : hint_range(0.5, 8.0) = 3.0;
uniform int element_style = 0;
uniform float seed_v = 0.0;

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
		p = rot * p * 2.03 + vec2(1.7, 3.1);
		a *= 0.5;
	}
	return v;
}

float ridged(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		float n = 1.0 - abs(vnoise(p) * 2.0 - 1.0);
		v += a * n * n;
		p = rot * p * 2.11 + vec2(2.3, 1.1);
		a *= 0.5;
	}
	return v;
}

// Round soft particle fleck inside a jittered hash cell (zero blocky floor() squares!)
float round_flecks(vec2 uv, vec2 grid, float threshold, float seed) {
	vec2 p = uv * grid + vec2(seed * 7.3, seed * 3.1);
	vec2 cell = floor(p);
	vec2 f = fract(p) - 0.5;
	float h = hash21(cell);
	if (h < threshold) {
		return 0.0;
	}
	vec2 jitter = vec2(hash21(cell + vec2(17.1, 3.7)), hash21(cell + vec2(5.3, 29.9))) - 0.5;
	float d = length((f - jitter * 0.45) * vec2(1.0, 1.35));
	return smoothstep(0.28, 0.05, d);
}

// Analytical scroll spiral curl motif (inspired by bianca_03.png ornate turquoise ribbons!)
float spiral_curl(vec2 p, vec2 center, float radius, float dir, float turns) {
	vec2 d = p - center;
	float r = length(d);
	if (r > radius * 1.24) {
		return 0.0;
	}
	float a = atan(d.y, d.x) * dir;
	float rn = r / max(radius, 0.001);
	float spiral = sin(a - rn * turns * 6.2831853);
	float ridge = smoothstep(0.46, 0.88, spiral);
	float env = smoothstep(0.06, 0.16, rn) * (1.0 - smoothstep(0.74, 1.14, rn));
	return ridge * env;
}

void fragment() {
	// UV.x = angle along arc (0=tail..1=head), UV.y = radial thickness (0=inner..1=outer)
	float u = UV.x;
	float v = UV.y;

	// Curve the leading cutoff along the outer blade rim so the slash tip tapers like a swept crescent!
	float u_lead = u + (1.0 - v) * 0.15;
	float trail_head = min(1.06, progress * 1.20);
	float trail_tail = max(0.0, trail_head - 0.92);
	float along = smoothstep(trail_tail, max(trail_tail + 0.04, trail_head - 0.04), u)
		* (1.0 - smoothstep(trail_head - 0.03, trail_head + 0.035, u_lead));

	float taper = pow(max(sin(clamp(u, 0.0, 1.0) * 3.14159265), 0.0), 0.56);
	float life_fade = 1.0 - smoothstep(0.78, 1.0, progress);

	float razor_edge = smoothstep(0.87, 0.94, v) * (1.0 - smoothstep(0.975, 1.0, v));
	float mask = 0.0;
	vec3 col = edge_color.rgb;
	float local_int = intensity;

	if (element_style == 0) {
		// 0 - PHYSICAL: Crisp anime steel speed-line streaks + razor pure white cutting edge
		float n_warp = fbm(vec2(u * 4.5 + seed_v, v * 3.0)) - 0.5;
		float line_a = fbm(vec2(u * 2.8 - progress * 2.2 + seed_v, v * 20.0 + n_warp * 1.6));
		float line_b = fbm(vec2(u * 5.6 - progress * 3.0 + seed_v * 2.1, v * 36.0 - n_warp * 1.2));
		float streaks = smoothstep(0.46, 0.82, line_a * 0.62 + line_b * 0.38);
		float crisp_cut = smoothstep(0.24, 0.86, v) * (1.0 - smoothstep(0.91, 1.0, v));
		float body = crisp_cut * streaks * 0.78;
		float sub_edge = smoothstep(0.72, 0.80, v) * (1.0 - smoothstep(0.82, 0.88, v)) * (0.35 + 0.65 * streaks);
		mask = max(razor_edge * 1.05, max(body, sub_edge * 0.52));
		col = mix(edge_color.rgb, core_color.rgb, clamp(razor_edge * 1.15 + streaks * 0.38 + sub_edge * 0.35, 0.0, 1.0));
		local_int = intensity * 0.88;
	} else if (element_style == 1) {
		// 1 - FIRE (ue5peak_02.png!): Twisting continuous molten flame ribbons + charred ember gaps!
		float flow_u = u * 5.8 - progress * 3.0 + seed_v * 4.1;
		float warp_a = fbm(vec2(flow_u * 0.85, v * 3.2 + seed_v));
		float warp_b = fbm(vec2(flow_u * 1.35 + warp_a * 1.7, v * 4.8 - warp_a * 1.1));
		float tongue_wave = sin((v * 14.0 - u * 5.2) + warp_a * 5.4 + warp_b * 2.4);
		float tongues = smoothstep(-0.12, 0.72, tongue_wave) * smoothstep(0.06, 0.36, v);
		// Swirling continuous flame streaks around the arc (ue5peak_02.png!)
		float stream_a = smoothstep(0.32, 0.84, fbm(vec2(flow_u * 0.65, v * 6.5 + warp_a * 1.4)));
		float holes = smoothstep(0.28, 0.66, fbm(vec2(flow_u * 1.65, v * 6.0 + warp_b)));
		float flame_body = smoothstep(0.10 + (1.0 - warp_a) * 0.24, 0.46, v) * (1.0 - smoothstep(0.90, 1.0, v));
		float core_ribbons = smoothstep(0.50, 0.88, stream_a * 0.72 + tongues * 0.48) * smoothstep(0.26, 0.88, v);
		float hot_vein = smoothstep(0.68, 0.90, v + (warp_a - 0.5) * 0.28) * (1.0 - smoothstep(0.94, 1.0, v)) * smoothstep(0.36, 0.78, stream_a);
		float flecks = round_flecks(vec2(u, v), vec2(34.0, 10.0), 0.86, seed_v + 11.0) * (1.0 - smoothstep(0.0, 0.72, v)) * smoothstep(0.04, 0.14, v);
		float heat = clamp(hot_vein * 0.90 + core_ribbons * 0.70 + stream_a * 0.36 * v, 0.0, 1.0);
		vec3 c_crimson = vec3(0.92, 0.06, 0.0);
		vec3 c_orange = vec3(1.0, 0.32, 0.01);
		vec3 c_amber = vec3(1.0, 0.64, 0.06);
		vec3 c_white = vec3(1.0, 0.94, 0.62);
		col = mix(c_crimson, c_orange, smoothstep(0.10, 0.40, heat));
		col = mix(col, c_amber, smoothstep(0.42, 0.72, heat));
		col = mix(col, c_white, smoothstep(0.76, 0.97, heat));
		float body_m = flame_body * clamp(tongues * holes * 0.85 + core_ribbons * 0.72 + hot_vein * 0.68, 0.0, 1.0);
		mask = max(razor_edge * 0.78, max(body_m, flecks * 0.92));
		local_int = intensity * (0.72 + 0.52 * heat);
	} else if (element_style == 2) {
		// 2 - FROST: Sharp crystalline ice shards + swirling glacial azure-cyan ribbons (#0f6cff -> #72efff -> #ffffff)
		float mist_w = fbm(vec2(u * 5.2 - progress * 1.8 + seed_v, v * 4.5));
		float mist_curl = smoothstep(0.42, 0.84, fbm(vec2(u * 7.5 + mist_w * 1.4, v * 8.0 - mist_w * 1.1)));
		float facet_a = ridged(vec2(u * 12.0 + seed_v * 3.0, v * 4.4 + u * 2.5));
		float facet_b = ridged(vec2(u * 18.0 - seed_v * 2.0, v * 6.8 - u * 4.0));
		float shards = smoothstep(0.56, 0.92, max(facet_a, facet_b * 0.90)) * smoothstep(0.14, 0.62, v);
		float spike_freq = abs(fract(u * 14.0 + seed_v) * 2.0 - 1.0);
		float spike_mask = smoothstep(0.18 + spike_freq * 0.36, 0.48 + spike_freq * 0.24, v) * (1.0 - smoothstep(0.89, 0.98, v));
		float glint = round_flecks(vec2(u, v), vec2(38.0, 10.0), 0.88, seed_v + 7.0) * smoothstep(0.08, 0.88, v);
		float body_m = max(spike_mask * mist_curl * 0.58, shards * 0.92 * smoothstep(0.16, 0.46, v));
		mask = max(razor_edge * 0.95, max(body_m, glint * 0.92));
		vec3 c_deep = vec3(0.04, 0.36, 1.0);
		vec3 c_cyan = vec3(0.24, 0.86, 1.0);
		vec3 c_ice = vec3(0.92, 0.99, 1.0);
		float frost_t = clamp(razor_edge * 1.05 + shards * 0.58 + glint * 0.95, 0.0, 1.0);
		col = mix(c_deep, c_cyan, smoothstep(0.06, 0.50, frost_t));
		col = mix(col, c_ice, smoothstep(0.62, 0.95, frost_t));
		local_int = intensity * (0.64 + 0.52 * frost_t);
	} else if (element_style == 3) {
		// 3 - LIGHTNING: Jagged crackling branching electric bolts snapping violently across dark storm-ink!
		float step_t = floor(progress * 18.0 + seed_v * 5.0);
		float jitter_a = (fbm(vec2(u * 14.0 + step_t * 1.73, step_t * 0.61 + seed_v)) - 0.5) * 0.58;
		float jitter_b = (fbm(vec2(u * 26.0 - step_t * 2.17, step_t * 1.13 + seed_v)) - 0.5) * 0.50;
		float jitter_c = (fbm(vec2(u * 20.0 + step_t * 3.11, seed_v * 2.9)) - 0.5) * 0.64;
		float bolt_main = 1.0 - smoothstep(0.008, 0.056, abs(v - (0.62 + jitter_a)));
		float bolt_fork = 1.0 - smoothstep(0.006, 0.040, abs(v - (0.40 + jitter_b)));
		float bolt_inner = 1.0 - smoothstep(0.005, 0.032, abs(v - (0.78 + jitter_c * 0.52)));
		float branch = ridged(vec2(u * 18.0 + step_t * 0.93 + seed_v, v * 8.5 + jitter_a * 3.2));
		float arcs = smoothstep(0.72, 0.96, branch) * smoothstep(0.10, 0.35, v) * (1.0 - smoothstep(0.92, 1.0, v));
		float strobe = 0.84 + 0.24 * hash21(vec2(step_t, seed_v * 13.0));
		float core_volt = max(bolt_main, max(bolt_fork * 0.88, bolt_inner * 0.82));
		float edge_zap = smoothstep(0.88, 0.95, v + jitter_a * 0.14) * (1.0 - smoothstep(0.98, 1.0, v));
		float halo = smoothstep(0.0, 0.10, 1.0 - abs(v - (0.62 + jitter_a))) * 0.22;
		float fork_halo = smoothstep(0.0, 0.08, 1.0 - abs(v - (0.40 + jitter_b))) * 0.16;
		mask = max(edge_zap * 0.88, max(core_volt * 1.10, max(arcs * 0.92, max(halo, fork_halo)))) * strobe;
		vec3 c_violet = vec3(0.46, 0.14, 1.0);
		vec3 c_cyan = vec3(0.16, 0.82, 1.0);
		vec3 c_gold = vec3(1.0, 0.90, 0.32);
		vec3 c_bolt = vec3(0.97, 0.99, 1.0);
		float hot = clamp(core_volt * 1.15 + edge_zap * 0.72 + arcs * 0.55, 0.0, 1.0);
		col = mix(c_violet, c_cyan, smoothstep(0.10, 0.48, hot));
		col = mix(col, mix(c_bolt, c_gold, 0.36), smoothstep(0.62, 0.94, hot));
		local_int = intensity * (0.76 + 0.48 * hot);
	} else if (element_style == 4) {
		// 4 - POISON / VENOM: Organic bubbling acid veins + chartreuse-emerald swirls & violet spores (matches acid_puddle.gdshader!)
		vec2 p = vec2(u * 6.2 - progress * 2.1 + seed_v * 3.1, v * 3.8);
		float swirl_a = fbm(p);
		float swirl_b = fbm(p * 1.45 + vec2(swirl_a * 1.8, -swirl_a * 1.2));
		float veins = smoothstep(0.54, 0.88, ridged(p * 1.35 + vec2(swirl_a * 1.2, 0.0)));
		float bubble_field = fbm(p * 2.3 - vec2(progress * 1.2, -seed_v * 2.0));
		float bubbles = smoothstep(0.58, 0.71, bubble_field) * (1.0 - smoothstep(0.74, 0.86, bubble_field));
		float wobble_edge = smoothstep(0.84, 0.93, v + (swirl_a - 0.5) * 0.08) * (1.0 - smoothstep(0.96, 1.0, v));
		float spore_m = smoothstep(0.54, 0.80, fbm(p * 1.55 + vec2(-2.1, seed_v * 4.0))) * smoothstep(0.14, 0.78, v);
		float body_m = smoothstep(0.14 + (1.0 - swirl_a) * 0.24, 0.48, v) * (1.0 - smoothstep(0.89, 1.0, v));
		float organic = body_m * max(veins * 0.94, max(bubbles * 1.15, spore_m * 0.72));
		mask = max(wobble_edge * 0.92, organic);
		vec3 c_emerald = vec3(0.05, 0.62, 0.09);
		vec3 c_acid = vec3(0.42, 1.0, 0.06);
		vec3 c_core = vec3(0.82, 1.0, 0.36);
		vec3 c_violet = vec3(0.76, 0.12, 0.64);
		float acid_t = clamp(veins * 0.72 + bubbles * 0.90 + wobble_edge * 0.85, 0.0, 1.0);
		col = mix(c_emerald, c_acid, smoothstep(0.12, 0.55, acid_t));
		col = mix(col, c_core, smoothstep(0.70, 0.98, acid_t));
		col = mix(col, c_violet, spore_m * (1.0 - wobble_edge) * 0.78);
		local_int = intensity * (0.66 + 0.40 * acid_t);
	} else if (element_style == 5) {
		// 5 - ARCANE (bianca_03.png signature look!): Crisp swirling turquoise spiral filigree curls
		//     spanning the whole dark-ink crescent + sharp white-cyan cutting edge + subtle violet flecks!
		float flow = fbm(vec2(u * 4.2 - progress * 1.4 + seed_v * 2.3, v * 3.6));
		vec2 sp_uv = vec2(u * 4.0, v * 1.0);
		float c1 = spiral_curl(sp_uv, vec2(0.85, 0.48), 0.36, 1.0, 2.3);
		float c2 = spiral_curl(sp_uv, vec2(1.58, 0.46), 0.42, -1.0, 2.7);
		float c3 = spiral_curl(sp_uv, vec2(2.38, 0.49), 0.38, 1.0, 2.5);
		float c4 = spiral_curl(sp_uv, vec2(3.12, 0.46), 0.32, -1.0, 2.2);
		float curls = max(max(c1, c2), max(c3, c4));
		// Flowing calligraphy ribbons curling along the blade rim
		float rib_a = smoothstep(0.56, 0.90, sin((v * 24.0 - u * 12.0) + flow * 4.2));
		float rib_b = smoothstep(0.64, 0.94, sin((v * 42.0 + u * 8.0) - flow * 2.8));
		float rib_env = smoothstep(0.18, 0.48, v) * (1.0 - smoothstep(0.84, 0.95, v));
		float filigree = max(curls, (rib_a * 0.65 + rib_b * 0.45) * rib_env * 0.68);
		// Razor-sharp bright turquoise-white cutting edge + secondary inner glow rail
		float razor = smoothstep(0.86, 0.935, v) * (1.0 - smoothstep(0.975, 1.0, v));
		float sub_rail = smoothstep(0.75, 0.80, v) * (1.0 - smoothstep(0.81, 0.86, v)) * (0.50 + 0.50 * flow);
		float dust = round_flecks(vec2(u, v), vec2(44.0, 12.0), 0.90, seed_v + 13.0) * smoothstep(0.06, 0.88, v);
		mask = max(razor * 1.12, max(filigree * 0.96, max(sub_rail * 0.68, dust * 0.95)));
		vec3 c_indigo = vec3(0.32, 0.16, 0.98);
		vec3 c_turq = vec3(0.02, 0.78, 0.98);
		vec3 c_aqua = vec3(0.26, 0.96, 1.0);
		vec3 c_white = vec3(0.92, 0.99, 1.0);
		float mag_hint = smoothstep(0.62, 0.92, fbm(vec2(u * 5.0 + seed_v, v * 3.0))) * (1.0 - razor) * (1.0 - v * 0.55);
		col = mix(c_indigo, c_turq, smoothstep(0.08, 0.45, v));
		col = mix(col, c_aqua, smoothstep(0.45, 0.92, filigree * 0.80 + sub_rail * 0.65));
		col = mix(col, vec3(0.72, 0.22, 1.0), mag_hint * 0.34);
		col = mix(col, c_white, clamp(razor * 1.05 + dust * 0.85, 0.0, 1.0));
		local_int = intensity * (0.68 + 0.44 * clamp(razor + filigree * 0.38, 0.0, 1.0));
	} else if (element_style == 6) {
		// 6 - MYTHIC PRISMATIC (Astralith): celestial shifting rainbow ribbons + starlight flecks + razor gold-white edge
		float flow = fbm(vec2(u * 4.8 - progress * 1.8 + seed_v, v * 3.2));
		float ribbon = smoothstep(0.50, 0.88, sin((v * 20.0 - u * 10.0) + flow * 4.5));
		float razor = smoothstep(0.86, 0.935, v) * (1.0 - smoothstep(0.975, 1.0, v));
		float stars = round_flecks(vec2(u, v), vec2(46.0, 14.0), 0.87, seed_v + 19.0) * smoothstep(0.06, 0.92, v);
		float body_m = smoothstep(0.14, 0.48, v) * (1.0 - smoothstep(0.88, 1.0, v)) * (0.45 + 0.55 * ribbon);
		mask = max(razor * 1.15, max(body_m * 0.92, stars));
		float hue = fract(u * 0.95 - progress * 0.6 + v * 0.35 + seed_v * 0.1);
		vec3 p_raw = abs(fract(vec3(hue) + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
		vec3 prism = mix(vec3(1.0), clamp(p_raw - 1.0, 0.0, 1.0), 0.78);
		col = mix(prism, vec3(1.0, 0.92, 0.58), razor * 0.75);
		col = mix(col, vec3(1.0, 0.99, 1.0), clamp(stars * 0.9 + razor * 0.45, 0.0, 1.0));
		local_int = intensity * (0.70 + 0.42 * clamp(razor + stars * 0.5, 0.0, 1.0));
	} else {
		// 7 - ABYSSAL TIDE (Ruinwake / Aegisthorn): sweeping seafoam crest + teal undertow veins
		vec2 p = vec2(u * 5.2 - progress * 2.0 + seed_v, v * 3.4);
		float w_flow = fbm(p);
		float crest = smoothstep(0.56, 0.90, ridged(p * 1.4 + vec2(w_flow * 1.6, 0.0)));
		float razor = smoothstep(0.85, 0.93, v + (w_flow - 0.5) * 0.06) * (1.0 - smoothstep(0.97, 1.0, v));
		float spray = round_flecks(vec2(u, v), vec2(40.0, 12.0), 0.88, seed_v + 5.0) * smoothstep(0.10, 0.90, v);
		float body_m = smoothstep(0.16, 0.50, v) * (1.0 - smoothstep(0.88, 1.0, v)) * (0.35 + 0.65 * crest);
		mask = max(razor * 1.12, max(body_m * 0.95, spray * 0.90));
		float t_mix = clamp(crest * 0.7 + razor * 0.9 + spray * 0.6, 0.0, 1.0);
		col = mix(edge_color.rgb, core_color.rgb, smoothstep(0.20, 0.90, t_mix));
		local_int = intensity * (0.65 + 0.45 * t_mix);
	}

	float alpha = along * mask * taper * life_fade;
	// ACES-safe chroma-preserving soft compression: keeps saturated hues bold against bright stone
	// while capping bloom spillover cleanly near the 1.35 threshold (zero pastel whiteout).
	vec3 hdr_col = col * local_int;
	float peak = max(hdr_col.r, max(hdr_col.g, hdr_col.b));
	if (peak > 1.50) {
		float compressed = 1.50 + (peak - 1.50) / (1.0 + (peak - 1.50) * 1.35);
		hdr_col *= compressed / peak;
	}
	ALBEDO = hdr_col;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
