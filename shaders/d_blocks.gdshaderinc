// The blocks of floors 11-15. All of them are cut from the painted wall sheet (3.1 m, twelve blocks), either as the sheet lies on a
// wall in world space, or one whole block at a time, fitted to the side of a pier, beam or door frame so no block is cut in two.
// Paint (wash on the walls, pictures, signs) lies ON the blocks: gone at their worn rims, joints run through it.
const float WALL_TILE = 3.1;
const vec4 BLOCKS[7] = vec4[](vec4(0.3730, -0.0029, 0.7510, 0.2520), vec4(-0.0029, -0.0020, 0.3770, 0.2520), vec4(0.1221, 0.2471, 0.5029, 0.5010), vec4(0.4980, 0.2471, 0.8770, 0.5010),
	vec4(0.3711, 0.4971, 0.7520, 0.7510), vec4(-0.0020, 0.4980, 0.3760, 0.7520), vec4(0.1221, 0.7471, 0.5029, 1.0020));

// The same for the floor sheet (d_floor, slabs of a lane).
const vec4 SLABS[4] = vec4[](vec4(0.3340, -0.0039, 0.6699, 0.2500), vec4(0.4980, 0.2451, 0.8369, 0.5000), vec4(0.3311, 0.4941, 0.6709, 0.7500), vec4(0.4971, 0.7441, 0.8379, 1.0010));

// Paler rims, softer joints: calm plum lines instead of black ones.
vec3 d_cut(vec3 stone, vec3 mean, float joint) { vec3 d = stone - mean; return mean + d * mix(vec3(joint), vec3(1.45), step(vec3(0.0), d)); }

float d_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Every block is its own stone: cream, grey-mauve, dusty rose or pale.
vec3 d_tone(float id) {
	vec3 t = id < 0.40 ? vec3(1.04, 1.0, 0.90) : (id < 0.66 ? vec3(0.87, 0.91, 0.97) : (id < 0.84 ? vec3(1.04, 0.90, 0.86) : vec3(1.12, 1.09, 1.04)));
	return t * (0.92 + 0.16 * fract(id * 7.31));
}

// Where a side of `size` metres is cut: q = place on it (metres, y up). Out: block corner and size, its number, and which of its edges are outer edges.
void d_course(vec2 q, vec2 size, vec2 unit, float seed, out vec2 at, out vec2 bs, out float id, out vec4 outer) {
	float nv = max(1.0, round(size.y / unit.y));
	float ch = size.y / nv;
	float row = clamp(floor(q.y / ch), 0.0, nv - 1.0);
	float nu = max(1.0, round(size.x / unit.x));
	float bw = size.x / nu;
	float shift = (nu > 1.5 && mod(row + floor(seed * 2.0), 2.0) > 0.5) ? bw * 0.5 : 0.0;
	float k = floor((q.x + shift) / bw);
	float x0 = max(k * bw - shift, 0.0);
	float x1 = min((k + 1.0) * bw - shift, size.x);
	at = vec2(x0, row * ch);
	bs = vec2(max(x1 - x0, 0.02), ch);
	id = d_hash(vec2(k + 3.0 + seed * 17.0, row + 7.0 + seed * 5.0));
	outer = vec4(step(x0, 0.001), step(size.x - 0.001, x1), step(row, 0.5), step(nv - 1.5, row));
}

// Place in the wall sheet for the point p of a block bs metres big: rims keep their painted width, only the middle is fitted.
vec2 d_fit(vec4 r, float tile, vec2 p, vec2 bs, float id, vec4 outer) {
	vec2 rs = (r.zw - r.xy) * tile;
	const float J = 0.030;                                    // outer edges start at the pale rim, not in the joint
	p.x = mix(p.x, J + p.x * (bs.x - J) / bs.x, outer.x);
	p.x = mix(p.x, p.x * (bs.x - J) / bs.x, outer.y);
	p.y = mix(p.y, J + p.y * (bs.y - J) / bs.y, outer.z);
	p.y = mix(p.y, p.y * (bs.y - J) / bs.y, outer.w);
	if (fract(id * 13.7) > 0.5) p.x = bs.x - p.x;
	vec2 b = min(vec2(0.13), bs * 0.45);
	vec2 m = mix(b, rs - b, clamp((p - b) / max(bs - 2.0 * b, vec2(0.001)), 0.0, 1.0));
	m = mix(m, p, step(p, b));
	m = mix(m, rs - (bs - p), step(bs - b, p));
	return vec2(r.x + m.x / tile, r.w - m.y / tile);
}

vec2 d_block_uv(vec2 p, vec2 bs, float id, vec4 outer) { return d_fit(BLOCKS[int(id * 6.99)], WALL_TILE, p, bs, id, outer); }

// Colour in a picture on stone: deeper and clearer than the pale pigment of the sheets. v = 1 as painted.
vec3 d_vivid(vec3 c, float v) { return d_sat(pow(max(c, vec3(0.001)), vec3(mix(1.0, 1.30, v - 1.0))), v); }

// Distance to the nearest joint inside the block, metres.
float d_rim(vec2 p, vec2 bs) { vec2 e = min(p, bs - p); return min(e.x, e.y); }

// How much of the coloured wash is left at a point of a wall. rim = d_wall_slabs.a (0.5 = at the joint, 1 = 7 cm inside), id and centre of its block.
float d_wash(sampler2D noise, vec3 centre, float id, float rim, float brush_luma, vec3 w, float amount, vec2 edge) {
	float field = texture(noise, vec2(centre.x + centre.z, centre.y) / 11.0 + 0.43).r;
	float block = smoothstep(0.0, 0.10, amount + 0.16 - (id * 0.62 + (field - 0.5) * 1.3 + 0.12));             // some blocks lost all of it
	float fray = (texture(noise, vec2(w.x + w.z, w.y) / 1.7).g - 0.5) * 0.42 + (brush_luma - 0.45) * 0.5;
	return block * smoothstep(edge.x, edge.y, rim + fray);
}
