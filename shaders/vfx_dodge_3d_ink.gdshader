shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// Two-layer value-contrast dark ink/smoke backing for 3D Dodge & Dodge-Relic VFX.
// Paired with vfx_dodge_3d_add.gdshader (render_priority = 0) to guarantee crisp silhouette readability in lit rooms.
// Modes:
//   0 = Radial ground ring / dust & rune shock collar (UV centered disc)
//   1 = 3D slipstream wind-vortex cone / dash wake ribbon (UV.x along flow, UV.y across)
//   2 = 3D afterimage fluted shroud / ember or frost vortex column

uniform int mode = 0;
uniform vec3 ink_color : source_color = vec3(0.06, 0.08, 0.12);
uniform vec3 mid_color : source_color = vec3(0.18, 0.24, 0.34);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 0.82;
uniform float scroll_speed = 3.2;
uniform float seed_v = 0.7;

// Dave Hoskins artifact-free hash (zero sin-hash banding)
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

void fragment() {
	float fade_in = smoothstep(0.0, 0.10, progress);
	float fade_out = 1.0 - smoothstep(0.42, 1.0, progress);
	float life = fade_in * fade_out;
	float alpha = 0.0;
	vec3 col = ink_color;

	if (mode == 0) {
		// Expanding dark ground shock-collar + billowing smoke tufts
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		float ang = atan(p.y, p.x);
		float swirl = fbm(vec2(ang * 2.2 + seed_v - progress * 2.4, r * 4.5 - progress * scroll_speed));
		float ring_r = mix(0.24, 0.84, pow(progress, 0.62));
		float ring_w = mix(0.28, 0.14, progress);
		float band = 1.0 - smoothstep(0.0, ring_w, abs(r - ring_r + (swirl - 0.5) * 0.16));
		float wisps = smoothstep(0.32, 0.78, swirl);
		alpha = band * (0.48 + 0.52 * wisps) * (1.0 - smoothstep(0.86, 1.0, r)) * life;
		col = mix(ink_color, mid_color, smoothstep(0.45, 0.82, swirl));
	} else if (mode == 1) {
		// 3D slipstream cone & dash-wake ribbon ink backing
		float u = UV.x;
		float v = UV.y;
		float n = fbm(vec2(u * 4.2 - progress * scroll_speed + seed_v, v * 5.0 + seed_v * 0.6));
		float edge_v = sin(clamp(v, 0.0, 1.0) * 3.14159265);
		float head_tail = smoothstep(0.0, 0.16, u) * (1.0 - smoothstep(0.68, 1.0, u));
		float streaks = smoothstep(0.26, 0.76, n * 0.72 + edge_v * 0.42);
		alpha = pow(edge_v, 0.75) * head_tail * streaks * life;
		col = mix(ink_color, mid_color, smoothstep(0.35, 0.82, n));
	} else {
		// Mode 2: 3D afterimage fluted column / ember or frost vortex shroud
		float u = UV.x;
		float v = UV.y;
		float n = fbm(vec2(u * 5.0 + progress * 1.8 + seed_v, v * 3.6 - progress * scroll_speed));
		float vert_mask = smoothstep(0.0, 0.14, v) * (1.0 - smoothstep(0.58, 1.0, v));
		float fres = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.35);
		float dissolve = smoothstep(progress * 0.92 - 0.12, progress * 0.92 + 0.28, n);
		alpha = vert_mask * (0.35 + 0.65 * fres) * dissolve * life;
		col = mix(ink_color, mid_color, fres * 0.7 + n * 0.3);
	}

	ALBEDO = col;
	ALPHA = clamp(alpha * opacity, 0.0, 0.92);
}
