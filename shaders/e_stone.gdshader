shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
// Stratum E masonry: the painted wall sheet (e_wall) projected in world space. Painted moss grows out of the painted
// joints, thickest at the foot and under the vault. snap 1 = flat walls: the kit's small modelled block chamfers are
// ignored so only the painted joints show; snap 0 = vaults and trims, which keep their own curvature.
#include "res://shaders/e_common.gdshaderinc"
global uniform vec3 depths_fill;      // 1 on floors 1-5, the deep shade on floors 6-10 (fungal_light.gd)
uniform sampler2D wall_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float tile = 4.4;
uniform float snap : hint_range(0.0, 1.0) = 1.0;
uniform vec4 tint : source_color = vec4(0.98, 0.92, 0.84, 1.0);
uniform float saturation : hint_range(0.0, 2.0) = 0.62;
uniform vec4 moss_tint : source_color = vec4(1.00, 0.86, 0.60, 1.0);
uniform float moss_amount : hint_range(0.0, 2.0) = 1.0;
uniform float top_y = 6.4;
uniform float hemi_gain : hint_range(0.0, 1.0) = 0.24;
uniform float normal_depth : hint_range(0.0, 2.0) = 0.8;
uniform float plain : hint_range(0.0, 1.0) = 0.0;      // trims: keep the brushwork, drop most of the painted joints
varying vec3 w_pos;
varying vec3 w_nrm;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(w_nrm);
	vec3 a = abs(n);
	vec3 ax = a.x > a.y && a.x > a.z ? vec3(sign(n.x), 0.0, 0.0) : (a.y > a.z ? vec3(0.0, sign(n.y), 0.0) : vec3(0.0, 0.0, sign(n.z)));
	if (snap > 0.5 && a.y < 0.95) {   // chamfers of a wall face belong to that face
		ax = a.x > a.z ? vec3(sign(n.x), 0.0, 0.0) : vec3(0.0, 0.0, sign(n.z));
	}
	vec3 nn = normalize(mix(n, ax, snap));
	vec2 p = abs(ax.x) > 0.5 ? vec2(w_pos.z, -w_pos.y) : (abs(ax.y) > 0.5 ? w_pos.xz : vec2(w_pos.x, -w_pos.y));
	vec3 t = abs(ax.x) > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
	vec3 b = abs(ax.y) > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, -1.0, 0.0);
	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);
	vec3 col = textureGrad(wall_tex, p / tile, dx / tile, dy / tile).rgb;
	vec3 wash = textureLod(wall_tex, p / tile * 0.37 + vec2(0.31, 0.57), 6.5).rgb;   // the sheet's own blurred colour hides its repeat
	col *= mix(1.0, clamp(e_luma(wash) / 0.42, 0.75, 1.25), 0.45);
	col = mix(col, textureLod(wall_tex, p / tile, 5.0).rgb * clamp(e_luma(col) / 0.42, 0.80, 1.12), plain);
	float joint = 1.0 - smoothstep(0.10, 0.34, e_luma(col));                         // painted joints are the dark strokes
	col = e_sat(col * tint.rgb, saturation);
	float foot = 1.0 - smoothstep(0.0, 2.0, w_pos.y);
	float hang = smoothstep(top_y - 2.4, top_y, w_pos.y);
	vec3 moss = textureGrad(moss_tex, p / 3.0, dx / 3.0, dy / 3.0).rgb;
	float ml = e_luma(moss) / 0.30 - 1.0;                                            // its painted tufts shape the edge
	float place = (texture(noise_tex, p / 9.0).g - 0.5) * 1.5 + foot * 0.55 + hang * 0.38 + max(nn.y, 0.0) * 0.4;
	float mv = place * moss_amount + joint * 0.30 * moss_amount + ml * 0.34 - 0.58;
	float m = smoothstep(0.0, 0.07, mv) * min(moss_amount * 2.0, 1.0);
	col *= 1.0 - 0.30 * smoothstep(-0.14, 0.0, mv) * (1.0 - m) * min(moss_amount * 2.0, 1.0);   // the cushion's shadow on the stone
	col *= mix(1.0, 0.80, foot * foot);                                              // rising damp
	col = mix(col, e_sat(moss * moss_tint.rgb, 0.50) * mix(0.72, 1.0, smoothstep(0.0, 0.30, mv)), m);
	float ao = mix(0.72, 1.0, smoothstep(0.0, 0.45, w_pos.y));
	// the vault sinks into the dark: light belongs to the floor and what grows on it
	float high = smoothstep(2.6, 7.4, w_pos.y);
	col *= mix(vec3(1.0), vec3(0.34, 0.42, 0.45), high);
	ALBEDO = col * ao;
	ROUGHNESS = mix(mix(0.88, 0.70, foot * 0.7), 0.95, m);
	SPECULAR = 0.2;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	TANGENT = normalize((VIEW_MATRIX * vec4(t, 0.0)).xyz);
	BINORMAL = normalize((VIEW_MATRIX * vec4(b, 0.0)).xyz);
	NORMAL_MAP = textureGrad(wall_n, p / tile, dx / tile, dy / tile).xyz;
	NORMAL_MAP_DEPTH = normal_depth * (1.0 - m * 0.7) * (1.0 - plain * 0.6);
	EMISSION = col * mix(vec3(0.18, 0.20, 0.20), vec3(0.34, 0.39, 0.39), nn.y * 0.5 + 0.5) * hemi_gain * ao * depths_fill + e_vault_haze(w_pos.y) * depths_fill;
}
