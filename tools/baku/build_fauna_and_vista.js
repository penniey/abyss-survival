// Builds 8 watertight outward-CCW realistic-anime fauna, monster, and open-sky vista .glb assets
// for Abyssal Vale using Baku v0.7.5 (Blender 5.3).
//
// Run with:
//   BAKU_RUNTIME_DIR=/tmp/baku /home/antigravity/.local/bin/ba --session baku_fauna script \
//     /home/antigravity/abyss_survival/tools/baku/build_fauna_and_vista.js \
//     --root /home/antigravity/abyss_survival/assets/models \
//     --module_paths '["/home/antigravity/abyss_survival/tools/baku"]'
//
// Orientation contract:
//   Blender (+X right, +Y forward, +Z up) -> glTF / Godot (+X right, -Z forward, +Y up).
//   Standard Blender outward CCW winding everywhere (NO global .reverse()!).
//   ALL 5 fauna/monsters face Blender +Y (Godot -Z) with feet/hooves/paws/claws flush at z = 0 (Godot y = 0).

import {
  DEG,
  makeMat,
  MeshBuilder,
  clearScene,
  makeCollection,
  sampleCatmullRom,
  lerp,
  clamp,
  smoothstep,
  vAdd,
  vSub,
  vScale,
  vDot,
  vCross,
  vLen,
  vNorm,
  rotPointXYZ,
} from "./lib.js";

const FAUNA_DIR = "/home/antigravity/abyss_survival/assets/models/fauna";
const VISTA_DIR = "/home/antigravity/abyss_survival/assets/models/vista";
const PREVIEW_DIR = "/tmp/baku/scratch/fauna_preview";

// ---------------------------------------------------------------------------
// Deterministic pseudo-random / organic sculpting math helpers
// ---------------------------------------------------------------------------

function hash01(n) {
  const s = Math.sin(n * 127.1 + 311.7) * 43758.5453123;
  return s - Math.floor(s);
}

function groundMeshAtZ0(mb, targetZ = 0) {
  if (mb.verts.length === 0) return 0;
  let minZ = Infinity;
  for (const v of mb.verts) if (v[2] < minZ) minZ = v[2];
  const dz = targetZ - minZ;
  if (Math.abs(dz) > 1e-6) {
    for (const v of mb.verts) v[2] += dz;
  }
  return dz;
}

function computeMbBounds(mb) {
  const min = [Infinity, Infinity, Infinity];
  const max = [-Infinity, -Infinity, -Infinity];
  for (const v of mb.verts) {
    for (let k = 0; k < 3; k++) {
      if (v[k] < min[k]) min[k] = v[k];
      if (v[k] > max[k]) max[k] = v[k];
    }
  }
  return {
    min,
    max,
    size: [max[0] - min[0], max[1] - min[1], max[2] - min[2]],
    center: [(min[0] + max[0]) * 0.5, (min[1] + max[1]) * 0.5, (min[2] + max[2]) * 0.5],
  };
}

// Smooth Catmull-Rom interpolation across arbitrary numeric-array records
function sampleStations(stations, samplesPerSeg = 4) {
  const n = stations.length;
  if (n < 2) return stations.slice();
  const keys = Object.keys(stations[0]).filter(k => k !== "p");
  const get = i => stations[clamp(i, 0, n - 1)];
  const cr = (a, b, c, d, t) => {
    const t2 = t * t, t3 = t2 * t;
    return 0.5 * (
      2 * b +
      (-a + c) * t +
      (2 * a - 5 * b + 4 * c - d) * t2 +
      (-a + 3 * b - 3 * c + d) * t3
    );
  };
  const out = [];
  for (let i = 0; i < n - 1; i++) {
    const s0 = get(i - 1), s1 = get(i), s2 = get(i + 1), s3 = get(i + 2);
    const steps = i === n - 2 ? samplesPerSeg : samplesPerSeg - 1;
    for (let step = 0; step <= steps; step++) {
      const t = step / samplesPerSeg;
      const rec = {
        p: [
          cr(s0.p[0], s1.p[0], s2.p[0], s3.p[0], t),
          cr(s0.p[1], s1.p[1], s2.p[1], s3.p[1], t),
          cr(s0.p[2], s1.p[2], s2.p[2], s3.p[2], t),
        ],
      };
      for (const k of keys) {
        const v1 = s1[k] ?? 0, v2 = s2[k] ?? 0;
        rec[k] = lerp(v1, v2, t);
      }
      out.push(rec);
    }
  }
  return out;
}

// Sculpted anatomical multi-ring loft along an arbitrary 3D Catmull-Rom spine.
// Up-anchored orthonormal basis prevents twisting along animal spines & necks!
// Station fields: { p:[x,y,z], rx, rz, crest?, flatBot?, pinch?, rib?, bellyDrop?, yaw? }
function addAnatLoft(mb, stations, segs = 14, opts = {}) {
  const samplesPerSeg = opts.samples ?? 3;
  const dense = opts.interpolate === false ? stations : sampleStations(stations, samplesPerSeg);
  const worldUp = opts.worldUp ?? [0, 0, 1];
  const fallbackRight = opts.fallbackRight ?? [1, 0, 0];
  const rings = [];

  for (let i = 0; i < dense.length; i++) {
    const st = dense[i];
    let tangent;
    if (i === 0) tangent = vNorm(vSub(dense[1].p, dense[0].p), [0, 1, 0]);
    else if (i === dense.length - 1) tangent = vNorm(vSub(dense[i].p, dense[i - 1].p), [0, 1, 0]);
    else tangent = vNorm(vAdd(vNorm(vSub(dense[i].p, dense[i - 1].p)), vNorm(vSub(dense[i + 1].p, dense[i].p))), [0, 1, 0]);

    let right = vCross(tangent, worldUp);
    if (vLen(right) < 1e-4) right = fallbackRight.slice();
    else right = vNorm(right);
    let up = vNorm(vCross(right, tangent));

    const rx = Math.max(0.004, st.rx ?? 0.1);
    const rz = Math.max(0.004, st.rz ?? rx);
    const crest = st.crest ?? 0;
    const flatBot = st.flatBot ?? 0;
    const pinch = st.pinch ?? 0;
    const rib = st.rib ?? 0;
    const bellyDrop = st.bellyDrop ?? 0;
    const sq = st.sq ?? 0; // superellipse squarishness (0=ellipse, >0=armored/boxy)

    const ring = [];
    for (let s = 0; s < segs; s++) {
      const a = (s / segs) * Math.PI * 2;
      let cx = Math.cos(a);
      let cz = Math.sin(a);
      if (sq > 0) {
        const exp = lerp(1.0, 0.56, clamp(sq, 0, 1));
        cx = Math.sign(cx) * Math.pow(Math.abs(cx), exp);
        cz = Math.sign(cz) * Math.pow(Math.abs(cz), exp);
      }
      // Sculpted dorsal spine crest pinch
      if (crest > 0 && cz > 0.25) {
        const k = Math.pow((cz - 0.25) / 0.75, 1.6);
        cz += crest * k;
        cx *= 1.0 - clamp(crest * 0.48, 0, 0.55) * k;
      }
      // Belly flattening or slight sag
      if (flatBot > 0 && cz < 0) {
        cz *= lerp(1.0, 1.0 - flatBot, Math.pow(-cz, 1.4));
      }
      if (bellyDrop !== 0 && cz < 0) {
        cz -= bellyDrop * Math.pow(-cz, 1.2);
      }
      // Subtle flank muscle pinching (gives sleek waist/shoulder/cheek facets!)
      if (pinch > 0) {
        const sideK = Math.pow(Math.abs(cx), 1.5) * Math.max(0, 1 - Math.abs(cz) * 1.15);
        cx *= 1.0 - pinch * sideK;
      }
      // Rib/segment fluting
      const flute = rib !== 0 ? 1.0 + rib * Math.cos(a * (opts.ribFreq ?? 6)) : 1.0;
      const lx = cx * rx * flute;
      const lz = cz * rz * flute;
      ring.push([
        st.p[0] + right[0] * lx + up[0] * lz,
        st.p[1] + right[1] * lx + up[1] * lz,
        st.p[2] + right[2] * lx + up[2] * lz,
      ]);
    }
    rings.push(ring);
  }

  mb.addLoft(rings, {
    capStart: opts.capStart ?? true,
    capEnd: opts.capEnd ?? true,
    smooth: opts.smooth ?? true,
    mat: opts.mat ?? 0,
    uvScale: opts.uvScale ?? 0.65,
  });
}

// Anatomical jointed limb using parallel-transport frame so vertical legs never twist!
function addLimbChain(mb, joints, segs = 10, opts = {}) {
  const samplesPerSeg = opts.samples ?? 3;
  const dense = opts.interpolate === false ? joints : sampleStations(joints, samplesPerSeg);
  let normal = null;
  const rings = [];

  for (let i = 0; i < dense.length; i++) {
    const st = dense[i];
    let t;
    if (i === 0) t = vNorm(vSub(dense[1].p, dense[0].p), [0, 0, -1]);
    else if (i === dense.length - 1) t = vNorm(vSub(dense[i].p, dense[i - 1].p), [0, 0, -1]);
    else t = vNorm(vAdd(vNorm(vSub(dense[i].p, dense[i - 1].p)), vNorm(vSub(dense[i + 1].p, dense[i].p))), [0, 0, -1]);

    if (!normal) {
      const ref = opts.sideRef ?? [1, 0, 0];
      normal = vNorm(vSub(ref, vScale(t, vDot(ref, t))), [1, 0, 0]);
    } else {
      const proj = vSub(normal, vScale(t, vDot(normal, t)));
      if (vLen(proj) > 1e-4) normal = vNorm(proj);
    }
    const binormal = vNorm(vCross(t, normal));
    const rx = Math.max(0.004, st.rx ?? 0.08);
    const ry = Math.max(0.004, st.ry ?? rx);
    const sq = st.sq ?? 0;

    const ring = [];
    for (let s = 0; s < segs; s++) {
      const a = (s / segs) * Math.PI * 2;
      let ca = Math.cos(a), sa = Math.sin(a);
      if (sq > 0) {
        const exp = lerp(1.0, 0.60, clamp(sq, 0, 1));
        ca = Math.sign(ca) * Math.pow(Math.abs(ca), exp);
        sa = Math.sign(sa) * Math.pow(Math.abs(sa), exp);
      }
      const lx = ca * rx;
      const ly = sa * ry;
      ring.push([
        st.p[0] + normal[0] * lx + binormal[0] * ly,
        st.p[1] + normal[1] * lx + binormal[1] * ly,
        st.p[2] + normal[2] * lx + binormal[2] * ly,
      ]);
    }
    rings.push(ring);
  }
  mb.addLoft(rings, {
    capStart: true,
    capEnd: true,
    smooth: opts.smooth ?? true,
    mat: opts.mat ?? 0,
    uvScale: opts.uvScale ?? 0.8,
  });
}

// Smooth tapered horn / antler / tusk / tail / hanging vine along Catmull-Rom curve
function addTaperedCurve(mb, ctrlPts, radii, segs = 8, samplesPerSeg = 4, opts = {}) {
  const stations = ctrlPts.map((p, i) => ({
    p,
    rx: radii[i] * (opts.ellipX ?? 1),
    ry: radii[i] * (opts.ellipY ?? 1),
    sq: opts.sq ?? 0,
  }));
  addLimbChain(mb, stations, segs, {
    samples: samplesPerSeg,
    smooth: opts.smooth ?? true,
    mat: opts.mat ?? 0,
    sideRef: opts.sideRef ?? [1, 0, 0],
    uvScale: opts.uvScale ?? 1.0,
  });
}

// Crisp sculpted cloven/split hoof grounded cleanly on z0..z0+h
function addSplitHoof(mb, cx, cy, z0, radius, height, mat, dewclaw = true, matDew = mat) {
  for (const s of [-1, 1]) {
    const dx = s * radius * 0.44;
    const w = radius * 0.48;
    const rings = [];
    const levels = [
      { z: z0,          yOff: radius * 0.16, rx: w * 1.04, ry: radius * 1.05 },
      { z: z0 + height * 0.48, yOff: radius * 0.06, rx: w * 0.94, ry: radius * 0.92 },
      { z: z0 + height, yOff: -radius * 0.04, rx: w * 0.82, ry: radius * 0.78 },
    ];
    for (const lv of levels) {
      const ring = [];
      for (let i = 0; i < 8; i++) {
        const a = (i / 8) * Math.PI * 2;
        let lx = Math.cos(a) * lv.rx;
        let ly = Math.sin(a) * lv.ry;
        // Inner cleft flat face between toes
        if (s * lx < -lv.rx * 0.25) lx = -s * lv.rx * 0.25;
        // Slightly squared front toe
        if (ly > lv.ry * 0.55) ly = lv.ry * 0.55 + (ly - lv.ry * 0.55) * 0.4;
        ring.push([cx + dx + lx, cy + lv.yOff + ly, lv.z]);
      }
      rings.push(ring);
    }
    mb.addLoft(rings, { capStart: true, capEnd: true, smooth: false, mat });
  }
  if (dewclaw) {
    for (const s of [-1, 1]) {
      mb.addCone ? null : addTaperedCurve(
        mb,
        [[cx + s * radius * 0.42, cy - radius * 0.58, z0 + height * 1.45], [cx + s * radius * 0.48, cy - radius * 0.92, z0 + height * 0.75]],
        [radius * 0.22, radius * 0.07],
        6,
        2,
        { mat: matDew, smooth: true }
      );
    }
  }
}

// Sculpted fur / bristle / mane / plume tuft sweeping smoothly along a curve to a sharp anime tip
function addFurTuft(mb, root, tip, midArc, width, thick, mat, segsLen = 5) {
  const pts = [];
  const ws = [];
  const ts = [];
  for (let i = 0; i <= segsLen; i++) {
    const t = i / segsLen;
    const it = 1 - t;
    pts.push([
      it * it * root[0] + 2 * it * t * midArc[0] + t * t * tip[0],
      it * it * root[1] + 2 * it * t * midArc[1] + t * t * tip[1],
      it * it * root[2] + 2 * it * t * midArc[2] + t * t * tip[2],
    ]);
    const prof = Math.sin(Math.pow(t, 0.62) * Math.PI * 0.98);
    ws.push(Math.max(0.004, width * lerp(0.82, 0.06, Math.pow(t, 1.15)) * (0.45 + 0.55 * prof)));
    ts.push(Math.max(0.004, thick * lerp(0.90, 0.06, Math.pow(t, 1.2))));
  }
  const rings = [];
  for (let i = 0; i < pts.length; i++) {
    const tan = i === 0
      ? vNorm(vSub(pts[1], pts[0]))
      : (i === pts.length - 1 ? vNorm(vSub(pts[i], pts[i - 1])) : vNorm(vSub(pts[i + 1], pts[i - 1])));
    let side = vCross(tan, [0, 0, 1]);
    if (vLen(side) < 1e-4) side = [1, 0, 0];
    else side = vNorm(side);
    const up = vNorm(vCross(side, tan));
    const w = ws[i], h = ts[i];
    // 6-vertex crisp anime fur diamond-ridge cross-section
    const profile = [
      [w, 0],
      [w * 0.36, h * 0.78],
      [-w * 0.36, h * 0.78],
      [-w, 0],
      [-w * 0.32, -h * 0.65],
      [w * 0.32, -h * 0.65],
    ];
    rings.push(profile.map(([px, pz]) => [
      pts[i][0] + side[0] * px + up[0] * pz,
      pts[i][1] + side[1] * px + up[1] * pz,
      pts[i][2] + side[2] * px + up[2] * pz,
    ]));
  }
  mb.addLoft(rings, { capStart: true, capEnd: true, smooth: true, mat });
}

