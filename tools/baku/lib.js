// Baku v0.7.5 (Blender 5.3) shared procedural geometry & Slime-Style material library
// for Abyssal Vale. Standard Blender outward CCW winding everywhere (NO global reverse!).
// Export Y-up glTF converts Blender (+X right, +Y forward, +Z up) -> Godot (+X right, -Z forward, +Y up).

export const DEG = Math.PI / 180;

// ---------------------------------------------------------------------------
// Color & Slime-Style PBR Material Palette
// ---------------------------------------------------------------------------

export function srgbToLin(c) {
  const v = clamp(c, 0, 1);
  return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
}

export function rgb(r, g, b, a = 1) {
  return [srgbToLin(r), srgbToLin(g), srgbToLin(b), a];
}

// Calm Slime-Style palette (no near-black <20% lightness, no neon >95%, warm wood/leather shadows)
export const PALETTE = {
  // Timber & wood
  woodDark:    [0.40, 0.29, 0.21],
  woodBeam:    [0.48, 0.35, 0.25],
  woodPlank:   [0.57, 0.43, 0.30],
  woodLight:   [0.68, 0.54, 0.38],
  woodAcacia:  [0.60, 0.42, 0.28],
  woodChar:    [0.30, 0.25, 0.23],
  woodGnarl:   [0.43, 0.34, 0.28],
  bark:        [0.46, 0.35, 0.26],

  // Stone & clay (muted storybook tones)
  stoneDark:   [0.43, 0.44, 0.46],
  stoneBase:   [0.55, 0.54, 0.52],
  stoneWarm:   [0.60, 0.57, 0.52],
  stoneTrim:   [0.69, 0.67, 0.62],
  stoneMoss:   [0.38, 0.53, 0.40],
  mossSoft:    [0.33, 0.56, 0.39],
  clayOven:    [0.61, 0.47, 0.37],
  clayRim:     [0.69, 0.57, 0.46],

  // Metals (glossy cel highlight via metallic >= 0.72)
  iron:        [0.39, 0.43, 0.49],
  ironLight:   [0.52, 0.56, 0.62],
  bronze:      [0.71, 0.53, 0.29],
  bronzeDark:  [0.55, 0.40, 0.24],
  sunsteel:    [0.82, 0.65, 0.33],
  aetherSteel: [0.62, 0.76, 0.84],

  // Cloth, hide & organics
  hideTan:     [0.63, 0.48, 0.34],
  hideCream:   [0.82, 0.76, 0.63],
  leather:     [0.54, 0.38, 0.26],
  clothCream:  [0.81, 0.78, 0.70],
  clothMoss:   [0.29, 0.51, 0.46],
  clothTeal:   [0.32, 0.58, 0.55],
  clothWarm:   [0.68, 0.47, 0.36],
  parchment:   [0.83, 0.77, 0.63],
  rope:        [0.69, 0.58, 0.41],
  roast:       [0.64, 0.37, 0.25],
  bone:        [0.80, 0.76, 0.66],

  // Glider signature tones
  sporeFabric: [0.34, 0.75, 0.60],
  sporeTrim:   [0.24, 0.50, 0.43],
  sunFabric:   [0.87, 0.81, 0.64],
  sunTrim:     [0.80, 0.62, 0.30],
  sunFrame:    [0.57, 0.44, 0.29],

  // Accents & gentle emission
  ember:       [0.88, 0.43, 0.17],
  emberCore:   [0.94, 0.63, 0.24],
  ash:         [0.39, 0.38, 0.40],
  crystal:     [0.38, 0.80, 0.88],
};

export function makeMat(name, srgb, opts = {}) {
  const existing = D.materials.get(name);
  if (existing && opts.reuse !== false) return existing;
  const mat = D.materials.new(name);
  mat.use_nodes = true;
  const bsdf = mat.node_tree.nodes.get("Principled BSDF");
  if (!bsdf) return mat;

  // Guard Slime-Style luminance band softly on base colors
  const col = rgb(srgb[0], srgb[1], srgb[2], opts.alpha ?? 1);
  bsdf.inputs.get("Base Color").default_value = col;
  bsdf.inputs.get("Metallic").default_value = opts.metallic ?? 0.0;
  bsdf.inputs.get("Roughness").default_value = opts.roughness ?? 0.82;
  const spec = bsdf.inputs.get("Specular IOR Level");
  if (spec) spec.default_value = opts.specular ?? ((opts.metallic ?? 0) > 0.3 ? 0.55 : 0.28);

  if (opts.emission) {
    const ec = bsdf.inputs.get("Emission Color");
    const es = bsdf.inputs.get("Emission Strength");
    if (ec) ec.default_value = rgb(opts.emission[0], opts.emission[1], opts.emission[2], 1);
    if (es) es.default_value = opts.emissionStrength ?? 1.0;
  }
  // Viewport solid color for fast workbench previews
  mat.diffuse_color = col;
  mat.metallic = opts.metallic ?? 0.0;
  mat.roughness = opts.roughness ?? 0.82;
  return mat;
}

