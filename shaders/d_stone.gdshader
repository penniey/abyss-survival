shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
// Sandstone of floors 11-15: chunky painted blocks with pale worn rims and plum joints, on every stone surface.
//   source 0  walls: the painted block sheet in world space, so walls run on from room to room; `plaster` = its coloured wash
//   source 1  built pieces (door frames, piers, beams, steps): whole blocks fitted to each side. UV = metres on the side, UV2 = its size.
//             This is the TRIM of a room, quieter than its walls: long dressed stones, warm and pale, one soft worn edge, few joints.
//             Without a size: the wall sheet. signs = 1 paints sun, lotus and scarab on tall sides (piers), one on each stone
//   source 2  a painting on UV (column shafts, capitals, friezes, ceilings). <sheet>_paint has alpha: paint on blocks; `span` = metres per UV
//             unit, `cut` = blocks in it (0 = one stone; x = 1 on a round shaft: drums, no upright joint). Without alpha: the sheet covers everything
//   source 3  painted by vertex colour (sRGB numbers), old paint worn through to the stone
// COLOR.r (0, 1, 2) or COLOR.a (3) = baked occlusion. Sand settles on ledges and climbs the foot of every wall.
#include "res://shaders/d_common.gdshaderinc"
#include "res://shaders/d_blocks.gdshaderinc"
uniform int source = 0;
uniform sampler2D wall_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_map : filter_nearest, repeat_enable;            // which block is where (d_wall_slabs)
uniform sampler2D wall_edge : filter_linear_mipmap, repeat_enable;
uniform sampler2D dressed_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sheet_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float saturation : hint_range(0.0, 2.0) = 1.0;
uniform float normal_depth : hint_range(0.0, 2.0) = 0.8;
uniform float wear : hint_range(0.0, 1.0) = 0.5;        // source 2 and 3: how much paint has gone
uniform float dust : hint_range(0.0, 2.0) = 1.0;
uniform float top_dark : hint_range(0.0, 1.0) = 0.42;
uniform vec2 uv_scale = vec2(1.0);
uniform vec2 uv_offset = vec2(0.0);
uniform vec2 span = vec2(0.0);
uniform vec2 cut = vec2(0.0);
uniform int signs = 0;
uniform int lining = 0;                                  // door stone: tall sides in low courses of one and two stones. 1 = frame, 2 = passage, darker toward its middle
uniform vec2 unit = vec2(2.2, 1.9);                       // source 1: size of a stone, metres
uniform float tile = 3.1;                                 // source 0: metres the wall sheet covers (big halls have bigger blocks)
uniform float vivid : hint_range(1.0, 2.0) = 1.35;        // strength of the old paint
uniform float joints : hint_range(0.0, 1.0) = 0.62;       // how dark the joints are
uniform float glow : hint_range(0.0, 4.0) = 0.0;         // turquoise paint shines from inside (living signs)
uniform vec3 glow_color = vec3(0.14, 0.88, 0.74);
uniform vec4 plaster : source_color = vec4(1.0, 1.0, 1.0, 0.0);   // source 0: coloured wash on the blocks (a = how much is left)
uniform vec4 dado : source_color = vec4(0.45, 0.16, 0.12, 1.0);    // the two lowest courses have their own colour
uniform vec4 dado_line : source_color = vec4(0.86, 0.62, 0.26, 1.0);
uniform float dado_y = 1.55;
global uniform vec3 depths_hero;                          // chest of the hero: stone between the camera and it dissolves (crypt_light.gd)
varying flat float seed;
varying vec3 w_pos;
varying vec3 w_nrm;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	seed = d_hash(floor(MODEL_MATRIX[3].xz * 4.0 + 0.5) + UV2 * 3.0);
}

