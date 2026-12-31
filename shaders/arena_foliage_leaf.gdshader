shader_type spatial;
render_mode cull_disabled, specular_disabled, alpha_to_coverage;
// Volumetric Rift arena bushes, hedges, wall ivy, hanging vines and desert scrub.
// Painted gouache leaf clusters (textures/arena/foliage/foliage_atlas.png) over soft-ball baked normals.
// COLOR.r = height/shade ramp, COLOR.g = core AO, COLOR.b = woody stem mask, COLOR.a = wind/bend weight.
// INSTANCE_CUSTOM = (hue_vary, wind_phase, tint_mix, scale_hint).
#include "res://shaders/slime_light.gdshaderinc"

global uniform vec3 depths_fill;
uniform sampler2D leaf_pic : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 col_deep : source_color = vec4(0.11, 0.25, 0.24, 1.0);
uniform vec4 col_mid : source_color = vec4(0.20, 0.42, 0.29, 1.0);
uniform vec4 col_light : source_color = vec4(0.46, 0.66, 0.36, 1.0);
uniform vec4 wood_col : source_color = vec4(0.36, 0.28, 0.21, 1.0);
uniform float light_gain : hint_range(0.0, 2.0) = 0.38;
uniform float self_glow : hint_range(0.0, 1.0) = 0.13;
uniform float through : hint_range(0.0, 2.0) = 0.85;
uniform float wind : hint_range(0.0, 0.35) = 0.085;
uniform float far_end = 115.0;
uniform float fade_near : hint_range(0.3, 3.0) = 1.35;
uniform vec3 player_world_pos = vec3(0.0, -9999.0, 0.0);
uniform float bend_radius = 1.20;
uniform float bend = 0.36;

varying vec3 v_nrm;
varying vec4 v_data;
varying float v_vary;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	float cam_d = length(CAMERA_POSITION_WORLD - foot);
	float shrink = 1.0 - smoothstep(far_end * 0.84, far_end, cam_d);
	vec3 pos = VERTEX * shrink;
	vec3 wp = (MODEL_MATRIX * vec4(pos, 1.0)).xyz;
	float w = COLOR.a * shrink;
	float beat = (UV2.x + INSTANCE_CUSTOM.y) * 6.283185;
	// Gusty arena wind wave (matching arena_grass.gdshader) + local leaf flutter
	float gust = textureLod(noise_tex, wp.xz / 14.0 + TIME * vec2(0.035, 0.02), 1.0).r - 0.5;
	float quick = sin(TIME * 2.1 + beat + wp.y * 1.4);
	vec3 off = vec3(
		0.80 * gust * 1.7 + quick * 0.24,
		-0.08 * abs(gust) + 0.08 * quick,
		0.50 * gust * 1.7 + cos(TIME * 1.6 + beat * 0.7) * 0.20
	) * wind * w;
	// Gentle bend away from the hero (registered via F1Dressing.register_bend_material)
	if (bend > 0.001 && w > 0.001) {
		vec2 away = wp.xz - player_world_pos.xz;
		float d = length(away);
		float h_ok = 1.0 - smoothstep(1.2, 2.1, abs(wp.y - player_world_pos.y));
		if (d < bend_radius && h_ok > 0.001) {
			float push = (1.0 - smoothstep(0.15, bend_radius, d)) * h_ok * w;
			vec2 dir = d > 0.01 ? away / d : vec2(0.7, 0.7);
			off += vec3(dir.x * push * bend, -0.22 * push * bend, dir.y * push * bend);
		}
	}
	VERTEX = pos + inverse(mat3(MODEL_MATRIX)) * off;
	v_nrm = mat3(MODEL_MATRIX) * NORMAL;
	v_data = COLOR;
	v_vary = (INSTANCE_CUSTOM.x - 0.5) * 0.75 + (sin(wp.x * 0.7 + sin(wp.z * 0.6) * 2.0) * 0.25);
}

void fragment() {
	float cam = length(VERTEX);
	if (cam < fade_near) {
		float dots = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (smoothstep(fade_near * 0.42, fade_near, cam) < dots) { discard; }
	}
	vec3 wn = normalize(v_nrm);
	vec3 col;
	float is_wood = step(0.5, v_data.b);
	vec4 pic = texture(leaf_pic, UV);
	vec2 px = UV * vec2(textureSize(leaf_pic, 0));
	float mip = max(0.0, 0.5 * log2(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px)))));
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ALPHA_ANTIALIASING_EDGE = 0.30;
	ALPHA_TEXTURE_COORDINATE = px;
	if (is_wood > 0.5) {
		ALPHA = 1.0;
		col = wood_col.rgb * mix(0.62, 1.18, v_data.r);
	} else {
		ALPHA = clamp(pic.a * (1.0 + mip * 0.28), 0.0, 1.0);
		float r = clamp(v_data.r, 0.0, 1.0);
		vec3 pal = r < 0.5
			? mix(col_deep.rgb, col_mid.rgb, r * 2.0)
			: mix(col_mid.rgb, col_light.rgb, (r - 0.5) * 2.0);
		col = pal * pic.rgb * 1.88 * mix(0.84, 1.0, v_data.g);
		col *= 1.0 + v_vary * vec3(0.14, 0.08, -0.07);
	}
	vec3 deep = col * mix(vec3(1.0), pure_hue(col), 0.28) * vec3(0.58, 0.70, 0.80);
	if (!FRONT_FACING) { col = mix(col, deep, 0.28 * (1.0 - is_wood)); }
	col = mix(col, deep, 0.40 * (1.0 - smoothstep(-0.7, 0.32, wn.y)));
	ALBEDO = max(col, vec3(0.0));
	ROUGHNESS = 0.92;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	BACKLIGHT = vec3(1.0 - is_wood);
	EMISSION = ALBEDO * self_glow * depths_fill;
}

void light() {
	vec3 lc = LIGHT_COLOR * ATTENUATION;
	DIFFUSE_LIGHT += slime_light(NORMAL, LIGHT, mix(ALBEDO, vec3(dot(ALBEDO, vec3(0.3, 0.6, 0.1))), 0.52), lc, 0.0) * light_gain;
	float back = clamp(-dot(NORMAL, LIGHT) * 0.5 + 0.5, 0.0, 1.0) * pow(clamp(dot(-LIGHT, VIEW) * 0.5 + 0.5, 0.0, 1.0), 3.0);
	DIFFUSE_LIGHT += vec3(0.95, 1.0, 0.52) * lc / (vec3(1.0) + lc * 0.6) * back * through * light_gain * BACKLIGHT.x;
}