// Sculpted cupped pointed ear (outer shell + crisp inner recessed pocket!)
function addCuppedEar(mb, pos, rotDeg, length, width, thick, matOuter, matInner) {
  const mkPt = p => vAdd(pos, rotPointXYZ(p, rotDeg));
  const stations = [
    { p: mkPt([0, 0, 0]),                rx: width * 0.44, ry: thick * 0.90 },
    { p: mkPt([0, -0.02 * length, 0.36 * length]), rx: width * 0.54, ry: thick * 0.66 },
    { p: mkPt([0, -0.01 * length, 0.72 * length]), rx: width * 0.34, ry: thick * 0.44 },
    { p: mkPt([0, 0.03 * length, length]),         rx: width * 0.07, ry: thick * 0.22 },
  ];
  // Outer ear shell oriented cleanly with local X wide, local Y thin
  const rings = [];
  for (let i = 0; i < stations.length; i++) {
    const st = stations[i];
    const ring = [];
    for (let s = 0; s < 8; s++) {
      const a = (s / 8) * Math.PI * 2;
      let lx = Math.cos(a) * st.rx;
      let ly = Math.sin(a) * st.ry;
      // Cupped hollow facing +Y (forward!)
      if (ly > 0) ly *= 0.22;
      const q = rotPointXYZ([lx, ly, 0], rotDeg);
      ring.push([st.p[0] + q[0], st.p[1] + q[1], st.p[2] + q[2]]);
    }
    rings.push(ring);
  }
  mb.addLoft(rings, { capStart: true, capEnd: true, smooth: true, mat: matOuter });

  // Inner ear pad inset neatly forward
  const inRings = [];
  for (let i = 0; i < 3; i++) {
    const t = i / 2;
    const z = lerp(0.16, 0.78, t) * length;
    const rx = width * lerp(0.28, 0.14, t);
    const ry = thick * 0.24;
    const ring = [];
    for (let s = 0; s < 6; s++) {
      const a = (s / 6) * Math.PI * 2;
      const q = rotPointXYZ([Math.cos(a) * rx, Math.sin(a) * ry + thick * 0.24, z], rotDeg);
      ring.push([pos[0] + q[0], pos[1] + q[1], pos[2] + q[2]]);
    }
    inRings.push(ring);
  }
  mb.addLoft(inRings, { capStart: true, capEnd: true, smooth: true, mat: matInner });
}

// Sculpted sharp curved scythe / talon blade with diamond airfoil cross-section
function addSculptedBlade(mb, ctrlPts, widths, thicks, mat, samplesPerSeg = 5) {
  const n = ctrlPts.length;
  const get = i => ctrlPts[clamp(i, 0, n - 1)];
  const cr = (a, b, c, d, t) => {
    const t2 = t * t, t3 = t2 * t;
    return 0.5 * (2 * b + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (-a + 3 * b - 3 * c + d) * t3);
  };
  const dense = [];
  for (let i = 0; i < n - 1; i++) {
    const p0 = get(i - 1), p1 = get(i), p2 = get(i + 1), p3 = get(i + 2);
    const steps = i === n - 2 ? samplesPerSeg : samplesPerSeg - 1;
    for (let s = 0; s <= steps; s++) {
      const t = s / samplesPerSeg;
      dense.push({
        p: [cr(p0[0], p1[0], p2[0], p3[0], t), cr(p0[1], p1[1], p2[1], p3[1], t), cr(p0[2], p1[2], p2[2], p3[2], t)],
        w: lerp(widths[i], widths[i + 1], t),
        th: lerp(thicks[i], thicks[i + 1], t),
      });
    }
  }
  const rings = [];
  for (let i = 0; i < dense.length; i++) {
    const st = dense[i];
    const tan = i === 0 ? vNorm(vSub(dense[1].p, dense[0].p)) : (i === dense.length - 1 ? vNorm(vSub(dense[i].p, dense[i - 1].p)) : vNorm(vSub(dense[i + 1].p, dense[i - 1].p)));
    let side = vCross(tan, [0, 1, 0]);
    if (vLen(side) < 1e-4) side = [1, 0, 0];
    else side = vNorm(side);
    const edgeDir = vNorm(vCross(side, tan));
    const w = Math.max(0.008, st.w);
    const th = Math.max(0.006, st.th);
    // Razor curved scythe cross-section: thick spine ridge back, crisp cutting edge front!
    const prof = [
      [0, w * 0.42],
      [th * 0.92, w * 0.14],
      [th * 0.56, -w * 0.34],
      [0, -w * 0.64],
      [-th * 0.56, -w * 0.34],
      [-th * 0.92, w * 0.14],
    ];
    rings.push(prof.map(([sx, ex]) => [
      st.p[0] + side[0] * sx + edgeDir[0] * ex,
      st.p[1] + side[1] * sx + edgeDir[1] * ex,
      st.p[2] + side[2] * sx + edgeDir[2] * ex,
    ]));
  }
  mb.addLoft(rings, { capStart: true, capEnd: true, smooth: false, mat });
}

// Sculpted displaced faceted rock / karst crag / cumulus cloud lobe (watertight polar loft!)
function addDisplacedMass(mb, center, radii, segsU = 14, segsV = 9, opts = {}) {
  const seed = opts.seed ?? 1.0;
  const strataFreq = opts.strataFreq ?? 0;
  const strataAmp = opts.strataAmp ?? 0;
  const fluteFreq = opts.fluteFreq ?? 0;
  const fluteAmp = opts.fluteAmp ?? 0;
  const lumpAmp = opts.lumpAmp ?? 0.08;
  const flatTop = opts.flatTop ?? 0;
  const flatBot = opts.flatBot ?? 0;
  const taperTop = opts.taperTop ?? 1.0;
  const taperBot = opts.taperBot ?? 1.0;
  const overhang = opts.overhang ?? 0;
  const rot = opts.rot ?? [0, 0, 0];

  const evalDisp = (a, phi, u) => {
    const t = (phi + Math.PI * 0.5) / Math.PI; // 0=bottom, 1=top
    let rMult = 1.0;
    if (lumpAmp > 0) {
      rMult += lumpAmp * (
        0.55 * Math.sin(a * 3 + seed * 1.7 + phi * 2.1) +
        0.30 * Math.cos(a * 5 - seed * 2.3 + phi * 3.4) +
        0.22 * Math.sin(a * 2 + seed * 4.1 - phi * 4.0)
      );
    }
    if (fluteAmp > 0 && fluteFreq > 0) {
      rMult += fluteAmp * (
        0.65 * Math.sin(a * fluteFreq + seed * 1.3) +
        0.35 * Math.cos(a * (fluteFreq + 3) - seed * 2.1 + phi * 1.5)
      );
    }
    if (strataAmp > 0 && strataFreq > 0) {
      const band = Math.sin(t * Math.PI * strataFreq + seed * 0.9);
      rMult += strataAmp * Math.sign(band) * Math.pow(Math.abs(band), 0.6);
    }
    const taper = lerp(taperBot, taperTop, t) + overhang * Math.sin(t * Math.PI) * Math.pow(t, 1.4);
    let cp = Math.cos(phi) * rMult * taper;
    let sp = Math.sin(phi);
    if (flatTop > 0 && sp > 0) sp = lerp(sp, Math.pow(sp, 0.55) * (1 - flatTop * 0.45), smoothstep(0.15, 1.0, sp));
    if (flatBot > 0 && sp < 0) sp = -lerp(-sp, Math.pow(-sp, 0.55) * (1 - flatBot * 0.45), smoothstep(0.15, 1.0, -sp));
    return [cp * Math.cos(a) * radii[0], cp * Math.sin(a) * radii[1], sp * radii[2]];
  };

  const verts = [];
  const faces = [];
  const zBotLocal = -radii[2] * (flatBot > 0 ? (1 - flatBot * 0.45) : 1);
  const zTopLocal = radii[2] * (flatTop > 0 ? (1 - flatTop * 0.45) : 1);
  const botIdx = verts.length;
  verts.push(vAdd(center, rotPointXYZ([0, 0, zBotLocal], rot)));
  const topIdx = verts.length;
  verts.push(vAdd(center, rotPointXYZ([0, 0, zTopLocal], rot)));

  const rings = [];
  for (let iv = 1; iv < segsV; iv++) {
    const t = iv / segsV;
    const phi = -Math.PI * 0.5 + t * Math.PI;
    const ring = [];
    for (let iu = 0; iu < segsU; iu++) {
      const a = (iu / segsU) * Math.PI * 2;
      const lp = evalDisp(a, phi, t);
      ring.push(verts.length);
      verts.push(vAdd(center, rotPointXYZ(lp, rot)));
    }
    rings.push(ring);
  }
  // Bottom cap
  for (let iu = 0; iu < segsU; iu++) {
    const j = (iu + 1) % segsU;
    faces.push([botIdx, rings[0][j], rings[0][iu]]);
  }
  // Middle quads
  for (let r = 0; r < rings.length - 1; r++) {
    for (let iu = 0; iu < segsU; iu++) {
      const j = (iu + 1) % segsU;
      faces.push([rings[r][iu], rings[r][j], rings[r + 1][j], rings[r + 1][iu]]);
    }
  }
  // Top cap
  const topR = rings[rings.length - 1];
  for (let iu = 0; iu < segsU; iu++) {
    const j = (iu + 1) % segsU;
    faces.push([topR[iu], topR[j], topIdx]);
  }
  mb._commitPart(verts, faces, {
    mat: opts.mat ?? 0,
    smooth: opts.smooth ?? false,
    closed: true,
    uvScale: opts.uvScale ?? 0.2,
  });
}

// Layered anime cliff-pine / broadleaf foliage clump (NEVER a bare raw sphere!)
function addStylizedTree(mb, basePos, height, leanDeg, seed, matBark, matDark, matMid, matLight, style = "pine") {
  const lean = rotPointXYZ([0, 0, height], [leanDeg[0], leanDeg[1], 0]);
  const mid = [
    basePos[0] + lean[0] * 0.48 + Math.sin(seed * 2.1) * height * 0.05,
    basePos[1] + lean[1] * 0.48 + Math.cos(seed * 1.7) * height * 0.05,
    basePos[2] + height * 0.48,
  ];
  const top = vAdd(basePos, [lean[0], lean[1], height * (style === "pine" ? 0.92 : 0.72)]);
  addTaperedCurve(mb, [basePos, mid, top], [height * 0.062, height * 0.038, height * 0.015], 7, 2, { mat: matBark });

  if (style === "pine") {
    // 4 layered faceted scalloped anime conifer tiers
    for (let t = 0; t < 4; t++) {
      const f = lerp(0.36, 0.95, t / 3);
      const c = [
        lerp(basePos[0], top[0], f),
        lerp(basePos[1], top[1], f),
        basePos[2] + height * lerp(0.42, 0.98, t / 3),
      ];
      const rad = height * lerp(0.34, 0.13, t / 3);
      const h = height * lerp(0.26, 0.20, t / 3);
      const mat = t === 0 ? matDark : (t < 3 ? matMid : matLight);
      addDisplacedMass(mb, c, [rad, rad, h], 9, 5, {
        seed: seed + t * 3.1,
        fluteFreq: 5,
        fluteAmp: 0.20,
        lumpAmp: 0.08,
        taperTop: 0.35,
        taperBot: 1.15,
        flatBot: 0.55,
        mat,
        smooth: false,
      });
    }
  } else {
    // Broadleaf multi-lobe billowing storybook crown
    const crownBase = vAdd(basePos, [lean[0] * 0.8, lean[1] * 0.8, height * 0.76]);
    addDisplacedMass(mb, crownBase, [height * 0.34, height * 0.32, height * 0.24], 10, 6, {
      seed: seed + 1.1, lumpAmp: 0.16, flatBot: 0.38, mat: matDark, smooth: true,
    });
    for (let i = 0; i < 4; i++) {
      const a = seed + (i / 4) * Math.PI * 2 + 0.3;
      const off = [Math.cos(a) * height * 0.22, Math.sin(a) * height * 0.20, height * (i % 2 === 0 ? 0.12 : 0.04)];
      addDisplacedMass(mb, vAdd(crownBase, off), [height * 0.23, height * 0.22, height * 0.18], 9, 5, {
        seed: seed + i * 2.4, lumpAmp: 0.18, flatBot: 0.30, mat: i % 2 === 0 ? matLight : matMid, smooth: true,
      });
    }
  }
}

// ===========================================================================
// 1. FOREST BOAR (~1.82 m nose-to-tail, ~1.22 m crest height, faces +Y)
// ===========================================================================