// ---------------------------------------------------------------------------
// Math helpers
// ---------------------------------------------------------------------------

export function clamp(v, lo, hi) {
  return v < lo ? lo : v > hi ? hi : v;
}

export function lerp(a, b, t) {
  return a + (b - a) * t;
}

export function smoothstep(a, b, x) {
  const t = clamp((x - a) / (b - a || 1e-6), 0, 1);
  return t * t * (3 - 2 * t);
}

export function vAdd(a, b) { return [a[0] + b[0], a[1] + b[1], a[2] + b[2]]; }
export function vSub(a, b) { return [a[0] - b[0], a[1] - b[1], a[2] - b[2]]; }
export function vScale(a, s) { return [a[0] * s, a[1] * s, a[2] * s]; }
export function vDot(a, b) { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; }
export function vCross(a, b) {
  return [
    a[1] * b[2] - a[2] * b[1],
    a[2] * b[0] - a[0] * b[2],
    a[0] * b[1] - a[1] * b[0],
  ];
}
export function vLen(a) { return Math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2]); }
export function vNorm(a, fallback = [0, 0, 1]) {
  const l = vLen(a);
  return l > 1e-8 ? [a[0] / l, a[1] / l, a[2] / l] : fallback.slice();
}

export function rotPointXYZ(p, rotDeg) {
  let [x, y, z] = p;
  const [rx, ry, rz] = rotDeg;
  if (rx) {
    const c = Math.cos(rx * DEG), s = Math.sin(rx * DEG);
    const ny = y * c - z * s;
    const nz = y * s + z * c;
    y = ny; z = nz;
  }
  if (ry) {
    const c = Math.cos(ry * DEG), s = Math.sin(ry * DEG);
    const nx = x * c + z * s;
    const nz = -x * s + z * c;
    x = nx; z = nz;
  }
  if (rz) {
    const c = Math.cos(rz * DEG), s = Math.sin(rz * DEG);
    const nx = x * c - y * s;
    const ny = x * s + y * c;
    x = nx; y = ny;
  }
  return [x, y, z];
}

export function transformPoint(p, opts = {}) {
  const sc = opts.scale;
  let q = p;
  if (sc != null) {
    if (Array.isArray(sc)) q = [q[0] * sc[0], q[1] * sc[1], q[2] * sc[2]];
    else q = [q[0] * sc, q[1] * sc, q[2] * sc];
  }
  if (opts.rot) q = rotPointXYZ(q, opts.rot);
  if (opts.pos) q = [q[0] + opts.pos[0], q[1] + opts.pos[1], q[2] + opts.pos[2]];
  return q;
}

export function signedVolume(verts, faces) {
  let vol = 0;
  for (const f of faces) {
    if (f.length < 3) continue;
    const a = verts[f[0]];
    for (let i = 1; i < f.length - 1; i++) {
      const b = verts[f[i]];
      const c = verts[f[i + 1]];
      vol += vDot(a, vCross(b, c)) / 6;
    }
  }
  return vol;
}

function orientFacesOutward(verts, faces) {
  if (signedVolume(verts, faces) < 0) {
    return faces.map(f => f.slice().reverse());
  }
  return faces;
}

function triArea(a, b, c) {
  return 0.5 * vLen(vCross(vSub(b, a), vSub(c, a)));
}

// ---------------------------------------------------------------------------
// Watertight Procedural MeshBuilder
// ---------------------------------------------------------------------------

export class MeshBuilder {
  constructor() {
    this.verts = [];
    this.faces = [];
    this.faceMats = [];
    this.faceSmooth = [];
    this.faceUVs = []; // optional per-face array of [u, v]
  }

