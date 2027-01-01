shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
// Ground of the open Rift arenas. Four painted sheets in world space, mixed by a layout mask (see arena_kit.gd terrain()):
//   base = where the mask is black, R = sheet a, G = sheet b, B = wetness, A = shade (1 = none), steep slopes = cliff sheet.
// The sheets' own light and dark parts break up every border, so grass creeps into joints and sand lies in hollows.
// A round picture (medallion) can lie in the middle of the arena. Light and shade are those of f1_stone.gdshader.
#include "res://shaders/f1_common.gdshaderinc"
global uniform vec3 depths_fill;
uniform sampler2D base_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D base_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D a_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D a_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D b_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D b_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 base_tint : source_color = vec4(1.0);
uniform vec4 a_tint : source_color = vec4(1.0);
uniform vec4 b_tint : source_color = vec4(1.0);
uniform vec4 cliff_tint : source_color = vec4(1.0);
uniform vec4 sizes = vec4(5.0, 4.6, 4.6, 6.0);           // metres per tile: base, a, b, cliff
uniform vec3 lumas = vec3(0.45);                          // mean lightness of base, a, b
uniform float border = 0.22;                              // softness of the borders between sheets
uniform vec3 organic = vec3(1.0, 0.0, 0.0);               // base, a, b: 1 = grown ground (turned and rescaled far away, so no repeat shows), 0 = paving
uniform float relief = 0.8;
uniform float saturation : hint_range(0.0, 2.0) = 0.9;
uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform float mask_half = 64.0;
uniform sampler2D medal_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 medal = vec4(0.0);                           // x, z, radius, 0 = none / 1 = on
uniform vec4 medal_tint : source_color = vec4(1.0);
uniform float hemi_gain = 0.28;
uniform vec4 hemi_sky : source_color = vec4(0.40, 0.62, 0.72, 1.0);
uniform vec4 shade_tint : source_color = vec4(0.62, 0.80, 1.0, 1.0);
uniform float light_gain = 1.15;
varying vec3 w_pos;
varying vec3 w_nrm;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

// One sheet; its blurred self at another scale breaks up the repeat.
vec3 sheet(sampler2D t, vec2 p, float s, float grown, float far) {
	vec3 c = texture(t, p / s).rgb;
	if (grown > 0.5) {      // two more looks at the same sheet, turned, mixed by the sheet's own big soft washes
		vec3 c2 = texture(t, mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * p / (s * 1.37) + 0.31).rgb;
		vec3 c3 = texture(t, mat2(vec2(0.31, -0.95), vec2(0.95, 0.31)) * p / (s * 2.9) + 0.77).rgb;
		c = mix(c, c2, smoothstep(0.42, 0.58, texture(noise_tex, p / 23.0).r));
		c = mix(c, c3, far * 0.65);
	}
	float wash = luma(textureLod(t, p / s * 0.231 + 0.37, 5.0).rgb) / max(luma(textureLod(t, vec2(0.5), 12.0).rgb), 0.05);
	return c * mix(1.0, clamp(wash, 0.7, 1.3), 0.6 * grown);     // on paving the big wash would show as straight bands
}

