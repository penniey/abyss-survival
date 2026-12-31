shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
// Stratum E glowing water = shaders/f1_water.gdshader (the fountain water: ripples, refraction, short reflection march,
// foam, glints) plus what thin ribbons and pools on a flat floor need:
//  - the bed is virtual: COLOR.r 0 (shore) .. 1 (middle) x bed_depth; real things standing in the water still get foam
//  - UV = metres (across, along) so streams flow along their course; COLOR.a fades the surface out
//  - the shallows, the shore line and the caustic glints emit light in HDR (glow)
#include "res://shaders/f1_common.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

group_uniforms palette;
uniform vec4 shallow_color : source_color = vec4(0.16, 0.50, 0.54, 1.0);
uniform vec4 deep_color : source_color = vec4(0.03, 0.17, 0.25, 1.0);
uniform vec4 foam_color : source_color = vec4(0.75, 0.96, 0.95, 1.0);
uniform vec4 sky_color : source_color = vec4(0.24, 0.46, 0.54, 1.0);   // reflection fallback
uniform float absorb : hint_range(0.1, 12.0) = 1.6;          // depth (m) -> deep colour speed
uniform float clarity : hint_range(0.0, 1.0) = 0.65;        // how much bed shows through in shallows

uniform float bed_depth : hint_range(0.0, 2.0) = 0.45;
uniform vec4 glow_color : source_color = vec4(0.30, 1.0, 0.78, 1.0);
uniform float glow : hint_range(0.0, 6.0) = 1.0;
uniform float gain = 1.0;                // HDR level of the environment in use, set by FungalMats

group_uniforms waves;
uniform float wave_scale : hint_range(0.1, 3.0) = 0.55;
uniform float wave_strength : hint_range(0.0, 2.0) = 0.28;
uniform vec2 flow = vec2(0.45, 0.25);
uniform float ripple_strength : hint_range(0.0, 2.0) = 0.55;
uniform float ripple_cell : hint_range(0.8, 8.0) = 3.0;

group_uniforms reflection;
uniform float reflect_strength : hint_range(0.0, 2.0) = 1.25;
uniform float fresnel_power : hint_range(0.5, 8.0) = 2.6;
uniform float refract_amount : hint_range(0.0, 0.2) = 0.04;
uniform float glint : hint_range(0.0, 3.0) = 0.55;
uniform float lamp_glint : hint_range(0.0, 1.0) = 1.0;       // hard glints of real lights; 0 on the wide pools of the Rift arena

group_uniforms shore;
uniform float foam_width : hint_range(0.02, 1.0) = 0.07;
uniform float foam_amount : hint_range(0.0, 2.0) = 0.45;
uniform float edge_glow : hint_range(0.0, 2.0) = 0.28;

varying vec3 w_pos;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 view_from_depth(mat4 ipm, vec2 uv, float d) {
	vec4 v = ipm * vec4(uv * 2.0 - 1.0, d, 1.0);
	return v.xyz / v.w;
}

// height-field-ish normal offset from the baked noise (2 smooth scrolling layers, zero high-freq shimmer)
vec2 wave_grad(vec2 p, float t) {
	vec2 g = vec2(0.0);
	vec2 u1 = p * 0.30 * wave_scale + flow * t * 0.035;
	vec2 u2 = p * 0.72 * wave_scale - flow.yx * t * 0.045;
	float e = 0.005;
	float h1 = texture(noise_tex, u1).g;
	g += vec2(texture(noise_tex, u1 + vec2(e, 0.0)).g - h1, texture(noise_tex, u1 + vec2(0.0, e)).g - h1) / e * 0.012;
	float h2 = texture(noise_tex, u2).r;
	g += vec2(texture(noise_tex, u2 + vec2(e, 0.0)).r - h2, texture(noise_tex, u2 + vec2(0.0, e)).r - h2) / e * 0.010;
	return g * wave_strength;
}