  _commitPart(localVerts, localFaces, opts = {}) {
    if (opts.closed !== false) {
      localFaces = orientFacesOutward(localVerts, localFaces);
    }
    const base = this.verts.length;
    const mirrored = opts.scale && Array.isArray(opts.scale) &&
      ((opts.scale[0] < 0 ? 1 : 0) + (opts.scale[1] < 0 ? 1 : 0) + (opts.scale[2] < 0 ? 1 : 0)) % 2 === 1;

    for (const p of localVerts) {
      this.verts.push(transformPoint(p, opts));
    }
    const matIdx = opts.mat ?? 0;
    const smooth = opts.smooth ?? false;
    const uvScale = opts.uvScale ?? 0.5;

    for (let fi = 0; fi < localFaces.length; fi++) {
      const raw = localFaces[fi];
      const f = mirrored ? raw.slice().reverse() : raw;
      // Drop degenerate edges/tris
      const dedup = [];
      for (const idx of f) {
        if (dedup.length === 0 || dedup[dedup.length - 1] !== idx) dedup.push(idx);
      }
      if (dedup.length > 1 && dedup[0] === dedup[dedup.length - 1]) dedup.pop();
      if (dedup.length < 3) continue;
      if (dedup.length === 3) {
        if (triArea(localVerts[dedup[0]], localVerts[dedup[1]], localVerts[dedup[2]]) < 1e-8) continue;
      }
      const mapped = dedup.map(i => base + i);
      this.faces.push(mapped);
      this.faceMats.push(matIdx);
      this.faceSmooth.push(typeof smooth === "function" ? smooth(fi, mapped) : !!smooth);

      // Compute clean box-projected UVs in world/part space unless explicit UVs provided
      if (opts.uvs && opts.uvs[fi]) {
        const uvs = mirrored ? opts.uvs[fi].slice().reverse() : opts.uvs[fi];
        this.faceUVs.push(uvs);
      } else {
        const p0 = this.verts[mapped[0]];
        const p1 = this.verts[mapped[1]];
        const p2 = this.verts[mapped[2]];
        const n = vCross(vSub(p1, p0), vSub(p2, p0));
        const ax = Math.abs(n[0]), ay = Math.abs(n[1]), az = Math.abs(n[2]);
        const uvs = mapped.map(vi => {
          const v = this.verts[vi];
          if (az >= ax && az >= ay) return [v[0] * uvScale, v[1] * uvScale];
          if (ax >= ay && ax >= az) return [v[1] * uvScale, v[2] * uvScale];
          return [v[0] * uvScale, v[2] * uvScale];
        });
        this.faceUVs.push(uvs);
      }
    }
  }