function buildForestBoar() {
  const mats = [
    makeMat("BoarCoat",    [0.49, 0.34, 0.25], { roughness: 0.84 }), // warm russet-umber
    makeMat("BoarBristle", [0.30, 0.29, 0.35], { roughness: 0.88 }), // deep slate-brown crest (not black!)
    makeMat("BoarBelly",   [0.64, 0.50, 0.37], { roughness: 0.84 }), // muted warm tan
    makeMat("BoarSnout",   [0.68, 0.48, 0.45], { roughness: 0.68 }), // dusty rose-clay nose disc
    makeMat("BoarTusk",    [0.87, 0.81, 0.69], { roughness: 0.38 }), // warm ivory tusks
    makeMat("BoarHoof",    [0.27, 0.26, 0.32], { roughness: 0.60 }), // deep slate hoof
    makeMat("BoarEye",     [0.82, 0.48, 0.22], { roughness: 0.22, emission: [0.85, 0.45, 0.18], emissionStrength: 0.25 }),
  ];
  const [COAT, BRIS, BELLY, SNOUT, TUSK, HOOF, EYE] = [0, 1, 2, 3, 4, 5, 6];
  const mb = new MeshBuilder();

  // Muscular barrel torso sloping powerfully from towering shoulders to lean rump (+Y forward!)
  addAnatLoft(mb, [
    { p: [0, -0.78, 0.68], rx: 0.13, rz: 0.14, crest: 0.06, flatBot: 0.08 },
    { p: [0, -0.58, 0.72], rx: 0.30, rz: 0.30, crest: 0.12, flatBot: 0.10, pinch: 0.04 },
    { p: [0, -0.32, 0.74], rx: 0.35, rz: 0.34, crest: 0.14, flatBot: 0.14, pinch: 0.06 },
    { p: [0,  0.00, 0.76], rx: 0.37, rz: 0.39, crest: 0.18, bellyDrop: 0.11, pinch: 0.05 },
    { p: [0,  0.32, 0.80], rx: 0.42, rz: 0.46, crest: 0.24, bellyDrop: 0.11, pinch: 0.02 }, // towering shoulder hump!
    { p: [0,  0.56, 0.79], rx: 0.36, rz: 0.38, crest: 0.18, flatBot: 0.10 },
    { p: [0,  0.70, 0.77], rx: 0.30, rz: 0.31, crest: 0.12, flatBot: 0.10 },
  ], 18, { mat: COAT, samples: 3 });

  // Warm tan sculpted ventral chest & belly muscle plate
  addAnatLoft(mb, [
    { p: [0, -0.44, 0.50], rx: 0.16, rz: 0.08 },
    { p: [0, -0.05, 0.42], rx: 0.26, rz: 0.11 },
    { p: [0,  0.36, 0.44], rx: 0.28, rz: 0.13 },
    { p: [0,  0.60, 0.56], rx: 0.18, rz: 0.10 },
  ], 12, { mat: BELLY, samples: 3 });

  // Subtle embedded scapula & haunch contour bolsters (blended tightly inside torso!)
  for (const s of [-1, 1]) {
    addAnatLoft(mb, [
      { p: [s * 0.18, 0.12, 0.74], rx: 0.15, rz: 0.24 },
      { p: [s * 0.23, 0.34, 0.72], rx: 0.19, rz: 0.28 },
      { p: [s * 0.18, 0.52, 0.68], rx: 0.13, rz: 0.21 },
    ], 12, { mat: COAT });
    addAnatLoft(mb, [
      { p: [s * 0.17, -0.58, 0.69], rx: 0.14, rz: 0.20 },
      { p: [s * 0.22, -0.38, 0.68], rx: 0.18, rz: 0.25 },
      { p: [s * 0.16, -0.20, 0.67], rx: 0.12, rz: 0.17 },
    ], 12, { mat: COAT });
  }

  // Thick tapered wedge-shaped skull + fierce long boar snout
  addAnatLoft(mb, [
    { p: [0, 0.52, 0.77], rx: 0.31, rz: 0.32, crest: 0.16 },
    { p: [0, 0.76, 0.79], rx: 0.27, rz: 0.27, crest: 0.20, pinch: 0.08 }, // broad forehead/brow
    { p: [0, 0.94, 0.72], rx: 0.185, rz: 0.18, flatBot: 0.18, pinch: 0.10 },
    { p: [0, 1.14, 0.65], rx: 0.12, rz: 0.115, flatBot: 0.24 },
    { p: [0, 1.25, 0.64], rx: 0.112, rz: 0.098, flatBot: 0.20 },
  ], 16, { mat: COAT, samples: 3 });

  // Lower jaw tucked cleanly into neck throat
  addAnatLoft(mb, [
    { p: [0, 0.62, 0.60], rx: 0.20, rz: 0.11 },
    { p: [0, 0.90, 0.57], rx: 0.135, rz: 0.085 },
    { p: [0, 1.12, 0.56], rx: 0.09, rz: 0.062 },
  ], 10, { mat: BELLY, samples: 2 });

  // Broad slate dorsal bristle ridge + 7 sweeping backward-angled hair tufts
  addAnatLoft(mb, [
    { p: [0, -0.60, 0.98], rx: 0.05, rz: 0.05, crest: 0.3 },
    { p: [0, -0.22, 1.07], rx: 0.08, rz: 0.10, crest: 0.4 },
    { p: [0,  0.18, 1.19], rx: 0.10, rz: 0.13, crest: 0.45 },
    { p: [0,  0.50, 1.16], rx: 0.09, rz: 0.11, crest: 0.35 },
    { p: [0,  0.74, 1.01], rx: 0.06, rz: 0.07, crest: 0.3 },
  ], 10, { mat: BRIS, samples: 3 });

  const bristleSpans = [
    [0.64, 0.98, 0.44, 1.16, 0.09, 0.08],
    [0.48, 1.10, 0.22, 1.32, 0.11, 0.10],
    [0.32, 1.15, 0.04, 1.38, 0.12, 0.10],
    [0.14, 1.12, -0.14, 1.32, 0.11, 0.09],
    [-0.04, 1.07, -0.32, 1.24, 0.10, 0.08],
    [-0.24, 1.03, -0.50, 1.16, 0.085, 0.07],
    [-0.44, 0.97, -0.68, 1.07, 0.07, 0.06],
  ];
  for (const [y0, z0, y1, z1, w, th] of bristleSpans) {
    addFurTuft(mb, [0, y0, z0], [0, y1, z1], [0, lerp(y0, y1, 0.45), Math.max(z0, z1) + 0.04], w, th, BRIS, 4);
  }

  // Cheekbone fur tufts & dark slate muzzle bridge saddle
  addAnatLoft(mb, [
    { p: [0, 0.84, 0.87], rx: 0.14, rz: 0.055 },
    { p: [0, 1.08, 0.73], rx: 0.092, rz: 0.046 },
    { p: [0, 1.23, 0.70], rx: 0.082, rz: 0.038 },
  ], 10, { mat: BRIS, samples: 2 });

  // Flared fleshy snout disc with dual recessed nostril dimples
  mb.addCylinder(0.116, 0.105, 0.075, 14, {
    pos: [0, 1.255, 0.642], rot: [-92, 0, 0], scale: [1.08, 0.88, 1.0], bevel: 0.018, mat: SNOUT, smooth: true,
  });
  for (const s of [-1, 1]) {
    mb.addSphere(0.028, 8, 6, { pos: [s * 0.044, 1.295, 0.648], scale: [0.85, 0.55, 1.05], mat: HOOF });
    // Sculpted cheek bristle ruff
    addFurTuft(mb, [s * 0.21, 0.80, 0.66], [s * 0.29, 0.62, 0.56], [s * 0.28, 0.72, 0.61], 0.065, 0.045, BRIS, 4);

    // Sweeping lower curved ivory tusks (signature anime boar silhouette!)
    addTaperedCurve(
      mb,
      [
        [s * 0.10, 1.06, 0.58],
        [s * 0.23, 1.13, 0.62],
        [s * 0.29, 1.19, 0.76],
        [s * 0.24, 1.22, 0.90],
      ],
      [0.038, 0.034, 0.023, 0.007],
      8,
      4,
      { mat: TUSK }
    );
    // Smaller upper whetstone tusks
    addTaperedCurve(
      mb,
      [
        [s * 0.11, 1.09, 0.64],
        [s * 0.18, 1.12, 0.60],
        [s * 0.20, 1.14, 0.65],
      ],
      [0.024, 0.018, 0.007],
      7,
      3,
      { mat: TUSK }
    );

    // Sculpted brow ridge + recessed glowing amber eye
    mb.addSphere(0.052, 8, 6, { pos: [s * 0.19, 0.87, 0.86], scale: [0.95, 1.35, 0.62], rot: [12, 0, -s * 18], mat: BRIS });
    mb.addSphere(0.042, 10, 8, { pos: [s * 0.195, 0.86, 0.81], mat: EYE });

    // Alert cupped pointed ears angled slightly back & outward
    addCuppedEar(mb, [s * 0.21, 0.66, 0.94], [-18, s * 28, -s * 22], 0.25, 0.15, 0.045, BRIS, SNOUT);
  }

  // Four powerful jointed legs with split hooves planted cleanly at z = 0!
  for (const s of [-1, 1]) {
    // Front leg (muscular scapula -> angled elbow -> lean cannon -> fetlock)
    addLimbChain(mb, [
      { p: [s * 0.26, 0.34, 0.68], rx: 0.12, ry: 0.14 },
      { p: [s * 0.27, 0.26, 0.44], rx: 0.095, ry: 0.105 },
      { p: [s * 0.25, 0.32, 0.24], rx: 0.070, ry: 0.074 },
      { p: [s * 0.25, 0.35, 0.10], rx: 0.062, ry: 0.066 },
    ], 10, { mat: COAT, samples: 3 });
    addSplitHoof(mb, s * 0.25, 0.37, 0.0, 0.078, 0.105, HOOF, true, HOOF);

    // Hind leg (thick curved ham thigh -> backward hock -> lean cannon -> fetlock)
    addLimbChain(mb, [
      { p: [s * 0.25, -0.44, 0.66], rx: 0.135, ry: 0.155 },
      { p: [s * 0.26, -0.34, 0.42], rx: 0.096, ry: 0.112 },
      { p: [s * 0.25, -0.54, 0.25], rx: 0.070, ry: 0.076 },
      { p: [s * 0.25, -0.48, 0.10], rx: 0.062, ry: 0.066 },
    ], 10, { mat: COAT, samples: 3 });
    addSplitHoof(mb, s * 0.25, -0.46, 0.0, 0.076, 0.105, HOOF, true, HOOF);
  }

  // Sinuous curly tail emerging high off the rump + bristled tip tuft
  const tailPts = [];
  const tailR = [];
  for (let i = 0; i <= 10; i++) {
    const t = i / 10;
    const ang = t * Math.PI * 1.95;
    tailPts.push([
      Math.sin(ang * 0.9) * 0.085,
      -0.76 - 0.14 * Math.sin(t * Math.PI * 0.85) - 0.07 * Math.cos(ang),
      0.74 + t * 0.24 + 0.07 * Math.sin(ang),
    ]);
    tailR.push(lerp(0.036, 0.016, t));
  }
  addTaperedCurve(mb, tailPts, tailR, 7, 2, { mat: BRIS });
  const tEnd = tailPts[tailPts.length - 1];
  addFurTuft(mb, tEnd, [tEnd[0] + 0.02, tEnd[1] - 0.14, tEnd[2] - 0.04], [tEnd[0], tEnd[1] - 0.07, tEnd[2] + 0.03], 0.055, 0.045, BRIS, 4);

  groundMeshAtZ0(mb, 0);
  return { name: "forest_boar", mb, mats, dir: FAUNA_DIR };
}

// ===========================================================================
// 2. FOREST STAG (~2.18 m tall to antler tips, ~1.36 m shoulder, faces +Y)
// ===========================================================================

function buildForestStag() {
  const mats = [
    makeMat("StagCoat",   [0.62, 0.42, 0.27], { roughness: 0.82 }), // rich golden chestnut
    makeMat("StagDark",   [0.44, 0.30, 0.21], { roughness: 0.85 }), // warm umber neck/saddle
    makeMat("StagCream",  [0.88, 0.84, 0.75], { roughness: 0.84 }), // crisp cream rump patch, bib, tail underside
    makeMat("StagAntler", [0.83, 0.77, 0.65], { roughness: 0.50 }), // bone ivory antlers
    makeMat("StagBurr",   [0.56, 0.46, 0.36], { roughness: 0.68 }), // antler base burr
    makeMat("StagHoof",   [0.27, 0.26, 0.31], { roughness: 0.55 }), // deep slate hooves/nose
    makeMat("StagEye",    [0.24, 0.21, 0.27], { roughness: 0.16 }), // dark gentle anime eye
  ];
  const [COAT, DARK, CREAM, ANT, BURR, HOOF, EYE] = [0, 1, 2, 3, 4, 5, 6];
  const mb = new MeshBuilder();

  // Athletic slender-waisted cervid torso (+Y forward!)
  addAnatLoft(mb, [
    { p: [0, -0.78, 1.09], rx: 0.12, rz: 0.14 },
    { p: [0, -0.60, 1.15], rx: 0.24, rz: 0.25, crest: 0.08, pinch: 0.05 }, // rounded haunches
    { p: [0, -0.26, 1.13], rx: 0.21, rz: 0.22, flatBot: 0.10, pinch: 0.09 }, // sharply tucked waist
    { p: [0,  0.14, 1.12], rx: 0.26, rz: 0.32, crest: 0.12, bellyDrop: 0.06, pinch: 0.05 }, // deep ribcage
    { p: [0,  0.44, 1.19], rx: 0.27, rz: 0.34, crest: 0.16, bellyDrop: 0.04 }, // high proud withers/chest
    { p: [0,  0.60, 1.24], rx: 0.21, rz: 0.25, crest: 0.10 },
  ], 16, { mat: COAT, samples: 3 });

  // Smooth umber dorsal spine shading blended flush along back & neck!
  addAnatLoft(mb, [
    { p: [0, -0.45, 1.32], rx: 0.04, rz: 0.03, crest: 0.08 },
    { p: [0,  0.04, 1.34], rx: 0.14, rz: 0.07, crest: 0.12 },
    { p: [0,  0.38, 1.38], rx: 0.17, rz: 0.10, crest: 0.14 },
    { p: [0,  0.56, 1.44], rx: 0.14, rz: 0.10, crest: 0.14 },
    { p: [0,  0.66, 1.66], rx: 0.08, rz: 0.06, crest: 0.10 },
    { p: [0,  0.68, 1.76], rx: 0.03, rz: 0.03, crest: 0.06 },
  ], 12, { mat: DARK, samples: 3 });

  // Graceful S-arched slender neck sweeping proudly up from chest
  addAnatLoft(mb, [
    { p: [0, 0.44, 1.14], rx: 0.24, rz: 0.28 },
    { p: [0, 0.60, 1.34], rx: 0.18, rz: 0.22, pinch: 0.08 },
    { p: [0, 0.68, 1.58], rx: 0.145, rz: 0.17, pinch: 0.10 },
    { p: [0, 0.72, 1.77], rx: 0.12, rz: 0.13, pinch: 0.08 },
  ], 14, { mat: COAT, samples: 3 });

  // Soft cream chest bib & smooth overlapping downward throat ruff
  addAnatLoft(mb, [
    { p: [0, -0.34, 0.94], rx: 0.12, rz: 0.05 },
    { p: [0,  0.12, 0.82], rx: 0.19, rz: 0.09 },
    { p: [0,  0.52, 0.96], rx: 0.20, rz: 0.14 },
    { p: [0,  0.64, 1.24], rx: 0.14, rz: 0.11 },
    { p: [0,  0.71, 1.52], rx: 0.09, rz: 0.07 },
  ], 12, { mat: CREAM, samples: 3 });
  for (let i = 0; i < 3; i++) {
    const t = i / 2;
    const y = lerp(0.68, 0.74, t);
    const z = lerp(1.06, 1.42, t);
    addFurTuft(mb, [0, y, z + 0.08], [0, y - 0.05, z - 0.14], [0, y + 0.05, z - 0.03], 0.135 - t * 0.03, 0.068, CREAM, 4);
  }

  // Crisp signature WHITE RUMP PATCH tucked cleanly flush into rear haunches!
  addDisplacedMass(mb, [0, -0.66, 1.12], [0.215, 0.15, 0.205], 12, 8, {
    seed: 0.4, lumpAmp: 0.025, mat: CREAM, smooth: true,
  });
  for (const s of [-1, 1]) {
    addDisplacedMass(mb, [s * 0.13, -0.62, 1.09], [0.105, 0.12, 0.155], 10, 6, {
      seed: s, lumpAmp: 0.015, mat: CREAM, smooth: true,
    });
  }
  // Short crisp deer tail (chestnut outer top, cream underside) draping cleanly over rump patch
  addFurTuft(mb, [0, -0.78, 1.16], [0, -0.88, 0.92], [0, -0.89, 1.06], 0.078, 0.042, CREAM, 4);
  addFurTuft(mb, [0, -0.76, 1.19], [0, -0.87, 0.96], [0, -0.88, 1.09], 0.066, 0.030, DARK, 4);

  // Refined cervid skull with sculpted forehead/brow stop & delicate tapered muzzle
  addAnatLoft(mb, [
    { p: [0, 0.62, 1.78], rx: 0.132, rz: 0.145 },
    { p: [0, 0.74, 1.82], rx: 0.145, rz: 0.145, pinch: 0.06 },
    { p: [0, 0.87, 1.77], rx: 0.105, rz: 0.102, pinch: 0.10 },
    { p: [0, 1.02, 1.69], rx: 0.068, rz: 0.066, flatBot: 0.24 },
    { p: [0, 1.12, 1.65], rx: 0.052, rz: 0.048, flatBot: 0.22 },
  ], 16, { mat: COAT, samples: 3 });
  // Cream muzzle chin accent & dark slate nose pad
  mb.addSphere(0.046, 10, 8, { pos: [0, 1.08, 1.64], scale: [1.0, 1.5, 0.58], mat: CREAM });
  mb.addSphere(0.042, 10, 8, { pos: [0, 1.135, 1.665], scale: [1.08, 0.75, 0.88], mat: HOOF });

  // Erect cupped ears, expressive dark eyes, & MAGNIFICENT 6-POINT BRANCHING ANTLERS!
  for (const s of [-1, 1]) {
    addCuppedEar(mb, [s * 0.11, 0.65, 1.88], [-16, s * 40, -s * 24], 0.24, 0.13, 0.036, COAT, CREAM);
    // Eye + subtle brow ridge
    mb.addSphere(0.034, 10, 8, { pos: [s * 0.102, 0.81, 1.81], scale: [0.85, 1.18, 0.96], mat: EYE });

    // Heavy textured antler burr pedestal
    mb.addCylinder(0.046, 0.038, 0.065, 10, {
      pos: [s * 0.07, 0.70, 1.91], rot: [-14, s * 22, 0], mat: BURR, bevel: 0.010, smooth: true,
    });

    // Main sweeping antler beam (curving out -> back -> sweeping proudly forward & up to Point 3!)
    const beamPts = [
      [s * 0.08, 0.70, 1.93],
      [s * 0.24, 0.66, 2.04],
      [s * 0.42, 0.57, 2.20],
      [s * 0.48, 0.54, 2.40],
      [s * 0.41, 0.62, 2.58], // crown tip (Point 3)
    ];
    addTaperedCurve(mb, beamPts, [0.035, 0.030, 0.025, 0.019, 0.007], 8, 4, { mat: ANT });

    // Brow tine sweeping sharply forward & upward (Point 1)
    addTaperedCurve(mb, [
      [s * 0.18, 0.68, 2.01],
      [s * 0.26, 0.84, 2.08],
      [s * 0.28, 0.95, 2.22],
    ], [0.024, 0.017, 0.006], 7, 3, { mat: ANT });

    // Mid-beam trez tine sweeping up & forward-outward (Point 2)
    addTaperedCurve(mb, [
      [s * 0.40, 0.58, 2.18],
      [s * 0.52, 0.69, 2.28],
      [s * 0.56, 0.76, 2.43],
    ], [0.022, 0.015, 0.006], 7, 3, { mat: ANT });

    // Small rear royal fork tine near top? Wait: prompt explicitly specifies "branching 6-point antlers"
    // 3 points left + 3 points right = EXACT 6-point antlers!
  }

  // Four slender aristocratic jointed hoofed legs planted cleanly at z = 0!
  for (const s of [-1, 1]) {
    // Front leg (muscular scapula -> slender knee -> straight cannon -> angled pastern)
    addLimbChain(mb, [
      { p: [s * 0.20, 0.42, 1.06], rx: 0.095, ry: 0.115 },
      { p: [s * 0.19, 0.36, 0.74], rx: 0.058, ry: 0.068 },
      { p: [s * 0.18, 0.39, 0.46], rx: 0.044, ry: 0.048 }, // knee
      { p: [s * 0.18, 0.39, 0.17], rx: 0.036, ry: 0.040 }, // fetlock
      { p: [s * 0.18, 0.44, 0.08], rx: 0.036, ry: 0.042 }, // pastern
    ], 10, { mat: COAT, samples: 3 });
    addSplitHoof(mb, s * 0.18, 0.45, 0.0, 0.054, 0.092, HOOF, true, HOOF);

    // Hind leg (sculpted sloped thigh -> high backward hock -> slender vertical cannon -> pastern)
    addLimbChain(mb, [
      { p: [s * 0.19, -0.52, 1.08], rx: 0.115, ry: 0.145 },
      { p: [s * 0.19, -0.38, 0.76], rx: 0.068, ry: 0.085 },
      { p: [s * 0.19, -0.64, 0.50], rx: 0.048, ry: 0.056 }, // high hock joint!
      { p: [s * 0.18, -0.61, 0.17], rx: 0.037, ry: 0.041 },
      { p: [s * 0.18, -0.55, 0.08], rx: 0.036, ry: 0.042 },
    ], 10, { mat: COAT, samples: 3 });
    addSplitHoof(mb, s * 0.18, -0.54, 0.0, 0.052, 0.092, HOOF, true, HOOF);
  }

  // Note: scale gently so total antler-tip height lands right ~2.18 m? Currently ~2.58 m!
  // Let's scale uniformly to ~2.15 m tall (~1.16 m shoulder, sleek noble stag)!
  const targetH = 2.15;
  groundMeshAtZ0(mb, 0);
  const b = computeMbBounds(mb);
  const sc = targetH / b.size[2];
  for (const v of mb.verts) {
    v[0] *= sc; v[1] *= sc; v[2] *= sc;
  }
  groundMeshAtZ0(mb, 0);
  return { name: "forest_stag", mb, mats, dir: FAUNA_DIR };
}

