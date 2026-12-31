shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;
// F1Fire - a storybook fire with a real body, for torches, bowls, campfires and candles.
// The mesh is only a box. Every pixel walks its view ray through a flame made of rounded tongues that grow together at the foot
// and part at the tips. So the flame has a front and a back, tongues cover each other, and the hot inside shifts when you walk
// round it. The room's own depth decides what stands in front of it.
//
// Mesh contract (f1_fire.gd): UV2.x = 1 the box, 4 a spark; UV2.y = seed of a spark. 1 unit = the size of the fire.
group_uniforms fire;
uniform float fire_seed = 0.0;
uniform float speed : hint_range(0.2, 3.0) = 1.0;
uniform float intensity : hint_range(0.2, 4.0) = 1.0;
uniform int tongues : hint_range(0, 6) = 6;        // round the middle one. 0 = candle

group_uniforms palette;
uniform vec4 col_edge : source_color = vec4(0.95, 0.24, 0.04, 1.0);
uniform vec4 col_mid : source_color = vec4(1.00, 0.47, 0.06, 1.0);
uniform vec4 col_hot : source_color = vec4(1.00, 0.72, 0.18, 1.0);
uniform vec4 col_core : source_color = vec4(1.00, 0.92, 0.58, 1.0);

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

varying flat float v_seed;     // fires of one batch (candles) differ by where they stand
varying flat vec3 v_eye;       // the camera, in the space of the fire
varying flat float v_size;
varying vec3 v_pos;
varying float v_fade;
varying flat vec3 v_spark;

const float TOP = 1.44;
const float WIDE = 0.62;