  // Exact watertight 24-vertex chamfered box (6 main quads + 12 bevel quads + 8 corner tris).
  // Zero overlapping bevel artifacts, outward CCW verified!
  // size = [sx, sy, sz], bevel = chamfer width (clamped safely < minDim * 0.42).
  // anchor = "center" | "bottom" (bottom places minZ at pos.z).
  addChamferBox(size, opts = {}) {
    const [sx, sy, sz] = size;
    const hx = sx * 0.5, hy = sy * 0.5, hz = sz * 0.5;
    const zShift = opts.anchor === "bottom" ? hz : 0;
    const bMax = Math.min(hx, hy, hz) * 0.42;
    const b = clamp(opts.bevel ?? Math.min(sx, sy, sz) * 0.12, 0.002, bMax);

    if (b <= 0.001) {
      return this.addBox(size, opts);
    }

    const verts = [];
    const idx = new Map();
    const keyOf = (s0, s1, s2, axis) => `${s0},${s1},${s2},${axis}`;
    const signs = [-1, 1];
    // For each of the 8 octants (sx, sy, sz), 3 vertices sit back by bevel b on one axis:
    // axis 0 => x pulled to full, y & z inset by b
    // axis 1 => y pulled to full, x & z inset by b
    // axis 2 => z pulled to full, x & y inset by b
    for (const qx of signs) {
      for (const qy of signs) {
        for (const qz of signs) {
          idx.set(keyOf(qx, qy, qz, 0), verts.length);
          verts.push([qx * hx, qy * (hy - b), qz * (hz - b) + zShift]);
          idx.set(keyOf(qx, qy, qz, 1), verts.length);
          verts.push([qx * (hx - b), qy * hy, qz * (hz - b) + zShift]);
          idx.set(keyOf(qx, qy, qz, 2), verts.length);
          verts.push([qx * (hx - b), qy * (hy - b), qz * hz + zShift]);
        }
      }
    }
    const g = (qx, qy, qz, ax) => idx.get(keyOf(qx, qy, qz, ax));
    const faces = [];

    // 6 main inset faces (outward CCW)
    faces.push([g(1, -1, -1, 0), g(1, 1, -1, 0), g(1, 1, 1, 0), g(1, -1, 1, 0)]);    // +X
    faces.push([g(-1, 1, -1, 0), g(-1, -1, -1, 0), g(-1, -1, 1, 0), g(-1, 1, 1, 0)]); // -X
    faces.push([g(1, 1, -1, 1), g(-1, 1, -1, 1), g(-1, 1, 1, 1), g(1, 1, 1, 1)]);    // +Y
    faces.push([g(-1, -1, -1, 1), g(1, -1, -1, 1), g(1, -1, 1, 1), g(-1, -1, 1, 1)]); // -Y
    faces.push([g(-1, -1, 1, 2), g(1, -1, 1, 2), g(1, 1, 1, 2), g(-1, 1, 1, 2)]);    // +Z
    faces.push([g(-1, 1, -1, 2), g(1, 1, -1, 2), g(1, -1, -1, 2), g(-1, -1, -1, 2)]); // -Z

    // 12 edge bevel quads (connecting two orthogonal main face edges)
    for (const qx of signs) {
      for (const qy of signs) {
        faces.push([g(qx, qy, -1, 0), g(qx, qy, 1, 0), g(qx, qy, 1, 1), g(qx, qy, -1, 1)]);
      }
      for (const qz of signs) {
        faces.push([g(qx, -1, qz, 0), g(qx, 1, qz, 0), g(qx, 1, qz, 2), g(qx, -1, qz, 2)]);
      }
    }
    for (const qy of signs) {
      for (const qz of signs) {
        faces.push([g(-1, qy, qz, 1), g(1, qy, qz, 1), g(1, qy, qz, 2), g(-1, qy, qz, 2)]);
      }
    }

    // 8 corner bevel triangles (oriented outward automatically per face)
    for (const qx of signs) {
      for (const qy of signs) {
        for (const qz of signs) {
          const tri = [g(qx, qy, qz, 0), g(qx, qy, qz, 1), g(qx, qy, qz, 2)];
          const p0 = verts[tri[0]], p1 = verts[tri[1]], p2 = verts[tri[2]];
          const n = vCross(vSub(p1, p0), vSub(p2, p0));
          const cen = [(p0[0] + p1[0] + p2[0]) / 3, (p0[1] + p1[1] + p2[1]) / 3, (p0[2] + p1[2] + p2[2]) / 3 - zShift];
          if (vDot(n, cen) < 0) tri.reverse();
          faces.push(tri);
        }
      }
    }

    // Ensure every bevel quad faces away from box center
    for (let i = 6; i < 18; i++) {
      const f = faces[i];
      const p0 = verts[f[0]], p1 = verts[f[1]], p2 = verts[f[2]];
      const n = vCross(vSub(p1, p0), vSub(p2, p0));
      const cen = [
        (verts[f[0]][0] + verts[f[1]][0] + verts[f[2]][0] + verts[f[3]][0]) * 0.25,
        (verts[f[0]][1] + verts[f[1]][1] + verts[f[2]][1] + verts[f[3]][1]) * 0.25,
        (verts[f[0]][2] + verts[f[1]][2] + verts[f[2]][2] + verts[f[3]][2]) * 0.25 - zShift,
      ];
      if (vDot(n, cen) < 0) f.reverse();
    }

    this._commitPart(verts, faces, opts);
  }

  addBox(size, opts = {}) {
    const [sx, sy, sz] = size;
    const hx = sx * 0.5, hy = sy * 0.5, hz = sz * 0.5;
    const zShift = opts.anchor === "bottom" ? hz : 0;
    const verts = [
      [-hx, -hy, -hz + zShift], [hx, -hy, -hz + zShift], [hx, hy, -hz + zShift], [-hx, hy, -hz + zShift],
      [-hx, -hy, hz + zShift],  [hx, -hy, hz + zShift],  [hx, hy, hz + zShift],  [-hx, hy, hz + zShift],
    ];
    const faces = [
      [0, 3, 2, 1], [4, 5, 6, 7],
      [0, 1, 5, 4], [1, 2, 6, 5],
      [2, 3, 7, 6], [3, 0, 4, 7],
    ];
    this._commitPart(verts, faces, opts);
  }