// ===========================================================================
// 3. STONE BRUTE (~6.0 m tall colossal mossy granite golem, cyan rune core, faces +Y)
// ===========================================================================

function buildStoneBrute() {
  const mats = [
    makeMat("BruteBasalt", [0.37, 0.40, 0.47], { roughness: 0.88 }), // dark cool slate muscle-stone
    makeMat("BruteStone",  [0.54, 0.56, 0.60], { roughness: 0.86 }), // carved granite slabs
    makeMat("BruteTrim",   [0.68, 0.68, 0.64], { roughness: 0.84 }), // pale limestone ridges/horns
    makeMat("BruteMoss",   [0.33, 0.56, 0.37], { roughness: 0.90 }), // lush cushion moss
    makeMat("BruteRune",   [0.38, 0.85, 0.94], { roughness: 0.18, emission: [0.38, 0.86, 0.96], emissionStrength: 1.4 }),
    makeMat("BruteEye",    [0.95, 0.72, 0.30], { roughness: 0.22, emission: [0.96, 0.74, 0.28], emissionStrength: 1.6 }),
  ];
  const [BAS, STN, TRM, MOSS, RUNE, EYE] = [0, 1, 2, 3, 4, 5];
  const mb = new MeshBuilder();

  // Sturdy basalt pelvis + waist column
  addAnatLoft(mb, [
    { p: [0, 0.0, 2.08], rx: 1.08, rz: 0.76, sq: 0.55 },
    { p: [0, 0.02, 2.68], rx: 0.96, rz: 0.72, sq: 0.48 },
    { p: [0, 0.12, 3.25], rx: 1.32, rz: 0.98, sq: 0.52 },
  ], 12, { mat: BAS, samples: 2 });

  // Broad sloped colossal chest core curving forward heroically (+Y)
  addAnatLoft(mb, [
    { p: [0, 0.06, 3.10], rx: 1.30, rz: 0.96, sq: 0.52 },
    { p: [0, 0.22, 3.85], rx: 1.68, rz: 1.18, sq: 0.55 },
    { p: [0, 0.16, 4.65], rx: 1.56, rz: 1.12, sq: 0.58 },
    { p: [0, -0.05, 5.15], rx: 1.02, rz: 0.76, sq: 0.52 },
  ], 14, { mat: BAS, samples: 3 });

  // Sculpted armor breastplates framing a WIDE OPEN RECESSED CYAN RUNE CORE CAVITY (+Y front)!
  for (const s of [-1, 1]) {
    // Swept angled pectoral granite plates angled outward leaving the glowing core boldly visible!
    mb.addChamferBox([0.84, 0.56, 1.10], {
      pos: [s * 1.14, 1.02, 4.16], rot: [12, s * -16, s * -28], bevel: 0.10, mat: STN, smooth: false,
    });
    // Lower abdominal stone rib slats framing core
    mb.addChamferBox([0.58, 0.36, 0.34], {
      pos: [s * 0.72, 1.08, 3.44], rot: [8, s * 14, s * -20], bevel: 0.06, mat: TRM, smooth: false,
    });
    // Collarstone gorget frame arching cleanly outside neck
    mb.addChamferBox([0.88, 0.44, 0.34], {
      pos: [s * 0.86, 1.04, 4.86], rot: [14, s * 22, s * -22], bevel: 0.07, mat: STN, smooth: false,
    });
  }
  // Recessed deep basalt cavity backing behind rune core
  mb.addChamferBox([1.12, 0.32, 1.12], {
    pos: [0, 1.02, 4.16], rot: [8, 0, 45], bevel: 0.06, mat: BAS,
  });
  // Sculpted bold faceted cyan Aether rune core crystal protruding cleanly from recess!
  addDisplacedMass(mb, [0, 1.24, 4.18], [0.54, 0.36, 0.66], 6, 4, {
    seed: 0.2, lumpAmp: 0.02, mat: RUNE, smooth: false,
  });
  for (let i = 0; i < 4; i++) {
    const a = (i / 4) * Math.PI * 2 + Math.PI * 0.25;
    mb.addChamferBox([0.16, 0.22, 0.46], {
      pos: [Math.cos(a) * 0.60, 1.22, 4.18 + Math.sin(a) * 0.66],
      rot: [8, (a * 180) / Math.PI + 45, 0],
      bevel: 0.03, mat: TRM,
    });
  }

  // Towering arched mountain-slab dorsal carapace welded snugly to torso (zero gap!) + moss + 3 crystals
  addDisplacedMass(mb, [0, -0.26, 4.46], [1.78, 1.38, 1.18], 12, 7, {
    seed: 2.3, strataFreq: 4, strataAmp: 0.07, fluteFreq: 5, fluteAmp: 0.09, lumpAmp: 0.12, flatTop: 0.35, mat: STN,
  });
  addDisplacedMass(mb, [0, -0.18, 5.26], [1.34, 0.96, 0.72], 10, 6, {
    seed: 5.1, lumpAmp: 0.14, flatTop: 0.42, mat: TRM,
  });
  addDisplacedMass(mb, [0, -0.14, 5.74], [1.26, 0.86, 0.30], 11, 5, {
    seed: 7.4, lumpAmp: 0.20, flatBot: 0.45, mat: MOSS, smooth: true,
  });
  // Protruding dorsal cyan Aether crystal shards
  const shardSpecs = [
    [[0, -0.34, 5.55], [0.22, -0.52, 6.38], 0.24, 0.05],
    [[-0.68, -0.46, 5.28], [-1.02, -0.78, 6.08], 0.19, 0.04],
    [[0.70, -0.42, 5.30], [1.10, -0.72, 6.04], 0.18, 0.04],
  ];
  for (const [p0, p1, r0, r1] of shardSpecs) {
    addTaperedCurve(mb, [p0, p1], [r0, r1], 6, 2, { mat: RUNE, smooth: false });
  }

  // Waist loin-tasset armor plates
  mb.addChamferBox([0.84, 0.32, 0.88], { pos: [0, 0.86, 2.28], rot: [-10, 0, 0], bevel: 0.07, mat: STN });
  for (const s of [-1, 1]) {
    mb.addChamferBox([0.64, 0.88, 0.72], { pos: [s * 1.12, 0.04, 2.40], rot: [0, s * -16, 0], bevel: 0.08, mat: STN });
  }

  // HEROIC HORNED MOSSY CRAG HEAD raised cleanly above chest collar (+Y forward!)
  addDisplacedMass(mb, [0, 0.92, 5.26], [0.72, 0.68, 0.64], 10, 6, {
    seed: 3.7, lumpAmp: 0.14, flatTop: 0.35, mat: STN,
  });
  // Heavy stone brow overhang & recessed glowing amber eyes
  mb.addChamferBox([1.22, 0.56, 0.28], { pos: [0, 1.28, 5.48], rot: [12, 0, 0], bevel: 0.06, mat: TRM });
  mb.addChamferBox([0.96, 0.68, 0.38], { pos: [0, 1.14, 4.82], rot: [-6, 0, 0], bevel: 0.07, mat: BAS }); // jaw
  mb.addChamferBox([0.78, 0.24, 0.20], { pos: [0, 1.44, 4.86], bevel: 0.04, mat: TRM }); // chin slab
  for (const s of [-1, 1]) {
    mb.addSphere(0.115, 8, 6, { pos: [s * 0.28, 1.52, 5.29], scale: [1.15, 0.65, 0.75], mat: EYE });
    // Swept curved mossy limestone ram/bull horns framing heroic head silhouette!
    addTaperedCurve(mb, [
      [s * 0.56, 0.84, 5.48],
      [s * 1.04, 0.88, 5.72],
      [s * 1.26, 1.18, 6.08],
      [s * 1.06, 1.40, 6.36],
    ], [0.20, 0.15, 0.10, 0.032], 7, 3, { mat: TRM, smooth: false });
  }
  // Crown moss tuft on head
  addDisplacedMass(mb, [0, 0.84, 5.78], [0.62, 0.52, 0.20], 9, 5, {
    seed: 9.2, lumpAmp: 0.18, flatBot: 0.45, mat: MOSS, smooth: true,
  });

  // MASSIVE BOULDER PAULDRONS + FACETED STONE-PLATED ARMS & WRAPPED FISTS
  for (const s of [-1, 1]) {
    // Huge layered boulder pauldron + moss cap
    addDisplacedMass(mb, [s * 2.06, 0.04, 4.78], [0.92, 0.88, 0.68], 10, 6, {
      seed: s > 0 ? 4.4 : 8.1, strataFreq: 3, strataAmp: 0.06, lumpAmp: 0.16, flatBot: 0.28, mat: STN,
    });
    addDisplacedMass(mb, [s * 2.10, 0.00, 5.32], [0.78, 0.74, 0.26], 9, 5, {
      seed: s > 0 ? 1.8 : 6.7, lumpAmp: 0.20, flatBot: 0.45, mat: MOSS, smooth: true,
    });
    // Muscular upper arm
    addLimbChain(mb, [
      { p: [s * 2.00, 0.02, 4.42], rx: 0.52, ry: 0.56 },
      { p: [s * 2.28, -0.06, 3.60], rx: 0.48, ry: 0.52 },
      { p: [s * 2.36, 0.08, 2.86], rx: 0.46, ry: 0.48 },
    ], 10, { mat: BAS, samples: 2 });
    // Massive flared granite-slab forearm bracer with faceted outer armor ridge!
    addLimbChain(mb, [
      { p: [s * 2.36, 0.10, 2.94], rx: 0.54, ry: 0.56, sq: 0.72 },
      { p: [s * 2.42, 0.36, 2.24], rx: 0.66, ry: 0.68, sq: 0.75 },
      { p: [s * 2.36, 0.62, 1.56], rx: 0.58, ry: 0.60, sq: 0.70 },
    ], 8, { mat: STN, samples: 2, smooth: false });
    mb.addChamferBox([0.38, 0.78, 1.18], {
      pos: [s * 2.86, 0.38, 2.22], rot: [-14, s * 8, 0], bevel: 0.08, mat: TRM,
    });
    // Elbow moss pad
    addDisplacedMass(mb, [s * 2.52, -0.22, 2.98], [0.36, 0.34, 0.22], 8, 5, {
      seed: 3.1 + s, lumpAmp: 0.16, mat: MOSS, smooth: true,
    });
    // Colossal clenched stone fist (fingers curled cleanly underneath palm!)
    mb.addChamferBox([0.92, 0.90, 0.68], {
      pos: [s * 2.34, 0.70, 1.24], rot: [12, 0, s * -6], bevel: 0.12, mat: TRM,
    });
    for (let k = 0; k < 4; k++) {
      const ky = 0.44 + k * 0.18;
      mb.addChamferBox([0.36, 0.16, 0.34], {
        pos: [s * 2.42, ky + 0.04, 0.88], rot: [12, s * 22, 0], bevel: 0.04, mat: STN,
      });
    }
    // Opposing curled thick stone thumb tucked neatly forward
    mb.addChamferBox([0.30, 0.28, 0.38], {
      pos: [s * 1.98, 0.98, 1.00], rot: [20, s * 24, 0], bevel: 0.05, mat: STN,
    });
  }

  // STURDY PILLAR LEGS with faceted kneepads, greaves & broad 3-toed stone feet at z = 0!
  for (const s of [-1, 1]) {
    addLimbChain(mb, [
      { p: [s * 0.88, 0.02, 2.26], rx: 0.56, ry: 0.58, sq: 0.45 },
      { p: [s * 0.92, 0.08, 1.50], rx: 0.50, ry: 0.54, sq: 0.52 },
      { p: [s * 0.96, -0.02, 0.86], rx: 0.54, ry: 0.58, sq: 0.58 },
      { p: [s * 0.98, 0.04, 0.36], rx: 0.62, ry: 0.66, sq: 0.62 },
    ], 10, { mat: BAS, samples: 2 });
    // Faceted shin greave & boulder kneepad
    mb.addChamferBox([0.92, 0.56, 0.96], {
      pos: [s * 0.96, 0.32, 0.82], rot: [-6, 0, s * -4], bevel: 0.12, mat: STN,
    });
    addDisplacedMass(mb, [s * 0.94, 0.46, 1.48], [0.40, 0.30, 0.34], 8, 5, {
      seed: 1.9 + s, lumpAmp: 0.12, mat: TRM,
    });
    // Broad flat grounded foot slab + 3 thick stone toes flush at z = 0
    mb.addChamferBox([1.14, 1.24, 0.42], { pos: [s * 0.98, 0.16, 0.0], anchor: "bottom", bevel: 0.08, mat: STN });
    for (const tx of [-0.36, 0.0, 0.36]) {
      mb.addChamferBox([0.32, 0.46, 0.28], {
        pos: [s * 0.98 + tx, 0.78 + (tx === 0 ? 0.10 : 0.0), 0.0], anchor: "bottom", bevel: 0.05, mat: TRM,
      });
    }
  }

  // Scale cleanly to ~6.0 m total height!
  groundMeshAtZ0(mb, 0);
  const b = computeMbBounds(mb);
  const sc = 6.0 / b.size[2];
  for (const v of mb.verts) {
    v[0] *= sc; v[1] *= sc; v[2] *= sc;
  }
  groundMeshAtZ0(mb, 0);
  return { name: "stone_brute", mb, mats, dir: FAUNA_DIR };
}

