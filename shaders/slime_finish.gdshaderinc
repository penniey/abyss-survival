// The one finish for everything that is not stone: characters, enemies, weapons, armour, loose props.
// It follows the in-game cave slime (slime_sss.gdshader): clean colour, wide soft light, shadows that stay in the
// object's own colour, a deeper coloured edge, one crisp oval highlight on metal. No black, no outline.
// Rules: .agents/skills/slime-style/SKILL.md. Used by anime_cel.gdshader and anime_cel_hero.gdshader.

#include "res://shaders/slime_light.gdshaderinc"

uniform vec4 base_color : source_color = vec4(1.0);
uniform bool use_texture = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float albedo_saturation : hint_range(0.0, 2.0) = 1.10;
// Metal: from the texture (use_metallic_map) or for the whole object (gloss, for untextured blades and gold).
uniform bool use_metallic_map = false;
uniform sampler2D metallic_tex : filter_linear_mipmap;
uniform float gloss : hint_range(0.0, 1.0) = 0.0;
uniform float matte_shine : hint_range(0.0, 1.0) = 0.0;   // highlight on non-metal, for glaze and gems
uniform vec2 highlight_size = vec2(0.20, 0.10);           // half axes of the oval

uniform bool use_emissive_map = false;
uniform sampler2D emissive_tex : source_color, filter_linear_mipmap;
uniform vec4 emissive_tint : source_color = vec4(1.0);
uniform float emissive_strength : hint_range(0.0, 4.0) = 0.0;
uniform float emissive_cover : hint_range(0.0, 1.0) = 0.0;   // 1 = glowing parts take emissive_tint fully (boss phases)
uniform float self_glow : hint_range(0.0, 1.0) = 0.13;    // own colour as light. 0.13 = normal, 1 = lit from inside

// Upper rim. At low intensity it is the slime's pale aqua; above 0.28 it takes rim_color (elites, enrage).
uniform vec4 rim_color : source_color = vec4(0.72, 0.97, 1.0, 1.0);
uniform float rim_intensity : hint_range(0.0, 3.0) = 0.15;

uniform float light_gain : hint_range(0.0, 2.0) = 0.37;
uniform float edge_strength : hint_range(0.0, 1.0) = 0.58;
uniform float under_fade : hint_range(0.0, 1.0) = 0.30;   // light top to deep underside

// How the picture gets onto the model. 0 = its own UVs, 1 = one flat front picture (swords), 2 = tiled from three sides (rocks).
uniform int map_mode = 0;
uniform vec3 map_center = vec3(0.0);
uniform vec2 map_size = vec2(1.0);
uniform float map_tile = 1.0;

// Gameplay feedback.
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 hit_flash_color : source_color = vec4(1.0, 0.96, 0.88, 1.0);
uniform float stagger_glow : hint_range(0.0, 1.0) = 0.0;
uniform vec4 stagger_glow_color : source_color = vec4(1.0, 0.16, 0.10, 1.0);
uniform vec4 signal_color : source_color = vec4(1.0, 0.45, 0.10, 1.0);
uniform float signal : hint_range(0.0, 1.0) = 0.0;        // strong edge all around: burn, venom ... and boss phases

#ifdef HERO_DYE
// The hero's clothes in other colours: hero_dye.png says which spots are blue cloth (red), cream cloth (green), leather (blue) and
// steel (alpha). The colour replaces the painted one and keeps its light and dark strokes. Alpha of a colour = how strongly.
// Red with green or blue = plain sleeve or glove: there the painting is blotchy, so only the new colour counts, alpha = how light it is.
uniform sampler2D dye_mask : filter_linear_mipmap, hint_default_black;
uniform vec4 dye_cloth : source_color = vec4(0.0);
uniform vec4 dye_cream : source_color = vec4(0.0);
uniform vec4 dye_leather : source_color = vec4(0.0);
uniform vec4 dye_steel : source_color = vec4(0.0);

vec3 dyed(vec3 c, vec2 uv, out float plain) {
	vec4 m = texture(dye_mask, uv);
	plain = smoothstep(1.1, 1.5, m.r + max(m.g, m.b)) * dye_cream.a;
	float shade = 0.4 + 0.9 * m.a;
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(c, dye_cloth.rgb * clamp(l / 0.055, 0.45, 2.2), m.r * dye_cloth.a * (1.0 - plain));
	c = mix(c, dye_cream.rgb * mix(clamp(l / 0.66, 0.35, 1.4), shade, plain), m.g * dye_cream.a);
	c = mix(c, dye_leather.rgb * mix(clamp(l / 0.060, 0.45, 2.2), shade, plain), m.b * dye_leather.a);
	return mix(c, dye_steel.rgb * clamp(l / 0.155, 0.40, 2.2), m.a * dye_steel.a * (1.0 - plain));
}
#endif

#ifdef LENS_FADE
#include "res://shaders/d_vfx_fade.gdshaderinc"
#endif

const vec3 SHINE_COLOR = vec3(0.93, 0.99, 1.0);

varying vec3 v_obj_pos;
varying vec3 v_obj_normal;