  // Watertight cylinder/frustum with optional top/bottom chamfer bevels.
  // anchor = "bottom" (z in [0, h]) or "center" (z in [-h/2, h/2]).
  addCylinder(rBot, rTop, height, segs = 12, opts = {}) {
    const z0 = opts.anchor === "bottom" ? 0 : -height * 0.5;
    const z1 = z0 + height;
    const bev = opts.bevel ?? 0;
    const profile = [];
    if (bev > 0.001 && height > bev * 2.5 && rBot > bev * 1.4 && rTop > bev * 1.4) {
      profile.push([0, z0]);
      profile.push([rBot - bev, z0]);
      profile.push([rBot, z0 + bev]);
      profile.push([rTop, z1 - bev]);
      profile.push([rTop - bev, z1]);
      profile.push([0, z1]);
    } else {
      profile.push([0, z0]);
      if (rBot > 0.0005) profile.push([rBot, z0]);
      if (rTop > 0.0005) profile.push([rTop, z1]);
      profile.push([0, z1]);
    }
    this.addLathe(profile, segs, opts);
  }

  // Watertight revolved profile [[r, z], ...] around local Z axis.
  // Automatically closes poles where r <= 1e-4. Smooth shading on rings by default.
  addLathe(profile, segs = 16, opts = {}) {
    const verts = [];
    const faces = [];
    const ringIndices = [];
    const angle0 = opts.angleOffset ?? 0;

    for (const [r, z] of profile) {
      if (r <= 1e-4) {
        const pi = verts.length;
        verts.push([0, 0, z]);
        ringIndices.push({ pole: true, idx: pi });
      } else {
        const arr = [];
        for (let i = 0; i < segs; i++) {
          const a = angle0 + (i / segs) * Math.PI * 2;
          arr.push(verts.length);
          verts.push([Math.cos(a) * r, Math.sin(a) * r, z]);
        }
        ringIndices.push({ pole: false, arr });
      }
    }

    for (let ri = 0; ri < ringIndices.length - 1; ri++) {
      const a = ringIndices[ri];
      const b = ringIndices[ri + 1];
      if (a.pole && b.pole) continue;
      if (a.pole && !b.pole) {
        for (let i = 0; i < segs; i++) {
          const j = (i + 1) % segs;
          faces.push([a.idx, b.arr[j], b.arr[i]]);
        }
      } else if (!a.pole && b.pole) {
        for (let i = 0; i < segs; i++) {
          const j = (i + 1) % segs;
          faces.push([a.arr[i], a.arr[j], b.idx]);
        }
      } else {
        for (let i = 0; i < segs; i++) {
          const j = (i + 1) % segs;
          faces.push([a.arr[i], a.arr[j], b.arr[j], b.arr[i]]);
        }
      }
    }

    this._commitPart(verts, faces, { smooth: true, ...opts });
  }

  // Watertight UV sphere with merged poles (no degenerate zero-area quads).
  addSphere(radius, segsU = 14, segsV = 8, opts = {}) {
    const profile = [];
    for (let iv = 0; iv <= segsV; iv++) {
      const t = iv / segsV;
      const phi = -Math.PI * 0.5 + t * Math.PI;
      const r = iv === 0 || iv === segsV ? 0 : Math.cos(phi) * radius;
      const z = Math.sin(phi) * radius;
      profile.push([r, z]);
    }
    this.addLathe(profile, segsU, { smooth: true, ...opts });
  }

  // Extruded watertight 2D polygon [[x, y], ...] along Z from z0 to z1 with optional bevel inset.
  addExtrudePoly(poly2D, z0, z1, opts = {}) {
    const n = poly2D.length;
    if (n < 3) return;
    const bev = clamp(opts.bevel ?? 0, 0, Math.abs(z1 - z0) * 0.3);
    const bevelScale = opts.bevelScale ?? 0.92;
    let cx = 0, cy = 0;
    for (const p of poly2D) { cx += p[0]; cy += p[1]; }
    cx /= n; cy /= n;

    // Ensure CCW 2D winding
    let area2 = 0;
    for (let i = 0; i < n; i++) {
      const a = poly2D[i], b = poly2D[(i + 1) % n];
      area2 += a[0] * b[1] - b[0] * a[1];
    }
    const pts = area2 >= 0 ? poly2D : poly2D.slice().reverse();
    const scalePt = (p, s) => [cx + (p[0] - cx) * s, cy + (p[1] - cy) * s];

    const lo = Math.min(z0, z1), hi = Math.max(z0, z1);
    const rings = [];
    if (bev > 0.001) {
      rings.push(pts.map(p => [...scalePt(p, bevelScale), lo]));
      rings.push(pts.map(p => [p[0], p[1], lo + bev]));
      rings.push(pts.map(p => [p[0], p[1], hi - bev]));
      rings.push(pts.map(p => [...scalePt(p, bevelScale), hi]));
    } else {
      rings.push(pts.map(p => [p[0], p[1], lo]));
      rings.push(pts.map(p => [p[0], p[1], hi]));
    }
    this.addLoft(rings, { capStart: true, capEnd: true, smooth: false, ...opts });
  }