// ===========================================================================
// 4. CLIFF STALKER (~4.5 m body, sleek armored chitin-and-bone apex predator, faces +Y)
// ===========================================================================

function buildCliffStalker() {
  const mats = [
    makeMat("StalkerChitin", [0.27, 0.30, 0.42], { roughness: 0.46, metallic: 0.18 }), // deep indigo chitin (never black!)
    makeMat("StalkerPlate",  [0.37, 0.41, 0.54], { roughness: 0.42, metallic: 0.22 }), // cool steel-indigo armor edges
    makeMat("StalkerBone",   [0.84, 0.78, 0.66], { roughness: 0.48 }), // ivory bone skull, horns, scythes
    makeMat("StalkerSinew",  [0.66, 0.30, 0.33], { roughness: 0.64 }), // muted crimson-rose joint sinew
    makeMat("StalkerCore",   [0.95, 0.43, 0.35], { roughness: 0.20, emission: [0.96, 0.42, 0.34], emissionStrength: 1.35 }),
  ];
  const [CHIT, PLT, BONE, SINEW, CORE] = [0, 1, 2, 3, 4];
  const mb = new MeshBuilder();

  // Arched sleek segmented carapace torso -> wasp waist -> sweeping elevated abdomen (+Y forward!)
  addAnatLoft(mb, [
    { p: [0, -1.78, 2.38], rx: 0.18, rz: 0.20, crest: 0.28 },
    { p: [0, -1.32, 2.28], rx: 0.46, rz: 0.54, crest: 0.24, pinch: 0.12 },
    { p: [0, -0.78, 2.02], rx: 0.42, rz: 0.44, crest: 0.20, pinch: 0.14 },
    { p: [0, -0.24, 1.78], rx: 0.24, rz: 0.25, pinch: 0.10 }, // pinched mantis waist!
    { p: [0,  0.34, 1.98], rx: 0.50, rz: 0.52, crest: 0.22, pinch: 0.08 }, // muscular armored thorax
    { p: [0,  0.90, 2.22], rx: 0.46, rz: 0.44, crest: 0.18, pinch: 0.10 },
    { p: [0,  1.26, 2.48], rx: 0.28, rz: 0.28, crest: 0.14 },
  ], 14, { mat: CHIT, samples: 3 });

  // Overlapping curved dorsal carapace plates & sharp bone spine ridge along arched back
  const plateStations = [
    { p: [0, 0.80, 2.52], w: 0.48, l: 0.42, tilt: 22 },
    { p: [0, 0.34, 2.36], w: 0.56, l: 0.44, tilt: 12 },
    { p: [0, -0.68, 2.38], w: 0.48, l: 0.44, tilt: -26 },
    { p: [0, -1.16, 2.66], w: 0.52, l: 0.48, tilt: -30 },
    { p: [0, -1.58, 2.74], w: 0.38, l: 0.42, tilt: -20 },
  ];
  for (let i = 0; i < plateStations.length; i++) {
    const ps = plateStations[i];
    addDisplacedMass(mb, ps.p, [ps.w, ps.l, 0.24], 10, 5, {
      seed: i * 1.9, lumpAmp: 0.08, flatBot: 0.50, rot: [ps.tilt, 0, 0], mat: PLT, smooth: false,
    });
    // Sharp swept ivory dorsal spine fin crowning each carapace segment!
    addSculptedBlade(mb, [
      [0, ps.p[1] + 0.05, ps.p[2] + 0.06],
      [0, ps.p[1] - 0.16, ps.p[2] + 0.38],
      [0, ps.p[1] - 0.34, ps.p[2] + 0.62 - i * 0.05],
    ], [0.18, 0.11, 0.02], [0.07, 0.045, 0.015], BONE, 3);
  }

  // Exposed glowing coral-crimson weakpoint sac nestled beneath anterior thorax keel (+Y)!
  addDisplacedMass(mb, [0, 0.86, 1.84], [0.30, 0.32, 0.28], 12, 8, {
    seed: 0.7, lumpAmp: 0.06, mat: CORE, smooth: true,
  });

  // Sinew-armored arched neck sweeping aggressively forward & upward
  addAnatLoft(mb, [
    { p: [0, 1.06, 2.38], rx: 0.26, rz: 0.28 },
    { p: [0, 1.38, 2.72], rx: 0.21, rz: 0.24, pinch: 0.12 },
    { p: [0, 1.66, 3.06], rx: 0.20, rz: 0.22 },
  ], 12, { mat: SINEW, samples: 3 });

  // Sleek horned predatory skull (ivory bone armor mask + sharp snout + jaw)
  addAnatLoft(mb, [
    { p: [0, 1.54, 3.16], rx: 0.32, rz: 0.26, crest: 0.20 },
    { p: [0, 1.86, 3.16], rx: 0.30, rz: 0.23, pinch: 0.18, crest: 0.16 },
    { p: [0, 2.22, 3.02], rx: 0.18, rz: 0.15, flatBot: 0.32, crest: 0.12 },
    { p: [0, 2.48, 2.90], rx: 0.09, rz: 0.08, flatBot: 0.30 },
  ], 12, { mat: BONE, samples: 3, smooth: false });

  // Predator crown horns, cheek spurs, 4 glowing eyes, & curved serrated bone mandibles!
  for (const s of [-1, 1]) {
    // Swept colossal twin ivory crown horns (thicker muscular bases!)
    addTaperedCurve(mb, [
      [s * 0.20, 1.66, 3.30],
      [s * 0.42, 1.28, 3.64],
      [s * 0.48, 0.88, 3.84],
      [s * 0.36, 0.56, 3.92],
    ], [0.115, 0.082, 0.048, 0.012], 7, 4, { mat: BONE, smooth: false });
    // Secondary cheek blade horns
    addTaperedCurve(mb, [
      [s * 0.28, 1.76, 3.14],
      [s * 0.46, 1.48, 3.22],
      [s * 0.50, 1.26, 3.30],
    ], [0.055, 0.036, 0.009], 6, 3, { mat: PLT, smooth: false });
    // Twin pairs of glowing coral-amber predator eyes
    mb.addSphere(0.068, 8, 6, { pos: [s * 0.22, 2.04, 3.20], scale: [0.85, 1.35, 0.78], mat: CORE });
    mb.addSphere(0.044, 8, 6, { pos: [s * 0.28, 1.88, 3.26], mat: CORE });
    // Curved wicked serrated bone mandibles flanking jaw!
    addTaperedCurve(mb, [
      [s * 0.16, 2.12, 2.94],
      [s * 0.28, 2.38, 2.80],
      [s * 0.18, 2.60, 2.74],
      [s * 0.06, 2.66, 2.78],
    ], [0.058, 0.042, 0.024, 0.008], 6, 3, { mat: BONE, smooth: false });
  }

  // TWIN LONG CURVED SCYTHE FORELIMBS (iconic mantis-drake weapon arms!)
  for (const s of [-1, 1]) {
    // Broad shoulder socket + muscular upper arm angled out/forward
    mb.addSphere(0.28, 10, 8, { pos: [s * 0.46, 0.90, 2.24], mat: PLT });
    addLimbChain(mb, [
      { p: [s * 0.48, 0.90, 2.24], rx: 0.22, ry: 0.24 },
      { p: [s * 0.88, 1.36, 2.54], rx: 0.19, ry: 0.21 },
      { p: [s * 1.14, 1.88, 2.24], rx: 0.17, ry: 0.18 },
    ], 9, { mat: CHIT, samples: 3 });
    // Elbow bone spur
    addTaperedCurve(mb, [
      [s * 1.12, 1.84, 2.30],
      [s * 1.28, 1.68, 2.66],
    ], [0.075, 0.014], 6, 2, { mat: BONE, smooth: false });
    // Broad sweeping razor curved ivory scythe forearm blade!
    addSculptedBlade(mb, [
      [s * 1.14, 1.86, 2.22],
      [s * 1.24, 2.54, 1.70],
      [s * 1.06, 2.74, 1.02],
      [s * 0.74, 2.36, 0.36],
    ], [0.26, 0.38, 0.28, 0.035], [0.115, 0.095, 0.06, 0.014], BONE, 5);
    // Sinew inner blade collar
    addDisplacedMass(mb, [s * 1.14, 1.96, 2.16], [0.15, 0.18, 0.16], 7, 5, {
      seed: s, mat: SINEW, smooth: false,
    });
  }

  // FOUR MUSCULAR BENT ARACHNID/RAPTOR LEGS (wide coiled bent pounce stance, claws flush at z = 0!)
  const legSpecs = [
    { s: -1, hip: [-0.42, 0.48, 1.86], knee: [-1.22, 0.94, 2.52], hock: [-1.66, 1.24, 1.18], foot: [-1.42, 1.10, 0.08] },
    { s:  1, hip: [ 0.42, 0.48, 1.86], knee: [ 1.22, 0.94, 2.52], hock: [ 1.66, 1.24, 1.18], foot: [ 1.42, 1.10, 0.08] },
    { s: -1, hip: [-0.44, -0.96, 2.04], knee: [-1.30, -1.52, 2.70], hock: [-1.74, -1.82, 1.22], foot: [-1.48, -1.62, 0.08] },
    { s:  1, hip: [ 0.44, -0.96, 2.04], knee: [ 1.30, -1.52, 2.70], hock: [ 1.74, -1.82, 1.22], foot: [ 1.48, -1.62, 0.08] },
  ];
  for (const lg of legSpecs) {
    // Muscular armored chitin femur
    addLimbChain(mb, [
      { p: lg.hip, rx: 0.25, ry: 0.27 },
      { p: [lerp(lg.hip[0], lg.knee[0], 0.5), lerp(lg.hip[1], lg.knee[1], 0.5), lerp(lg.hip[2], lg.knee[2], 0.5) + 0.16], rx: 0.24, ry: 0.27 },
      { p: lg.knee, rx: 0.18, ry: 0.20 },
    ], 9, { mat: CHIT, samples: 3 });
    // Armored bone knee cap spike
    addTaperedCurve(mb, [
      lg.knee,
      [lg.knee[0] + lg.s * 0.18, lg.knee[1] + (lg.knee[1] > 0 ? 0.12 : -0.12), lg.knee[2] + 0.42],
    ], [0.13, 0.016], 6, 2, { mat: BONE, smooth: false });
    // Sweeping angled muscular chitin-and-bone tibia curving strongly outward then tucked back!
    addLimbChain(mb, [
      { p: lg.knee, rx: 0.17, ry: 0.19, sq: 0.42 },
      { p: [lerp(lg.knee[0], lg.hock[0], 0.52), lerp(lg.knee[1], lg.hock[1], 0.52), lerp(lg.knee[2], lg.hock[2], 0.52)], rx: 0.145, ry: 0.165, sq: 0.45 },
      { p: lg.hock, rx: 0.12, ry: 0.135, sq: 0.35 },
    ], 8, { mat: BONE, samples: 2, smooth: false });
    // Compact crimson sinew hock joint cuff
    mb.addSphere(0.115, 8, 6, { pos: lg.hock, mat: SINEW });
    // Lower bent armored chitin tarsus angled inward gripping ground
    addLimbChain(mb, [
      { p: lg.hock, rx: 0.115, ry: 0.125, sq: 0.35 },
      { p: [lerp(lg.hock[0], lg.foot[0], 0.55), lerp(lg.hock[1], lg.foot[1], 0.55), lerp(lg.hock[2], lg.foot[2], 0.55)], rx: 0.095, ry: 0.105 },
      { p: lg.foot, rx: 0.088, ry: 0.095 },
    ], 8, { mat: CHIT, samples: 2, smooth: false });
    // Flared raptor claw foot pad resting cleanly flush on z = 0!
    mb.addSphere(0.105, 8, 6, { pos: [lg.foot[0], lg.foot[1], 0.075], scale: [1.45, 1.55, 0.80], mat: PLT });
    for (const ang of [-28, 0, 28]) {
      const dx = Math.sin(ang * DEG) * 0.22;
      const dy = Math.cos(ang * DEG) * 0.28 * (lg.foot[1] > 0 ? 1 : -1);
      addTaperedCurve(mb, [
        [lg.foot[0], lg.foot[1], 0.075],
        [lg.foot[0] + dx, lg.foot[1] + dy, 0.025],
      ], [0.052, 0.012], 6, 2, { mat: BONE });
    }
  }

  // LONG TAPERED BARBED TAIL arcing high behind abdomen like a scorpion-wyvern whip!
  const tailCtrl = [
    [0, -1.68, 2.38],
    [0, -2.30, 2.66],
    [0, -2.72, 3.28],
    [0, -2.52, 4.02],
    [0, -1.98, 4.38],
    [0, -1.46, 4.24],
  ];
  addTaperedCurve(mb, tailCtrl, [0.22, 0.17, 0.13, 0.095, 0.065, 0.04], 9, 4, { mat: CHIT });
  // Segmented armor rings along tail
  const tDense = sampleCatmullRom(tailCtrl, 4);
  for (let i = 3; i < tDense.length - 3; i += 4) {
    const p = tDense[i];
    const r = lerp(0.19, 0.07, i / tDense.length);
    addDisplacedMass(mb, p, [r * 1.15, r * 1.05, r * 0.92], 8, 4, {
      seed: i, mat: PLT, smooth: false,
    });
  }
  // Fierce barbed ivory scorpion-stinger spear tip!
  addSculptedBlade(mb, [
    [0, -1.52, 4.26],
    [0, -1.16, 4.08],
    [0, -0.82, 3.82],
  ], [0.18, 0.11, 0.02], [0.075, 0.045, 0.015], BONE, 4);
  for (const s of [-1, 1]) {
    addTaperedCurve(mb, [
      [0, -1.42, 4.22],
      [s * 0.24, -1.66, 4.30],
    ], [0.048, 0.010], 6, 2, { mat: BONE, smooth: false });
  }

  // Scale cleanly to ~4.5 m body height (scaled to 12 m in-game!)
  groundMeshAtZ0(mb, 0);
  const b = computeMbBounds(mb);
  const sc = 4.5 / b.size[2];
  for (const v of mb.verts) {
    v[0] *= sc; v[1] *= sc; v[2] *= sc;
  }
  groundMeshAtZ0(mb, 0);
  return { name: "cliff_stalker", mb, mats, dir: FAUNA_DIR };
}

// ===========================================================================
// 5. FROST WOLF (~1.50 m tall to ear tips, alpine dire wolf w/ frost ruff, faces +Y)
// ===========================================================================