float hash1(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float smin(float a, float b, float k) {
	float h = max(k - abs(a - b), 0.0) / k;
	return min(a, b) - h * h * k * 0.25;
}

// One rounded tongue: thin at the foot, a belly, a long tip that whips. Negative inside. The slope of the middle line is taken
// out of the distance, otherwise the ray steps over the thin leaning tips.
float tongue(vec3 p, vec2 foot, float tall, float wide, vec2 lean, float ph, float t) {
	float q = clamp(p.y / tall, 0.0, 1.0);
	float ax = q * 4.0 - t * 3.3 + ph;
	float az = q * 3.5 - t * 2.8 + ph * 1.7;
	float whip = (0.035 + 0.115 * q) * q;
	vec2 wave = vec2(sin(ax), cos(az));
	vec2 s = foot * (1.0 - 0.45 * q) + lean * q * q + wave * whip;
	vec2 slope = (lean * 2.0 * q - foot * 0.45 + wave * (0.035 + 0.23 * q) + vec2(4.0 * cos(ax), -3.5 * sin(az)) * whip) / tall;
	float r = wide * (pow(1.0 - q, 1.05) * (0.72 + 0.50 * smoothstep(0.0, 0.30, q)) - 0.05 * q);
	return length(vec3((p.xz - s) * inversesqrt(1.0 + dot(slope, slope)), max(p.y - tall, 0.0))) - r;
}

float flame(vec3 p, float ph, float t) {
	float bob = 0.055 * sin(t * 4.3 + ph) + 0.035 * sin(t * 7.1 + ph * 2.3);
	if (tongues == 0) {
		return max(tongue(p, vec2(0.0), 0.86 + bob, 0.235, vec2(0.05 * sin(t * 0.9 + ph), 0.05 * cos(t * 0.7 + ph)), ph, t), -p.y - 0.02);
	}
	// the whole fire turns slowly and twists a little on its way up
	float a = p.y * 0.9 + t * 0.22 + ph;
	mat2 turn = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	vec3 w = vec3(turn * p.xz, p.y).xzy;
	float k = mix(0.115, 0.035, smoothstep(0.05, 0.60, p.y));
	float d = tongue(w, vec2(0.0), 1.00 + bob * 1.4, 0.180, vec2(0.05, -0.03), ph, t);
	for (int i = 0; i < tongues; i++) {
		float f = float(i);
		float ang = f * 6.2831853 / float(tongues) + 0.5 * sin(f * 2.4);
		vec2 dir = vec2(cos(ang), sin(ang));
		float own = ph + f * 2.399;
		float tall = 0.53 + 0.17 * sin(f * 4.1 + 1.0) + 0.10 * sin(t * (2.7 + 0.35 * f) + own * 2.0);
		d = smin(d, tongue(w, dir * 0.150, tall, 0.108 + 0.022 * sin(f * 3.3), dir * (0.02 + 0.10 * sin(f * 1.7 + 0.6)), own, t), k);
	}
	// drops that let go of the tips, rise and melt away
	for (int i = 0; i < 2; i++) {
		float f = float(i);
		float life = fract(t * 0.47 + f * 0.5 + ph * 0.61);
		vec2 tip = vec2(0.05, -0.03) + vec2(sin(3.8 - t * 3.3 + ph), cos(3.3 - t * 2.8 + ph * 1.7)) * 0.13;
		vec3 c = vec3(tip * (1.0 - 0.5 * life), 0.0).xzy + vec3(0.0, mix(0.90, 1.27 - 0.08 * f, life), 0.0);
		float grow = smoothstep(0.0, 0.30, life) * (1.0 - life);
		d = smin(d, (length((w - c) * vec3(1.0, 0.45, 1.0)) - 0.050 * grow), 0.030);
	}
	// a round foot, so the flame grows out of its coals
	return -smin(-d, -(length(vec3(p.x, (p.y - 0.13) * 1.55, p.z)) - 0.31 - max(p.y - 0.13, 0.0) * 4.0), 0.06);
}

void vertex() {
	v_size = length(MODEL_MATRIX[1].xyz);
	v_seed = fract(fire_seed + dot(MODEL_MATRIX[3].xyz, vec3(3.71, 0.0, 5.93)));
	v_eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	v_pos = VERTEX;
	v_fade = 1.0;
	v_spark = vec3(1.0);
	if (UV2.x > 3.5) {
		// spark: rises on its own life and drifts in a lazy spiral, a little longer than wide
		float seed = fract(UV2.y + v_seed);
		float h1 = hash1(seed * 13.7 + 0.37);
		float h2 = hash1(seed * 7.31 + 3.11);
		float h3 = hash1(seed * 3.17 + 7.73);
		float life = fract(TIME * speed * (0.16 + 0.22 * h1) + h2);
		vec3 at = vec3((h3 - 0.5) * 0.70 + sin(TIME * 1.35 + seed * 21.0) * 0.12 * life, 0.20 + 1.14 * life,
			(h1 - 0.5) * 0.70 + cos(TIME * 1.10 + seed * 17.0) * 0.12 * life);
		vec3 c = (MODELVIEW_MATRIX * vec4(at, 1.0)).xyz;
		c += vec3(VERTEX.xy * vec2(1.0, 1.6), 0.0) * (0.014 + 0.016 * h2) * max(v_size, 0.65);
		VERTEX = (inverse(MODELVIEW_MATRIX) * vec4(c, 1.0)).xyz;
		v_fade = smoothstep(0.0, 0.10, life) * (1.0 - smoothstep(0.62, 1.0, life));
		v_spark = mix(col_edge.rgb, col_hot.rgb, h3);
	}
}

void fragment() {
	float t = TIME * speed;
	vec4 far = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float room = length(far.xyz / far.w) / v_size;                      // how far the ray may go, in fire sizes
	vec3 col;
	float a = 0.0;

	if (UV2.x > 3.5) {
		a = smoothstep(0.5, 0.30, length(UV - 0.5)) * v_fade * step(length(VERTEX) / v_size, room);
		col = v_spark * 1.9;
	} else {
		vec3 rd = normalize(v_pos - v_eye);
		// where the ray is inside the box
		vec3 inv = 1.0 / (rd + vec3(1e-6));
		vec3 lo = (vec3(-WIDE, -0.12, -WIDE) - v_eye) * inv;
		vec3 hi = (vec3(WIDE, TOP, WIDE) - v_eye) * inv;
		vec3 near3 = min(lo, hi);
		vec3 far3 = max(lo, hi);
		float t0 = max(max(near3.x, near3.y), max(near3.z, 0.0));
		float t1 = min(min(far3.x, far3.y), min(far3.z, room));
		if (t1 <= t0) {
			discard;
		}
		// closest point to the middle axis: outside of 0.5 there is only glow
		float flat2 = max(dot(rd.xz, rd.xz), 1e-5);
		float tc = clamp(-dot(v_eye.xz, rd.xz) / flat2, t0, t1);
		vec3 pc = v_eye + rd * tc;
		float axis = length(pc.xz);
		float ph = v_seed * 6.2831853;

		float s = t0;
		float hit = -1.0;
		float near_d = 1.0;
		float near_y = pc.y;
		float graze = 1.0;                                              // how close the ray passed a tongue in front
		float last = 1.0;
		if (axis < 0.47) {
			s = max(t0, tc - sqrt(max(0.2209 - axis * axis, 0.0) / flat2));   // start at the 0.47 cylinder
			for (int i = 0; i < 24; i++) {
				vec3 p = v_eye + rd * s;
				float d = flame(p, ph, t);
				if (d < near_d) {
					near_d = d;
					near_y = p.y;
				}
				if (d < 0.003) {
					hit = s;
					break;
				}
				if (d > last) {
					graze = min(graze, last);
				}
				last = d;
				s += max(d * 0.78, 0.012);
				if (s > t1) {
					break;
				}
			}
		}

		// warm air round the fire, gone before the box ends
		float air = length(vec3(pc.x, (pc.y - 0.42) * 0.72, pc.z)) / WIDE;
		float glow = pow(clamp(1.0 - air, 0.0, 1.0), 2.4) * 0.20 * smoothstep(0.0, 0.35, room - tc);
		vec3 glow_col = mix(col_edge.rgb, col_mid.rgb, 0.8) * 1.15;
		float px = max(length(dFdx(rd)), length(dFdy(rd))) * tc;

		float up = smoothstep(0.02, 0.80, near_y);
		vec3 skin = mix(col_mid.rgb, col_edge.rgb, up * 0.75);
		if (hit < 0.0) {
			// just beside the body: a soft seam of about two pixels
			a = (1.0 - smoothstep(0.0025, 0.004 + px * 1.6, near_d)) * 0.96;
			col = mix(skin, col_edge.rgb, 0.8) * 1.10;
		} else {
			vec3 p = v_eye + rd * hit;
			vec2 e = vec2(0.012, -0.012);
			vec3 n = normalize(e.xyy * flame(p + e.xyy, ph, t) + e.yyx * flame(p + e.yyx, ph, t)
				+ e.yxy * flame(p + e.yxy, ph, t) + e.xxx * flame(p + e.xxx, ph, t));
			float face = clamp(-dot(n, rd), 0.0, 1.0);
			// go on through the body and look for the hot parts (skip interior march on distant torches > 13m).
			float hot = 1.0;
			float core = 1.0;
			float at_hot = 0.0;
			float best = 0.0;
			if (length(v_eye) < 13.0) {
				float q = 0.04;
				for (int i = 0; i < 6; i++) {
					vec3 pi = v_eye + rd * (hit + q);
					float d = flame(pi, ph, t);
					if (d + 0.045 + 0.060 * pi.y < hot) {
						hot = d + 0.045 + 0.060 * pi.y;
						at_hot = q;
					}
					if (d + 0.092 + 0.130 * pi.y < core) {
						core = d + 0.092 + 0.130 * pi.y;
						best = q;
					}
					q += 0.092;
					if (hit + q > t1) {
						break;
					}
				}
			} else {
				hot = -0.02 * (1.0 - up);
				core = -0.02 * clamp(1.0 - up * 1.4, 0.0, 1.0);
			}
			// skin: clean orange, a deeper edge that also separates a tongue from the one behind it
			col = mix(col_edge.rgb, skin, smoothstep(0.02, 0.58, face)) * 1.10;
			float clear = exp(-max(at_hot - 0.05, 0.0) * 2.2) * smoothstep(0.10, 0.50, face);
			col = mix(col, mix(col_hot.rgb, col_mid.rgb, 0.25 * up) * 1.16, smoothstep(0.014, -0.016, hot) * clear);
			col = mix(col, col_core.rgb * 1.25, smoothstep(0.016, -0.024, core) * clear);
			col = mix(col, col_edge.rgb * 1.10, 0.75 * (1.0 - smoothstep(0.002, 0.004 + px * 3.0, graze)));
			// soft light from below on the outer tongues, as in the belly of the slime
			col += col_hot.rgb * 0.16 * clamp(-n.y, 0.0, 1.0) * (1.0 - up);
			a = mix(0.97, 0.88, up) * smoothstep(0.0, 0.035, room - hit);
		}
		col = mix(glow_col, col, a / max(a + glow * (1.0 - a), 1e-4));
		a = a + glow * (1.0 - a);
	}

	ALBEDO = col * intensity;
	ALPHA = clamp(a, 0.0, 1.0);
}
