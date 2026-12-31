// Shared depth-buffer box projection + surface-blending helpers for ground indicators & floor VFX.
// Pairs with SurfaceProjection.unit_box_mesh() (1x1x1 BoxMesh, pure Y yaw, zero -90 deg X tilt)
// and render_mode: unshaded, depth_draw_never, cull_front, depth_test_disabled, shadows_disabled.
//
// IMPORTANT:
// - Compute dFdx/dFdy BEFORE any early return/discard so 2x2 pixel quad derivatives stay clean.
// - arena_height_tex rejects hero/enemy silhouettes cleanly across slopes/ramps (with bridge/deck fallback).
// - bg_color / bg_luma allow dark washes and interior tints to soak into stone/grass relief underneath.

global uniform sampler2D arena_height_tex : filter_linear, repeat_disable;
global uniform vec4 arena_height_params; // x = half_c, y = inv_gn, z = enabled (0/1), w = unused

uniform sampler2D vfx_depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D vfx_screen_tex : hint_screen_texture, filter_linear, repeat_disable;

varying vec4 v_proj_inv_m0;
varying vec4 v_proj_inv_m1;
varying vec4 v_proj_inv_m2;
varying vec3 v_proj_origin;

struct SurfaceProj {
	bool valid;
	vec2 uv;
	vec3 world_pos;
	vec3 local_pos;
	vec3 surf_normal;
	float surface_mask;
	vec3 bg_color;
	float bg_luma;
};

struct ProjVaryings {
	vec4 r0;
	vec4 r1;
	vec4 r2;
	vec3 origin;
};

ProjVaryings vfx_proj_compute(mat4 model_matrix) {
	mat4 inv_m = inverse(model_matrix);
	ProjVaryings o;
	// Pack rows 0..2 of inverse(MODEL_MATRIX) into varyings so fragment transforms world->local in 3 dot products.
	o.r0 = vec4(inv_m[0].x, inv_m[1].x, inv_m[2].x, inv_m[3].x);
	o.r1 = vec4(inv_m[0].y, inv_m[1].y, inv_m[2].y, inv_m[3].y);
	o.r2 = vec4(inv_m[0].z, inv_m[1].z, inv_m[2].z, inv_m[3].z);
	o.origin = model_matrix[3].xyz;
	return o;
}

float vfx_sample_arena_height(vec2 world_xz) {
	float half_c = arena_height_params.x;
	float inv_gn = arena_height_params.y;
	vec2 h_uv = clamp((world_xz + vec2(half_c + 0.5)) * inv_gn, vec2(inv_gn * 0.5), vec2(1.0 - inv_gn * 0.5));
	return textureLod(arena_height_tex, h_uv, 0.0).r;
}

