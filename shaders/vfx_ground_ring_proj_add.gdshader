shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_front, depth_test_disabled, shadows_disabled;

#include "res://shaders/vfx_surface_project.gdshaderinc"

// Surface-projected ACES-safe energy ring (mode 0) paired over vfx_ground_ring_proj_ink.

uniform vec3 core_color : source_color = vec3(0.95, 0.99, 1.0);
uniform vec3 mid_color : source_color = vec3(0.24, 0.84, 1.0);
uniform vec3 edge_color : source_color = vec3(0.08, 0.36, 0.85);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.1, 3.0) = 1.24;
uniform float scroll_speed = 4.2;
uniform float seed_v = 1.3;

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

float round_flecks(vec2 uv, float scale) {
	vec2 g = uv * scale;
	vec2 cell = floor(g);
	vec2 f = fract(g);
	float h1 = hash12(cell + vec2(seed_v, 3.1));
	float h2 = hash12(cell + vec2(7.3, seed_v));
	vec2 center = vec2(0.24 + 0.52 * h1, 0.24 + 0.52 * h2);
	float d = length(f - center);
	float r = mix(0.05, 0.15, hash12(cell + vec2(11.7, 5.2)));
	return (1.0 - smoothstep(r * 0.35, r, d)) * step(0.62, h1);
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
	float fade_in = smoothstep(0.0, 0.06, progress);
	float fade_out = 1.0 - smoothstep(0.38, 1.0, progress);
	float life = fade_in * fade_out;
	float ang = atan(p.y, p.x);
	float n = fbm(vec2(ang * 3.0 + seed_v + progress * 3.0, r * 5.0 - progress * scroll_speed));
	float r1 = mix(0.22, 0.86, pow(progress, 0.58));
	float r2 = mix(0.14, 0.68, pow(progress, 0.72));
	float main_ring = exp(-pow((r - r1) / mix(0.09, 0.045, progress), 2.0));
	float echo_ring = exp(-pow((r - r2) / 0.032, 2.0)) * 0.65;
	float radial_rays = pow(0.5 + 0.5 * cos(ang * 12.0 + seed_v * 3.0 - progress * 5.0), 4.0) * smoothstep(0.18, 0.65, r) * (1.0 - smoothstep(0.75, 0.96, r));
	float flecks = round_flecks(vec2(ang / 6.283185 + 0.5, r - progress * 0.6), 9.0) * (1.0 - smoothstep(0.82, 0.98, r));
	float relief = vfx_surface_relief(sp.bg_luma, 0.42);
	float energy = (main_ring * (0.65 + 0.45 * n) + echo_ring + radial_rays * 0.38 + flecks * 0.85) * (1.0 - smoothstep(0.88, 1.0, r)) * life * relief * sp.surface_mask;
	if (energy < 0.01) {
		discard;
	}
	vec3 col = mix(edge_color, mid_color, clamp(energy * 0.9, 0.0, 1.0));
	col = mix(col, core_color, smoothstep(0.65, 1.15, main_ring + flecks));
	ALBEDO = col * energy * intensity * vfx_slope_shade(sp.surf_normal);
	ALPHA = clamp(energy, 0.0, 1.0);
}
