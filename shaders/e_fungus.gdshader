shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
// Stratum E painted fungus: trunks, gilled funnels, caps, shelf brackets, roots. All colour and grain come from the
// painted sheets in textures/stratum_e/; the shader only lights them: warm light through thin flesh (COLOR.b), living
// glow between the gills, painted moss on low / upward faces (COLOR.g), cool rim light. Bright painted spots can glow.
// Mushrooms are one organism: `part` says where on it a surface sits, the sheets give strokes and folds, and the colour
// comes from one species ramp that runs from foot over stem and gill rim to crown without a break at the seams.
#include "res://shaders/e_common.gdshaderinc"
global uniform vec3 depths_fill;      // 1 on floors 1-5, the deep shade on floors 6-10 (fungal_light.gd)
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float saturation : hint_range(0.0, 2.0) = 1.0;
uniform vec2 uv_scale = vec2(1.0);
uniform float normal_depth : hint_range(0.0, 2.0) = 0.7;
uniform float roughness : hint_range(0.0, 1.0) = 0.82;
uniform float moss_amount : hint_range(0.0, 2.0) = 1.0;
uniform vec4 moss_tint : source_color = vec4(1.00, 0.86, 0.60, 1.0);
uniform vec4 bleed_color : source_color = vec4(1.0, 0.62, 0.50, 1.0);
uniform float bleed : hint_range(0.0, 2.0) = 0.5;
uniform vec4 glow_color : source_color = vec4(0.35, 1.0, 0.78, 1.0);
uniform float glow : hint_range(0.0, 6.0) = 0.0;       // breathes outward along UV.y (gills)
uniform float spot_glow : hint_range(0.0, 6.0) = 0.0;  // the painting's own mint and rose spots shine (creature caps)
uniform vec4 glow_rim : source_color = vec4(1.0, 0.5, 0.74, 0.0);   // gills: second colour toward the lip, a = how much
uniform float shine = 1.0;               // share of the glow this species shows
uniform float creature = 0.0;            // 1: keeps its own light in the dark, so enemies stay readable
uniform float gain = 1.0;                // HDR level of the environment in use, set by FungalMats
uniform vec4 rim_color : source_color = vec4(0.62, 0.86, 0.82, 1.0);
uniform float rim : hint_range(0.0, 2.0) = 0.30;
uniform vec4 hemi_sky : source_color = vec4(0.54, 0.62, 0.62, 1.0);
uniform vec4 hemi_ground : source_color = vec4(0.42, 0.36, 0.30, 1.0);
uniform float hemi_gain : hint_range(0.0, 1.5) = 0.30;
uniform int part = 0;                    // 0 plain paint, 1 stem (COLOR.a foot to neck), 2 gills, 3 cap, 4 whole mushroom (COLOR.a)
uniform vec3 sheet_mean = vec3(1.0);     // mean linear colour of the sheet (caps: of the skin between the spots)
uniform float hue_keep : hint_range(0.0, 1.0) = 0.35;  // how much of the sheet's own hues stays in the species colour
uniform vec4 sp_foot : source_color = vec4(1.0);
uniform vec4 sp_stem : source_color = vec4(1.0);
uniform vec4 sp_rim : source_color = vec4(1.0);
uniform vec4 sp_cap : source_color = vec4(1.0);
uniform vec4 sp_spot : source_color = vec4(1.0);
uniform float near_fade : hint_range(0.0, 6.0) = 0.0;  // crowns dissolve this close (m) to the camera
uniform float root_warp : hint_range(0.0, 2.0) = 0.0;  // world-space organic vertex warp (wall roots only)
uniform float bark_noise : hint_range(0.0, 2.0) = 0.0; // world-space macro bark value, tint, UV offset and moss patches
varying vec3 w_pos;
varying vec3 w_nrm;
varying vec2 v_inst_uv;

float e_hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float e_vnoise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(e_hash31(i + vec3(0.0, 0.0, 0.0)), e_hash31(i + vec3(1.0, 0.0, 0.0)), u.x),
			mix(e_hash31(i + vec3(0.0, 1.0, 0.0)), e_hash31(i + vec3(1.0, 1.0, 0.0)), u.x), u.y),
		mix(mix(e_hash31(i + vec3(0.0, 0.0, 1.0)), e_hash31(i + vec3(1.0, 0.0, 1.0)), u.x),
			mix(e_hash31(i + vec3(0.0, 1.0, 1.0)), e_hash31(i + vec3(1.0, 1.0, 1.0)), u.x), u.y),
		u.z);
}