SurfaceProj vfx_proj_sample(vec2 screen_uv, mat4 inv_proj, mat4 inv_view) {
	SurfaceProj res;
	res.valid = false;
	res.uv = vec2(0.5);
	res.world_pos = vec3(0.0);
	res.local_pos = vec3(0.0);
	res.surf_normal = vec3(0.0, 1.0, 0.0);
	res.surface_mask = 0.0;
	res.bg_color = vec3(0.5);
	res.bg_luma = 0.5;

	float raw_d = textureLod(vfx_depth_tex, screen_uv, 0.0).r;
	float safe_d = max(raw_d, 0.000001);
	vec4 view_p = inv_proj * vec4(screen_uv * 2.0 - 1.0, safe_d, 1.0);
	vec3 w = (inv_view * vec4(view_p.xyz / view_p.w, 1.0)).xyz;

	// Compute screen-space world derivatives BEFORE any early return/discard!
	vec3 dwdx = dFdx(w);
	vec3 dwdy = dFdy(w);

	if (raw_d <= 0.000001) {
		return res;
	}

	vec4 wh = vec4(w, 1.0);
	vec3 lp = vec3(dot(v_proj_inv_m0, wh), dot(v_proj_inv_m1, wh), dot(v_proj_inv_m2, wh));
	if (abs(lp.x) > 0.5 || abs(lp.y) > 0.5 || abs(lp.z) > 0.5) {
		return res;
	}

	vec3 n_raw = cross(dwdy, dwdx);
	float n_len = length(n_raw);
	vec3 n_up = (n_len > 0.0000001) ? (n_raw / n_len) : vec3(0.0, 1.0, 0.0);
	if (n_up.y < 0.0) {
		n_up = -n_up;
	}

	float slope_mask = mix(0.75, 1.0, smoothstep(0.05, 0.45, n_up.y));
	float vert_mask = 1.0 - smoothstep(0.42, 0.50, abs(lp.y));
	float ground_mask = 1.0;

	if (arena_height_params.z > 0.5) {
		float origin_h = vfx_sample_arena_height(v_proj_origin.xz);
		if (abs(v_proj_origin.y - origin_h) <= 0.90) {
			float terrain_h = vfx_sample_arena_height(w.xz);
			float hx = vfx_sample_arena_height(w.xz + vec2(1.4, 0.0)) - vfx_sample_arena_height(w.xz - vec2(1.4, 0.0));
			float hz = vfx_sample_arena_height(w.xz + vec2(0.0, 1.4)) - vfx_sample_arena_height(w.xz - vec2(0.0, 1.4));
			float terrain_slope = length(vec2(hx, hz)) / 2.8;
			// 0.0 on flat plateaus and 18 deg ramps (slope <= 0.36); 1.0 on 4m cliff walls where T_CliffRock meshes protrude
			float is_cliff_rock = smoothstep(0.42, 0.85, terrain_slope);
			float dy_g = w.y - terrain_h;
			float up_m = 1.0 - smoothstep(mix(0.10, 1.40, is_cliff_rock), mix(0.24, 2.20, is_cliff_rock), max(dy_g, 0.0));
			float down_m = 1.0 - smoothstep(mix(0.26, 1.00, is_cliff_rock), mix(0.55, 1.80, is_cliff_rock), max(-dy_g, 0.0));
			ground_mask = up_m * down_m;
		} else {
			// Elevated bridge or deck fallback: asymmetric clamp around the box origin plane.
			float dy_d = w.y - v_proj_origin.y;
			float up_d = 1.0 - smoothstep(0.08, 0.20, max(dy_d, 0.0));
			float down_d = 1.0 - smoothstep(0.26, 0.55, max(-dy_d, 0.0));
			ground_mask = up_d * down_d;
		}
	} else {
		float dy_f = w.y - v_proj_origin.y;
		float up_f = 1.0 - smoothstep(0.08, 0.20, max(dy_f, 0.0));
		float down_f = 1.0 - smoothstep(0.26, 0.55, max(-dy_f, 0.0));
		ground_mask = up_f * down_f;
	}

	float sm = slope_mask * vert_mask * ground_mask;
	if (sm < 0.004) {
		return res;
	}

	vec3 bg = textureLod(vfx_screen_tex, screen_uv, 0.0).rgb;
	float luma = dot(bg, vec3(0.299, 0.587, 0.114));

	res.valid = true;
	res.uv = lp.xz + vec2(0.5);
	res.world_pos = w;
	res.local_pos = lp;
	res.surf_normal = n_up;
	res.surface_mask = sm;
	res.bg_color = bg;
	res.bg_luma = luma;
	return res;
}

float vfx_surface_relief(float bg_luma, float strength) {
	return mix(1.0, clamp(0.78 + bg_luma * 0.52, 0.72, 1.20), strength);
}

vec3 vfx_surface_stain(vec3 bg_color, vec3 stain_color, float stain_amount) {
	return mix(stain_color, bg_color * stain_color * 1.95, clamp(stain_amount * 0.55, 0.0, 0.65));
}

float vfx_slope_shade(vec3 surf_normal) {
	return 0.82 + 0.18 * clamp(dot(surf_normal, normalize(vec3(0.45, 0.84, 0.32))), 0.0, 1.0);
}
