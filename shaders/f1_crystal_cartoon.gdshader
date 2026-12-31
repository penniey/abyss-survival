shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back, depth_draw_always;
// Floor 1 Stylized Cartoon Crystal Shader (painterly anime/Ghibli glossy glass pass — style_root_island.png).
// Keeps crisp cel-stepped facet value breaks, luminous gradients, glossy anime glass reflections
// (cel sky-gradient env reflection + crisp angled window-sheen stripes, zero harsh point-light dot),
// sorting-safe opaque screen-space crystalline refraction (`hint_screen_texture` + `depth_draw_always`),
// delicate floating parallax motifs via `motif_mode`, and AgX-safe HDR caps:
//   motif_mode = 0 : Galaxy stars & soft circular bokeh orbs (violet_starfield)
//   motif_mode = 1 : Delicate 6-pointed snowflakes & twinkling 4-point frost glints (ice_frost)
//   motif_mode = 2 : Translucent glowing dew/mana orbs & soft 4-point sparkles (emerald_cell)
//   motif_mode = 3 : Rising graphic ember diamonds & warm spark streaks (crimson_fracture)
//   motif_mode = 4 : Painted diagonal light ribbons, luminous aqua orbs & 4-point stars (teal_azure_violet)
#include "res://shaders/f1_common.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;

group_uniforms palette;
uniform vec4 deep_color : source_color = vec4(0.05, 0.22, 0.42, 1.0);
uniform vec4 mid_color : source_color = vec4(0.10, 0.56, 0.72, 1.0);
uniform vec4 bright_color : source_color = vec4(0.32, 0.86, 0.96, 1.0);
uniform vec4 core_color : source_color = vec4(0.56, 0.98, 1.0, 1.0);
uniform vec4 rim_color : source_color = vec4(0.54, 0.46, 0.96, 1.0);
uniform vec4 edge_color : source_color = vec4(0.46, 0.40, 0.92, 1.0);
uniform vec4 edge_top_color : source_color = vec4(0.84, 0.78, 1.0, 1.0);
uniform vec4 motif_color : source_color = vec4(0.90, 0.98, 1.0, 1.0);
uniform vec4 crack_color : source_color = vec4(0.68, 0.96, 1.0, 1.0);
uniform vec4 cloud_color : source_color = vec4(0.24, 0.62, 0.90, 1.0);
uniform vec4 spec_color : source_color = vec4(0.94, 0.98, 1.0, 1.0);
uniform vec4 glint_color : source_color = vec4(0.94, 0.96, 1.0, 1.0);

group_uniforms stylization;
uniform float energy : hint_range(0.0, 6.0) = 0.92;
uniform float facet_strength : hint_range(0.0, 1.0) = 0.62;
uniform float cel_steps : hint_range(0.0, 8.0) = 3.0;
uniform float cel_smoothness : hint_range(0.01, 0.4) = 0.14;
uniform float height_m = 1.45;
uniform float height_offset = 0.0;
uniform float grad_power : hint_range(0.3, 3.0) = 1.02;
uniform float tip_boost : hint_range(0.0, 2.0) = 0.28;
uniform float sss_strength : hint_range(0.0, 2.0) = 0.34;
uniform float max_hdr : hint_range(0.5, 4.0) = 2.95;
uniform float bloom_boost : hint_range(0.0, 2.5) = 0.65;
uniform float shadow_floor : hint_range(0.0, 0.5) = 0.14;
uniform float albedo_scale : hint_range(0.0, 1.0) = 0.22;
uniform float crys_roughness : hint_range(0.05, 0.95) = 0.13;
uniform float crys_specular : hint_range(0.0, 1.0) = 0.34;
uniform float glass_reflect_strength : hint_range(0.0, 2.0) = 0.72;
uniform float refract_amount : hint_range(0.0, 0.8) = 0.30;
uniform float refract_offset : hint_range(0.0, 0.08) = 0.026;
uniform float clearcoat_val : hint_range(0.0, 1.0) = 0.65;

group_uniforms stylized_motif;
uniform int motif_mode : hint_range(0, 4) = 4;
uniform float motif_scale : hint_range(1.0, 12.0) = 3.8;
uniform float motif_density : hint_range(0.0, 1.5) = 0.72;
uniform float motif_strength : hint_range(0.0, 3.0) = 1.25;
uniform float motif_speed : hint_range(0.0, 3.0) = 0.35;
uniform float ribbon_strength : hint_range(0.0, 2.0) = 0.45;

group_uniforms parallax_internal;
uniform float parallax_depth : hint_range(0.0, 1.2) = 0.36;
uniform int crack_mode : hint_range(0, 2) = 2;
uniform float crack_scale : hint_range(0.5, 8.0) = 2.4;
uniform float crack_strength : hint_range(0.0, 3.0) = 0.0;
uniform float crack_sharpness : hint_range(1.0, 40.0) = 18.0;
uniform float cloud_strength : hint_range(0.0, 2.0) = 0.55;
uniform float cloud_scale : hint_range(0.3, 4.0) = 1.0;