// the same, closed in x after `per` cells (UV.x runs 0..1 round a trunk)
float e_vnoise3p(vec3 p, float per) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float x0 = mod(i.x, per);
	float x1 = mod(i.x + 1.0, per);
	return mix(
		mix(mix(e_hash31(vec3(x0, i.yz)), e_hash31(vec3(x1, i.yz)), u.x), mix(e_hash31(vec3(x0, i.y + 1.0, i.z)), e_hash31(vec3(x1, i.y + 1.0, i.z)), u.x), u.y),
		mix(mix(e_hash31(vec3(x0, i.y, i.z + 1.0)), e_hash31(vec3(x1, i.y, i.z + 1.0)), u.x), mix(e_hash31(vec3(x0, i.yz + 1.0)), e_hash31(vec3(x1, i.yz + 1.0)), u.x), u.y),
		u.z);
}

float e_fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 3; i++) {
		v += a * e_vnoise3(p);
		p = p * 2.07 + vec3(11.3, 7.1, 17.9);
		a *= 0.48;
	}
	return v;
}

void vertex() {
	vec3 w0 = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (root_warp > 0.0) {
		float h_mask = smoothstep(0.22, 1.15, w0.y);
		vec3 q1 = w0 * 0.62;
		vec3 q2 = w0 * 1.65 + vec3(13.7, 5.3, 29.1);
		float nx = (e_vnoise3(q1) - 0.5) * 1.45 + (e_vnoise3(q2) - 0.5) * 0.55;
		float ny = (e_vnoise3(q1 + vec3(7.1, 19.3, 3.7)) - 0.5) * 1.15 + (e_vnoise3(q2 + vec3(4.3, 11.9, 17.1)) - 0.5) * 0.45;
		float nz = (e_vnoise3(q1 + vec3(23.5, 2.9, 14.3)) - 0.5) * 0.85 + (e_vnoise3(q2 + vec3(9.7, 21.1, 6.3)) - 0.5) * 0.35;
		float wall_hug = mix(0.35, 1.0, smoothstep(0.55, 0.90, COLOR.r));
		VERTEX += vec3(nx * 0.145, ny * 0.085, nz * 0.036 * wall_hug) * root_warp * h_mask;
	}
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	vec3 inst_o = MODEL_MATRIX[3].xyz;
	v_inst_uv = vec2(e_hash31(inst_o * 0.37 + vec3(1.3, 2.7, 4.1)), e_hash31(inst_o * 0.53 + vec3(9.1, 3.3, 6.7)));
}

// h: 0 foot, 0.5 neck, 0.75 rim, 1 crown
vec3 organism(float h) {
	vec3 c = mix(sp_foot.rgb, sp_stem.rgb, smoothstep(0.0, 0.16, h));
	c = mix(c, sp_rim.rgb, smoothstep(0.20, 0.75, h));
	return mix(c, sp_cap.rgb, smoothstep(0.75, 1.0, h));
}