  // Watertight loft through closed vertex rings [ [ [x,y,z], ... ], ... ].
  // All rings must have equal vertex count. Optionally caps start & end with fan around centroid.
  addLoft(rings, opts = {}) {
    if (rings.length < 2) return;
    const m = rings[0].length;
    const verts = [];
    const faces = [];
    const rIdx = [];

    for (const ring of rings) {
      const arr = [];
      for (const p of ring) {
        arr.push(verts.length);
        verts.push([p[0], p[1], p[2]]);
      }
      rIdx.push(arr);
    }

    for (let ri = 0; ri < rIdx.length - 1; ri++) {
      const a = rIdx[ri], b = rIdx[ri + 1];
      for (let i = 0; i < m; i++) {
        const j = (i + 1) % m;
        faces.push([a[i], a[j], b[j], b[i]]);
      }
    }

    const addCap = (ringArr, reverse) => {
      let cx = 0, cy = 0, cz = 0;
      for (const vi of ringArr) {
        cx += verts[vi][0]; cy += verts[vi][1]; cz += verts[vi][2];
      }
      if (m <= 4) {
        faces.push(reverse ? ringArr.slice().reverse() : ringArr.slice());
      } else {
        const ci = verts.length;
        verts.push([cx / m, cy / m, cz / m]);
        for (let i = 0; i < m; i++) {
          const j = (i + 1) % m;
          faces.push(reverse ? [ci, ringArr[j], ringArr[i]] : [ci, ringArr[i], ringArr[j]]);
        }
      }
    };

    if (opts.capStart !== false) addCap(rIdx[0], true);
    if (opts.capEnd !== false) addCap(rIdx[rIdx.length - 1], false);

    this._commitPart(verts, faces, { closed: (opts.capStart !== false && opts.capEnd !== false), ...opts });
  }

  // Watertight swept circular/elliptical tube along a 3D polyline using parallel-transport frames.
  addTube(points, radii, segs = 10, opts = {}) {
    if (points.length < 2) return;
    const isArrR = Array.isArray(radii);
    const rxScale = opts.ellipX ?? 1.0;
    const ryScale = opts.ellipY ?? 1.0;
    const rings = [];

    let prevT = vNorm(vSub(points[1], points[0]), [0, 0, 1]);
    let ref = Math.abs(prevT[2]) < 0.9 ? [0, 0, 1] : [1, 0, 0];
    let normal = vNorm(vCross(ref, prevT), [1, 0, 0]);
    let binormal = vNorm(vCross(prevT, normal), [0, 1, 0]);

    for (let i = 0; i < points.length; i++) {
      let t;
      if (i === 0) t = vNorm(vSub(points[1], points[0]), prevT);
      else if (i === points.length - 1) t = vNorm(vSub(points[i], points[i - 1]), prevT);
      else t = vNorm(vAdd(vNorm(vSub(points[i], points[i - 1]), prevT), vNorm(vSub(points[i + 1], points[i]), prevT)), prevT);

      // Parallel transport normal onto plane perpendicular to t
      const proj = vSub(normal, vScale(t, vDot(normal, t)));
      if (vLen(proj) > 1e-5) normal = vNorm(proj);
      else {
        const alt = Math.abs(t[2]) < 0.9 ? [0, 0, 1] : [1, 0, 0];
        normal = vNorm(vCross(alt, t));
      }
      binormal = vNorm(vCross(t, normal));
      prevT = t;

      const r = Math.max(0.002, isArrR ? radii[i] : radii);
      const p = points[i];
      const ring = [];
      for (let s = 0; s < segs; s++) {
        const a = (s / segs) * Math.PI * 2;
        const ca = Math.cos(a) * r * rxScale;
        const sa = Math.sin(a) * r * ryScale;
        ring.push([
          p[0] + normal[0] * ca + binormal[0] * sa,
          p[1] + normal[1] * ca + binormal[1] * sa,
          p[2] + normal[2] * ca + binormal[2] * sa,
        ]);
      }
      rings.push(ring);
    }

    this.addLoft(rings, { capStart: opts.capStart !== false, capEnd: opts.capEnd !== false, smooth: true, ...opts });
  }