group_uniforms sparkles_and_edges;
uniform float sparkle_density : hint_range(0.0, 1.5) = 0.52;
uniform float sparkle_strength : hint_range(0.0, 3.0) = 1.15;
uniform float bokeh_amount : hint_range(0.0, 1.0) = 0.25;
uniform float bokeh_scale : hint_range(2.0, 24.0) = 9.0;
uniform float twinkle_speed : hint_range(0.0, 6.0) = 1.65;
uniform float rim_power : hint_range(0.5, 6.0) = 2.05;
uniform float rim_strength : hint_range(0.0, 4.0) = 1.25;
uniform float edge_strength : hint_range(0.0, 3.0) = 0.95;
uniform float edge_sharpness : hint_range(0.5, 8.0) = 2.1;
uniform float sheen_strength : hint_range(0.0, 2.0) = 0.42;
uniform float glint_strength : hint_range(0.0, 2.0) = 0.26;

group_uniforms animation;
uniform float sweep_speed : hint_range(0.0, 3.0) = 0.45;
uniform float sweep_strength : hint_range(0.0, 1.5) = 0.20;
uniform float pulse_speed : hint_range(0.0, 5.0) = 1.0;
uniform float pulse_amount : hint_range(0.0, 0.5) = 0.12;

group_uniforms base_blend;
uniform float base_blend_h : hint_range(0.0, 1.5) = 0.46;
uniform vec4 base_stone_color : source_color = vec4(0.46, 0.53, 0.62, 1.0);
uniform vec4 base_moss_color : source_color = vec4(0.36, 0.58, 0.42, 1.0);

group_uniforms mesh_textures;
uniform bool use_mesh_tex = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform float tex_normal_strength : hint_range(0.0, 2.0) = 0.80;
uniform float tex_crystal_sat_min : hint_range(0.0, 0.8) = 0.36;
uniform float tex_crystal_sat_max : hint_range(0.1, 1.0) = 0.54;
uniform float tex_tint_mix : hint_range(0.0, 1.0) = 0.12;
uniform bool tex_mask_crystal_only = true;
uniform float tex_force_crystal_y = -1.0;
uniform float stone_lift : hint_range(0.0, 0.3) = 0.05;

varying vec3 w_pos;
varying vec3 l_pos;
varying vec3 v_smooth_wn;
varying float v_seed;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	l_pos = VERTEX;
	v_smooth_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_seed = f1_hash12(floor(MODEL_MATRIX[3].xz * 2.0 + MODEL_MATRIX[3].y));
}

// Distance from point p to segment a-b.
float seg_dist(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
	return length(pa - ba * h);
}

vec2 rot2(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Smoothstep cel quantization.
float cel_quantize(float x, float steps, float smooth_w) {
	if (steps <= 0.5) {
		return clamp(x, 0.0, 1.0);
	}
	float s = clamp(x, 0.0, 0.9999) * steps;
	float fl = floor(s);
	float fr = fract(s);
	float t = smoothstep(0.5 - smooth_w, 0.5 + smooth_w, fr);
	return clamp((fl + t) / steps, 0.0, 1.0);
}

// Delicate stylized 6-pointed snowflake SDF centered at origin with radius R.
float snowflake_sdf(vec2 q, float r) {
	float dist_len = length(q);
	if (dist_len > r * 1.15) {
		return 0.0;
	}
	float ang = atan(q.y, q.x);
	float sector = 1.04719755; // PI / 3
	float a = mod(ang + sector * 0.5, sector) - sector * 0.5;
	vec2 rq = vec2(cos(a), abs(sin(a))) * dist_len;
	vec2 b_dir = vec2(0.5, 0.8660254);
	float d = seg_dist(rq, vec2(0.0), vec2(r, 0.0));
	d = min(d, seg_dist(rq, vec2(r * 0.44, 0.0), vec2(r * 0.44, 0.0) + b_dir * (r * 0.32)));
	d = min(d, seg_dist(rq, vec2(r * 0.72, 0.0), vec2(r * 0.72, 0.0) + b_dir * (r * 0.20)));
	float center_dot = smoothstep(r * 0.11, r * 0.02, dist_len);
	float arms = smoothstep(r * 0.072, r * 0.020, d);
	float halo = smoothstep(r * 0.18, r * 0.015, d) * 0.20;
	return clamp(max(max(arms, center_dot), halo), 0.0, 1.0);
}

// Parallaxed layer of delicate floating 6-pointed snowflakes (varied depth/opacity).
float snowflake_layer(vec2 p, float scale, float density, float seed, float time_v) {
	vec2 sp = p * scale;
	vec2 id = floor(sp);
	vec2 f = fract(sp) - 0.5;
	float acc = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 cid = id + g;
			float keep = f1_hash12(cid + seed * 9.7);
			if (keep > clamp(density * 0.56, 0.0, 0.88)) {
				continue;
			}
			vec2 rnd = f1_hash22(cid * 1.43 + seed);
			vec2 drift = vec2(sin(time_v * 0.55 + keep * 12.0) * 0.06, 0.0);
			vec2 pos = g + (rnd - 0.5) * 0.56 + drift;
			vec2 q = f - pos;
			float r = mix(0.16, 0.28, f1_hash12(cid + seed + 7.1));
			float spin = rnd.x * 6.283 + time_v * (0.28 + rnd.y * 0.22) * (keep > 0.5 ? 1.0 : -1.0);
			float depth_fade = mix(0.45, 0.96, f1_hash12(cid + seed + 15.3));
			float tw = 0.78 + 0.22 * sin(time_v * twinkle_speed * 0.9 + keep * 19.3);
			acc = max(acc, snowflake_sdf(rot2(q, spin), r) * tw * depth_fade);
		}
	}
	return acc;
}