function buildFrostWolf() {
  const mats = [
    makeMat("WolfPelt",   [0.58, 0.66, 0.76], { roughness: 0.80 }), // glacial silver-slate blue
    makeMat("WolfDark",   [0.34, 0.41, 0.54], { roughness: 0.84 }), // deep steel-blue saddle/ear tips (not black!)
    makeMat("WolfFrost",  [0.88, 0.91, 0.94], { roughness: 0.78 }), // crisp frost-ivory mane tips/bib/tail tip
    makeMat("WolfNose",   [0.27, 0.30, 0.39], { roughness: 0.48 }), // deep indigo nose/claws
    makeMat("WolfEye",    [0.42, 0.86, 0.95], { roughness: 0.16, emission: [0.40, 0.84, 0.95], emissionStrength: 0.65 }),
  ];
  const [PELT, DARK, FROST, NOSE, EYE] = [0, 1, 2, 3, 4];
  const mb = new MeshBuilder();

  // Deep athletic lupine ribcage -> narrow tucked waist -> taut muscular haunches (+Y forward!)
  addAnatLoft(mb, [
    { p: [0, -0.78, 0.80], rx: 0.10, rz: 0.11 },
    { p: [0, -0.58, 0.83], rx: 0.22, rz: 0.22, crest: 0.06, pinch: 0.06 }, // muscular haunches
    { p: [0, -0.26, 0.82], rx: 0.18, rz: 0.19, flatBot: 0.14, pinch: 0.12 }, // sharply tucked athletic waist!
    { p: [0,  0.14, 0.78], rx: 0.25, rz: 0.31, crest: 0.12, bellyDrop: 0.08, pinch: 0.06 }, // deep ribcage
    { p: [0,  0.46, 0.85], rx: 0.27, rz: 0.34, crest: 0.16, bellyDrop: 0.04 }, // broad wolf shoulders
    { p: [0,  0.66, 0.92], rx: 0.22, rz: 0.26, crest: 0.12 },
  ], 16, { mat: PELT, samples: 3 });

  // Deeper steel-blue dorsal spine shading blended flush along back
  addAnatLoft(mb, [
    { p: [0, -0.68, 0.94], rx: 0.06, rz: 0.03, crest: 0.10 },
    { p: [0, -0.22, 0.95], rx: 0.13, rz: 0.06, crest: 0.12 },
    { p: [0,  0.24, 1.00], rx: 0.18, rz: 0.08, crest: 0.16 },
    { p: [0,  0.54, 1.06], rx: 0.15, rz: 0.08, crest: 0.14 },
    { p: [0,  0.68, 1.12], rx: 0.06, rz: 0.04, crest: 0.08 },
  ], 12, { mat: DARK, samples: 3 });

  // Frost-ivory chest bib & tucked belly fur
  addAnatLoft(mb, [
    { p: [0, -0.34, 0.65], rx: 0.11, rz: 0.05 },
    { p: [0,  0.12, 0.50], rx: 0.17, rz: 0.09 },
    { p: [0,  0.50, 0.58], rx: 0.22, rz: 0.15 },
    { p: [0,  0.70, 0.78], rx: 0.19, rz: 0.14 },
  ], 12, { mat: FROST, samples: 3 });

  // Thick proud arched neck leading into sculpted wolf skull
  addAnatLoft(mb, [
    { p: [0, 0.48, 0.88], rx: 0.25, rz: 0.28 },
    { p: [0, 0.66, 1.04], rx: 0.22, rz: 0.25 },
    { p: [0, 0.80, 1.18], rx: 0.18, rz: 0.19 },
  ], 14, { mat: PELT, samples: 3 });

  // LUSH CONTINUOUS FROST-TIPPED NECK RUFF & SHOULDER MANE (full anime volume, ZERO airy fish-fin gaps!)
  addAnatLoft(mb, [
    { p: [0, 0.44, 0.90], rx: 0.28, rz: 0.28, crest: 0.14 },
    { p: [0, 0.62, 1.00], rx: 0.30, rz: 0.31, crest: 0.16, rib: 0.07 },
    { p: [0, 0.76, 1.09], rx: 0.26, rz: 0.27, crest: 0.12, rib: 0.06 },
    { p: [0, 0.84, 1.15], rx: 0.18, rz: 0.19 },
  ], 16, { mat: PELT, samples: 3, ribFreq: 7 });
  // Tier 1: Broad overlapping glacial-blue shoulder-mane sheets
  for (let i = 0; i < 8; i++) {
    const a = (i / 8) * Math.PI * 2;
    const ox = Math.sin(a) * 0.22;
    const oz = Math.cos(a) * 0.22;
    const root = [ox * 0.92, 0.64, 0.98 + oz * 0.92];
    const tip = [ox * 1.24, 0.30, 0.92 + oz * 1.05];
    const mid = [ox * 1.18, 0.48, 0.97 + oz * 1.04];
    addFurTuft(mb, root, tip, mid, 0.165, 0.095, i % 2 === 0 ? DARK : PELT, 4);
  }
  // Tier 2: Thick crisp frost-ivory overlapping outer ruff cape hugging neck & chest bib!
  for (let i = 0; i < 10; i++) {
    const a = (i / 10) * Math.PI * 2 + 0.18;
    const ox = Math.sin(a) * 0.21;
    const oz = Math.cos(a) * 0.21;
    const isFront = oz < -0.10;
    const root = [ox * 0.95, 0.74 + (isFront ? 0.04 : -0.02), 1.05 + oz * 0.90];
    const tip = [ox * (isFront ? 0.92 : 1.22), isFront ? 0.62 : 0.44, 0.98 + oz * 1.12 + (isFront ? -0.14 : 0.02)];
    const mid = [ox * 1.14, 0.60, 1.04 + oz * 1.04];
    addFurTuft(mb, root, tip, mid, 0.155, 0.088, FROST, 4);
  }

  // Sculpted lupine skull (crisp stop, broad cheekbones, fuller noble wolf muzzle!)
  addAnatLoft(mb, [
    { p: [0, 0.68, 1.22], rx: 0.182, rz: 0.172, pinch: 0.04 },
    { p: [0, 0.84, 1.23], rx: 0.195, rz: 0.172, crest: 0.08, pinch: 0.05 }, // broad cranium/cheeks
    { p: [0, 0.97, 1.19], rx: 0.132, rz: 0.122, pinch: 0.10 }, // crisp lupine stop!
    { p: [0, 1.15, 1.14], rx: 0.092, rz: 0.084, flatBot: 0.26 },
    { p: [0, 1.28, 1.12], rx: 0.068, rz: 0.060, flatBot: 0.24 },
  ], 16, { mat: PELT, samples: 3 });

  // Crisp frost-ivory lower jaw & muzzle underside + dark indigo nose pad
  addAnatLoft(mb, [
    { p: [0, 0.84, 1.11], rx: 0.14, rz: 0.072 },
    { p: [0, 1.09, 1.07], rx: 0.082, rz: 0.054 },
    { p: [0, 1.24, 1.06], rx: 0.054, rz: 0.040 },
  ], 10, { mat: FROST, samples: 2 });
  mb.addSphere(0.050, 10, 8, { pos: [0, 1.29, 1.125], scale: [1.10, 0.84, 0.88], mat: NOSE });

  // Alert pointed ears, fuller cheek ruff hugging jaw, glowing ice-cyan eyes!
  for (const s of [-1, 1]) {
    addCuppedEar(mb, [s * 0.128, 0.78, 1.335], [-12, s * 14, -s * 14], 0.25, 0.145, 0.042, DARK, FROST);
    // Soft broad cheek ruff blades hugging neckline
    addFurTuft(mb, [s * 0.16, 0.84, 1.18], [s * 0.26, 0.66, 1.10], [s * 0.24, 0.76, 1.14], 0.105, 0.060, FROST, 4);
    addFurTuft(mb, [s * 0.15, 0.78, 1.24], [s * 0.25, 0.58, 1.18], [s * 0.23, 0.68, 1.21], 0.092, 0.052, FROST, 3);
    // Fierce brow ridge + luminous ice-cyan wolf eye
    mb.addSphere(0.042, 8, 6, { pos: [s * 0.125, 0.94, 1.275], scale: [0.95, 1.4, 0.56], rot: [16, 0, -s * 20], mat: DARK });
    mb.addSphere(0.035, 10, 8, { pos: [s * 0.13, 0.93, 1.238], scale: [0.88, 1.15, 0.92], mat: EYE });
  }

  // Four agile jointed canine legs with sculpted multi-toed paws flush at z = 0!
  const addWolfPaw = (cx, cy, matBoot, matClaw) => {
    mb.addSphere(0.072, 10, 6, { pos: [cx, cy + 0.03, 0.052], scale: [1.05, 1.35, 0.76], mat: matBoot });
    for (const tx of [-0.036, 0.0, 0.036]) {
      mb.addSphere(0.028, 7, 5, { pos: [cx + tx, cy + 0.105 + (tx === 0 ? 0.015 : 0), 0.032], scale: [0.92, 1.25, 0.90], mat: matBoot });
      mb.addTaperedCurve ? null : addTaperedCurve(
        mb,
        [[cx + tx, cy + 0.12, 0.030], [cx + tx, cy + 0.155, 0.010]],
        [0.014, 0.005], 5, 2, { mat: matClaw }
      );
    }
  };
  for (const s of [-1, 1]) {
    // Front leg (agile shoulder -> elbow -> lean forearm -> pastern -> paw)
    addLimbChain(mb, [
      { p: [s * 0.21, 0.42, 0.76], rx: 0.095, ry: 0.115 },
      { p: [s * 0.20, 0.34, 0.48], rx: 0.068, ry: 0.076 },
      { p: [s * 0.19, 0.38, 0.20], rx: 0.050, ry: 0.055 },
      { p: [s * 0.19, 0.41, 0.07], rx: 0.048, ry: 0.052 },
    ], 10, { mat: PELT, samples: 3 });
    // Frost-white lower sock band
    addLimbChain(mb, [
      { p: [s * 0.19, 0.38, 0.22], rx: 0.052, ry: 0.057 },
      { p: [s * 0.19, 0.41, 0.07], rx: 0.050, ry: 0.055 },
    ], 9, { mat: FROST, samples: 2 });
    addWolfPaw(s * 0.19, 0.42, FROST, NOSE);

    // Hind leg (muscular thigh -> high backward hock -> slender vertical metatarsal -> paw)
    addLimbChain(mb, [
      { p: [s * 0.20, -0.52, 0.78], rx: 0.115, ry: 0.145 },
      { p: [s * 0.20, -0.38, 0.50], rx: 0.076, ry: 0.094 },
      { p: [s * 0.19, -0.64, 0.30], rx: 0.054, ry: 0.064 },
      { p: [s * 0.19, -0.58, 0.07], rx: 0.048, ry: 0.052 },
    ], 10, { mat: PELT, samples: 3 });
    addLimbChain(mb, [
      { p: [s * 0.19, -0.62, 0.22], rx: 0.052, ry: 0.058 },
      { p: [s * 0.19, -0.58, 0.07], rx: 0.050, ry: 0.054 },
    ], 9, { mat: FROST, samples: 2 });
    addWolfPaw(s * 0.19, -0.57, FROST, NOSE);
  }

  // THICK BUSHY FLOWING TAIL curving gracefully back with layered frost-white plume tip!
  addAnatLoft(mb, [
    { p: [0, -0.74, 0.84], rx: 0.085, rz: 0.085 },
    { p: [0, -1.04, 0.82], rx: 0.14, rz: 0.13, crest: 0.18 },
    { p: [0, -1.32, 0.72], rx: 0.16, rz: 0.14, crest: 0.20 },
    { p: [0, -1.52, 0.76], rx: 0.12, rz: 0.10 },
  ], 12, { mat: PELT, samples: 3 });
  addAnatLoft(mb, [
    { p: [0, -1.36, 0.72], rx: 0.13, rz: 0.11 },
    { p: [0, -1.58, 0.78], rx: 0.11, rz: 0.095, crest: 0.15 },
    { p: [0, -1.76, 0.88], rx: 0.035, rz: 0.032 },
  ], 10, { mat: FROST, samples: 3 });
  for (const s of [-1, 1]) {
    addFurTuft(mb, [s * 0.08, -1.08, 0.80], [s * 0.18, -1.42, 0.68], [s * 0.16, -1.24, 0.74], 0.08, 0.055, PELT, 4);
  }

  // Scale cleanly to ~1.50 m tall to ear tips!
  groundMeshAtZ0(mb, 0);
  const b = computeMbBounds(mb);
  const sc = 1.50 / b.size[2];
  for (const v of mb.verts) {
    v[0] *= sc; v[1] *= sc; v[2] *= sc;
  }
  groundMeshAtZ0(mb, 0);
  return { name: "frost_wolf", mb, mats, dir: FAUNA_DIR };
}

// ===========================================================================
// 6. VISTA FLOATING ISLAND (inverted faceted crag, hanging roots, verdant plateau, multi-spired citadel)
// ===========================================================================