  // Watertight sculpted arch voussoir block (for true curved stone arches & hearth mouths).
  // Built in X-Z plane centered at (cx, 0, cz), extruded along Y [-depth/2, +depth/2].
  addArchVoussoir(rIn, rOut, depth, a0, a1, opts = {}) {
    const gap = opts.gap ?? 0.008;
    const da = (a1 - a0) * 0.5;
    const mid = (a0 + a1) * 0.5;
    const adj = Math.max(0.005, da - gap);
    const aa = mid - adj, ab = mid + adj;
    const hy = depth * 0.5;
    const bev = clamp(opts.bevel ?? 0.015, 0.0, Math.min(depth, rOut - rIn) * 0.25);
    const cx = opts.cx ?? 0, cz = opts.cz ?? 0;

    // 2D quad in X-Z plane, then loft along Y with chamfered front/back faces
    const pt = (r, a, y) => [cx + Math.cos(a) * r, y, cz + Math.sin(a) * r];
    const rings = [];
    if (bev > 0.001) {
      const rInB = rIn + bev * 0.55;
      const rOutB = rOut - bev * 0.55;
      const daB = Math.max(0.004, adj - bev * 0.35 / Math.max(0.2, rIn));
      rings.push([pt(rInB, mid - daB, -hy), pt(rOutB, mid - daB, -hy), pt(rOutB, mid + daB, -hy), pt(rInB, mid + daB, -hy)]);
      rings.push([pt(rIn, aa, -hy + bev), pt(rOut, aa, -hy + bev), pt(rOut, ab, -hy + bev), pt(rIn, ab, -hy + bev)]);
      rings.push([pt(rIn, aa, hy - bev), pt(rOut, aa, hy - bev), pt(rOut, ab, hy - bev), pt(rIn, ab, hy - bev)]);
      rings.push([pt(rInB, mid - daB, hy), pt(rOutB, mid - daB, hy), pt(rOutB, mid + daB, hy), pt(rInB, mid + daB, hy)]);
    } else {
      rings.push([pt(rIn, aa, -hy), pt(rOut, aa, -hy), pt(rOut, ab, -hy), pt(rIn, ab, -hy)]);
      rings.push([pt(rIn, aa, hy), pt(rOut, aa, hy), pt(rOut, ab, hy), pt(rIn, ab, hy)]);
    }
    this.addLoft(rings, { capStart: true, capEnd: true, smooth: false, ...opts });
  }

  // Watertight sculpted glider wing half (thick cambered airfoil shell).
  // side = +1 (right +X) or -1 (left -X).
  // fn(u, v) returns { x, y, zTop, zBot } for u in [0..1] (root->tip), v in [0..1] (lead->trail).
  // Automatically builds a closed loop cross-section at every span station u so every edge
  // (leading, trailing, root cap, tip cap) is 100% manifold and watertight!
  addAirfoilWing(side, segsU, segsV, evalFn, opts = {}) {
    // Explicit lead+trail finite thickness keeps every edge manifold and watertight.
    const solidRings = [];
    for (let iu = 0; iu <= segsU; iu++) {
      const u = iu / segsU;
      const sr = [];
      // Top v: 0 -> 1
      for (let iv = 0; iv <= segsV; iv++) {
        const v = iv / segsV;
        const s = evalFn(u, v);
        const midZ = (s.zTop + s.zBot) * 0.5;
        const halfT = Math.max(0.009, (s.zTop - s.zBot) * 0.5);
        sr.push([side * s.x, s.y, midZ + halfT]);
      }
      // Bottom v: 1 -> 0
      for (let iv = segsV; iv >= 0; iv--) {
        const v = iv / segsV;
        const s = evalFn(u, v);
        const midZ = (s.zTop + s.zBot) * 0.5;
        const halfT = Math.max(0.009, (s.zTop - s.zBot) * 0.5);
        sr.push([side * s.x, s.y, midZ - halfT]);
      }
      solidRings.push(sr);
    }

    // Note: mirror flipping is handled cleanly by orientFacesOutward in addLoft -> _commitPart!
    this.addLoft(solidRings, { capStart: true, capEnd: true, smooth: true, closed: true, ...opts });
  }