// Crisp anime 4-point twinkling star / frost diamond sparkle layer.
float star4_layer(vec2 p, float scale, float density, float seed, float time_v) {
	vec2 sp = p * scale;
	vec2 id = floor(sp);
	vec2 f = fract(sp) - 0.5;
	float acc = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 cid = id + g;
			float keep = f1_hash12(cid + seed * 5.9);
			if (keep > clamp(density * 0.58, 0.0, 0.92)) {
				continue;
			}
			vec2 rnd = f1_hash22(cid * 1.71 + seed);
			vec2 pos = g + (rnd - 0.5) * 0.68;
			vec2 q = f - pos;
			float tw = 0.52 + 0.48 * pow(0.5 + 0.5 * sin(time_v * twinkle_speed + keep * 31.4 + rnd.y * 6.28), 2.0);
			float sz = mix(0.08, 0.21, f1_hash12(cid + seed + 13.7)) * (0.65 + 0.35 * tw);
			// Pinched 4-point star (arms along X and Y + tiny bright center core).
			float ax = abs(q.x);
			float ay = abs(q.y);
			float arm_x = smoothstep(sz * 0.22, 0.0, ay) * smoothstep(sz, 0.0, ax);
			float arm_y = smoothstep(sz * 0.22, 0.0, ax) * smoothstep(sz, 0.0, ay);
			float core = smoothstep(sz * 0.32, 0.0, length(q));
			acc += clamp(max(max(arm_x, arm_y), core * 1.15), 0.0, 1.2) * tw;
		}
	}
	return clamp(acc, 0.0, 1.6);
}

// Delicate translucent dew / mana orbs (soft glowing sphere, whisper-thin rim, tiny pinpoint sheen — zero eyeball look!).
float bubble_layer(vec2 p, float scale, float density, float seed, float time_v) {
	vec2 sp = p * scale;
	vec2 id = floor(sp);
	vec2 f = fract(sp) - 0.5;
	float acc = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 cid = id + g;
			float keep = f1_hash12(cid + seed * 6.3);
			if (keep > clamp(density * 0.58, 0.0, 0.86)) {
				continue;
			}
			vec2 rnd = f1_hash22(cid * 1.27 + seed);
			vec2 sway = vec2(sin(time_v * 0.8 + keep * 14.0) * 0.05, 0.0);
			vec2 pos = g + (rnd - 0.5) * 0.58 + sway;
			vec2 q = f - pos;
			float d = length(q);
			float r = mix(0.075, 0.165, f1_hash12(cid + seed + 22.4));
			float orb_glow = smoothstep(r * 1.35, r * 0.08, d) * 0.42;
			float rim = smoothstep(r * 0.14, r * 0.02, abs(d - r)) * 0.28;
			float hi = smoothstep(r * 0.24, r * 0.04, length(q - vec2(-r * 0.30, r * 0.30))) * 0.72;
			float tw = 0.72 + 0.28 * sin(time_v * twinkle_speed * 0.7 + keep * 21.0);
			acc = max(acc, clamp((orb_glow + rim + hi) * tw, 0.0, 1.0));
		}
	}
	return acc;
}

// Rising graphic anime ember diamonds & glowing sparks (crimson_fracture).
float diamond_ember_layer(vec2 p, float scale, float density, float seed, float time_v) {
	vec2 sp = p * scale;
	vec2 id = floor(sp);
	vec2 f = fract(sp) - 0.5;
	float acc = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 cid = id + g;
			float keep = f1_hash12(cid + seed * 8.1);
			if (keep > clamp(density * 0.62, 0.0, 0.92)) {
				continue;
			}
			vec2 rnd = f1_hash22(cid * 1.53 + seed);
			vec2 pos = g + (rnd - 0.5) * 0.62 + vec2(sin(time_v * 1.1 + keep * 15.0) * 0.04, 0.0);
			vec2 q = f - pos;
			float tw = 0.65 + 0.35 * sin(time_v * twinkle_speed * 1.2 + keep * 24.0);
			float r = mix(0.08, 0.21, f1_hash12(cid + seed + 9.4));
			// Elongated vertical graphic diamond (crisp rhombus + soft warm halo).
			float dm = abs(q.x) * 1.55 + abs(q.y) * 0.85;
			float core = smoothstep(r * 0.92, r * 0.28, dm);
			float halo = smoothstep(r * 2.1, r * 0.25, dm) * 0.28;
			acc = max(acc, clamp((core + halo) * tw, 0.0, 1.25));
		}
	}
	return acc;
}

