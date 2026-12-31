shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Solid 3D volumetric Rift arena plants: ferns, flower carpets, tall seed grass, broad-leaf clumps,
// reeds, lily pads, glowing mushrooms, aloes, date-palm seedlings and desert bunchgrass.
// COLOR.r = shade ramp, COLOR.g = accent mask (petals/caps/blooms), COLOR.b = core/bark mask, COLOR.a = wind/bend weight.
// UV.x < 1.5 = leaf blade (midrib + tip highlight), UV.x >= 1.5 = solid stem/cap/center.
// UV2.x = leaf beat, UV2.y = bioluminescent glow mask.
// INSTANCE_CUSTOM = (hue_vary, wind_phase, accent_mix, scale_hint).
#include "res://shaders/slime_light.gdshaderinc"

global uniform vec3 depths_fill;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 col_deep : source_color = vec4(0.11, 0.26, 0.22, 1.0);
uniform vec4 col_mid : source_color = vec4(0.22, 0.46, 0.28, 1.0);
uniform vec4 col_light : source_color = vec4(0.52, 0.72, 0.36, 1.0);
uniform vec4 accent_a : source_color = vec4(0.95, 0.94, 0.88, 1.0);
uniform vec4 accent_b : source_color = vec4(0.96, 0.88, 0.56, 1.0);
uniform vec4 core_col : source_color = vec4(0.92, 0.70, 0.24, 1.0);
uniform vec4 glow_col : source_color = vec4(0.32, 0.94, 0.92, 1.0);
uniform float glow_strength : hint_range(0.0, 3.0) = 0.0;
uniform float light_gain : hint_range(0.0, 2.0) = 0.42;
uniform float self_glow : hint_range(0.0, 1.0) = 0.16;
uniform float through : hint_range(0.0, 2.0) = 0.95;
uniform float wind : hint_range(0.0, 0.35) = 0.095;
uniform float far_end = 90.0;
uniform float fade_near : hint_range(0.3, 3.0) = 0.90;
uniform vec3 player_world_pos = vec3(0.0, -9999.0, 0.0);
uniform float bend_radius = 1.15;
uniform float bend = 0.46;

varying vec3 v_nrm;
varying vec4 v_data;
varying float v_vary;
varying float v_accent_mix;
varying float v_glow;
varying float v_beat;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	float cam_d = length(CAMERA_POSITION_WORLD - foot);
	float shrink = 1.0 - smoothstep(far_end * 0.82, far_end, cam_d);
	vec3 pos = VERTEX * shrink;
	vec3 wp = (MODEL_MATRIX * vec4(pos, 1.0)).xyz;
	float w = COLOR.a * shrink;
	v_beat = (UV2.x + INSTANCE_CUSTOM.y) * 6.283185;
	// Gusty arena wind matching arena_grass.gdshader + gentle flutter
	float gust = textureLod(noise_tex, wp.xz / 14.0 + TIME * vec2(0.035, 0.02), 1.0).r - 0.5;
	float quick = sin(TIME * 2.2 + v_beat + wp.y * 1.5);
	vec3 off = vec3(
		0.80 * gust * 1.9 + quick * 0.25,
		-0.09 * abs(gust),
		0.50 * gust * 1.9 + cos(TIME * 1.7 + v_beat * 0.6) * 0.20
	) * wind * w;
	// Bend away from the hero when walking through beds
	if (bend > 0.001 && w > 0.001) {
		vec2 away = wp.xz - player_world_pos.xz;
		float d = length(away);
		float h_ok = 1.0 - smoothstep(1.1, 1.9, abs(wp.y - player_world_pos.y));
		if (d < bend_radius && h_ok > 0.001) {
			float push = (1.0 - smoothstep(0.12, bend_radius, d)) * h_ok * w;
			vec2 dir = d > 0.01 ? away / d : vec2(0.7, 0.7);
			off += vec3(dir.x * push * bend, -0.28 * push * bend, dir.y * push * bend);
		}
	}
	VERTEX = pos + inverse(mat3(MODEL_MATRIX)) * off;
	v_nrm = mat3(MODEL_MATRIX) * NORMAL;
	v_data = COLOR;
	v_vary = (INSTANCE_CUSTOM.x - 0.5) * 0.72 + sin(wp.x * 0.9 + sin(wp.z * 0.8) * 2.0) * 0.28;
	v_accent_mix = INSTANCE_CUSTOM.z;
	v_glow = UV2.y;
}