void fragment() {
	if (near_fade > 0.0) {
		float keep = smoothstep(near_fade * 0.55, near_fade, length(VERTEX));
		if (keep < 0.999 && keep <= fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))))) {
			discard;
		}
	}
	vec2 uv = UV * uv_scale;
	float bn = clamp(bark_noise, 0.0, 1.0);
	if (bn > 0.0) {
		float v_jit = (e_vnoise3(w_pos * 0.55) - 0.5) * 0.10;
		uv += v_inst_uv * bn + vec2(0.0, v_jit * bn);
	}
	vec3 paint = texture(albedo_tex, uv).rgb;
	vec3 col = paint * tint.rgb;
	float inner = 1.0;                   // 0 at the seams to the neighbouring part: tint, glow and strokes fade in from there
	if (part > 0) {
		float h = COLOR.a;
		if (part == 1) {
			h *= 0.5;
			inner = 1.0 - smoothstep(0.80, 1.0, COLOR.a);
		} else if (part == 2) {
			// glTF flips V on export: UV.y = 1 at the neck, 0 at the outer gill rim.
			float g_out = clamp(1.0 - UV.y, 0.0, 1.0);
			h = 0.5 + 0.25 * max(smoothstep(0.25, 0.70, COLOR.b), smoothstep(0.18, 0.95, g_out));
			inner = smoothstep(0.0, 0.30, g_out) * (1.0 - smoothstep(0.76, 0.96, g_out));
		} else if (part == 3) {
			inner = 1.0 - smoothstep(0.40, 0.98, COLOR.b);        // the skin colour runs right to the thin lip
			h = 0.75 + 0.25 * inner;
		}
		float seam_s = (part >= 1 && part <= 3) ? mix(0.10, 1.0, smoothstep(0.0, 0.38, inner)) : 1.0;
		vec3 stroke = paint / sheet_mean;
		stroke = mix(vec3(e_luma(stroke)), stroke, hue_keep);
		stroke = pow(max(stroke, vec3(0.0)), vec3(part == 2 ? 1.9 : 1.35));   // folds and gills need more depth than the sheet has
		stroke = mix(vec3(1.0), stroke, seam_s);
		col = organism(h) * stroke;
		if (part == 3) {
			col = mix(col, sp_spot.rgb * e_luma(paint) / 0.60, smoothstep(0.42, 0.56, e_luma(paint)) * smoothstep(0.0, 0.30, inner));
		}
		col *= mix(vec3(1.0), tint.rgb, inner);
	}
	float eff_moss_amount = moss_amount;
	float bark_crack = 0.0;
	float bark_damp = 0.0;
	if (bn > 0.0) {
		// Macro weathered value & warm-umber / cool-slate temperature patches (breaks uniform flat tan)
		float macro = e_fbm3(w_pos * 0.48);
		float detail = e_vnoise3(w_pos * 1.85 + vec3(5.2, 13.7, 8.9));
		float patch_v = clamp(macro * 0.62 + detail * 0.38, 0.0, 1.0);
		float val_mul = mix(0.62, 1.24, smoothstep(0.16, 0.84, patch_v));
		float temp_n = e_fbm3(w_pos * 0.36 + vec3(31.4, 9.2, 17.8));
		vec3 tint_shift = mix(vec3(1.14, 0.92, 0.78), vec3(0.80, 0.96, 1.04), smoothstep(0.22, 0.78, temp_n));
		// Anisotropic longitudinal bark crevices & knotted ridges flowing along UV.y + world grain
		float f1 = abs(e_vnoise3p(vec3(uv.x * 8.0 + macro * 1.4, uv.y * 2.1, w_pos.y * 0.65), 8.0) - 0.5) * 2.0;
		float f2 = abs(e_vnoise3p(vec3(uv.x * 16.0 - detail * 1.1, uv.y * 4.4, w_pos.x * 0.8 + w_pos.z * 0.8), 16.0) - 0.5) * 2.0;
		bark_crack = (1.0 - smoothstep(0.0, 0.24, f1)) * 0.65 + (1.0 - smoothstep(0.0, 0.18, f2)) * 0.35;
		float bark_ridge = smoothstep(0.62, 0.94, f1) * 0.16;
		// Subtle pale sage-teal lichen flecks on weathered bark knots (keeps painterly feel, never gritty)
		float lichen_mask = smoothstep(0.66, 0.84, e_fbm3(w_pos * 1.35 + vec3(14.1, 2.7, 23.4))) * smoothstep(0.25, 0.75, detail);
		vec3 bark_col = col * tint_shift * val_mul;
		bark_col *= (1.0 - bark_crack * 0.42 + bark_ridge);
		bark_col = mix(bark_col, bark_col * vec3(0.82, 1.16, 1.04) + vec3(0.03, 0.055, 0.045), lichen_mask * 0.42);
		col = mix(col, bark_col, bn);
		// Damp patches near lower roots & crevices vary roughness so bioluminescent lights catch subtle wet bark sheen
		bark_damp = clamp((1.0 - smoothstep(0.2, 3.2, w_pos.y)) * 0.55 + (1.0 - macro) * 0.45, 0.0, 1.0) * bn;
		float moss_macro = e_fbm3(w_pos * 0.58 + vec3(19.3, 4.1, 27.5));
		eff_moss_amount *= mix(1.0, mix(0.35, 1.75, smoothstep(0.20, 0.76, moss_macro)), bn);
	}
	col = e_sat(col, saturation);
	vec3 n = normalize(w_nrm);
	vec3 bw = abs(n);
	bw /= bw.x + bw.y + bw.z;
	vec3 moss = texture(moss_tex, w_pos.xz * 0.40).rgb * bw.y + texture(moss_tex, w_pos.xy * 0.40).rgb * bw.z + texture(moss_tex, w_pos.zy * 0.40).rgb * bw.x;
	// the painted moss' own light/dark strokes shape the edge of the mask
	float mv = COLOR.g * eff_moss_amount * (0.65 + 0.35 * n.y) + (e_luma(moss) / 0.30 - 1.0) * 0.34 - 0.50;
	float m = smoothstep(0.0, 0.08, mv);
	col *= 1.0 - 0.28 * smoothstep(-0.14, 0.0, mv) * (1.0 - m);
	col = mix(col, e_sat(moss * moss_tint.rgb, 0.50) * mix(0.72, 1.0, smoothstep(0.0, 0.30, mv)), m);
	float ao = COLOR.r * (1.0 - bark_crack * 0.25 * bn);
	float seam_mat = (part >= 1 && part <= 3) ? smoothstep(0.0, 0.35, inner) : 1.0;
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float ink = smoothstep(0.66, 0.95, 1.0 - ndv) * 0.28;
	ALBEDO = col * mix(mix(part == 2 ? 0.20 : 0.62, 0.44, bn), 1.0, ao);
	ALBEDO = mix(ALBEDO, ALBEDO * vec3(0.42, 0.56, 0.64), ink);
	float base_rough = mix(0.78, roughness, seam_mat);
	base_rough = mix(base_rough, mix(0.92, 0.58, bark_damp), bn);
	ROUGHNESS = mix(base_rough, 0.95, m);
	SPECULAR = mix(0.25, 0.42, bark_damp * (1.0 - m));
	NORMAL_MAP = texture(normal_tex, uv).xyz;
	NORMAL_MAP_DEPTH = normal_depth * mix(0.20, 1.0, seam_mat) * (1.0 - m * 0.7);
	AO = ao;
	AO_LIGHT_AFFECT = 0.25;
	float thin = COLOR.b * (1.0 - m);
	BACKLIGHT = bleed_color.rgb * thin * bleed;
	float fres = pow(1.0 - ndv, 3.0);
	float top_w = smoothstep(-0.10, 0.80, n.y);
	float eff_hemi = mix(0.30, hemi_gain, seam_mat);
	vec3 hemi = mix(hemi_ground.rgb, hemi_sky.rgb, n.y * 0.5 + 0.5) * eff_hemi * mix(depths_fill, vec3(1.0), creature);
	float breath = 0.75 + 0.25 * sin(TIME * 0.9 - UV.y * 5.0 + w_pos.x * 0.4 + w_pos.z * 0.3);
	float along = part == 2 ? inner : 0.35 + 0.65 * (1.0 - abs(UV.y * 2.0 - 1.0));
	float pmax = max(paint.r, max(paint.g, paint.b));
	float spot = smoothstep(0.22, 0.50, pmax) * smoothstep(0.10, 0.30, pmax - min(paint.r, min(paint.g, paint.b)));
	vec3 living = mix(glow_color.rgb, glow_rim.rgb, part == 2 ? glow_rim.a * smoothstep(0.45, 0.95, 1.0 - UV.y) : 0.0) * paint * glow * along;
	if (part == 2) {
		// The painted ridges catch light; the furrows should stay visible at peak glow.
		living *= mix(0.34, 1.12, smoothstep(0.58, 1.14, e_luma(paint) / e_luma(sheet_mean)));
	} else if (part == 3) {
		// The crown stays dark between its painted freckles and the thin translucent lip.
		float freckles = smoothstep(0.48, 0.64, e_luma(paint)) * smoothstep(0.0, 0.35, inner);
		float lip = smoothstep(0.55, 0.98, thin) * 0.30;
		living = glow_color.rgb * glow * (freckles + lip) * ao;
	} else if (part == 4) {              // glowcaps shine in their own colour: faint in the stem, strong under the cap
		living = col * glow * COLOR.b * (0.40 + 0.60 * ndv);
	}
	float eff_rim = mix(0.25, rim, seam_mat);
	vec3 eff_rim_col = mix(vec3(0.62, 0.86, 0.82), rim_color.rgb, seam_mat);
	EMISSION = col * hemi * mix(0.5, 1.0, ao)
		+ eff_rim_col * fres * eff_rim * (0.25 + 0.75 * thin) * ao * 0.35
		+ eff_rim_col * pow(1.0 - ndv, 2.8) * top_w * 0.22 * ao
		+ (living * shine + paint * spot * spot_glow) * breath * gain * (1.0 - m);
}