// Parallaxed starfield / circular bokeh dot layer (violet_starfield gold standard).
vec2 star_bokeh_layer(vec2 p, float scale, float density, float seed, float time_v) {
	vec2 sp = p * scale;
	vec2 id = floor(sp);
	vec2 f = fract(sp) - 0.5;
	float sharp_acc = 0.0;
	float halo_acc = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 cid = id + g;
			float keep = f1_hash12(cid + seed * 7.3);
			if (keep > clamp(density * 0.64, 0.0, 0.96)) {
				continue;
			}
			vec2 rnd = f1_hash22(cid * 1.31 + seed);
			vec2 pos = g + (rnd - 0.5) * 0.78;
			float d = length(f - pos);
			float sz = mix(0.052, 0.17, pow(f1_hash12(cid + seed + 19.7), 2.1));
			float tw = 0.66 + 0.34 * sin(time_v * twinkle_speed + keep * 25.13 + rnd.x * 6.28);
			float pin = smoothstep(sz * 0.60, 0.0, d);
			float halo = smoothstep(sz * 2.25, sz * 0.16, d);
			sharp_acc += pin * tw;
			halo_acc += halo * tw * (0.42 + 0.58 * smoothstep(0.55, 1.0, keep));
		}
	}
	return vec2(clamp(sharp_acc, 0.0, 1.6), clamp(halo_acc, 0.0, 1.3));
}

// Optional legacy Voronoi edge helper (only runs when crack_strength > 0.001).
vec2 voronoi_f1_edge(vec2 x) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	float md1 = 8.0;
	float md2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = f1_hash22(n + g);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < md1) {
				md2 = md1;
				md1 = d;
			} else if (d < md2) {
				md2 = d;
			}
		}
	}
	return vec2(sqrt(md1), sqrt(md2) - sqrt(md1));
}

vec2 triplanar_uv(vec3 lp, vec3 ln) {
	vec3 an = abs(ln);
	if (an.x > an.y && an.x > an.z) {
		return lp.zy;
	} else if (an.y > an.z) {
		return lp.xz;
	}
	return lp.xy;
}

vec2 triplanar_dir(vec3 ld, vec3 ln) {
	vec3 an = abs(ln);
	if (an.x > an.y && an.x > an.z) {
		return ld.zy;
	} else if (an.y > an.z) {
		return ld.xz;
	}
	return ld.xy;
}