vec3 paint_at(vec2 uv) {
	if (map_mode == 1) {
		return texture(albedo_tex, (v_obj_pos.xy - map_center.xy) / map_size * vec2(1.0, -1.0) + 0.5).rgb;
	}
	if (map_mode == 2) {
		vec3 w = pow(abs(normalize(v_obj_normal)), vec3(18.0));
		w /= w.x + w.y + w.z;
		vec3 q = v_obj_pos * map_tile;
		return texture(albedo_tex, vec2(q.z, -q.y)).rgb * w.x + texture(albedo_tex, q.xz + 0.37).rgb * w.y
			+ texture(albedo_tex, vec2(q.x, -q.y) + 0.61).rgb * w.z;
	}
	return texture(albedo_tex, uv).rgb;
}

void vertex() {
	v_obj_pos = VERTEX;
	v_obj_normal = NORMAL;
}

void fragment() {
#ifdef LENS_FADE
	if (!IN_SHADOW_PASS && faded(VERTEX, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD, FRAGCOORD.xy)) { discard; }
#endif
	// Godot already turns NORMAL around on back faces. Do not flip it again.
	vec3 col = base_color.rgb;
	float plain_spot = 0.0;
	if (use_texture) {
		vec3 paint = paint_at(UV);
#ifdef HERO_DYE
		paint = dyed(paint, UV, plain_spot);
#endif
		col *= paint;
	}
	float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = max(mix(vec3(luma), col, albedo_saturation), vec3(0.0));

	float metal = gloss;
	if (use_metallic_map) {
		metal = max(metal, smoothstep(0.30, 0.70, texture(metallic_tex, UV).r) * (1.0 - plain_spot));
	}
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float top_w = smoothstep(-0.1, 0.8, wn.y);

	// Edge and underside: the same colour, deeper and purer.
	vec3 deep = col * mix(vec3(1.0), pure_hue(col), 0.7) * 0.55;
	vec3 body = mix(col, deep, smoothstep(0.62, 0.92, 1.0 - ndv) * edge_strength * (1.0 - 0.6 * top_w));
	body = mix(body, deep, under_fade * (1.0 - smoothstep(-0.75, 0.45, wn.y)));

	// Metal gets a clear light side and dark side.
	vec3 hdir = normalize(vec3(-0.40, 0.68, 0.62));
	float hv = dot(NORMAL, hdir);
	body = mix(body, mix(deep * 1.15, body * 1.16, smoothstep(-0.25, 0.85, hv)), metal * 0.75);

	// Rim light from above.
	float tinted = smoothstep(0.28, 0.50, rim_intensity);
	vec3 rim_c = mix(SLIME_RIM, rim_color.rgb, tinted);
	float rim = pow(1.0 - ndv, 2.6) * mix(0.30, 0.75, tinted) * smoothstep(0.0, 0.12, rim_intensity) * (0.12 + 0.88 * top_w);
	body = mix(body, rim_c, clamp(rim, 0.0, 0.5) * 0.6);

	float sig = pow(1.0 - ndv, 2.2) * signal;
	body = mix(body, signal_color.rgb, sig * 0.8);

	vec3 glow_px = vec3(0.0);
	if (use_emissive_map && emissive_strength > 0.001) {
		vec3 e = texture(emissive_tex, UV).rgb;
		float lum = max(e.r, max(e.g, e.b));
		glow_px = mix(e, lum * emissive_tint.rgb, mix(0.78, 1.0, emissive_cover)) * emissive_strength;
		body = mix(body, emissive_tint.rgb, clamp(lum * 1.5, 0.0, 1.0) * emissive_cover);
	}

	// One crisp oval highlight, upper left, exactly where the slime has it.
	vec3 nd = NORMAL - hdir * hv;
	vec3 hax = normalize(vec3(0.88, 0.42, 0.0));
	vec3 hay = normalize(cross(hdir, hax));
	float hd = length(vec2(dot(nd, hax) / highlight_size.x, dot(nd, hay) / highlight_size.y));
	float aa = clamp(fwidth(hd) * 1.2, 0.03, 0.5);
	float shine = (1.0 - smoothstep(1.0 - aa, 1.0 + aa, hd)) * step(0.0, hv) * 0.9 * mix(matte_shine, 1.0, metal);
	body = mix(body, SHINE_COLOR, shine * 0.80);

	// During a flash the room light steps back, so the signal colour stays pure.
	ALBEDO = body * (1.0 - clamp(max(hit_flash, stagger_glow), 0.0, 1.0));
#ifdef LACE_CUTOUT
	// Lace, scalloped hems and hair tips: the holes are in the texture.
	ALPHA = use_texture ? texture(albedo_tex, UV).a : 1.0;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
#endif
	ROUGHNESS = 0.92;
	METALLIC = 0.0;

	vec3 em = body * self_glow + rim_c * rim * mix(0.10, 0.30, tinted) + SHINE_COLOR * shine * 0.10
		+ glow_px + signal_color.rgb * sig * 0.5;
	em = mix(em, mix(col, hit_flash_color.rgb, 0.72) * 1.28, hit_flash);
	EMISSION = mix(em, stagger_glow_color.rgb * 2.2, clamp(stagger_glow, 0.0, 1.0));
}

void light() {
	// Skin stays soft: no hard shade edge across a face.
	float skin = clamp((ALBEDO.r - ALBEDO.b) * 4.0, 0.0, 1.0) * smoothstep(0.34, 0.52, ALBEDO.g);
	DIFFUSE_LIGHT += slime_light(NORMAL, LIGHT, ALBEDO, LIGHT_COLOR * ATTENUATION, skin) * light_gain;
}