function buildVistaFloatingIsland() {
  const mats = [
    makeMat("IslandRockDark",  [0.42, 0.44, 0.50], { roughness: 0.90 }), // luminous cool slate underside (readable facets!)
    makeMat("IslandRock",      [0.58, 0.55, 0.50], { roughness: 0.88 }), // sunlit warm limestone cliff
    makeMat("IslandMoss",      [0.38, 0.58, 0.35], { roughness: 0.88 }), // verdant plateau meadow
    makeMat("IslandTreeDark",  [0.27, 0.45, 0.30], { roughness: 0.88 }),
    makeMat("IslandTreeLight", [0.49, 0.68, 0.40], { roughness: 0.86 }),
    makeMat("IslandCitadel",   [0.78, 0.74, 0.66], { roughness: 0.82 }), // pale sandstone-ivory walls
    makeMat("IslandTrim",      [0.86, 0.82, 0.73], { roughness: 0.78 }), // bright carved limestone trim
    makeMat("IslandGold",      [0.78, 0.60, 0.31], { metallic: 0.86, roughness: 0.28 }), // gilded bronze domes/spires!
    makeMat("IslandRoof",      [0.62, 0.44, 0.35], { roughness: 0.80 }), // warm muted terracotta eaves
    makeMat("IslandVine",      [0.46, 0.36, 0.28], { roughness: 0.88 }), // gnarled hanging roots
    makeMat("IslandGlow",      [0.95, 0.82, 0.52], { roughness: 0.25, emission: [0.95, 0.78, 0.44], emissionStrength: 0.85 }),
  ];
  const [R_DK, R_MD, MOSS, T_DK, T_LT, CIT, TRM, GOLD, ROOF, VINE, GLOW] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10];
  const mb = new MeshBuilder();

  // Main inverted rugged faceted rocky crag mass (more organic conical silhouette, less flat umbrella!)
  const cragRings = [
    { z: -16.0, r: 0.55, flute: 0.26, seed: 1.1 },
    { z: -12.4, r: 2.9,  flute: 0.24, seed: 1.7 },
    { z: -8.6,  r: 6.1,  flute: 0.22, seed: 2.4 },
    { z: -5.0,  r: 8.8,  flute: 0.20, seed: 3.1 },
    { z: -2.1,  r: 10.6, flute: 0.16, seed: 3.8 },
    { z: -0.2,  r: 11.4, flute: 0.12, seed: 4.5 },
  ];
  const segs = 16;
  const rings = [];
  for (const cr of cragRings) {
    const ring = [];
    for (let i = 0; i < segs; i++) {
      const a = (i / segs) * Math.PI * 2;
      const rad = cr.r * (1 + cr.flute * Math.sin(a * 5 + cr.seed) + cr.flute * 0.55 * Math.cos(a * 3 - cr.seed * 1.4));
      ring.push([Math.cos(a) * rad * 1.04, Math.sin(a) * rad * 0.94, cr.z + Math.sin(a * 4 + cr.seed) * 0.34]);
    }
    rings.push(ring);
  }
  mb.addLoft(rings, { capStart: true, capEnd: true, smooth: false, mat: R_DK, uvScale: 0.1 });

  // Blended rugged cliff buttresses & secondary stalactite fins hugging crag core
  const spurSpecs = [
    [5.2, -2.6, -5.8, 3.6, 3.2, 5.8, 1.3],
    [-5.4, 2.2, -5.2, 3.7, 3.0, 5.4, 2.7],
    [1.8, 5.8, -4.8, 3.2, 3.3, 5.0, 4.1],
    [-2.8, -5.4, -6.2, 3.0, 2.9, 6.0, 5.5],
    [6.6, 3.0, -3.4, 2.8, 2.5, 4.2, 6.2],
    [-6.8, -2.6, -3.6, 2.7, 2.8, 4.0, 7.1],
  ];
  for (const [x, y, z, rx, ry, rz, seed] of spurSpecs) {
    addDisplacedMass(mb, [x, y, z], [rx, ry, rz], 10, 6, {
      seed, fluteFreq: 5, fluteAmp: 0.22, taperBot: 0.22, taperTop: 1.06, flatTop: 0.45,
      mat: seed % 2 > 1 ? R_MD : R_DK, smooth: false,
    });
  }
  // Upper rim sunlit limestone cliff collar + moss ledges wrapping rim!
  addDisplacedMass(mb, [0, 0, -1.0], [11.5, 10.3, 2.0], 16, 5, {
    seed: 0.9, strataFreq: 3, strataAmp: 0.08, fluteFreq: 6, fluteAmp: 0.14, flatTop: 0.72, mat: R_MD, smooth: false,
  });
  for (let i = 0; i < 6; i++) {
    const a = (i / 6) * Math.PI * 2 + 0.4;
    addDisplacedMass(mb, [Math.cos(a) * 9.8, Math.sin(a) * 8.8, -1.1], [2.4, 2.1, 0.85], 9, 4, {
      seed: i * 1.9, lumpAmp: 0.18, flatBot: 0.48, mat: MOSS, smooth: true,
    });
  }

  // Two small hovering companion crag shards near the island flank
  for (const [x, y, z, sx, sz, seed] of [[13.2, -4.5, -3.2, 1.8, 3.2, 3.3], [-12.8, 4.2, -5.6, 1.4, 2.6, 6.4]]) {
    addDisplacedMass(mb, [x, y, z], [sx, sx * 0.9, sz], 8, 5, {
      seed, fluteFreq: 4, fluteAmp: 0.20, taperBot: 0.18, flatTop: 0.65, mat: R_DK,
    });
    addDisplacedMass(mb, [x, y, z + sz * 0.56], [sx * 0.98, sx * 0.88, 0.55], 8, 4, {
      seed: seed + 1, lumpAmp: 0.14, flatBot: 0.45, mat: MOSS, smooth: true,
    });
  }

  // Thicker lush hanging twisted vine roots cascading visibly off underside crag & overhangs!
  for (let i = 0; i < 16; i++) {
    const a = (i / 16) * Math.PI * 2 + 0.15;
    const r0 = lerp(4.4, 10.2, hash01(i + 2));
    const z0 = lerp(-0.5, -4.8, hash01(i + 11));
    const len = lerp(5.2, 11.8, hash01(i + 23));
    const x0 = Math.cos(a) * r0, y0 = Math.sin(a) * r0 * 0.9;
    addTaperedCurve(mb, [
      [x0, y0, z0],
      [x0 * 0.93 + Math.sin(a * 2) * 0.5, y0 * 0.93, z0 - len * 0.35],
      [x0 * 0.85 - Math.cos(a * 3) * 0.7, y0 * 0.85, z0 - len * 0.72],
      [x0 * 0.80, y0 * 0.80, z0 - len],
    ], [0.34, 0.22, 0.13, 0.035], 7, 3, { mat: i % 4 === 0 ? T_DK : VINE });
  }

  // TERRACED VERDANT PLATEAU TOP (3 lush mossy grass tiers stepping up!)
  const tiers = [
    { z: 0.15, rx: 11.9, ry: 10.6, h: 1.05, ox: 0.0, oy: 0.0, seed: 1.2 },
    { z: 1.60, rx: 8.8,  ry: 7.9,  h: 1.45, ox: -0.4, oy: 0.3, seed: 2.5 },
    { z: 3.15, rx: 5.9,  ry: 5.4,  h: 1.35, ox: -0.2, oy: 0.2, seed: 3.9 },
  ];
  for (let i = 0; i < tiers.length; i++) {
    const tr = tiers[i];
    if (i > 0) {
      addDisplacedMass(mb, [tr.ox, tr.oy, tr.z - 0.65], [tr.rx * 0.96, tr.ry * 0.96, tr.h * 0.8], 14, 4, {
        seed: tr.seed, fluteFreq: 7, fluteAmp: 0.06, flatTop: 0.75, flatBot: 0.55, mat: CIT, smooth: false,
      });
    }
    addDisplacedMass(mb, [tr.ox, tr.oy, tr.z], [tr.rx, tr.ry, 0.92], 16, 5, {
      seed: tr.seed + 0.5, fluteFreq: 6, fluteAmp: 0.08, lumpAmp: 0.06, flatTop: 0.75, flatBot: 0.40, mat: MOSS, smooth: true,
    });
  }

  // Lush cliffside pine & broadleaf trees ringing the verdant terraces & rim!
  const treeSpots = [
    [-8.6, -2.6, 0.45, 3.4, "pine"], [-7.8, 3.4, 0.55, 3.0, "broad"], [7.8, -3.8, 0.45, 3.2, "pine"],
    [8.2, 2.4, 0.50, 2.8, "broad"], [-3.8, -7.8, 0.45, 3.6, "pine"], [4.6, 6.8, 0.45, 3.1, "pine"],
    [9.6, -0.8, 0.25, 2.6, "broad"], [-9.4, 0.6, 0.25, 2.9, "pine"], [0.4, -8.8, 0.30, 2.8, "broad"],
    [-6.2, 0.8, 1.90, 2.7, "pine"], [5.8, -0.6, 1.95, 2.5, "broad"], [-2.2, 5.4, 1.95, 2.8, "pine"],
    [2.8, -5.6, 1.90, 2.9, "pine"], [-4.4, -3.2, 3.45, 2.3, "broad"], [3.9, 2.6, 3.45, 2.4, "pine"],
  ];
  for (let i = 0; i < treeSpots.length; i++) {
    const [tx, ty, tz, th, st] = treeSpots[i];
    addStylizedTree(mb, [tx, ty, tz], th, [Math.sin(i * 1.7) * 6, Math.cos(i * 2.3) * 6], i * 1.4, VINE, T_DK, MOSS, T_LT, st);
  }

  // MULTI-SPIRED STONE CITADEL (echoing image_3.png golden-domed sanctuary & flanking spires!)
  const cx = -0.2, cy = 0.2, cz = 3.65;
  // Circular stepped sandstone plinth + buttresses
  mb.addCylinder(4.6, 4.3, 0.9, 14, { pos: [cx, cy, cz], anchor: "bottom", bevel: 0.12, mat: CIT });
  mb.addCylinder(3.8, 3.6, 0.6, 14, { pos: [cx, cy, cz + 0.85], anchor: "bottom", bevel: 0.08, mat: TRM });
  // Main sanctuary drum hall with colonnade ribs
  mb.addCylinder(3.0, 2.85, 2.8, 12, { pos: [cx, cy, cz + 1.40], anchor: "bottom", bevel: 0.08, mat: CIT });
  for (let i = 0; i < 8; i++) {
    const a = (i / 8) * Math.PI * 2;
    mb.addChamferBox([0.36, 0.48, 2.6], {
      pos: [cx + Math.cos(a) * 2.92, cy + Math.sin(a) * 2.92, cz + 1.45],
      rot: [0, 0, (a * 180) / Math.PI], anchor: "bottom", bevel: 0.05, mat: TRM,
    });
    // Subtle glowing sanctuary window slit between buttresses
    const wa = a + Math.PI / 8;
    mb.addChamferBox([0.28, 0.12, 1.05], {
      pos: [cx + Math.cos(wa) * 2.90, cy + Math.sin(wa) * 2.90, cz + 2.25],
      rot: [0, 0, (wa * 180) / Math.PI + 90], anchor: "bottom", bevel: 0.02, mat: GLOW,
    });
  }
  // Tiered terracotta eave ring
  mb.addCylinder(3.35, 2.45, 0.65, 12, { pos: [cx, cy, cz + 4.15], anchor: "bottom", mat: ROOF });
  // Upper lantern drum
  mb.addCylinder(1.85, 1.75, 1.65, 10, { pos: [cx, cy, cz + 4.68], anchor: "bottom", bevel: 0.06, mat: TRM });
  // Soaring gilded bronze onion-needle sanctuary dome & spire finial!
  mb.addLathe([
    [0.0, 6.25],
    [2.10, 6.25],
    [2.28, 6.85],
    [1.82, 7.65],
    [1.06, 8.35],
    [0.44, 9.25],
    [0.24, 10.6],
    [0.14, 12.1],
    [0.04, 13.6],
    [0.0, 13.85],
  ], 14, { pos: [cx, cy, cz], mat: GOLD, smooth: true });

  // 4 flanking slender satellite bell-towers/minarets with golden spire caps!
  const towerSpots = [
    [cx + 3.2, cy + 2.3, 2.1, 0.92, 4.8],
    [cx - 3.3, cy + 2.1, 2.1, 0.85, 4.2],
    [cx + 2.9, cy - 2.6, 2.1, 0.78, 3.8],
    [cx - 3.1, cy - 2.3, 2.1, 0.96, 5.1],
  ];
  for (const [tx, ty, tz, r, h] of towerSpots) {
    mb.addCylinder(r * 1.15, r * 0.96, h, 8, { pos: [tx, ty, tz], anchor: "bottom", bevel: 0.06, mat: CIT });
    mb.addCylinder(r * 1.24, r * 0.92, 0.35, 8, { pos: [tx, ty, tz + h - 0.15], anchor: "bottom", mat: ROOF });
    mb.addCylinder(r * 0.72, r * 0.68, 1.05, 8, { pos: [tx, ty, tz + h + 0.10], anchor: "bottom", mat: TRM });
    mb.addLathe([
      [0.0, 0.0],
      [r * 0.90, 0.0],
      [r * 0.66, 0.65],
      [r * 0.24, 1.65],
      [0.06, 2.95],
      [0.0, 3.15],
    ], 10, { pos: [tx, ty, tz + h + 1.08], mat: GOLD, smooth: true });
  }

  // Dramatic projecting STONE ARCHWAY GATE & aqueduct buttress on +Y front rim!
  const gx = 0.0, gy = 7.2, gz = 0.6;
  for (const s of [-1, 1]) {
    mb.addChamferBox([1.15, 1.25, 3.1], { pos: [gx + s * 1.65, gy, gz], anchor: "bottom", bevel: 0.08, mat: CIT });
    mb.addChamferBox([1.32, 1.42, 0.42], { pos: [gx + s * 1.65, gy, gz + 2.95], anchor: "bottom", bevel: 0.06, mat: TRM });
  }
  for (let i = 0; i < 7; i++) {
    const a0 = (i / 7) * Math.PI;
    const a1 = ((i + 1) / 7) * Math.PI;
    mb.addArchVoussoir(1.15, 1.72, 1.18, a0, a1, {
      cx: gx, cz: gz + 3.05, pos: [0, gy, 0], bevel: 0.06, gap: 0.02, mat: i === 3 ? GOLD : TRM,
    });
  }
  // Curved viaduct steps linking archway back to upper citadel plaza
  mb.addChamferBox([2.4, 3.2, 0.65], { pos: [gx, gy - 2.0, gz + 1.45], rot: [24, 0, 0], anchor: "bottom", bevel: 0.08, mat: TRM });
  // Small pagoda lookout pavilion perched on outer terrace edge (-X, -Y)
  mb.addCylinder(1.65, 1.55, 2.2, 8, { pos: [-6.8, -4.2, 0.4], anchor: "bottom", bevel: 0.06, mat: CIT });
  mb.addCylinder(2.15, 0.65, 1.05, 8, { pos: [-6.8, -4.2, 2.55], anchor: "bottom", mat: ROOF });
  mb.addLathe([[0, 0], [0.55, 0], [0.16, 0.85], [0, 1.35]], 8, { pos: [-6.8, -4.2, 3.55], mat: GOLD, smooth: true });

  // Note: keep plateau rim near z = 0 (underside crag drops negative ~ -15 m, spire rises to ~ +17.5 m)
  return { name: "vista_floating_island", mb, mats, dir: VISTA_DIR };
}

// ===========================================================================
// 7. VISTA KARST SPIRE (~38 m tall vertical striated limestone pillar + mossy forested cap)
// ===========================================================================