void fragment() {
	vec3 wn = normalize(w_nrm);
	vec2 p = w_pos.xz;
	vec4 m = texture(mask_tex, p / (mask_half * 2.0) + 0.5);
	float far = smoothstep(12.0, 46.0, length(CAMERA_POSITION_WORLD - w_pos));
	vec3 cb = sheet(base_tex, p, sizes.x, organic.x, far) * base_tint.rgb;
	vec3 ca = sheet(a_tex, p, sizes.y, organic.y, far) * a_tint.rgb;
	vec3 cc = sheet(b_tex, p, sizes.z, organic.z, far) * b_tint.rgb;
	// a stone stands out where it is pale, its joints sink where it is dark
	float wa = smoothstep(0.5 - border, 0.5 + border, m.r + (luma(ca) / max(lumas.y, 0.05) - 1.0) * 0.55 * (1.0 - abs(m.r * 2.0 - 1.0)));
	float wb = smoothstep(0.5 - border, 0.5 + border, m.g + (luma(cc) / max(lumas.z, 0.05) - 1.0) * 0.55 * (1.0 - abs(m.g * 2.0 - 1.0)));
	vec3 col = mix(mix(cb, ca, wa), cc, wb);
	vec3 nm = mix(mix(texture(base_n, p / sizes.x).xyz, texture(a_n, p / sizes.y).xyz, wa), texture(b_n, p / sizes.z).xyz, wb) * 2.0 - 1.0;
	if (medal.w > 0.5) {
		vec2 q = (p - medal.xy) / medal.z;
		vec4 md = texture(medal_tex, q * 0.5 + 0.5);
		float in_ = md.a * (1.0 - smoothstep(0.985, 1.0, length(q)));
		col = mix(col, md.rgb * medal_tint.rgb, in_);
		nm = mix(nm, vec3(0.0, 0.0, 1.0), in_ * 0.7);
		wa = max(wa, in_);
	}
	float steep = 1.0 - smoothstep(0.62, 0.84, wn.y);
	if (steep > 0.001) {
		float wx = pow(abs(wn.x), 4.0);
		float wz = pow(abs(wn.z), 4.0);
		float w_sum = max(wx + wz, 0.0001);
		wx /= w_sum;
		wz /= w_sum;
		vec2 warp_x = (texture(noise_tex, mat2(vec2(0.86, 0.51), vec2(-0.51, 0.86)) * w_pos.zy / 31.0).rg - 0.5) * 3.8;
		vec2 warp_z = (texture(noise_tex, mat2(vec2(0.64, -0.77), vec2(0.77, 0.64)) * w_pos.xy / 31.0 + 0.43).rg - 0.5) * 3.8;
		vec2 cp_x = vec2(w_pos.z, -w_pos.y) + warp_x;
		vec2 cp_z = vec2(w_pos.x, -w_pos.y) + warp_z;
		vec3 cl_x = sheet(cliff_tex, cp_x, sizes.w, 1.0, far);
		vec3 cl_z = sheet(cliff_tex, cp_z, sizes.w, 1.0, far);
		vec3 cl = (cl_x * wx + cl_z * wz) * cliff_tint.rgb;
		float n_blend_x = smoothstep(0.42, 0.58, texture(noise_tex, cp_x / 23.0).r);
		float n_blend_z = smoothstep(0.42, 0.58, texture(noise_tex, cp_z / 23.0).r);
		vec3 cn_x = mix(
			texture(cliff_n, cp_x / sizes.w).xyz,
			texture(cliff_n, mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * cp_x / (sizes.w * 1.37) + 0.31).xyz,
			n_blend_x
		);
		vec3 cn_z = mix(
			texture(cliff_n, cp_z / sizes.w).xyz,
			texture(cliff_n, mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * cp_z / (sizes.w * 1.37) + 0.31).xyz,
			n_blend_z
		);
		vec3 cn = (cn_x * wx + cn_z * wz) * 2.0 - 1.0;
		float lip_noise = (texture(noise_tex, p / 17.0 + 0.19).r - 0.5) * 0.18;
		float shelf = smoothstep(0.45, 0.72, wn.y + lip_noise);
		cl = mix(cl, cb, shelf * 0.65);
		float k = smoothstep(0.25, 0.75, steep + (luma(cl) - 0.4) * 0.5 * (1.0 - steep));
		col = mix(col, cl, k);
		nm = mix(nm, cn, k * (1.0 - shelf * 0.55));
	}
	col = f1_sat(col, saturation);
	float wet = m.b * (1.0 - wb * 0.5);
	col *= mix(1.0, 0.70, wet);
	float shade = mix(0.42, 1.0, m.a);
	col *= mix(vec3(0.74, 0.86, 1.0), vec3(1.0), m.a);    // shade is bluer, never grey
	vec3 n = normalize(wn + vec3(nm.x, 0.0, -nm.y) * 0.55 * relief);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = max(col * shade, vec3(0.0));
	ROUGHNESS = mix(0.92, 0.22, wet);
	SPECULAR = mix(0.18, 0.7, wet);
	EMISSION = ALBEDO * mix(vec3(0.40, 0.32, 0.24), hemi_sky.rgb, clamp(n.y * 0.5 + 0.5, 0.0, 1.0)) * depths_fill * hemi_gain * 0.56;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float wrap = clamp((nl + 0.44) / 1.44, 0.0, 1.0);
	wrap = wrap * wrap * (3.0 - 2.0 * wrap);
	vec3 lc = LIGHT_COLOR / (vec3(1.0) + LIGHT_COLOR * 0.20);
	DIFFUSE_LIGHT += lc * ATTENUATION * (0.10 + 0.90 * wrap) * mix(shade_tint.rgb, vec3(1.0), smoothstep(0.05, 0.65, wrap)) * light_gain * 1.08 / PI;
	float gloss = 1.0 - ROUGHNESS;
	float sp = pow(max(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0), mix(6.0, 200.0, gloss * gloss)) * gloss * step(0.0, nl);
	SPECULAR_LIGHT += lc * ATTENUATION * sp * 0.16;
}