void fragment() {
	float close = 0.0;                                       // stone right beside the camera (a doorway the hero walks through) steps back
	if (!IN_SHADOW_PASS) {
		vec3 eye = depths_hero - CAMERA_POSITION_WORLD;
		float len = length(eye);
		if (len < 8.0) {
			vec3 rel = w_pos - CAMERA_POSITION_WORLD;
			close = 1.0 - smoothstep(1.2, 4.2, length(rel));
			float along = dot(rel, eye) / (len * len);
			float off = length(rel - eye * along);
			float hole = (1.0 - smoothstep(0.55, 1.05, off)) * (1.0 - smoothstep(0.68, 0.88, along)) * step(0.0, along);
			vec2 sp = floor(FRAGCOORD.xy);
			if (hole * 0.94 > fract(52.9829189 * fract(dot(sp, vec2(0.06711056, 0.00583715))))) discard;
		}
	}
	vec3 n = normalize(w_nrm);
	vec3 a = abs(n);
	bool side_x = a.x > a.z;
	bool flat_y = a.y > 0.72;
	vec2 p = flat_y ? w_pos.xz : (side_x ? vec2(w_pos.z, -w_pos.y) : vec2(w_pos.x, -w_pos.y));
	float foot_n = texture(noise_tex, vec2(w_pos.x + w_pos.z, w_pos.y * 0.4) / 6.0).g;
	vec3 bw = pow(a, vec3(6.0));                                      // round shafts: blend the three directions, no seam
	bw /= bw.x + bw.y + bw.z;
	vec3 brush = texture(dressed_tex, w_pos.zy / 2.6).rgb * bw.x + texture(dressed_tex, w_pos.xz / 2.6).rgb * bw.y + texture(dressed_tex, w_pos.xy / 2.6).rgb * bw.z;
	vec3 mean = textureLod(wall_tex, vec2(0.0), 10.0).rgb;
	float ao = source == 3 ? COLOR.a : COLOR.r;
	vec3 col;
	vec3 stone = brush;
	float lit = 0.0;
	float id = 0.3;
	float rim = 1.0;                          // 0.5 at the joint, 1 well inside the block (as in d_wall_slabs)
	vec3 nm = vec3(0.5, 0.5, 1.0);
	bool sheet_wall = source == 0 || (source == 1 && UV2.x < 0.01);
	vec2 q = source == 2 ? fract(UV) * span : UV;
	vec2 dx = source == 2 ? dFdx(UV) * span : dFdx(UV);
	vec2 dy = source == 2 ? dFdy(UV) * span : dFdy(UV);
	if (sheet_wall) {
		float tl = source == 0 ? tile : WALL_TILE;
		vec2 uv = p / tl;
		stone = textureGrad(wall_tex, uv, dFdx(p) / tl, dFdy(p) / tl).rgb;
		nm = textureGrad(wall_n, uv, dFdx(p) / tl, dFdy(p) / tl).xyz;
		vec4 sm = textureLod(wall_map, uv, 0.0);
		vec2 cell = floor(uv - sm.rg + 0.5);
		id = d_hash(cell + sm.b * 31.0 + (side_x ? 0.5 : 0.0));
		rim = textureGrad(wall_edge, uv, dFdx(p) / tl, dFdy(p) / tl).a;
		stone = d_cut(stone, mean, joints * 0.80);
		if (plaster.a > 0.0 && source == 0 && !flat_y) {
			vec2 c = (cell + sm.rg) * tl;
			vec3 centre = side_x ? vec3(w_pos.x, -c.y, c.x) : vec3(c.x, -c.y, w_pos.z);
			float on = d_wash(noise_tex, centre, id, rim, d_luma(brush), w_pos, plaster.a, vec2(0.60, 0.92));
			vec3 coat = centre.y < dado_y ? dado.rgb : plaster.rgb;
			float ln = smoothstep(0.050, 0.042, abs(w_pos.y - dado_y - 0.17 + (foot_n - 0.5) * 0.03));
			coat = mix(coat, dado_line.rgb, ln);
			coat *= mix(1.0, 0.92 + 0.16 * fract(id * 5.7), 1.0) * mix(vec3(1.0), d_tone(id), 0.6) * pow(max(stone / mean, vec3(0.02)), vec3(0.9));             // brush strokes and joints of the block stay
			vec3 bare = d_sat(stone * d_tone(id), 0.72);
			stone = mix(bare, coat, on * 0.88) / max(d_tone(id), vec3(0.01));
		}
	} else if ((source == 1) || (source == 2 && cut.x > 0.0)) {
		vec2 size = source == 1 ? UV2 : span;
		vec2 at, bs; vec4 outer;
		bool door = source == 1 && lining > 0 && size.y > 3.0;
		d_course(q, size, source == 1 ? (door ? vec2(9.0, 0.88) : unit) : span / cut, source == 1 ? seed : 0.6, at, bs, id, outer);
		if (door && mod(floor(at.y / 0.88 + 0.5), 2.0) > 0.5 && size.x > 0.5) {                 // every second course is two stones, cut in another place each time
			float x = size.x * (0.36 + 0.28 * fract(id * 5.3));
			bool right = q.x > x;
			at.x = right ? x : 0.0;
			bs.x = right ? size.x - x : x;
			outer.xy = right ? vec2(0.0, 1.0) : vec2(1.0, 0.0);
			id = fract(id + (right ? 0.37 : 0.0));
		}
		if (source == 2) { outer = vec4(0.0); id = d_hash(vec2(id, floor(UV.x) + floor(UV.y) * 3.0)); }
		vec2 at_p = q - at;
		bool drum = source == 2 && cut.x < 1.5;
		if (drum) at_p.x = 0.14 + abs(mod(at_p.x, span.x * 0.5) - span.x * 0.25) * min(1.0, (bs.x - 0.28) / (span.x * 0.25));      // goes round without a seam
		vec2 uv = d_block_uv(at_p, bs, id, outer);
		stone = textureGrad(wall_tex, uv, dx / WALL_TILE, dy / WALL_TILE).rgb;
		nm = textureGrad(wall_n, uv, dx / WALL_TILE, dy / WALL_TILE).xyz;
		rim = textureGrad(wall_edge, uv, dx / WALL_TILE, dy / WALL_TILE).a;
		stone = d_cut(stone, mean, joints);
		if (lining > 0) stone = mix(mean, stone, 0.58);
		float inner = smoothstep(0.035, 0.12, drum ? min(at_p.y, bs.y - at_p.y) : d_rim(at_p, bs));      // dressed stone: only its worn edge is seen
		stone = mix(stone, brush, inner * 0.85);
		nm = mix(nm, vec3(0.5, 0.5, 1.0), inner * 0.85);
		rim = mix(rim, 1.0, inner);
		stone *= mix(vec3(1.0), d_tone(id), 0.35) * vec3(1.10, 1.06, 1.01) / max(d_tone(id), vec3(0.01));
	}
	stone *= d_tone(id);
	float gone = brush.r * 0.9 + (texture(noise_tex, vec2(w_pos.x + w_pos.z, w_pos.y) / 1.9).g - 0.5) * 0.9 + (texture(noise_tex, vec2(w_pos.x - w_pos.z, w_pos.y) / 6.0 + 0.4).r - 0.5) * 1.2;
	float keep = (1.0 - smoothstep(0.62, 1.05, gone + (wear - 0.5) * 0.8)) * smoothstep(0.56, 0.86, rim + (brush.r - 0.5) * 0.4);      // paint: off at the worn rims, thin in rubbed places
	// Old signs on piers and shafts: many stones are empty, every sign is worn in its own way, the larger ones lie across a joint.
	float scuff = texture(noise_tex, vec2(w_pos.x + w_pos.z, w_pos.y) / 1.3 + seed * 7.0).g + (brush.r - 0.5) * 0.55 + (texture(noise_tex, vec2(w_pos.x - w_pos.z, w_pos.y) / 3.1 + seed * 3.0).r - 0.5) * 0.5;
	if (source == 1 && signs > 0 && UV2.y > 4.0 && UV2.x > 0.8) {
		float face = d_hash(vec2(seed * 91.0 + (side_x ? 3.0 : 0.0), n.x + n.z > 0.0 ? 5.0 : 11.0));
		int plan = int(face * 5.99);
		vec3 one = plan == 0 ? vec3(0.50, 0.92, 1.0) : (plan == 1 ? vec3(0.345, 1.16, 1.0) : (plan == 2 ? vec3(0.167, 0.92, 1.0) : (plan == 3 ? vec3(0.655, 1.16, 1.0) : (plan == 4 ? vec3(0.83, 0.92, 1.0) : vec3(0.47, 1.10, 1.0)))));
		vec3 two = plan == 2 ? vec3(0.80, 1.04, 1.0) : (plan == 1 ? vec3(0.85, 0.86, 1.0) : vec3(0.0));
		for (int i = 0; i < 2; i++) {
			vec3 sg = i == 0 ? one : two;
			if (sg.z < 0.5) continue;
			float h = fract(face * 13.7 + float(i) * 0.41);
			int w = int(h * 2.99);
			vec2 g = (UV - vec2(UV2.x * (0.5 + (fract(h * 7.0) - 0.5) * 0.06), UV2.y * sg.x)) / (vec2(0.78, 0.94) * sg.y);
			vec2 gs = vec2(0.78, 0.94) * sg.y;
			vec4 r = w == 0 ? vec4(0.0775, 0.337, 0.193, 0.326) : (w == 1 ? vec4(0.426, 0.337, 0.193, 0.326) : vec4(0.7925, 0.337, 0.193, 0.326));
			vec4 s = textureGrad(sheet_tex, r.xy + vec2(0.5 + g.x, 0.5 - g.y) * r.zw, vec2(dx.x, -dx.y) / gs * r.zw, vec2(dy.x, -dy.y) / gs * r.zw);
			float inside = step(abs(g.x), 0.499) * step(abs(g.y), 0.499);
			float left = 1.0 - smoothstep(-0.05, 0.07, scuff - mix(0.84, 0.75, fract(h * 11.0)));       // 30 to 50 % is gone
			vec3 pic = d_sat(d_vivid(s.rgb, vivid), w == 0 ? 0.64 : 0.88);
			stone = mix(stone, pic * pow(max(stone / mean, vec3(0.02)), vec3(0.85)), s.a * inside * left * mix(0.35, 1.0, keep) * 0.86);
		}
	}
	if (source == 2) {
		vec2 puv = UV * uv_scale + uv_offset;
		vec4 paint = texture(sheet_tex, puv);
		if (cut.x > 0.5 && cut.x < 1.5 && span.y > 2.0 && puv.y > 0.30 && puv.y < 0.755) {        // the three signs of a shaft
			float turn = floor(fract(puv.x) * 3.0);
			float h = d_hash(vec2(seed * 57.0 + turn, 4.0));
			vec2 mid = vec2(turn < 0.5 ? 0.174 : (turn < 1.5 ? 0.5225 : 0.889), 0.50);
			float big = fract(h * 9.1) > 0.45 ? 1.30 : 1.0;
			vec2 at = mid + (vec2(fract(puv.x), puv.y + (big > 1.1 ? 0.045 : 0.0)) - mid) / big;
			paint = textureGrad(sheet_tex, at, dFdx(UV) * uv_scale / big, dFdy(UV) * uv_scale / big);
			paint.a *= step(abs(at.y - 0.50), 0.18) * step(0.5, h) * (1.0 - smoothstep(-0.05, 0.07, scuff - mix(0.84, 0.75, fract(h * 11.0)))) * 0.88;
			paint.rgb = d_sat(paint.rgb, turn < 0.5 ? 0.64 : 0.88);
		}
		vec3 grain = clamp(stone / mean, vec3(0.2), vec3(1.5));
		stone = mix(stone, (cut.x > 1.5 ? paint.rgb : d_vivid(paint.rgb, vivid)) * grain, paint.a * (cut.x > 0.0 ? mix(0.66, 1.0, keep) : 1.0) * 0.95);
		lit = smoothstep(0.05, 0.22, paint.g - paint.r) * paint.a;
	} else if (source == 3) {
		vec3 paint = pow(COLOR.rgb, vec3(2.2));
		float off = smoothstep(0.62, 1.05, gone + (wear - 0.5) * 0.8);
		stone = mix(paint * clamp(brush / mean, vec3(0.6), vec3(1.4)), brush, off * 0.80);
		lit = smoothstep(0.08, 0.30, paint.g - paint.r) * (1.0 - off);
	}
	col = d_sat(stone * tint.rgb, plaster.a > 0.0 && source == 0 ? 0.76 : (source >= 2 ? saturation * 0.92 : saturation));
	float patch_n = texture(noise_tex, vec2(w_pos.x + w_pos.z, w_pos.y * 1.3) / 13.0 + 0.17).r;       // broad weathering over many blocks
	col *= mix(vec3(0.84, 0.86, 0.92), vec3(1.05, 1.04, 1.0), smoothstep(0.32, 0.62, patch_n));
	// sand
	vec3 sand = texture(sand_tex, w_pos.xz / 2.7 + w_pos.y * 0.13).rgb;
	float ledge = smoothstep(0.62, 0.95, n.y) * smoothstep(0.30, 0.52, foot_n + 0.10);
	float climb = 1.0 - smoothstep(0.0, 0.16 + 0.75 * smoothstep(0.35, 0.75, foot_n), w_pos.y);
	float s = clamp(max(ledge, climb * 0.85) * dust, 0.0, 1.0);
	col = mix(col, d_sat(sand, 0.70), s);
	// shade
	float foot = smoothstep(0.0, 0.55, w_pos.y);
	float occ = mix(0.62, 1.0, foot) * mix(1.0, ao, 0.92);
	vec3 deep = pow(max(col, vec3(0.001)), vec3(1.0, 1.14, 1.0)) * vec3(0.72, 0.76, 0.95);        // occluded stone turns dusk blue
	col = mix(deep * 0.55, col, occ);
	col *= mix(vec3(1.0), vec3(0.50, 0.54, 0.68), smoothstep(3.4, 9.0, w_pos.y) * top_dark * 1.6);
	col *= mix(vec3(1.0), vec3(0.56, 0.60, 0.70), close);
	if (lining == 2) col *= mix(vec3(0.90, 0.91, 0.95), vec3(0.34, 0.39, 0.52), smoothstep(0.0, 0.85, UV.x / max(UV2.x, 0.01)));
	else if (lining == 1) col *= vec3(0.90, 0.92, 0.95);
	ALBEDO = col;
	ROUGHNESS = 0.92;
	SPECULAR = 0.12;
	if (sheet_wall) {
		vec3 t = flat_y ? vec3(1.0, 0.0, 0.0) : (side_x ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0));
		vec3 b = flat_y ? vec3(0.0, 0.0, 1.0) : vec3(0.0, -1.0, 0.0);
		TANGENT = normalize((VIEW_MATRIX * vec4(t, 0.0)).xyz);
		BINORMAL = normalize((VIEW_MATRIX * vec4(b, 0.0)).xyz);
		NORMAL_MAP = nm;
		NORMAL_MAP_DEPTH = normal_depth * (1.0 - s);
	} else if (source == 1 || source == 2) {                   // tangents from the way the metres run over the surface
		vec3 px = dFdx(VERTEX), py = dFdy(VERTEX);
		vec3 u = cross(py, NORMAL) * dx.x + cross(NORMAL, px) * dy.x;
		vec3 v = cross(py, NORMAL) * dx.y + cross(NORMAL, px) * dy.y;
		float k = max(dot(u, u), dot(v, v));
		if (k > 1e-14) {
			vec2 b = (nm.xy * 2.0 - 1.0) * normal_depth * 0.8 * (1.0 - s) * (FRONT_FACING ? 1.0 : -1.0);
			NORMAL = normalize(NORMAL + (u * b.x + v * b.y) / sqrt(k) * sign(dot(cross(px, py), NORMAL) + 1e-9));
		}
	}
	EMISSION = col * d_bounce(n, w_pos.y) * mix(0.45, 1.0, occ) * depths_fill + glow_color * lit * glow * (1.0 - s);
}