void fragment() {
	float cam = length(VERTEX);
	if (cam < fade_near) {
		float dots = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (smoothstep(fade_near * 0.35, fade_near, cam) < dots) { discard; }
	}
	vec3 wn = normalize(v_nrm);
	float r = clamp(v_data.r, 0.0, 1.0);
	float is_accent = step(0.5, v_data.g);
	float is_core = step(0.5, v_data.b);
	vec3 leaf_col = r < 0.5
		? mix(col_deep.rgb, col_mid.rgb, r * 2.0)
		: mix(col_mid.rgb, col_light.rgb, (r - 0.5) * 2.0);
	leaf_col *= 1.0 + v_vary * vec3(0.15, 0.08, -0.07);
	vec3 acc_col = mix(accent_a.rgb, accent_b.rgb, v_accent_mix) * mix(0.76, 1.14, r);
	vec3 cr_col = core_col.rgb * mix(0.74, 1.14, r);
	vec3 col = mix(leaf_col, acc_col, is_accent);
	col = mix(col, cr_col, is_core);

	// Subtle painted midrib and sunlit leaf rim (matching f1_leaf.gdshader)
	float is_blade = (1.0 - step(1.5, UV.x)) * (1.0 - is_accent) * (1.0 - is_core);
	float s = abs(UV.x * 2.0 - 1.0);
	float vein = (1.0 - smoothstep(0.0, 0.06 + max(fwidth(UV.x) * 2.5, 0.14), s)) * (1.0 - UV.y) * is_blade;
	col = mix(col, col * 1.24 + vec3(0.008, 0.014, 0.004), vein * 0.45);
	col = mix(col, col * vec3(1.28, 1.18, 1.04) + vec3(0.015, 0.018, 0.003), max(smoothstep(0.48, 1.0, UV.y), smoothstep(0.62, 1.0, s) * 0.65) * 0.52 * is_blade);

	// Shadows keep their own colour (slime-style rule 5)
	vec3 deep = col * mix(vec3(1.0), pure_hue(col), 0.28) * vec3(0.56, 0.68, 0.78);
	if (!FRONT_FACING) { col = mix(col, deep, 0.30 * is_blade); }
	col = mix(col, deep, 0.42 * (1.0 - smoothstep(-0.7, 0.35, wn.y)) * (1.0 - v_glow * 0.75));

	ALBEDO = max(col, vec3(0.0));
	ROUGHNESS = 0.90;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	BACKLIGHT = vec3(1.0 - is_core);
	float pulse = 0.86 + 0.14 * sin(TIME * 1.5 + v_beat);
	vec3 bio = mix(glow_col.rgb, acc_col, 0.35) * v_glow * glow_strength * pulse;
	EMISSION = ALBEDO * self_glow * depths_fill + min(bio, vec3(2.2));
}

void light() {
	vec3 lc = LIGHT_COLOR * ATTENUATION;
	DIFFUSE_LIGHT += slime_light(NORMAL, LIGHT, mix(ALBEDO, vec3(dot(ALBEDO, vec3(0.3, 0.6, 0.1))), 0.52), lc, 0.0) * light_gain;
	float back = clamp(-dot(NORMAL, LIGHT) * 0.5 + 0.5, 0.0, 1.0) * pow(clamp(dot(-LIGHT, VIEW) * 0.5 + 0.5, 0.0, 1.0), 3.0);
	DIFFUSE_LIGHT += vec3(0.95, 1.0, 0.48) * lc / (vec3(1.0) + lc * 0.6) * back * through * light_gain * BACKLIGHT.x;
}