// expanding drop rings, 2x2 nearest grid cells (covers max R = 0.42 seamlessly at 2.25x less cost)
vec2 ripple_grad(vec2 p, float t) {
	vec2 q = p / ripple_cell;
	vec2 ip = floor(q - 0.5);
	vec2 res = vec2(0.0);
	for (int j = 0; j <= 1; j++) {
		for (int i = 0; i <= 1; i++) {
			vec2 c = ip + vec2(float(i), float(j));
			vec2 h = f1_hash22(c);
			vec2 ctr = c + 0.25 + h * 0.5;
			float ph = fract(t * (0.16 + h.x * 0.10) + h.y * 7.0);
			vec2 dv = (q - ctr) * ripple_cell;
			float r = length(dv);
			float R = ph * ripple_cell * 0.42;
			float x = r - R;
			float env = exp(-x * x * 90.0) * (1.0 - ph) * (1.0 - ph);
			float w = cos(x * 38.0) * env;
			res += normalize(dv + 0.0001) * w * 0.35;
		}
	}
	return res * ripple_strength;
}

void fragment() {
	float t = TIME;
	vec2 gr = wave_grad(UV, t) + ripple_grad(UV, t);
	vec3 wn = normalize(vec3(-gr.x, 1.0, -gr.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	vec3 vdir = normalize(VERTEX);
	float ndv = clamp(dot(NORMAL, -vdir), 0.0, 1.0);

	// --- depth below the surface (vertical metres) ---------------------------------------------------
	float sd = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec3 sv = view_from_depth(INV_PROJECTION_MATRIX, SCREEN_UV, sd);
	vec3 s_world = (INV_VIEW_MATRIX * vec4(sv, 1.0)).xyz;
	float real = max(w_pos.y - s_world.y, 0.0);
	float wob = texture(noise_tex, UV * 0.35).r - 0.5;                       // the painted shore is never a straight line
	float wdepth = max(COLOR.r + wob * 0.30 * (1.0 - COLOR.r), 0.0) * bed_depth;
	float thick = wdepth * 2.0;

	// --- refraction (fades smoothly to 0 at shallow shores & solid edges; smooth depth-safe mask) ---
	float depth_fade = smoothstep(0.05, 0.25, wdepth) * smoothstep(0.05, 0.25, thick) * smoothstep(0.0, 0.008, real);
	vec2 off = (VIEW_MATRIX * vec4(wn.x, 0.0, wn.z, 0.0)).xy * refract_amount * depth_fade;
	vec2 ruv = clamp(SCREEN_UV + off, vec2(0.002), vec2(0.998));
	float rd = textureLod(depth_tex, ruv, 0.0).r;
	vec3 rv = view_from_depth(INV_PROJECTION_MATRIX, ruv, rd);
	float safe_refract = smoothstep(-0.005, 0.06, VERTEX.z - rv.z);
	vec3 bed_raw = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	vec3 bed_ref = textureLod(screen_tex, ruv, 0.0).rgb;
	vec3 bed = mix(bed_raw, bed_ref, safe_refract);
	float k = 1.0 - exp(-wdepth * absorb);
	vec3 shallow = shallow_color.rgb;
	vec3 under = mix(bed * mix(vec3(1.0), shallow * 1.5, 1.0 - clarity * 0.7), bed * 0.25 + shallow * 0.35, smoothstep(0.0, 0.6, k) * (1.0 - clarity * 0.4));
	under = mix(under, deep_color.rgb, smoothstep(0.1, 1.0, k) * 0.92);
	under = mix(under, shallow * 0.5 + deep_color.rgb * 0.5, 0.12);

	// --- screen-space reflection (lean 10-step march with calmer normal & soft mip blend for zero jitter) ---
	vec3 wn_refl = normalize(vec3(-gr.x * 0.45, 1.0, -gr.y * 0.45));
	vec3 n_refl = normalize((VIEW_MATRIX * vec4(wn_refl, 0.0)).xyz);
	vec3 rdir = reflect(vdir, n_refl);
	vec3 refl = sky_color.rgb * (0.7 + 0.5 * wn.y);
	float refl_fade = smoothstep(0.04, 0.20, wdepth);
	if (rdir.z < 0.0 && refl_fade > 0.02) {
		vec3 p = VERTEX;
		float stp = 0.22;
		for (int i = 0; i < 10; i++) {
			p += rdir * stp;
			stp *= 1.32;
			vec4 c = PROJECTION_MATRIX * vec4(p, 1.0);
			if (c.w <= 0.0) { break; }
			vec2 uv = c.xy / c.w * 0.5 + 0.5;
			if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) { break; }
			vec3 sp = view_from_depth(INV_PROJECTION_MATRIX, uv, textureLod(depth_tex, uv, 0.0).r);
			float dz = p.z - sp.z;
			float band = 0.45 + stp * 0.95;
			if (dz < 0.0 && dz > -band) {
				vec2 edge = smoothstep(0.0, 0.10, uv) * (1.0 - smoothstep(0.90, 1.0, uv));
				float thickness_fade = 1.0 - smoothstep(band * 0.45, band, -dz);
				float hit_w = edge.x * edge.y * thickness_fade * refl_fade;
				refl = mix(refl, textureLod(screen_tex, uv, 1.5).rgb, hit_w);
				break;
			}
		}
	}
	float fres = mix(0.06, 1.0, pow(1.0 - ndv, fresnel_power)) * reflect_strength;
	fres = clamp(fres, 0.0, 0.92);
	vec3 col = mix(under, refl, fres);

	// --- painted glints (torch / shaft sparkle) -----------------------------------------------------------
	float gl = texture(noise_tex, UV * 1.1 * wave_scale + vec2(t * 0.02, -t * 0.015)).a;
	float gl2 = texture(noise_tex, UV * 0.45 * wave_scale - vec2(t * 0.012, t * 0.02)).g;
	float sparkle = smoothstep(0.93, 1.0, gl * 0.5 + gl2 * 0.65 + gr.x * 0.5);
	col += sparkle * glint * 0.35 * vec3(0.6, 1.0, 1.0) * (0.4 + fres);

	// --- shoreline foam + edge highlight ---------------------------------------------------------------
	float nfoam = texture(noise_tex, UV * 1.3 + vec2(t * 0.03, t * 0.02)).b;
	float band = foam_width * (0.55 + 0.9 * nfoam);
	float foam = (1.0 - smoothstep(band * 0.55, band, wdepth)) * foam_amount;
	float foam2 = (1.0 - smoothstep(0.0, 0.05, abs(wdepth - band * 1.7 - sin(t * 0.8 + UV.x + UV.y) * 0.03))) * 0.35 * foam_amount;
	foam = clamp(foam + foam2 * step(0.5, nfoam + 0.3), 0.0, 1.0);
	foam = max(foam, (1.0 - smoothstep(0.004, 0.018, real)) * 0.5 * smoothstep(0.25, 0.60, COLOR.r));          // around stems, stones and feet
	col = mix(col, foam_color.rgb * 0.85, foam * 0.85);
	float shore = 1.0 - smoothstep(0.0, 0.45 * bed_depth, wdepth);
	col += shallow * shore * edge_glow * 0.25;
	// living light: two crossing taps of the same ripple noise give soft caustic threads, strongest in the shallows
	float c1 = texture(noise_tex, UV * 0.42 + gr * 0.12 + flow * t * 0.020).r;
	float c2 = texture(noise_tex, UV * 0.61 - gr * 0.12 - flow.yx * t * 0.026 + 0.37).g;
	float thread = 1.0 - smoothstep(0.0, 0.055, abs(c1 - c2));
	col += glow_color.rgb * glow * gain * (thread * thread * (0.10 + 0.22 * shore) + shore * 0.16 + foam * 0.35 + sparkle * 0.4);

	ALBEDO = vec3(0.0);
	EMISSION = col;
	ALPHA = clamp(COLOR.a, 0.0, 1.0);
	ROUGHNESS = 0.1;
	SPECULAR = 0.0;
}

void light() {
	// tiny painted glint from real lights: torches skate across the ripples
	vec3 h = normalize(VIEW + LIGHT);
	float sp = pow(max(dot(NORMAL, h), 0.0), 220.0);
	SPECULAR_LIGHT += min(LIGHT_COLOR * ATTENUATION, vec3(0.9)) * smoothstep(0.35, 0.6, sp) * 1.4 * lamp_glint;
}