function buildVistaKarstSpire() {
  const mats = [
    makeMat("KarstWarm",   [0.63, 0.59, 0.51], { roughness: 0.90 }), // sunlit limestone
    makeMat("KarstShade",  [0.44, 0.45, 0.48], { roughness: 0.92 }), // cool vertical striation bands
    makeMat("KarstLedge",  [0.73, 0.69, 0.61], { roughness: 0.86 }), // pale strata overhang lips
    makeMat("KarstMoss",   [0.35, 0.54, 0.35], { roughness: 0.88 }), // lush cliff moss
    makeMat("KarstPineDk", [0.27, 0.44, 0.30], { roughness: 0.88 }),
    makeMat("KarstPineLt", [0.46, 0.65, 0.39], { roughness: 0.86 }),
    makeMat("KarstBark",   [0.44, 0.35, 0.27], { roughness: 0.88 }),
  ];
  const [K_WM, K_SH, K_LD, MOSS, P_DK, P_LT, BARK] = [0, 1, 2, 3, 4, 5, 6];
  const mb = new MeshBuilder();

  // Helper to build a dramatic striated vertical karst rock column with stepped strata overhangs
  const addKarstColumn = (cx, cy, zBase, height, rBase, rTop, segs, seed, matMain, matBand) => {
    const levels = 11;
    const rings = [];
    for (let il = 0; il <= levels; il++) {
      const t = il / levels;
      const z = zBase + t * height;
      // Classic Zhangjiajie profile: flared root, slender waist, dramatic overhanging crown!
      const profile = lerp(rBase, rTop, t)
        * (1.0 + 0.14 * Math.sin(t * Math.PI * 5.2 + seed))
        * (t > 0.72 ? lerp(1.0, 1.24, (t - 0.72) / 0.28) : 1.0)
        * (t < 0.12 ? lerp(1.22, 1.0, t / 0.12) : 1.0);
      const ring = [];
      for (let i = 0; i < segs; i++) {
        const a = (i / segs) * Math.PI * 2;
        const flute = 1.0 + 0.16 * Math.sin(a * 6 + seed) + 0.10 * Math.cos(a * 9 - seed * 1.4);
        const rad = profile * flute;
        ring.push([
          cx + Math.cos(a) * rad + Math.sin(t * 2.2 + seed) * 0.35,
          cy + Math.sin(a) * rad * 0.90 + Math.cos(t * 1.9 + seed) * 0.25,
          z,
        ]);
      }
      rings.push(ring);
    }
    mb.addLoft(rings, { capStart: true, capEnd: true, smooth: false, mat: matMain, uvScale: 0.08 });

    // Continuous vertical striated rock buttress ribs anchored base-to-crown (no pasted caps!)
    for (let i = 0; i < 4; i++) {
      const a = seed + (i / 4) * Math.PI * 2 + 0.3;
      const ribH = height * lerp(0.55, 0.88, hash01(i + seed * 1.7));
      const rx = rBase * 0.44;
      addDisplacedMass(mb, [
        cx + Math.cos(a) * rBase * 0.62,
        cy + Math.sin(a) * rBase * 0.56,
        zBase + ribH * 0.5,
      ], [rx, rx * 0.78, ribH * 0.52], 9, 8, {
        seed: seed + i * 2.2, strataFreq: 7, strataAmp: 0.08, fluteFreq: 5, fluteAmp: 0.14, taperTop: 0.78, taperBot: 1.08, mat: matBand,
      });
    }
    // Horizontal stepped limestone strata overhang ledges + draping moss cushions!
    for (const f of [0.30, 0.56, 0.82]) {
      const z = zBase + f * height;
      const rLedge = lerp(rBase, rTop, f) * (f > 0.75 ? 1.26 : 1.18);
      addDisplacedMass(mb, [cx, cy, z], [rLedge, rLedge * 0.92, 1.15], 12, 4, {
        seed: seed + f * 7.0, fluteFreq: 6, fluteAmp: 0.16, flatTop: 0.72, flatBot: 0.48, mat: K_LD,
      });
      if (f > 0.40) {
        const mossAngle = seed * 1.8 + f * 4.0;
        addDisplacedMass(mb, [
          cx + Math.cos(mossAngle) * rLedge * 0.42,
          cy + Math.sin(mossAngle) * rLedge * 0.38,
          z + 0.72,
        ], [rLedge * 0.76, rLedge * 0.66, 0.56], 9, 4, {
          seed: seed + f * 9, lumpAmp: 0.18, flatBot: 0.48, mat: MOSS, smooth: true,
        });
      }
    }
  };

  // Three fused vertical karst monoliths creating iconic multi-peak pillar silhouette!
  addKarstColumn(0.0, 0.0, 0.0, 32.0, 4.4, 3.8, 14, 1.4, K_WM, K_SH);
  addKarstColumn(3.8, -1.5, 0.0, 22.5, 2.8, 2.3, 12, 3.7, K_SH, K_WM);
  addKarstColumn(-3.6, 2.1, 0.0, 17.5, 2.4, 1.9, 10, 6.2, K_WM, K_SH);

  // Lush overhanging mossy forested SUMMIT CAPS + anime cliff-pines on all 3 peaks!
  const crowns = [
    { x: 0.0, y: 0.0, z: 32.2, rx: 5.2, ry: 4.8, trees: [
      [-1.8, 0.6, 5.4, "pine"], [2.0, -0.8, 4.6, "pine"], [0.4, 1.8, 4.2, "broad"],
      [-0.2, -1.6, 6.1, "pine"], [2.4, 1.4, 3.6, "broad"], [-2.2, -1.4, 3.8, "broad"], [0.6, -0.1, 5.0, "pine"],
    ]},
    { x: 3.8, y: -1.5, z: 22.7, rx: 3.5, ry: 3.1, trees: [
      [0.5, 0.2, 4.5, "pine"], [-1.0, -0.7, 3.4, "broad"], [1.1, -0.9, 3.2, "pine"],
    ]},
    { x: -3.6, y: 2.1, z: 17.7, rx: 2.9, ry: 2.6, trees: [
      [0.2, -0.2, 4.1, "pine"], [-0.8, 0.6, 2.8, "broad"],
    ]},
  ];
  for (let ci = 0; ci < crowns.length; ci++) {
    const cr = crowns[ci];
    addDisplacedMass(mb, [cr.x, cr.y, cr.z], [cr.rx, cr.ry, 1.45], 14, 6, {
      seed: ci * 3.5 + 0.8, fluteFreq: 7, fluteAmp: 0.14, lumpAmp: 0.14, flatBot: 0.50, flatTop: 0.35, mat: MOSS, smooth: true,
    });
    for (let ti = 0; ti < cr.trees.length; ti++) {
      const [ox, oy, th, st] = cr.trees[ti];
      addStylizedTree(mb, [cr.x + ox, cr.y + oy, cr.z + 0.55], th, [Math.sin(ti * 2.1) * 7, Math.cos(ci + ti) * 6], ci * 5 + ti, BARK, P_DK, MOSS, P_LT, st);
    }
  }

  // Hanging cliffside vine tendrils draping down sheer striated faces
  for (let i = 0; i < 10; i++) {
    const a = (i / 10) * Math.PI * 2 + 0.3;
    const zTop = i < 6 ? 31.6 : 22.2;
    const cx = i < 6 ? 0 : 3.8;
    const cy = i < 6 ? 0 : -1.5;
    const r = i < 6 ? 4.4 : 2.8;
    const len = lerp(6.0, 12.8, hash01(i * 3.1));
    const px = cx + Math.cos(a) * r, py = cy + Math.sin(a) * r * 0.9;
    addTaperedCurve(mb, [
      [px, py, zTop],
      [px + Math.sin(a) * 0.35, py, zTop - len * 0.45],
      [px - Math.cos(a) * 0.30, py, zTop - len],
    ], [0.24, 0.14, 0.035], 6, 3, { mat: i % 3 === 0 ? P_DK : BARK });
  }

  groundMeshAtZ0(mb, 0);
  return { name: "vista_karst_spire", mb, mats, dir: VISTA_DIR };
}

// ===========================================================================
// 8. VISTA CLOUD BANK (volumetric multi-lobe sculpted anime cumulus formation!)
// ===========================================================================

function buildVistaCloudBank() {
  const mats = [
    makeMat("CloudSun",   [0.93, 0.93, 0.92], { roughness: 0.95 }), // sunlit warm cream-white (<95% Slime limit!)
    makeMat("CloudShade", [0.75, 0.81, 0.89], { roughness: 0.96 }), // cool sky-lavender underside deck
  ];
  const [SUN, SHD] = [0, 1];
  const mb = new MeshBuilder();

  // Broad softly-undulating condensation shelf (more overlap so billows blend smoothly!)
  const baseLobes = [
    [-8.6, -0.6, 1.7, 4.9, 4.0, 1.90, 1.1],
    [-4.4,  1.2, 2.0, 5.4, 4.4, 2.15, 2.3],
    [ 0.0, -0.3, 2.2, 6.2, 5.0, 2.35, 3.5],
    [ 4.6,  0.7, 2.0, 5.3, 4.3, 2.05, 4.7],
    [ 8.8, -0.5, 1.6, 4.6, 3.7, 1.75, 5.9],
    [-2.4, -2.5, 1.7, 4.5, 3.7, 1.80, 6.4],
    [ 3.0, -2.3, 1.7, 4.3, 3.5, 1.75, 7.2],
    [-5.8, -1.5, 1.5, 3.7, 3.2, 1.60, 8.1],
    [ 6.6,  2.1, 1.6, 3.9, 3.3, 1.65, 9.0],
  ];
  for (const [x, y, z, rx, ry, rz, seed] of baseLobes) {
    addDisplacedMass(mb, [x, y, z], [rx, ry, rz], 14, 9, {
      seed, lumpAmp: 0.17, flatBot: 0.62, mat: SHD, smooth: true,
    });
  }

  // Rising sunlit mid-tier volumetric cumulus billows (overlapping wider organic skirts!)
  const midLobes = [
    [-6.6, -0.2, 3.1, 3.9, 3.4, 2.40, 1.8],
    [-3.1,  0.5, 4.0, 4.5, 4.0, 2.85, 2.9],
    [ 0.5,  0.2, 4.4, 4.9, 4.3, 3.15, 4.0],
    [ 3.9,  0.4, 3.8, 4.3, 3.7, 2.65, 5.2],
    [ 7.5, -0.2, 2.8, 3.6, 3.0, 2.15, 6.3],
    [-1.4, -1.9, 3.2, 3.6, 3.1, 2.30, 7.4],
    [ 2.5, -1.5, 3.1, 3.5, 3.0, 2.20, 8.6],
    [10.9,  0.3, 2.2, 3.1, 2.3, 1.40, 9.5], // wind-sheared trailing wisp
  ];
  for (const [x, y, z, rx, ry, rz, seed] of midLobes) {
    addDisplacedMass(mb, [x, y, z], [rx, ry, rz], 14, 9, {
      seed, lumpAmp: 0.18, flatBot: 0.36, mat: SUN, smooth: true,
    });
  }

  // Heroic soaring anime cumulus turret peaks!
  const peakLobes = [
    [-2.3, 0.7, 5.9, 3.0, 2.7, 2.45, 3.1],
    [ 0.8, 0.1, 6.7, 3.4, 3.0, 2.85, 5.4],
    [ 2.9, 0.7, 5.6, 2.6, 2.3, 2.10, 7.7],
    [ 0.3, -0.5, 8.3, 2.15, 2.00, 1.75, 9.1], // soaring crown puff!
  ];
  for (const [x, y, z, rx, ry, rz, seed] of peakLobes) {
    addDisplacedMass(mb, [x, y, z], [rx, ry, rz], 14, 9, {
      seed, lumpAmp: 0.19, flatBot: 0.25, mat: SUN, smooth: true,
    });
  }

  groundMeshAtZ0(mb, 0);
  return { name: "vista_cloud_bank", mb, mats, dir: VISTA_DIR };
}

// ===========================================================================
// BUILD, VALIDATE, EXPORT ALL 8 .GLB FILES + MULTI-ANGLE CONTACT SHEETS
// ===========================================================================

clearScene();
const col = makeCollection("FaunaAndVista");

const builders = [
  buildForestBoar,
  buildForestStag,
  buildStoneBrute,
  buildCliffStalker,
  buildFrostWolf,
  buildVistaFloatingIsland,
  buildVistaKarstSpire,
  buildVistaCloudBank,
];

const report = [];
const objBounds = {};

for (const fn of builders) {
  const { name, mb, mats, dir } = fn();
  const bb = computeMbBounds(mb);
  objBounds[name] = bb;
  mb.build({ name, collection: col, materials: mats });

  const glbPath = `${dir}/${name}.glb`;
  const res = await ba.export.glb({
    objects: [name],
    path: glbPath,
    apply_modifiers: true,
  });

  report.push({
    name,
    path: glbPath,
    tris: res.triangles,
    verts: res.vertices,
    bytes: res.bytes,
    degen: res.degenerate_tris,
    non_manifold: res.non_manifold_edges,
    minZ_bl: Number(bb.min[2].toFixed(4)),
    size_bl: bb.size.map(v => Number(v.toFixed(3))),
    bounds_yup: res.bounds_yup,
    warnings: res.warnings?.length ?? 0,
  });
}

// Render multi-angle Cycles CPU preview contact sheets (verifying anatomy, +Y facing, grounded z=0, underside!)
const previewPaths = [];
if (!params?.skip_previews) {
  const w = C.scene.world ?? D.worlds.new("PreviewWorld");
  C.scene.world = w;
  w.use_nodes = true;
  const bg = w.node_tree.nodes.get("Background");
  if (bg) {
    bg.inputs.get("Color").default_value = [0.22, 0.28, 0.38, 1.0];
    bg.inputs.get("Strength").default_value = 1.1;
  }
  const sunData = D.lights.new("PreviewKey", "SUN");
  sunData.energy = 3.2;
  sunData.color = [1.0, 0.96, 0.90];
  const sunOb = D.objects.new("PreviewKey", sunData);
  sunOb.rotation_euler = [0.85, 0.22, 2.55]; // lights +Y front nicely!
  C.scene.collection.objects.link(sunOb);

  const fillData = D.lights.new("PreviewFill", "SUN");
  fillData.energy = 1.1;
  fillData.color = [0.72, 0.86, 1.0];
  const fillOb = D.objects.new("PreviewFill", fillData);
  fillOb.rotation_euler = [1.25, -0.35, -0.55];
  C.scene.collection.objects.link(fillOb);

  // Add subtle ground reference disc for fauna sheets only (NOT exported!)
  const gMb = new MeshBuilder();
  gMb.addCylinder(3.6, 3.6, 0.02, 28, { pos: [0, 0, -0.02], anchor: "bottom", mat: 0 });
  const gMat = makeMat("_GroundRef", [0.46, 0.50, 0.54], { roughness: 0.95 });
  gMb.build({ name: "_GroundRef", collection: col, materials: [gMat] });
  const gOb = D.objects.get("_GroundRef");

  const renderView = async (name, tag, dirVec, distMult = 1.65, showGround = false) => {
    const bb = objBounds[name];
    const maxDim = Math.max(bb.size[0], bb.size[1], bb.size[2]);
    const dist = maxDim * distMult;
    const dn = vNorm(dirVec);
    const target = bb.center;
    const loc = [target[0] + dn[0] * dist, target[1] + dn[1] * dist, target[2] + dn[2] * dist];
    if (showGround && gOb) {
      const gs = Math.max(0.5, maxDim / 3.0);
      gOb.scale = [gs, gs, 1.0];
    }
    const iso = showGround ? [name, "_GroundRef", "PreviewKey", "PreviewFill"] : [name, "PreviewKey", "PreviewFill"];
    const p = `${PREVIEW_DIR}/${name}_${tag}.png`;
    await ba.render.frame({
      path: p,
      isolate: iso,
      engine: "CYCLES",
      samples: 8,
      width: 400,
      height: 300,
      attach: "none",
      view: { location: loc, target, lens: 38 },
    });
    return p;
  };

  // Fauna sheet A: boar, stag, wolf (side + front3/4 + back3/4)
  const imgsA = [];
  for (const name of ["forest_boar", "forest_stag", "frost_wolf"]) {
    imgsA.push(await renderView(name, "side",    [1.0,  0.02, 0.08], 1.75, true));
    imgsA.push(await renderView(name, "front34", [0.68, 0.82, 0.30], 1.75, true));
    imgsA.push(await renderView(name, "back34",  [-0.74, -0.78, 0.36], 1.75, true));
  }
  const sA = `${PREVIEW_DIR}/sheet_fauna_small.png`;
  await ba.render.contact_sheet({ path: sA, cols: 3, tile_width: 400, tile_height: 300, label_position: "above", images: imgsA });
  previewPaths.push(sA);

  // Fauna sheet B: stone_brute, cliff_stalker (side + front3/4 + back3/4)
  const imgsB = [];
  for (const name of ["stone_brute", "cliff_stalker"]) {
    imgsB.push(await renderView(name, "side",    [1.0,  0.02, 0.12], 1.85, true));
    imgsB.push(await renderView(name, "front34", [0.62, 0.86, 0.28], 1.85, true));
    imgsB.push(await renderView(name, "back34",  [-0.72, -0.78, 0.36], 1.85, true));
  }
  const sB = `${PREVIEW_DIR}/sheet_monsters_giant.png`;
  await ba.render.contact_sheet({ path: sB, cols: 3, tile_width: 400, tile_height: 300, label_position: "above", images: imgsB });
  previewPaths.push(sB);

  // Vista sheet: floating island (hero3/4, underside, side), karst spire (hero3/4, summit3/4, side), cloud bank (hero3/4, side, underside)
  const imgsV = [
    await renderView("vista_floating_island", "hero34",    [0.66, 0.78, 0.38], 1.70, false),
    await renderView("vista_floating_island", "underside", [0.72, -0.68, -0.35], 1.70, false),
    await renderView("vista_floating_island", "back34",    [-0.70, -0.74, 0.44], 1.70, false),
    await renderView("vista_karst_spire",     "hero34",    [0.72, 0.72, 0.22], 1.65, false),
    await renderView("vista_karst_spire",     "top34",     [-0.55, 0.65, 0.62], 1.65, false),
    await renderView("vista_karst_spire",     "back",      [-0.82, -0.62, 0.18], 1.65, false),
    await renderView("vista_cloud_bank",      "hero34",    [0.52, 0.86, 0.36], 1.60, false),
    await renderView("vista_cloud_bank",      "side",      [0.98, 0.18, 0.12], 1.60, false),
    await renderView("vista_cloud_bank",      "under",     [0.45, -0.84, -0.28], 1.60, false),
  ];
  const sV = `${PREVIEW_DIR}/sheet_vista.png`;
  await ba.render.contact_sheet({ path: sV, cols: 3, tile_width: 400, tile_height: 300, label_position: "above", images: imgsV });
  previewPaths.push(sV);
}

return { count: report.length, report, previewPaths };