  // Finalize into a Blender mesh object linked to collection.
  build({ name, collection, materials, objPos = [0, 0, 0], objRotDeg = [0, 0, 0] }) {
    const mesh = D.meshes.new(`${name}_Mesh`);
    mesh.from_pydata(this.verts, [], this.faces);

    // Attach materials
    for (const m of materials) {
      mesh.materials.append(m);
    }

    // Apply per-polygon material_index & use_smooth
    const polys = mesh.polygons;
    const nPolys = polys.length;
    if (nPolys === this.faces.length) {
      const matArr = this.faceMats;
      const smArr = this.faceSmooth;
      for (let i = 0; i < nPolys; i++) {
        const p = polys[i];
        p.material_index = matArr[i];
        p.use_smooth = smArr[i];
      }
    }

    // Write clean UVMap
    const uvLayer = mesh.uv_layers.new({ name: "UVMap" });
    if (uvLayer && nPolys === this.faceUVs.length) {
      let li = 0;
      for (let fi = 0; fi < nPolys; fi++) {
        const uvs = this.faceUVs[fi];
        for (let k = 0; k < uvs.length; k++) {
          uvLayer.data[li].uv = uvs[k];
          li++;
        }
      }
    }

    mesh.update();

    const ob = D.objects.new(name, mesh);
    ob.location = objPos;
    ob.rotation_euler = [objRotDeg[0] * DEG, objRotDeg[1] * DEG, objRotDeg[2] * DEG];
    collection.objects.link(ob);
    return ob;
  }
}

// ---------------------------------------------------------------------------
// Scene & Export Helpers
// ---------------------------------------------------------------------------

export function clearScene() {
  for (const ob of [...D.objects]) {
    D.objects.remove(ob, { do_unlink: true });
  }
  for (const me of [...D.meshes]) {
    if (me.users === 0) D.meshes.remove(me);
  }
  for (const col of [...D.collections]) {
    D.collections.remove(col);
  }
}

export function makeCollection(name) {
  let col = D.collections.get(name);
  if (!col) {
    col = D.collections.new(name);
    C.scene.collection.children.link(col);
  }
  return col;
}

export function sampleCatmullRom(ctrlPts, samplesPerSeg = 6) {
  const out = [];
  const n = ctrlPts.length;
  if (n < 2) return ctrlPts.slice();
  const get = (i) => ctrlPts[clamp(i, 0, n - 1)];
  for (let i = 0; i < n - 1; i++) {
    const p0 = get(i - 1), p1 = get(i), p2 = get(i + 1), p3 = get(i + 2);
    const steps = i === n - 2 ? samplesPerSeg : samplesPerSeg - 1;
    for (let s = 0; s <= steps; s++) {
      const t = s / samplesPerSeg;
      const t2 = t * t, t3 = t2 * t;
      const pt = [0, 0, 0];
      for (let k = 0; k < 3; k++) {
        pt[k] = 0.5 * (
          2 * p1[k] +
          (-p0[k] + p2[k]) * t +
          (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2 +
          (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3
        );
      }
      out.push(pt);
    }
  }
  return out;
}

export function addLashingRing(mb, center, axis, radius, thickness, mat, segs = 12, tubeSegs = 6) {
  const n = vNorm(axis);
  const alt = Math.abs(n[2]) < 0.9 ? [0, 0, 1] : [1, 0, 0];
  const u = vNorm(vCross(alt, n));
  const v = vNorm(vCross(n, u));
  const verts = [];
  const rings = [];
  for (let i = 0; i < segs; i++) {
    const a = (i / segs) * Math.PI * 2;
    const ca = Math.cos(a), sa = Math.sin(a);
    const radDir = [u[0] * ca + v[0] * sa, u[1] * ca + v[1] * sa, u[2] * ca + v[2] * sa];
    const rc = [
      center[0] + radDir[0] * radius,
      center[1] + radDir[1] * radius,
      center[2] + radDir[2] * radius,
    ];
    const ring = [];
    for (let j = 0; j < tubeSegs; j++) {
      const b = (j / tubeSegs) * Math.PI * 2;
      const cb = Math.cos(b) * thickness, sb = Math.sin(b) * thickness;
      ring.push(verts.length);
      verts.push([
        rc[0] + radDir[0] * cb + n[0] * sb,
        rc[1] + radDir[1] * cb + n[1] * sb,
        rc[2] + radDir[2] * cb + n[2] * sb,
      ]);
    }
    rings.push(ring);
  }
  const faces = [];
  for (let i = 0; i < segs; i++) {
    const r0 = rings[i];
    const r1 = rings[(i + 1) % segs];
    for (let j = 0; j < tubeSegs; j++) {
      const j1 = (j + 1) % tubeSegs;
      faces.push([r0[j], r1[j], r1[j1], r0[j1]]);
    }
  }
  mb._commitPart(verts, faces, { mat, smooth: true, closed: true });
}