void fragment() {
	vec3 fn = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(fn, VIEW) < 0.0) { fn = -fn; }
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(fn, 0.0)).xyz);
	vec3 ln = normalize(transpose(mat3(MODEL_MATRIX)) * wn);

	// Optional baked mesh texture path (stone pedestal + metallic gold trim + crystal shards).
	float crystal_mask = 1.0;
	vec3 tex_alb = vec3(1.0);
	vec3 tex_nrm_map = vec3(0.5, 0.5, 1.0);
	float is_gold = 0.0;
	if (use_mesh_tex) {
		tex_alb = texture(albedo_tex, UV).rgb;
		tex_nrm_map = texture(normal_tex, UV).rgb;
		if (tex_mask_crystal_only) {
			float cmax = max(tex_alb.r, max(tex_alb.g, tex_alb.b));
			float cmin = min(tex_alb.r, min(tex_alb.g, tex_alb.b));
			float sat = cmax > 0.001 ? (cmax - cmin) / cmax : 0.0;
			is_gold = smoothstep(0.05, 0.14, tex_alb.r - tex_alb.b) * smoothstep(0.02, 0.10, tex_alb.g - tex_alb.b);
			float purple_match = smoothstep(0.18, 0.42, tex_alb.b) * smoothstep(0.06, 0.24, min(tex_alb.r, tex_alb.b) - tex_alb.g * 0.85);
			float cyan_match = smoothstep(0.28, 0.52, tex_alb.b) * smoothstep(0.08, 0.25, tex_alb.b - tex_alb.r);
			float hue_ok = max(purple_match, cyan_match);
			float rune_core = smoothstep(0.80, 0.94, cmax) * smoothstep(0.58, 0.82, tex_alb.b) * (1.0 - is_gold) * (1.0 - smoothstep(0.12, 0.30, tex_alb.r - tex_alb.b));
			float h_gate = height_offset > 0.01 ? smoothstep(height_offset - 0.18, height_offset + 0.05, l_pos.y) : 1.0;
			float masked = smoothstep(tex_crystal_sat_min, tex_crystal_sat_max, sat) * (1.0 - is_gold) * hue_ok;
			crystal_mask = clamp(max(masked, rune_core * 0.85) * mix(0.92, 1.0, h_gate), 0.0, 1.0);
			if (tex_force_crystal_y > 0.0) {
				crystal_mask = max(crystal_mask, smoothstep(tex_force_crystal_y - 0.14, tex_force_crystal_y + 0.12, l_pos.y));
			}
			crystal_mask = smoothstep(0.18, 0.62, crystal_mask);
		}
	}

	if (use_mesh_tex) {
		NORMAL = normalize(mix(NORMAL, fn, crystal_mask * 0.92));
		NORMAL_MAP = tex_nrm_map;
		NORMAL_MAP_DEPTH = mix(tex_normal_strength, tex_normal_strength * 0.18, crystal_mask);
	} else {
		NORMAL = fn;
	}

	// Continuous stipple-free facet variation hash (NO floor() boundaries).
	float fid = 0.5 + 0.5 * sin(dot(ln, vec3(11.3, 19.7, 14.1)) + v_seed * 13.7);
	float ndv = clamp(dot(fn, VIEW), 0.0, 1.0);
	float fres = pow(1.0 - ndv, rim_power);

	float hgt = height_m > 0.0 ? clamp((l_pos.y - height_offset) / height_m, 0.0, 1.0) : 0.5;
	float h_curve = pow(hgt, grad_power);

	// Seamless local-space refracted ray for clean internal parallax.
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
	vec3 l_view = normalize(transpose(mat3(MODEL_MATRIX)) * vw);
	vec3 l_refr = normalize(mix(l_view, -ln, 0.34));

	vec2 base_uv = triplanar_uv(l_pos, ln);
	vec2 p_dir = triplanar_dir(l_refr, ln);
	vec2 uv_near = base_uv + p_dir * (parallax_depth * 0.18);
	vec2 uv_mid = base_uv + p_dir * (parallax_depth * 0.42);
	vec2 uv_deep = base_uv + p_dir * (parallax_depth * 0.80);

	// 1. Soft painterly inner cloud wash (smooth low-frequency Ghibli glow, zero gritty noise).
	vec2 c_drift1 = vec2(TIME * 0.014, -TIME * 0.008);
	vec2 c_drift2 = vec2(-TIME * 0.010, TIME * 0.015);
	float cl1 = texture(noise_tex, uv_mid * (cloud_scale * 0.55) + c_drift1).r;
	float cl2 = texture(noise_tex, uv_deep * (cloud_scale * 0.38) + c_drift2 + vec2(0.37, 0.61)).g;
	float cloud_raw = cl1 * 0.56 + cl2 * 0.50;
	float cloud_soft = smoothstep(0.34, 0.82, cloud_raw) * cloud_strength;
	float cloud_depth_dim = mix(1.0 - cloud_strength * 0.18, 1.0, smoothstep(0.18, 0.62, cloud_raw));

	// 2. Stylized painted diagonal light ribbons (clean graphic sheen bands).
	float ribbon = 0.0;
	if (ribbon_strength > 0.001) {
		float rb1 = sin((uv_mid.x * 3.1 + uv_mid.y * 2.2) - TIME * motif_speed * 0.55 + v_seed * 6.28);
		float rb2 = sin((uv_deep.x * 2.0 - uv_deep.y * 1.4) + TIME * motif_speed * 0.35 + v_seed * 3.14);
		ribbon = (smoothstep(0.58, 0.90, rb1) * 0.65 + smoothstep(0.68, 0.94, rb2) * 0.45) * ribbon_strength;
	}

	// 3. Optional legacy hairline cracks (disabled by default: crack_strength = 0.0).
	float cracks = 0.0;
	if (crack_strength > 0.001) {
		vec2 v1 = voronoi_f1_edge(uv_mid * crack_scale);
		cracks = exp(-v1.y * crack_sharpness * 1.8) * crack_strength * 0.45;
	}

	// 4. Stylized floating parallax motif engine (`motif_mode`).
	float motif_add = 0.0;
	float star_add = 0.0;
	float bokeh_add = 0.0;
	if (motif_mode == 0) {
		// Galaxy stars & soft circular bokeh orbs (violet_starfield gold standard).
		vec2 sb1 = star_bokeh_layer(uv_near, bokeh_scale * 1.28, sparkle_density, 3.1 + v_seed, TIME);
		vec2 sb2 = star_bokeh_layer(uv_mid + vec2(1.4, 2.3), bokeh_scale * 0.80, sparkle_density * 0.94, 11.7 + v_seed, TIME * 0.85);
		vec2 sb3 = star_bokeh_layer(uv_deep + vec2(4.1, 0.9), bokeh_scale * 0.52, sparkle_density * 0.76, 23.4 + v_seed, TIME * 0.65);
		vec2 sb = sb1 * vec2(1.05, 0.52) + sb2 * vec2(0.76, 0.92) + sb3 * vec2(0.45, 0.78);
		star_add = sb.x * 1.18 * sparkle_strength;
		bokeh_add = sb.y * bokeh_amount * 0.68 * sparkle_strength;
	} else if (motif_mode == 1) {
		// Crisp 6-pointed parallax snowflakes drifting slowly + twinkling 4-point frost glints.
		vec2 sf_drift1 = vec2(0.0, -TIME * motif_speed * 0.14);
		vec2 sf_drift2 = vec2(0.0, -TIME * motif_speed * 0.09);
		float sf1 = snowflake_layer(uv_near + sf_drift1, motif_scale, motif_density, 2.3 + v_seed, TIME);
		float sf2 = snowflake_layer(uv_mid + sf_drift2 + vec2(0.7, 1.3), motif_scale * 0.74, motif_density * 0.85, 8.9 + v_seed, TIME);
		motif_add = max(sf1, sf2 * 0.72) * motif_strength;
		float st1 = star4_layer(uv_near + vec2(2.1, 0.4), bokeh_scale * 0.85, sparkle_density, 4.7 + v_seed, TIME);
		float st2 = star4_layer(uv_mid + vec2(0.8, 3.2), bokeh_scale * 0.58, sparkle_density * 0.78, 15.1 + v_seed, TIME * 0.85);
		star_add = (st1 + st2 * 0.65) * sparkle_strength;
	} else if (motif_mode == 2) {
		// Floating translucent rounded dew/bubble orbs + gentle 4-point diamond sparkles.
		vec2 b_drift1 = vec2(0.0, -TIME * motif_speed * 0.18);
		vec2 b_drift2 = vec2(0.0, -TIME * motif_speed * 0.12);
		float b1 = bubble_layer(uv_near + b_drift1, motif_scale, motif_density, 3.7 + v_seed, TIME);
		float b2 = bubble_layer(uv_mid + b_drift2 + vec2(1.5, 0.9), motif_scale * 0.72, motif_density * 0.80, 12.4 + v_seed, TIME);
		motif_add = max(b1, b2 * 0.65) * motif_strength;
		float st = star4_layer(uv_near + vec2(0.6, 1.8), bokeh_scale * 0.72, sparkle_density, 9.2 + v_seed, TIME);
		star_add = st * sparkle_strength;
	} else if (motif_mode == 3) {
		// Rising graphic ember diamonds & crisp warm spark streaks (zero hotspot dot!).
		vec2 e_drift1 = vec2(0.0, -TIME * motif_speed * 0.36);
		vec2 e_drift2 = vec2(0.0, -TIME * motif_speed * 0.24);
		float e1 = diamond_ember_layer(uv_near + e_drift1, motif_scale, motif_density, 5.1 + v_seed, TIME);
		float e2 = diamond_ember_layer(uv_mid + e_drift2 + vec2(1.2, 0.5), motif_scale * 0.78, motif_density * 0.82, 14.8 + v_seed, TIME);
		motif_add = max(e1, e2 * 0.72) * motif_strength;
		float st = star4_layer(uv_near + e_drift1 * 0.6 + vec2(2.3, 0.7), bokeh_scale * 0.70, sparkle_density, 7.6 + v_seed, TIME);
		star_add = st * sparkle_strength;
	} else {
		// Teal-Azure-Violet (style_root_island.png): dreamy aqua bubbles + twinkling 4-point stars + painted ribbons.
		vec2 a_drift = vec2(0.0, -TIME * motif_speed * 0.14);
		float b1 = bubble_layer(uv_mid + a_drift, motif_scale, motif_density, 6.2 + v_seed, TIME);
		motif_add = b1 * motif_strength;
		float st1 = star4_layer(uv_near + vec2(1.1, 0.5), bokeh_scale * 0.76, sparkle_density, 4.1 + v_seed, TIME);
		float st2 = star4_layer(uv_mid + vec2(2.7, 1.9), bokeh_scale * 0.54, sparkle_density * 0.72, 17.3 + v_seed, TIME * 0.9);
		star_add = (st1 + st2 * 0.62) * sparkle_strength;
	}

	// 5. Crisp anime/Ghibli cel facet lighting.
	vec3 key_dir = normalize(vec3(0.46, 0.68, 0.56));
	float key_ndotl = clamp(dot(wn, key_dir) * 0.5 + 0.5, 0.0, 1.0);
	float cel_key = cel_quantize(key_ndotl, cel_steps, cel_smoothness);
	float facet_var = mix(1.0 - facet_strength * 0.36, 1.0 + facet_strength * 0.24, fid);
	float lit_val = clamp(mix(shadow_floor, 1.0, cel_key) * facet_var, shadow_floor * 0.7, 1.12);

	vec3 ramp = mix(deep_color.rgb, mid_color.rgb, smoothstep(0.05, 0.56, h_curve));
	ramp = mix(ramp, bright_color.rgb, smoothstep(0.48, 0.98, h_curve));
	if (use_mesh_tex && tex_tint_mix > 0.001) {
		ramp = mix(ramp, ramp * mix(vec3(1.0), tex_alb * 1.12, 0.5), tex_tint_mix);
	}

	// Soft localized core glow (never washes out the crystal).
	float sss_view = pow(clamp(dot(-l_view, ln) * 0.5 + 0.5, 0.0, 1.0), 2.2);
	float sss_core = (0.20 + 0.80 * sss_view) * (0.26 + 0.74 * h_curve) * sss_strength;

	vec3 body = ramp * lit_val * cloud_depth_dim;
	body = mix(body, cloud_color.rgb * (0.50 + 0.50 * lit_val), clamp(cloud_soft * 0.45, 0.0, 0.52));
	body += core_color.rgb * (sss_core * 0.22 + pow(h_curve, 1.7) * tip_boost * 0.34);
	// Soft painted light ribbons glide gently inside the crystal facets.
	body += mix(core_color.rgb, spec_color.rgb, 0.45) * ribbon * 0.26;

	// Animated gentle upward shimmer band.
	if (sweep_strength > 0.001 && sweep_speed > 0.001) {
		float sw_pos = fract(hgt * 0.92 - TIME * sweep_speed * 0.34 + v_seed);
		float sweep_wave = exp(-pow((sw_pos - 0.5) * 4.4, 2.0)) * sweep_strength;
		body += mix(core_color.rgb, spec_color.rgb, 0.38) * sweep_wave * 0.24;
	}

	// 6. Clean stipple-free painted bevel/crease edge highlights.
	float n_diff = length(wn - v_smooth_wn);
	float edge_raw = max(n_diff * 2.25, pow(1.0 - ndv, 3.0) * edge_sharpness * 0.36);
	float edge_mask = smoothstep(0.28, 0.76, edge_raw);
	edge_mask = clamp(max(edge_mask, pow(1.0 - ndv, 3.6) * 0.60), 0.0, 1.0);
	vec3 edge_col_grad = mix(edge_color.rgb, edge_top_color.rgb, smoothstep(0.12, 0.92, h_curve));

	// 6.5. Glossy stylized anime glass reflection (cel sky-bounce + crisp diagonal window-sheen stripes — NO round dot blob!).
	vec3 refl_v = reflect(-VIEW, fn);
	vec3 refl_w = normalize((INV_VIEW_MATRIX * vec4(refl_v, 0.0)).xyz);
	float sky_t = smoothstep(-0.18, 0.72, refl_w.y);
	// Two clean cel-styled reflection stripes (feels like a polished anime crystal catching skylight & side bounce).
	float band_a = smoothstep(0.56, 0.62, refl_w.y + refl_w.x * 0.28) * (1.0 - smoothstep(0.74, 0.80, refl_w.y + refl_w.x * 0.28));
	float band_b = smoothstep(-0.08, -0.02, refl_w.y - refl_w.z * 0.35) * (1.0 - smoothstep(0.04, 0.10, refl_w.y - refl_w.z * 0.35));
	float env_fres = mix(0.24, 1.0, pow(1.0 - ndv, 1.65));
	vec3 sky_refl_col = mix(bright_color.rgb * 0.55, mix(spec_color.rgb, edge_top_color.rgb, 0.35), sky_t);
	vec3 glass_refl = (sky_refl_col * (0.28 + 0.34 * sky_t) + spec_color.rgb * (band_a * 0.62 + band_b * 0.36)) * env_fres * glass_reflect_strength;

	// 6.6. Sorting-safe screen-space crystalline refraction (shows real floor/wall/moss gently refracted through crystal!).
	vec2 ref_uv = clamp(SCREEN_UV + fn.xy * refract_offset * (0.45 + 0.55 * fres), vec2(0.002), vec2(0.998));
	vec3 bg_sample = textureLod(screen_tex, ref_uv, 1.5).rgb;
	vec3 refract_tint = mix(deep_color.rgb * 0.45 + mid_color.rgb * 0.75, bright_color.rgb * 1.15, 0.38 + 0.45 * h_curve);
	vec3 refracted_col = bg_sample * refract_tint * 1.65;
	float refr_mask = refract_amount * (0.58 + 0.42 * (1.0 - h_curve * 0.35)) * (1.0 - pow(1.0 - ndv, 3.0) * 0.45);
	body = mix(body, refracted_col, clamp(refr_mask, 0.0, 0.55));

	// 7. Wide soft painterly sheen (complements cel glass reflection without harsh red/white Phong orb!).
	vec3 half_v = normalize(VIEW + normalize((VIEW_MATRIX * vec4(key_dir, 0.0)).xyz));
	float sheen_dot = clamp(dot(fn, half_v), 0.0, 1.0);
	float soft_sheen = smoothstep(0.68, 0.90, sheen_dot) * sheen_strength * 0.24;
	float gl_phase = fract(fid * 17.3 + dot(vw, vec3(0.65, 1.25, 0.45)) * 1.9 + TIME * 0.05);
	float gl_band = (step(0.92, gl_phase) * 0.36 + step(0.97, gl_phase) * 0.48) * glint_strength;

	float pulse = 1.0 - pulse_amount * 0.5 + pulse_amount * 0.5 * (0.5 + 0.5 * sin(TIME * pulse_speed + v_seed * 6.283 + l_pos.y * 1.6));

	vec3 spark_col = mix(core_color.rgb, glint_color.rgb, 0.68);
	// Humble peak-only bloom lift: pushes ONLY tips, crisp rims/bevels, and floating motifs/sparkles
	// clearly above Floor1Env's glow_hdr_threshold (1.15) under SOFTLIGHT glow (0.35) + AgX (tonemap_white=6.0).
	float tip_bloom = pow(h_curve, 2.3) * (0.36 + 0.48 * sss_view) * bloom_boost;
	vec3 rim_edge_glow = (rim_color.rgb * fres * rim_strength + edge_col_grad * edge_mask * edge_strength) * (1.0 + bloom_boost * 0.58);
	vec3 motif_spark_glow = (motif_color.rgb * motif_add + spark_col * (star_add + bokeh_add)) * (1.0 + bloom_boost * 0.72);
	vec3 crys_em = (
		body * energy
		+ core_color.rgb * tip_bloom
		+ glass_refl
		+ crack_color.rgb * cracks
		+ rim_edge_glow
		+ spec_color.rgb * soft_sheen
		+ glint_color.rgb * gl_band * max(energy * 0.28, 0.14)
		+ motif_spark_glow
	) * pulse;

	// Painterly satin albedo keeps crystals rich & eliminates harsh point-light specular blobs!
	vec3 crys_alb = mix(deep_color.rgb * 0.85, mid_color.rgb * 0.92, h_curve * 0.45) * albedo_scale;

	// 8. Mossy stone collar base blend (for floor-seated crystal clusters).
	float base_mask = 0.0;
	vec3 stone_col = base_stone_color.rgb;
	if (base_blend_h > 0.001) {
		float base_n = texture(noise_tex, w_pos.xz * 2.4).r;
		float base_n2 = texture(noise_tex, l_pos.xz * 3.1).g;
		base_mask = 1.0 - smoothstep(base_blend_h * 0.45, max(base_blend_h, 0.05), l_pos.y + (base_n2 - 0.5) * 0.12);
		base_mask = clamp(base_mask, 0.0, 1.0);
		float moss_top = smoothstep(0.35, 0.82, wn.y) * smoothstep(0.34, 0.72, base_n);
		// Soft rounded rock with moss cushions, in the light of the crystals above it (no black facets, no dark ring).
		vec3 soft_n = normalize((VIEW_MATRIX * vec4(v_smooth_wn, 0.0)).xyz);
		NORMAL = normalize(mix(NORMAL, dot(soft_n, VIEW) < 0.0 ? -soft_n : soft_n, base_mask * 0.75));
		moss_top = smoothstep(0.45, 0.60, wn.y) * smoothstep(0.40, 0.58, base_n);
		stone_col = mix(base_stone_color.rgb * (0.94 + 0.10 * fid), base_moss_color.rgb * (0.92 + 0.16 * base_n), moss_top * 0.85);
		stone_col = mix(stone_col, bright_color.rgb, 0.22 * smoothstep(base_blend_h * 0.25, base_blend_h * 0.75, l_pos.y));
		stone_col *= mix(0.82, 1.0, smoothstep(0.0, 0.20, w_pos.y));
	}

	if (use_mesh_tex && tex_mask_crystal_only) {
		float cmax = max(tex_alb.r, max(tex_alb.g, tex_alb.b));
		vec3 ped_alb = tex_alb * mix(vec3(0.92, 0.96, 1.02), vec3(1.06, 0.98, 0.84), is_gold);
		float ped_rough = mix(0.86, 0.34, is_gold);
		float ped_metal = mix(0.02, 0.72, is_gold);

		ALBEDO = mix(ped_alb, crys_alb, crystal_mask);
		ROUGHNESS = mix(ped_rough, crys_roughness, crystal_mask);
		SPECULAR = mix(mix(0.28, 0.65, is_gold), crys_specular, crystal_mask);
		METALLIC = mix(ped_metal, 0.0, crystal_mask);
		CLEARCOAT = mix(0.0, clearcoat_val, crystal_mask);
		CLEARCOAT_ROUGHNESS = mix(0.5, 0.10, crystal_mask);

		vec3 em = crys_em * crystal_mask;
		float peak = max(em.r, max(em.g, em.b));
		if (peak > max_hdr) {
			em *= max_hdr / peak;
		}
		EMISSION = em + ped_alb * stone_lift * (1.0 - crystal_mask) * (0.45 + 0.55 * cmax);
	} else {
		float em_fade = 1.0 - smoothstep(0.18, 0.75, base_mask);
		ALBEDO = mix(crys_alb, stone_col, smoothstep(0.0, 0.35, base_mask));
		ROUGHNESS = mix(crys_roughness, 0.88, base_mask);
		SPECULAR = mix(crys_specular, 0.24, base_mask);
		METALLIC = 0.0;
		CLEARCOAT = clearcoat_val * em_fade;
		CLEARCOAT_ROUGHNESS = mix(0.5, 0.10, em_fade);
		vec3 em = crys_em * em_fade;
		float peak = max(em.r, max(em.g, em.b));
		if (peak > max_hdr) {
			em *= max_hdr / peak;
		}
		EMISSION = em + stone_col * 0.13 * base_mask;
	}
	float ink = smoothstep(0.68, 0.96, 1.0 - ndv) * 0.28;
	ALBEDO = mix(ALBEDO, ALBEDO * vec3(0.44, 0.56, 0.74), ink);
	float top_w = smoothstep(-0.1, 0.8, wn.y);
	EMISSION += ALBEDO * vec3(0.60, 0.88, 1.0) * pow(1.0 - ndv, 2.8) * top_w * 0.14;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float wrap = clamp((nl + 0.44) / 1.44, 0.0, 1.0);
	wrap = wrap * wrap * (3.0 - 2.0 * wrap);
	vec3 cool = mix(vec3(0.42, 0.84, 1.0), vec3(1.0), smoothstep(0.05, 0.65, wrap));
	vec3 lc = LIGHT_COLOR / (vec3(1.0) + LIGHT_COLOR * 0.20);
	float gloss = 1.0 - ROUGHNESS;
	vec3 back = pow(clamp(dot(-NORMAL, LIGHT) * 0.5 + 0.5, 0.0, 1.0), 2.0) * 0.45 * vec3(0.45, 0.94, 1.0) * gloss;
	DIFFUSE_LIGHT += lc * ATTENUATION * ((0.18 + 0.82 * wrap) * cool + back) * 1.38 / PI;
	vec3 h = normalize(VIEW + LIGHT);
	float sp = pow(max(dot(NORMAL, h), 0.0), mix(12.0, 220.0, gloss * gloss)) * gloss * step(0.0, nl);
	SPECULAR_LIGHT += lc * ATTENUATION * smoothstep(0.30, 0.46, sp) * 0.52;
}
