shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

// ACES-safe vivid energy pass for 3D Dodge & Dodge-Relic VFX (render_priority = 0).
// Layered over vfx_dodge_3d_ink.gdshader so energy filaments read razor-sharp without pastel blowout.
// Modes:
//   0 = Ground burst ring / arcane filigree / molten or glacial shock collar
//   1 = 3D slipstream wind-vortex cone & speed ribbons
//   2 = 3D translucent afterimage silhouette column / vortex wisps
//   3 = 3D sculpted wind-leaf / spark needle / shard highlight

uniform int mode = 0;
uniform vec3 core_color : source_color = vec3(0.95, 0.99, 1.0);
uniform vec3 mid_color : source_color = vec3(0.24, 0.84, 1.0);
uniform vec3 edge_color : source_color = vec3(0.08, 0.36, 0.85);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.1, 3.0) = 1.65;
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

void fragment() {
	float fade_in = smoothstep(0.0, 0.06, progress);
	float fade_out = 1.0 - smoothstep(0.38, 1.0, progress);
	float life = fade_in * fade_out;
	float energy = 0.0;
	vec3 col = mid_color;

	if (mode == 0) {
		// Razor ground burst ring + secondary harmonic echo ring + radial speed ticks
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		float ang = atan(p.y, p.x);
		float n = fbm(vec2(ang * 3.0 + seed_v + progress * 3.0, r * 5.0 - progress * scroll_speed));
		float r1 = mix(0.22, 0.86, pow(progress, 0.58));
		float r2 = mix(0.14, 0.68, pow(progress, 0.72));
		float main_ring = exp(-pow((r - r1) / mix(0.09, 0.045, progress), 2.0));
		float echo_ring = exp(-pow((r - r2) / 0.032, 2.0)) * 0.65;
		float radial_rays = pow(0.5 + 0.5 * cos(ang * 12.0 + seed_v * 3.0 - progress * 5.0), 4.0) * smoothstep(0.18, 0.65, r) * (1.0 - smoothstep(0.75, 0.96, r));
		float flecks = round_flecks(vec2(ang / 6.283185 + 0.5, r - progress * 0.6), 9.0) * (1.0 - smoothstep(0.82, 0.98, r));
		energy = (main_ring * (0.65 + 0.45 * n) + echo_ring + radial_rays * 0.38 + flecks * 0.85) * (1.0 - smoothstep(0.88, 1.0, r)) * life;
		col = mix(edge_color, mid_color, clamp(energy * 0.9, 0.0, 1.0));
		col = mix(col, core_color, smoothstep(0.65, 1.15, main_ring + flecks));
	} else if (mode == 1) {
		// 3D slipstream wind-vortex cone & razor speed ribbons
		float u = UV.x;
		float v = UV.y;
		float edge_v = sin(clamp(v, 0.0, 1.0) * 3.14159265);
		float head_tail = smoothstep(0.0, 0.10, u) * (1.0 - smoothstep(0.60, 1.0, u));
		float streak1 = fbm(vec2(u * 3.4 - progress * scroll_speed * 1.4 + seed_v, v * 9.0 + u * 2.2));
		float ribbon_core = smoothstep(0.36, 0.84, streak1) * pow(edge_v, 1.15);
		float spine = exp(-pow((v - 0.5) / 0.13, 2.0)) * (0.55 + 0.45 * streak1);
		float sparks = round_flecks(vec2(u * 1.8 - progress * 1.3, v * 1.2), 7.0) * edge_v;
		energy = (ribbon_core * 0.85 + spine * 0.72 + sparks * 0.90) * head_tail * life;
		col = mix(edge_color, mid_color, smoothstep(0.15, 0.65, energy));
		col = mix(col, core_color, smoothstep(0.62, 1.05, spine + sparks));
	} else if (mode == 2) {
		// 3D translucent Fresnel afterimage ghost column / spiral aura
		float u = UV.x;
		float v = UV.y;
		float fres = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.65);
		float n = fbm(vec2(u * 4.5 - progress * 2.5 + seed_v, v * 4.0 - progress * scroll_speed));
		float vert_mask = smoothstep(0.0, 0.12, v) * (1.0 - smoothstep(0.65, 1.0, v));
		float wisps = smoothstep(0.32, 0.82, n);
		float flecks = round_flecks(vec2(u, v - progress * 0.7), 8.0);
		energy = vert_mask * (fres * (0.65 + 0.55 * wisps) + flecks * 0.65) * life;
		col = mix(edge_color, mid_color, clamp(fres * 0.8 + wisps * 0.4, 0.0, 1.0));
		col = mix(col, core_color, smoothstep(0.70, 1.10, fres * 1.1 + flecks));
	} else {
		// Mode 3: Sculpted 3D wind-leaf / spark needle / crystal shard
		float core_l = smoothstep(0.0, 0.35, UV.y) * (1.0 - smoothstep(0.72, 1.0, UV.y));
		energy = (0.55 + 0.65 * core_l) * life;
		col = mix(mid_color, core_color, smoothstep(0.35, 0.85, UV.y));
	}

	ALBEDO = col * energy * intensity;
	ALPHA = clamp(energy, 0.0, 1.0);
}
