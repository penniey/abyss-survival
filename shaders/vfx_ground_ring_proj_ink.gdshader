shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_front, depth_test_disabled, shadows_disabled;

#include "res://shaders/vfx_surface_project.gdshaderinc"

// Surface-projected dark ink/smoke collar (mode 0) for expanding ground shockwave rings.

uniform vec3 ink_color : source_color = vec3(0.06, 0.08, 0.12);
uniform vec3 mid_color : source_color = vec3(0.18, 0.24, 0.34);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 0.82;
uniform float scroll_speed = 3.2;
uniform float seed_v = 0.7;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.54;
	mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.07 + vec2(1.7, 2.9);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	ProjVaryings pv = vfx_proj_compute(MODEL_MATRIX);
	v_proj_inv_m0 = pv.r0;
	v_proj_inv_m1 = pv.r1;
	v_proj_inv_m2 = pv.r2;
	v_proj_origin = pv.origin;
}

void fragment() {
	SurfaceProj sp = vfx_proj_sample(SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	if (!sp.valid) {
		discard;
	}
	vec2 p = sp.uv * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float fade_in = smoothstep(0.0, 0.10, progress);
	float fade_out = 1.0 - smoothstep(0.42, 1.0, progress);
	float life = fade_in * fade_out;
	float ang = atan(p.y, p.x);
	float swirl = fbm(vec2(ang * 2.2 + seed_v - progress * 2.4, r * 4.5 - progress * scroll_speed));
	float ring_r = mix(0.24, 0.84, pow(progress, 0.62));
	float ring_w = mix(0.28, 0.14, progress);
	float band = 1.0 - smoothstep(0.0, ring_w, abs(r - ring_r + (swirl - 0.5) * 0.16));
	float wisps = smoothstep(0.32, 0.78, swirl);
	float relief = vfx_surface_relief(sp.bg_luma, 0.55);
	float alpha = band * (0.48 + 0.52 * wisps) * (1.0 - smoothstep(0.86, 1.0, r)) * life * opacity * relief * sp.surface_mask;
	if (alpha < 0.01) {
		discard;
	}
	vec3 col = mix(ink_color, mid_color, smoothstep(0.45, 0.82, swirl));
	ALBEDO = vfx_surface_stain(sp.bg_color, col, 0.58);
	ALPHA = clamp(alpha, 0.0, 0.92);
}
