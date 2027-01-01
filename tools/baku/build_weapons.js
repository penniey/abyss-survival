// Builds all 19 Slime-Style-ready watertight outward-CCW melee weapons, tools & shields
// for Abyssal Vale via Baku v0.7.5.
//
// Run with:
//   BAKU_RUNTIME_DIR=/tmp/baku /home/antigravity/.local/bin/ba --session baku_weapons script \
//     /home/antigravity/abyss_survival/tools/baku/build_weapons.js \
//     --root /home/antigravity/abyss_survival/assets/models/weapons \
//     --module_paths '["/home/antigravity/abyss_survival/tools/baku"]'
//
// Orientation contract (Blender -> glTF/Godot Y-up):
//   Blender (+X right, +Y forward, +Z up) -> Godot (+X right, -Z forward, +Y up).
//   Standard Blender outward CCW winding everywhere (NO global .reverse()!).
//   - Weapons/tools (16): gripped at (0,0,0), handle/shaft & blade/head along Blender +Z (Godot +Y).
//     Cutting edge / striking head lies in Y-Z plane (front edge at Blender +Y = Godot -Z).
//   - Shields (3): centered at grip (0,0,0), front face pointing Blender -Y (Godot +Z),
//     vertical along Blender +Z (Godot +Y), width along X.

import {
  PALETTE,
  makeMat,
  MeshBuilder,
  clearScene,
  makeCollection,
  sampleCatmullRom,
  addLashingRing,
  lerp,
  clamp,
  vAdd,
  vSub,
  vScale,
  vNorm,
  vCross,
} from "./lib.js";

const OUT_DIR = "/home/antigravity/abyss_survival/assets/models/weapons";
const PREVIEW_DIR = "/tmp/baku/scratch/weapons_preview";

// ---------------------------------------------------------------------------
// Weapon Slime-Style Material Palette (calm luminance band, zero PBR noise!)
// Darkest tones >= 0.22 sRGB (no pure black), brightest <= 0.89 sRGB (no white blowout).
// Metals get high metallic + low roughness for crisp cel specular highlight.
// ---------------------------------------------------------------------------

function makeWeaponMats() {
  return {
    // Woods & organics (matte)
    ashWood:       makeMat("AshWood",       [0.64, 0.50, 0.35], { roughness: 0.80 }),
    oakWood:       makeMat("OakWood",       [0.48, 0.35, 0.24], { roughness: 0.82 }),
    walnutWood:    makeMat("WalnutWood",    [0.37, 0.27, 0.20], { roughness: 0.84 }),
    darkWood:      makeMat("DarkWood",      [0.31, 0.24, 0.20], { roughness: 0.86 }),
    plankLight:    makeMat("PlankLight",    [0.66, 0.52, 0.36], { roughness: 0.80 }),
    plankMid:      makeMat("PlankMid",      [0.54, 0.41, 0.28], { roughness: 0.82 }),
    plankTeal:     makeMat("PlankTeal",     [0.29, 0.51, 0.48], { roughness: 0.82 }),
    plankCream:    makeMat("PlankCream",    [0.79, 0.74, 0.62], { roughness: 0.82 }),
    leatherWrap:   makeMat("LeatherWrap",   [0.48, 0.32, 0.22], { roughness: 0.78 }),
    leatherDark:   makeMat("LeatherDark",   [0.34, 0.25, 0.20], { roughness: 0.80 }),
    leatherBlue:   makeMat("LeatherBlue",   [0.26, 0.31, 0.44], { roughness: 0.76 }),
    bone:          makeMat("Bone",          [0.80, 0.75, 0.64], { roughness: 0.74 }),
    rope:          makeMat("Rope",          [0.70, 0.58, 0.40], { roughness: 0.88 }),

    // Stone, flint & volcanic obsidian (slight glaze on obsidian)
    flintDark:     makeMat("FlintDark",     [0.34, 0.36, 0.40], { roughness: 0.66 }),
    flintMid:      makeMat("FlintMid",      [0.46, 0.48, 0.52], { roughness: 0.62 }),
    flintEdge:     makeMat("FlintEdge",     [0.61, 0.63, 0.66], { roughness: 0.48 }),
    obsidian:      makeMat("Obsidian",      [0.26, 0.27, 0.34], { roughness: 0.28, specular: 0.65 }),
    obsidianEdge:  makeMat("ObsidianEdge",  [0.44, 0.48, 0.58], { roughness: 0.20, specular: 0.72 }),

    // Tier metals (glossy cel highlight)
    ironDark:      makeMat("IronDark",      [0.35, 0.39, 0.45], { metallic: 0.84, roughness: 0.36 }),
    ironBright:    makeMat("IronBright",    [0.52, 0.56, 0.62], { metallic: 0.88, roughness: 0.26 }),
    copper:        makeMat("Copper",        [0.76, 0.47, 0.30], { metallic: 0.88, roughness: 0.28 }),
    copperDark:    makeMat("CopperDark",    [0.58, 0.35, 0.23], { metallic: 0.84, roughness: 0.34 }),
    copperEdge:    makeMat("CopperEdge",    [0.86, 0.60, 0.41], { metallic: 0.90, roughness: 0.20 }),
    bronze:        makeMat("Bronze",        [0.72, 0.54, 0.30], { metallic: 0.88, roughness: 0.28 }),
    bronzeDark:    makeMat("BronzeDark",    [0.54, 0.39, 0.23], { metallic: 0.82, roughness: 0.34 }),
    bronzeBright:  makeMat("BronzeBright",  [0.84, 0.67, 0.38], { metallic: 0.90, roughness: 0.22 }),

    // Aether tier (silver-blue steel + cyan rune crystal)
    aetherSteel:   makeMat("AetherSteel",   [0.64, 0.76, 0.85], { metallic: 0.88, roughness: 0.24 }),
    aetherEdge:    makeMat("AetherEdge",    [0.80, 0.88, 0.93], { metallic: 0.90, roughness: 0.18 }),
    aetherSlate:   makeMat("AetherSlate",   [0.34, 0.44, 0.56], { metallic: 0.82, roughness: 0.34 }),
    aetherRune:    makeMat("AetherRune",    [0.38, 0.86, 0.92], { roughness: 0.20, emission: [0.36, 0.84, 0.94], emissionStrength: 1.15 }),

    // Sunsteel / Frost-Royal tier (frost-forged ice silver + royal gold + sapphire)
    frostSilver:   makeMat("FrostSilver",   [0.72, 0.82, 0.90], { metallic: 0.90, roughness: 0.22 }),
    frostEdge:     makeMat("FrostEdge",     [0.84, 0.90, 0.94], { metallic: 0.92, roughness: 0.16 }),
    sunGold:       makeMat("SunGold",       [0.84, 0.66, 0.32], { metallic: 0.90, roughness: 0.24 }),
    sunGoldDark:   makeMat("SunGoldDark",   [0.64, 0.48, 0.24], { metallic: 0.86, roughness: 0.32 }),
    sapphire:      makeMat("Sapphire",      [0.24, 0.44, 0.76], { metallic: 0.30, roughness: 0.22, specular: 0.75 }),
    sapphireDeep:  makeMat("SapphireDeep",  [0.22, 0.34, 0.60], { metallic: 0.22, roughness: 0.30, specular: 0.65 }),
    frostGem:      makeMat("FrostGem",      [0.44, 0.84, 0.95], { roughness: 0.16, emission: [0.42, 0.82, 0.96], emissionStrength: 1.25 }),
  };
}

// ---------------------------------------------------------------------------
// Geometry Helpers (all watertight, outward CCW via MeshBuilder.addLoft)
// ---------------------------------------------------------------------------

// Adds stacked leather/raw-hide spiral grip wrap bands along Z.
function addGripWraps(mb, z0, z1, count, radius, cordR, mat, opts = {}) {
  const segs = opts.segs ?? 12;
  const tubeSegs = opts.tubeSegs ?? 6;
  const tilt = opts.tilt ?? 0.012;
  for (let i = 0; i < count; i++) {
    const t = count === 1 ? 0.5 : i / (count - 1);
    const z = lerp(z0, z1, t);
    const r = radius + (opts.taper ? lerp(opts.taper[0], opts.taper[1], t) : 0);
    addLashingRing(mb, [0, 0, z], [0, tilt, 1], r, cordR, mat, segs, tubeSegs);
  }
}

// Adds criss-cross rawhide/rope lashing loops around a shaft-head joint.
function addCrossLashing(mb, center, rX, rY, h, mat, bands = 3) {
  const [cx, cy, cz] = center;
  // Horizontal anchor collars above & below
  for (let i = 0; i < bands; i++) {
    const z = cz - h * 0.42 + (i / Math.max(1, bands - 1)) * (h * 0.84);
    addLashingRing(mb, [cx, cy, z], [0, 0, 1], Math.max(rX, rY), 0.0085, mat, 12, 6);
  }
  // Twin diagonal criss-cross lash straps spanning the head joint
  for (const sy of [-1, 1]) {
    for (const sx of [-1, 1]) {
      const pts = [
        [cx + sx * rX * 1.05, cy - sy * rY * 0.9, cz - h * 0.45],
        [cx + sx * rX * 1.18, cy, cz],
        [cx + sx * rX * 1.05, cy + sy * rY * 0.9, cz + h * 0.45],
      ];
      mb.addTube(pts, [0.0075, 0.0085, 0.0075], 6, { mat });
    }
  }
}

// Builds a closed symmetric blade cross-section in X-Y plane at station Z.
// Uses finite thickness (>= 0.002) at leading/trailing edges for watertight manifold export.
function bladeRing(yBack, yFront, z, halfT, opts = {}) {
  const edgeT = opts.edgeT ?? 0.0024;
  const spineT = opts.spineT ?? halfT * (opts.singleEdge ? 0.92 : 0.0);
  const midY = opts.midY ?? lerp(yBack, yFront, opts.midRatio ?? (opts.singleEdge ? 0.34 : 0.50));
  const fuller = opts.fuller ?? 0; // depth cut inward at midY (0 = diamond ridge, >0 = recessed fuller)
  const fHalfT = Math.max(0.0028, halfT - fuller);

  if (opts.singleEdge) {
    // 8-vert single-edged hunting/axe profile (flat/chamfered spine at yBack -> sharp edge at yFront)
    const yBevel = lerp(midY, yFront, 0.62);
    const bT = Math.max(edgeT + 0.001, halfT * 0.48);
    return [
      [spineT, yBack, z],
      [halfT, midY, z],
      [bT, yBevel, z],
      [edgeT, yFront, z],
      [-edgeT, yFront, z],
      [-bT, yBevel, z],
      [-halfT, midY, z],
      [-spineT, yBack, z],
    ];
  }

  if (fuller > 0.0008) {
    // 12-vert fullered double-edged dagger/spear profile (raised ridges flanking central groove!)
    const yB1 = lerp(yBack, midY, 0.52);
    const yF1 = lerp(midY, yFront, 0.48);
    return [
      [edgeT, yBack, z],
      [halfT, yB1, z],
      [fHalfT, midY, z],
      [halfT, yF1, z],
      [edgeT, yFront, z],
      [-edgeT, yFront, z],
      [-halfT, yF1, z],
      [-fHalfT, midY, z],
      [-halfT, yB1, z],
      [-edgeT, yBack, z],
    ];
  }

  // 8-vert double-edged crisp diamond-hex blade profile
  const yB1 = lerp(yBack, midY, 0.46);
  const yF1 = lerp(midY, yFront, 0.54);
  const shT = Math.max(edgeT + 0.001, halfT * 0.64);
  return [
    [edgeT, yBack, z],
    [shT, yB1, z],
    [halfT, midY, z],
    [shT, yF1, z],
    [edgeT, yFront, z],
    [-edgeT, yFront, z],
    [-shT, yF1, z],
    [-halfT, midY, z],
    [-shT, yB1, z],
    [-edgeT, yBack, z],
  ];
}

// Builds a curved double-sided weapon spike/head (e.g. pickaxe tine or axe cheek)
// lofting 8-vert beveled diamond cross-sections from root to tip along a polyline in Y-Z plane.
function addCurvedSpike(mb, spinePts, widthsZ, halfTsX, opts = {}) {
  const rings = [];
  const n = spinePts.length;
  for (let i = 0; i < n; i++) {
    const p = spinePts[i];
    let tVec;
    if (i === 0) tVec = vSub(spinePts[1], spinePts[0]);
    else if (i === n - 1) tVec = vSub(spinePts[n - 1], spinePts[n - 2]);
    else tVec = vSub(spinePts[i + 1], spinePts[i - 1]);
    // Normal in Y-Z plane perpendicular to tangent
    const lenYZ = Math.hypot(tVec[1], tVec[2]) || 1;
    const ny = -tVec[2] / lenYZ;
    const nz = tVec[1] / lenYZ;
    const w = Math.max(0.003, widthsZ[i] * 0.5);
    const ht = Math.max(0.0025, halfTsX[i]);
    const et = Math.min(ht * 0.42, 0.003);
    const shT = Math.max(et + 0.0008, ht * 0.68);
    const py = p[1], pz = p[2], px = p[0];
    rings.push([
      [px + et,  py - ny * w, pz - nz * w],
      [px + shT, py - ny * w * 0.45, pz - nz * w * 0.45],
      [px + ht,  py, pz],
      [px + shT, py + ny * w * 0.45, pz + nz * w * 0.45],
      [px + et,  py + ny * w, pz + nz * w],
      [px - et,  py + ny * w, pz + nz * w],
      [px - shT, py + ny * w * 0.45, pz + nz * w * 0.45],
      [px - ht,  py, pz],
      [px - shT, py - ny * w * 0.45, pz - nz * w * 0.45],
      [px - et,  py - ny * w, pz - nz * w],
    ]);
  }
  mb.addLoft(rings, { capStart: true, capEnd: true, smooth: opts.smooth ?? false, mat: opts.mat ?? 0 });
}

// Adds a lofted faceted axe head extending radially from shaft (y0) out toward cutting edge (y1),
// where each station is a vertical slice [zBot, zTop] with thickness halfT.
// Creates razor-crisp bearded axe silhouettes AND chamfered double-bevel cutting edges!
function addAxeHeadBlade(mb, stations, opts = {}) {
  const rings = [];
  for (const st of stations) {
    const { y, zBot, zTop, halfT, bevelT = Math.min(halfT * 0.35, 0.004), edgeDrop = 0 } = st;
    const zMid = lerp(zBot, zTop, 0.52);
    const zBBevel = zBot + Math.min(0.014, (zTop - zBot) * 0.14);
    const zTBevel = zTop - Math.min(0.014, (zTop - zBot) * 0.14);
    const bt = Math.max(0.0022, bevelT);
    const ht = Math.max(bt + 0.001, halfT);
    // Optional curve offset (edge arc sweeps slightly further out at middle)
    const yc = y + edgeDrop;
    rings.push([
      [bt, zBot, y],          // dummy replaced below:
    ]);
    rings.pop();
    // 8-vert vertical loop at station y (x, y, z)
    rings.push([
      [bt, y, zBot],
      [ht, y, zBBevel],
      [ht * 1.04, yc, zMid],
      [ht, y, zTBevel],
      [bt, y, zTop],
      [-bt, y, zTop],
      [-ht, y, zTBevel],
      [-ht * 1.04, yc, zMid],
      [-ht, y, zBBevel],
      [-bt, y, zBot],
    ]);
  }
  mb.addLoft(rings, { capStart: true, capEnd: true, smooth: opts.smooth ?? false, mat: opts.mat ?? 0 });
}

// Adds a faceted diamond/rhombus crystal gem (great for pommels, axe cores, spear cores, kite shield crests!)
function addGem(mb, center, rx, ry, rz, mat, opts = {}) {
  const segs = opts.segs ?? 6;
  const profile = [
    [0, -rz],
    [rx * 0.72, -rz * 0.30],
    [rx, 0],
    [rx * 0.72, rz * 0.32],
    [0, rz],
  ];
  mb.addLathe(profile, segs, {
    pos: center,
    rot: opts.rot ?? [0, 0, 0],
    scale: [1, ry / Math.max(0.001, rx), 1],
    smooth: false,
    mat,
  });
}

// Adds a clean chamfered dome rivet cluster arranged in a ring facing Blender -Y (shield front!).
function addShieldRivets(mb, count, radius, yOfR, size, mat, angleOffset = 0, zCenter = 0) {
  for (let i = 0; i < count; i++) {
    const a = angleOffset + (i / count) * Math.PI * 2;
    const x = Math.cos(a) * radius;
    const z = zCenter + Math.sin(a) * radius;
    const y = typeof yOfR === "function" ? yOfR(x, z) : yOfR;
    mb.addSphere(size, 7, 5, { pos: [x, y, z], scale: [1.0, 0.58, 1.0], mat });
  }
}

// Adds ergonomic shield back-harness centered right around grip (0, 0, 0) facing +Y!
function addShieldBackHarness(mb, width, matWood, matIron, matLeather) {
  const yBatten = 0.022;
  // Twin horizontal oak backing braces
  for (const sz of [-width * 0.24, width * 0.24]) {
    mb.addChamferBox([width * 0.74, 0.024, 0.055], { pos: [0, yBatten, sz], bevel: 0.006, mat: matWood });
  }
  // Leather forearm strap loop (-X side)
  const strapPts = [
    [-0.12, yBatten + 0.005, -0.06],
    [-0.12, yBatten + 0.070, 0.0],
    [-0.12, yBatten + 0.005, 0.06],
  ];
  mb.addTube(strapPts, [0.011, 0.013, 0.011], 6, { mat: matLeather, ellipX: 1.8, ellipY: 0.6 });
  // Iron central hand grip bar centered at (0, 0, 0) (vertical for left hand)
  mb.addTube([[0, yBatten, -0.105], [0, -0.002, -0.055], [0, -0.002, 0.055], [0, yBatten, 0.105]], [0.012, 0.014, 0.014, 0.012], 8, { mat: matIron });
  addGripWraps(mb, -0.048, 0.048, 5, 0.014, 0.004, matLeather, { segs: 8, tubeSegs: 5 });
}

// Smooth radial curve displacement for slightly convex roundshields (bulging toward -Y).
function roundShieldY(x, z, outerR, dishDepth = 0.042) {
  const r2 = (x * x + z * z) / Math.max(0.01, outerR * outerR);
  return -0.012 - dishDepth * (1 - clamp(r2, 0, 1.0));
}

// ===========================================================================
// 1. AXES (4)
// ===========================================================================

function buildAxeFlint(m) {
  // ~0.82 m: knapped flint bearded head + lashed organic ash timber haft
  const mats = [m.ashWood, m.oakWood, m.leatherWrap, m.rope, m.flintDark, m.flintMid, m.flintEdge, m.bone];
  const [AS, OA, LE, RP, FD, FM, FE, BN] = [0, 1, 2, 3, 4, 5, 6, 7];
  const mb = new MeshBuilder();

  // Subtle S-curved organic ash haft
  const haftPts = sampleCatmullRom([
    [0, -0.015, -0.24],
    [0, 0.004, -0.10],
    [0, 0.000, 0.08],
    [0, -0.010, 0.28],
    [0, 0.005, 0.46],
    [0, 0.010, 0.58],
  ], 4);
  mb.addTube(haftPts, haftPts.map((_, i) => {
    const t = i / (haftPts.length - 1);
    if (t < 0.12) return lerp(0.032, 0.022, t / 0.12);
    if (t > 0.72) return lerp(0.024, 0.031, (t - 0.72) / 0.28);
    return 0.022;
  }), 10, { mat: AS, ellipX: 0.78, ellipY: 1.12 });

  // Bone pommel cap + leather wrist lanyard loop
  mb.addCylinder(0.030, 0.024, 0.026, 10, { pos: [0, -0.015, -0.24], mat: BN, bevel: 0.005 });
  mb.addTube([
    [0.0, -0.035, -0.245],
    [0.014, -0.068, -0.295],
    [0.0, -0.060, -0.325],
    [-0.014, -0.045, -0.295],
    [0.0, -0.030, -0.245],
  ], 0.0055, 6, { mat: LE });

  // Wrapped leather grip right at (0,0,0)
  addGripWraps(mb, -0.095, 0.095, 9, 0.026, 0.0065, LE);
  mb.addCylinder(0.028, 0.028, 0.018, 10, { pos: [0, 0.0, 0.115], mat: RP });
  mb.addCylinder(0.028, 0.028, 0.018, 10, { pos: [0, 0.0, -0.115], mat: RP });

  // Split-timber head cheek wedges
  mb.addChamferBox([0.044, 0.072, 0.155], { pos: [0, 0.006, 0.48], bevel: 0.008, mat: OA });

  // Knapped flint bearded axe body (dark core + faceted mid + crisp light-flint edge bevel!)
  addAxeHeadBlade(mb, [
    { y: -0.075, zBot: 0.435, zTop: 0.525, halfT: 0.020, bevelT: 0.006 },
    { y: -0.020, zBot: 0.415, zTop: 0.535, halfT: 0.026, bevelT: 0.007 },
    { y: 0.048,  zBot: 0.405, zTop: 0.538, halfT: 0.024, bevelT: 0.005 },
    { y: 0.105,  zBot: 0.372, zTop: 0.548, halfT: 0.020, bevelT: 0.004 },
    { y: 0.158,  zBot: 0.326, zTop: 0.560, halfT: 0.015, bevelT: 0.003 },
    { y: 0.196,  zBot: 0.305, zTop: 0.568, halfT: 0.008, bevelT: 0.0025 },
  ], { mat: FD, smooth: false });

  // Faceted flint flake cheeks (layered knapping relief!)
  addAxeHeadBlade(mb, [
    { y: 0.065, zBot: 0.398, zTop: 0.522, halfT: 0.026, bevelT: 0.005 },
    { y: 0.132, zBot: 0.352, zTop: 0.542, halfT: 0.019, bevelT: 0.003 },
    { y: 0.172, zBot: 0.320, zTop: 0.556, halfT: 0.012, bevelT: 0.0025 },
  ], { mat: FM, smooth: false });

  // Bright knapped cutting edge bevel crescent
  addAxeHeadBlade(mb, [
    { y: 0.168, zBot: 0.312, zTop: 0.562, halfT: 0.011, bevelT: 0.003 },
    { y: 0.214, zBot: 0.296, zTop: 0.576, halfT: 0.0035, bevelT: 0.0022 },
  ], { mat: FE, smooth: false });

  // Flake notch ridges on back poll
  mb.addChamferBox([0.036, 0.052, 0.068], { pos: [0, -0.072, 0.478], rot: [6, 0, 0], bevel: 0.009, mat: FM });

  // Dense criss-cross sinew lashings binding flint head to shaft
  addCrossLashing(mb, [0, 0.008, 0.48], 0.034, 0.044, 0.15, RP, 4);

  return { name: "axe_flint", mb, mats };
}

function buildAxeCopper(m) {
  // ~0.92 m: broad hammered copper battle-axe + brass/bronze socket collar + oak haft
  const mats = [m.oakWood, m.leatherWrap, m.copper, m.copperDark, m.copperEdge, m.bronze, m.bronzeBright, m.ironDark];
  const [OA, LE, CU, CD, CE, BR, BB, ID] = [0, 1, 2, 3, 4, 5, 6, 7];
  const mb = new MeshBuilder();

  // Smooth oak haft with gentle rear curve
  const haftPts = sampleCatmullRom([
    [0, -0.010, -0.28],
    [0, 0.000, -0.08],
    [0, 0.002, 0.18],
    [0, -0.004, 0.42],
    [0, 0.000, 0.63],
  ], 4);
  mb.addTube(haftPts, haftPts.map((_, i) => {
    const t = i / (haftPts.length - 1);
    return lerp(0.023, 0.026, t) * (t < 0.08 ? 1.15 : 1.0);
  }), 12, { mat: OA, ellipX: 0.80, ellipY: 1.12 });

  // Brass pommel ferrule + rounded finial
  mb.addCylinder(0.030, 0.025, 0.055, 12, { pos: [0, -0.010, -0.275], mat: BR, bevel: 0.006 });
  mb.addSphere(0.024, 10, 8, { pos: [0, -0.010, -0.305], mat: BB });

  // Leather grip with bronze tack rivets
  addGripWraps(mb, -0.105, 0.105, 10, 0.026, 0.006, LE);
  mb.addCylinder(0.029, 0.029, 0.022, 12, { pos: [0, 0, -0.125], mat: BR, bevel: 0.004 });
  mb.addCylinder(0.029, 0.029, 0.022, 12, { pos: [0, 0, 0.125], mat: BR, bevel: 0.004 });

  // Heavy molded brass/bronze socket collar + side langets + rivets
  mb.addChamferBox([0.056, 0.094, 0.175], { pos: [0, 0.0, 0.51], bevel: 0.010, mat: BR });
  mb.addCylinder(0.038, 0.035, 0.032, 12, { pos: [0, 0, 0.405], mat: BB, bevel: 0.006 });
  mb.addCylinder(0.035, 0.038, 0.028, 12, { pos: [0, 0, 0.61], mat: BB, bevel: 0.006 });
  // Vertical langets down the shaft flanks
  for (const sx of [-0.024, 0.024]) {
    mb.addChamferBox([0.010, 0.026, 0.14], { pos: [sx, 0, 0.35], bevel: 0.002, mat: BB });
    mb.addSphere(0.007, 6, 5, { pos: [sx + Math.sign(sx) * 0.006, 0, 0.31], mat: BB });
    mb.addSphere(0.007, 6, 5, { pos: [sx + Math.sign(sx) * 0.006, 0, 0.38], mat: BB });
    mb.addSphere(0.008, 6, 5, { pos: [sx + Math.sign(sx) * 0.006, -0.01, 0.51], mat: ID });
    mb.addSphere(0.008, 6, 5, { pos: [sx + Math.sign(sx) * 0.006, 0.02, 0.55], mat: ID });
  }
  // Top protruding shaft cap
  mb.addCylinder(0.026, 0.016, 0.042, 10, { pos: [0, 0, 0.638], mat: ID, bevel: 0.004 });

  // Broad hammered copper battle-axe blade sweeping sharply downward & upward!
  addAxeHeadBlade(mb, [
    { y: 0.032, zBot: 0.450, zTop: 0.562, halfT: 0.022, bevelT: 0.005 },
    { y: 0.088, zBot: 0.422, zTop: 0.576, halfT: 0.018, bevelT: 0.004, edgeDrop: 0.008 },
    { y: 0.150, zBot: 0.370, zTop: 0.602, halfT: 0.014, bevelT: 0.003, edgeDrop: 0.018 },
    { y: 0.215, zBot: 0.312, zTop: 0.630, halfT: 0.011, bevelT: 0.0028, edgeDrop: 0.026 },
    { y: 0.246, zBot: 0.296, zTop: 0.642, halfT: 0.009, bevelT: 0.0025, edgeDrop: 0.030 },
  ], { mat: CU, smooth: false });

  // Recessed darker copper cheek plates for hammered two-tone depth
  addAxeHeadBlade(mb, [
    { y: 0.068, zBot: 0.448, zTop: 0.558, halfT: 0.021, bevelT: 0.004 },
    { y: 0.168, zBot: 0.382, zTop: 0.588, halfT: 0.016, bevelT: 0.003, edgeDrop: 0.016 },
  ], { mat: CD, smooth: false });

  // Gleaming burnished copper bevel cutting edge crescent
  addAxeHeadBlade(mb, [
    { y: 0.236, zBot: 0.300, zTop: 0.636, halfT: 0.010, bevelT: 0.003, edgeDrop: 0.028 },
    { y: 0.285, zBot: 0.284, zTop: 0.654, halfT: 0.0032, bevelT: 0.0020, edgeDrop: 0.040 },
  ], { mat: CE, smooth: false });

  // Rear squared bronze-capped hammer poll
  mb.addChamferBox([0.046, 0.095, 0.092], { pos: [0, -0.072, 0.51], bevel: 0.010, mat: CD });
  mb.addChamferBox([0.052, 0.028, 0.104], { pos: [0, -0.118, 0.51], bevel: 0.007, mat: BR });

  return { name: "axe_copper", mb, mats };
}

function buildAxeAether(m) {
  // ~1.05 m: twin-bevel rune-inlaid silver waraxe + cyan crystal core & back spike
  const mats = [m.darkWood, m.leatherBlue, m.aetherSteel, m.aetherEdge, m.aetherSlate, m.aetherRune];
  const [DW, LB, AS, AE, SL, RN] = [0, 1, 2, 3, 4, 5];
  const mb = new MeshBuilder();

  // Sleek tapered dark-wood + steel-reinforced haft
  mb.addCylinder(0.022, 0.025, 1.02, 12, { pos: [0, 0, 0.20], mat: DW, bevel: 0.004 });
  // Octagonal faceted silver pommel + glowing cyan gem
  mb.addCylinder(0.036, 0.024, 0.068, 8, { pos: [0, 0, -0.32], mat: AS, bevel: 0.006 });
  addGem(mb, [0, 0, -0.365], 0.024, 0.024, 0.036, RN, { segs: 6 });

  // Indigo leather grip wrap + silver ferrule rings
  addGripWraps(mb, -0.13, 0.13, 12, 0.025, 0.0055, LB, { segs: 12 });
  for (const rz of [-0.15, 0.0, 0.15, 0.38, 0.72]) {
    mb.addCylinder(0.032, 0.032, 0.026, 8, { pos: [0, 0, rz], mat: AS, bevel: 0.005 });
  }
  // Winged silver neck collar & glowing rune band
  mb.addChamferBox([0.054, 0.105, 0.20], { pos: [0, 0, 0.56], bevel: 0.011, mat: SL });
  mb.addChamferBox([0.060, 0.066, 0.066], { pos: [0, 0, 0.56], rot: [45, 0, 0], bevel: 0.006, mat: AS });
  addGem(mb, [0.032, 0, 0.56], 0.010, 0.028, 0.028, RN, { segs: 4 });
  addGem(mb, [-0.032, 0, 0.56], 0.010, 0.028, 0.028, RN, { segs: 4 });
  // Spear-point top finial
  addGem(mb, [0, 0, 0.79], 0.020, 0.032, 0.075, AE, { segs: 4 });

  // Twin-bevel primary silver crescent waraxe blade
  addAxeHeadBlade(mb, [
    { y: 0.038, zBot: 0.495, zTop: 0.625, halfT: 0.022, bevelT: 0.005 },
    { y: 0.115, zBot: 0.455, zTop: 0.665, halfT: 0.018, bevelT: 0.004, edgeDrop: 0.012 },
    { y: 0.195, zBot: 0.375, zTop: 0.720, halfT: 0.014, bevelT: 0.003, edgeDrop: 0.024 },
    { y: 0.268, zBot: 0.320, zTop: 0.752, halfT: 0.010, bevelT: 0.0026, edgeDrop: 0.036 },
  ], { mat: AS, smooth: false });
  // Inset slate-blue inner cheek plates
  addAxeHeadBlade(mb, [
    { y: 0.078, zBot: 0.488, zTop: 0.632, halfT: 0.022, bevelT: 0.004 },
    { y: 0.178, zBot: 0.422, zTop: 0.692, halfT: 0.0165, bevelT: 0.003, edgeDrop: 0.018 },
  ], { mat: SL, smooth: false });
  // Gleaming razor outer edge
  addAxeHeadBlade(mb, [
    { y: 0.258, zBot: 0.312, zTop: 0.756, halfT: 0.010, bevelT: 0.0028, edgeDrop: 0.034 },
    { y: 0.328, zBot: 0.296, zTop: 0.778, halfT: 0.003, bevelT: 0.0020, edgeDrop: 0.048 },
  ], { mat: AE, smooth: false });

  // Glowing inlaid cyan rune bars on both faces of the blade cheek!
  for (const sx of [-0.021, 0.021]) {
    mb.addChamferBox([0.006, 0.105, 0.014], { pos: [sx, 0.135, 0.56], rot: [0, 0, 0], bevel: 0.002, mat: RN });
    mb.addChamferBox([0.006, 0.072, 0.012], { pos: [sx, 0.175, 0.62], rot: [32, 0, 0], bevel: 0.002, mat: RN });
    mb.addChamferBox([0.006, 0.072, 0.012], { pos: [sx, 0.175, 0.50], rot: [-32, 0, 0], bevel: 0.002, mat: RN });
  }

  // Wicked curved back-fluke war-spike (-Y)
  addCurvedSpike(mb,
    [[0, -0.04, 0.565], [0, -0.12, 0.575], [0, -0.18, 0.545], [0, -0.22, 0.495]],
    [0.068, 0.050, 0.030, 0.006],
    [0.016, 0.013, 0.009, 0.003],
    { mat: AS }
  );

  return { name: "axe_aether", mb, mats };
}

function buildAxeSunsteel(m) {
  // ~1.14 m: frost-forged royal crescent battle-axe (gold scroll mounts, wide ice-silver crescent, sapphire core!)
  const mats = [m.leatherBlue, m.sunGold, m.sunGoldDark, m.frostSilver, m.frostEdge, m.sapphire, m.frostGem];
  const [LB, SG, GD, FS, FE, SA, FG] = [0, 1, 2, 3, 4, 5, 6];
  const mb = new MeshBuilder();

  // Ornate octagonal royal pole with sapphire-leather grip & gold collar divisions
  mb.addCylinder(0.023, 0.026, 1.08, 8, { pos: [0, 0, 0.22], mat: GD, bevel: 0.004 });
  addGripWraps(mb, -0.15, 0.15, 13, 0.0265, 0.0055, LB, { segs: 12 });
  for (const rz of [-0.18, -0.02, 0.16, 0.36, 0.72]) {
    mb.addCylinder(0.034, 0.034, 0.028, 8, { pos: [0, 0, rz], mat: SG, bevel: 0.005 });
  }
  // Fluted golden crown pommel + sapphire orb
  mb.addCylinder(0.042, 0.024, 0.075, 8, { pos: [0, 0, -0.34], mat: SG, bevel: 0.007 });
  addGem(mb, [0, 0, -0.39], 0.028, 0.028, 0.042, FG, { segs: 6 });

  // Sculpted royal gold socket mantle + glowing frost-sapphire medallion
  mb.addChamferBox([0.058, 0.118, 0.23], { pos: [0, 0, 0.56], bevel: 0.012, mat: SA });
  mb.addChamferBox([0.064, 0.088, 0.14], { pos: [0, 0, 0.56], rot: [45, 0, 0], bevel: 0.009, mat: SG });
  for (const sx of [-0.034, 0.034]) {
    addGem(mb, [sx, 0, 0.56], 0.014, 0.036, 0.044, FG, { segs: 6 });
  }

  // Soaring top royal spear-crown spike (+Z)
  addCurvedSpike(mb,
    [[0, 0.0, 0.70], [0, 0.006, 0.79], [0, 0.012, 0.87]],
    [0.062, 0.038, 0.006],
    [0.018, 0.012, 0.003],
    { mat: SG }
  );

  // Sweeping gilded collar arcs framing the crescent axe blade!
  for (const s of [-1, 1]) {
    const arcPts = sampleCatmullRom([
      [0, 0.035, 0.56 + s * 0.08],
      [0, 0.135, 0.56 + s * 0.125],
      [0, 0.235, 0.56 + s * 0.175],
    ], 4);
    mb.addTube(arcPts, arcPts.map((_, i) => lerp(0.020, 0.011, i / Math.max(1, arcPts.length - 1))), 8, { mat: SG, ellipX: 1.4, ellipY: 0.9 });
  }

  // Majestic wide frost-forged royal crescent blade
  addAxeHeadBlade(mb, [
    { y: 0.045, zBot: 0.465, zTop: 0.655, halfT: 0.022, bevelT: 0.005 },
    { y: 0.125, zBot: 0.422, zTop: 0.695, halfT: 0.019, bevelT: 0.004, edgeDrop: 0.014 },
    { y: 0.205, zBot: 0.355, zTop: 0.752, halfT: 0.015, bevelT: 0.003, edgeDrop: 0.028 },
    { y: 0.285, zBot: 0.300, zTop: 0.795, halfT: 0.011, bevelT: 0.0028, edgeDrop: 0.042 },
  ], { mat: FS, smooth: false });
  // Deep sapphire inner rune channel
  addAxeHeadBlade(mb, [
    { y: 0.085, zBot: 0.468, zTop: 0.652, halfT: 0.0225, bevelT: 0.004 },
    { y: 0.195, zBot: 0.405, zTop: 0.712, halfT: 0.017, bevelT: 0.003, edgeDrop: 0.022 },
  ], { mat: SA, smooth: false });
  // Outer ice-silver gleaming edge crescent
  addAxeHeadBlade(mb, [
    { y: 0.275, zBot: 0.288, zTop: 0.802, halfT: 0.010, bevelT: 0.0028, edgeDrop: 0.040 },
    { y: 0.365, zBot: 0.268, zTop: 0.822, halfT: 0.003, bevelT: 0.0020, edgeDrop: 0.056 },
  ], { mat: FE, smooth: false });

  // Radiant central frost-gold sunburst bar + ice crystal core on both blade cheeks
  for (const sx of [-0.023, 0.023]) {
    mb.addChamferBox([0.008, 0.14, 0.018], { pos: [sx, 0.155, 0.56], bevel: 0.002, mat: SG });
    addGem(mb, [sx + Math.sign(sx) * 0.003, 0.155, 0.56], 0.008, 0.026, 0.026, FG, { segs: 4 });
  }

  // Ornate rear dragon-wing counterweight beak (-Y)
  addCurvedSpike(mb,
    [[0, -0.04, 0.56], [0, -0.13, 0.59], [0, -0.21, 0.53], [0, -0.25, 0.46]],
    [0.086, 0.064, 0.036, 0.007],
    [0.018, 0.014, 0.009, 0.003],
    { mat: SG }
  );
  addCurvedSpike(mb,
    [[0, -0.045, 0.61], [0, -0.115, 0.65], [0, -0.165, 0.715]],
    [0.044, 0.030, 0.006],
    [0.012, 0.009, 0.003],
    { mat: FS }
  );

  return { name: "axe_sunsteel", mb, mats };
}

// ===========================================================================
// 2. KNIVES (4)
// ===========================================================================

function buildKnifeFlint(m) {
  // ~0.41 m: curved glossy obsidian-flint hunting knife + antler hilt + leather wrap
  const mats = [m.bone, m.leatherWrap, m.rope, m.obsidian, m.obsidianEdge, m.flintMid];
  const [BN, LE, RP, OB, OE, FM] = [0, 1, 2, 3, 4, 5];
  const mb = new MeshBuilder();

  // Gently curved carved bone/antler grip centered at (0,0,0)
  const gripPts = sampleCatmullRom([
    [0, -0.018, -0.12],
    [0, -0.004, -0.05],
    [0, 0.002, 0.02],
    [0, 0.004, 0.07],
  ], 3);
  mb.addTube(gripPts, gripPts.map((_, i) => lerp(0.021, 0.016, i / (gripPts.length - 1)) * (i === 0 ? 1.15 : 1.0)), 10, { mat: BN, ellipX: 0.72, ellipY: 1.15 });
  // Leather spiral grip wrap
  addGripWraps(mb, -0.072, 0.050, 7, 0.018, 0.0048, LE, { segs: 10, tubeSegs: 5 });
  // Wrist thong loop
  mb.addTube([[0, -0.022, -0.125], [0.008, -0.044, -0.165], [0, -0.036, -0.180], [-0.008, -0.028, -0.165], [0, -0.018, -0.125]], 0.004, 6, { mat: LE });
  // Lash collar holding tang
  addCrossLashing(mb, [0, 0.004, 0.076], 0.018, 0.026, 0.045, RP, 3);

  // Curved obsidian-flint hunting blade (upturned hunter belly, scalloped knapped spine!)
  const spinePts = [
    [0, 0.004, 0.075],
    [0, 0.014, 0.125],
    [0, 0.016, 0.175],
    [0, 0.002, 0.228],
    [0, -0.026, 0.278],
  ];
  const widths = [0.048, 0.060, 0.054, 0.036, 0.005];
  const thicks = [0.012, 0.011, 0.009, 0.006, 0.0025];
  addCurvedSpike(mb, spinePts, widths, thicks, { mat: OB });

  // Slate-blue knapped obsidian edge bevel strip along belly (+Y)
  const edgePts = [
    [0, 0.024, 0.088],
    [0, 0.040, 0.132],
    [0, 0.038, 0.182],
    [0, 0.016, 0.232],
    [0, -0.024, 0.278],
  ];
  addCurvedSpike(mb, edgePts, [0.016, 0.018, 0.015, 0.010, 0.004], [0.006, 0.0055, 0.005, 0.0038, 0.0022], { mat: OE });
  // Knapped spine heel bump
  mb.addChamferBox([0.018, 0.022, 0.032], { pos: [0, -0.016, 0.105], rot: [16, 0, 0], bevel: 0.004, mat: FM });

  return { name: "knife_flint", mb, mats };
}

function buildKnifeCopper(m) {
  // ~0.44 m: forged bronze hunter dirk with fuller, S-guard & ribbed walnut grip
  const mats = [m.walnutWood, m.leatherWrap, m.bronze, m.bronzeDark, m.bronzeBright, m.copperEdge];
  const [WA, LE, BR, BD, BB, CE] = [0, 1, 2, 3, 4, 5];
  const mb = new MeshBuilder();

  // Ribbed walnut handle + leather grip rings
  mb.addCylinder(0.019, 0.017, 0.17, 10, { pos: [0, 0, -0.015], mat: WA, scale: [0.76, 1.15, 1.0] });
  addGripWraps(mb, -0.075, 0.052, 7, 0.017, 0.0045, LE, { segs: 10, tubeSegs: 5 });
  // Bronze acorn pommel
  mb.addCylinder(0.024, 0.018, 0.025, 10, { pos: [0, 0, -0.105], mat: BR, bevel: 0.004 });
  mb.addSphere(0.022, 10, 8, { pos: [0, 0, -0.128], scale: [0.9, 1.0, 1.15], mat: BB });

  // S-curved forged bronze crossguard with ball finials
  const guardPts = sampleCatmullRom([
    [0, -0.072, 0.095],
    [0, -0.042, 0.080],
    [0, 0.0, 0.074],
    [0, 0.042, 0.068],
    [0, 0.072, 0.053],
  ], 4);
  mb.addTube(guardPts, guardPts.map((_, i) => {
    const t = i / Math.max(1, guardPts.length - 1);
    return lerp(0.011, 0.016, 1.0 - Math.abs(t * 2.0 - 1.0));
  }), 8, { mat: BR, ellipX: 1.0, ellipY: 1.1 });
  mb.addSphere(0.015, 8, 6, { pos: [0, -0.074, 0.096], mat: BB });
  mb.addSphere(0.015, 8, 6, { pos: [0, 0.074, 0.052], mat: BB });
  // Ricasso collar
  mb.addChamferBox([0.028, 0.052, 0.026], { pos: [0, 0, 0.092], bevel: 0.005, mat: BD });

  // Leaf-waisted double-edged bronze dirk blade WITH TRUE RECESSED FULLER!
  const stations = [
    { z: 0.098, w: 0.028, t: 0.011, f: 0.0042 },
    { z: 0.145, w: 0.032, t: 0.010, f: 0.0040 },
    { z: 0.195, w: 0.035, t: 0.009, f: 0.0036 },
    { z: 0.245, w: 0.027, t: 0.0075, f: 0.0022 },
    { z: 0.295, w: 0.012, t: 0.005, f: 0.0 },
    { z: 0.322, w: 0.003, t: 0.0026, f: 0.0 },
  ];
  const rings = stations.map(s => bladeRing(-s.w, s.w, s.z, s.t, { fuller: s.f, edgeT: 0.0022 }));
  mb.addLoft(rings, { capStart: true, capEnd: true, smooth: false, mat: BR });
  // Subtle raised gleaming edge bevel fins along fuller blade waist
  mb.addLoft([
    bladeRing(-0.029, 0.029, 0.104, 0.006, { edgeT: 0.0020 }),
    bladeRing(-0.037, 0.037, 0.195, 0.0055, { edgeT: 0.0020 }),
    bladeRing(-0.014, 0.014, 0.292, 0.0038, { edgeT: 0.0018 }),
    bladeRing(-0.0035, 0.0035, 0.324, 0.0024, { edgeT: 0.0016 }),
  ], { capStart: true, capEnd: true, smooth: false, mat: CE });

  return { name: "knife_copper", mb, mats };
}

function buildKnifeAether(m) {
  // ~0.48 m: sleek rune-etched silver assassin dagger + glowing cyan runes + winged guard
  const mats = [m.leatherBlue, m.aetherSteel, m.aetherEdge, m.aetherSlate, m.aetherRune];
  const [LB, AS, AE, SL, RN] = [0, 1, 2, 3, 4];
  const mb = new MeshBuilder();

  // Midnight-blue leather grip with silver wire collar dividers
  mb.addCylinder(0.016, 0.014, 0.165, 10, { pos: [0, 0, -0.012], mat: LB, scale: [0.74, 1.12, 1.0] });
  addGripWraps(mb, -0.070, 0.048, 8, 0.015, 0.0038, LB, { segs: 10, tubeSegs: 5 });
  for (const rz of [-0.088, -0.028, 0.032]) {
    mb.addCylinder(0.019, 0.019, 0.012, 8, { pos: [0, 0, rz], mat: AS, bevel: 0.002 });
  }
  // Ringed silver crescent pommel cradling a glowing cyan crystal drop
  addLashingRing(mb, [0, 0, -0.118], [1, 0, 0], 0.026, 0.006, AS, 12, 6);
  addGem(mb, [0, 0, -0.118], 0.013, 0.013, 0.020, RN, { segs: 6 });

  // Swept-forward V-winged assassin crossguard
  for (const sy of [-1, 1]) {
    const wPts = [[0, 0, 0.072], [0, sy * 0.038, 0.082], [0, sy * 0.074, 0.106]];
    mb.addTube(wPts, [0.015, 0.011, 0.005], 6, { mat: AS, ellipX: 0.72, ellipY: 1.3 });
  }
  mb.addChamferBox([0.024, 0.044, 0.028], { pos: [0, 0, 0.080], bevel: 0.005, mat: SL });

  // Sleek tapered double-edged assassin dagger blade with deep slate fuller!
  const bladeStations = [
    { z: 0.092, w: 0.026, t: 0.010, f: 0.0044 },
    { z: 0.138, w: 0.022, t: 0.009, f: 0.0038 },
    { z: 0.195, w: 0.020, t: 0.008, f: 0.0032 },
    { z: 0.258, w: 0.013, t: 0.006, f: 0.0018 },
    { z: 0.334, w: 0.0028, t: 0.0024, f: 0.0 },
  ];
  mb.addLoft(bladeStations.map(s => bladeRing(-s.w, s.w, s.z, s.t, { fuller: s.f, edgeT: 0.002 })), { capStart: true, capEnd: true, smooth: false, mat: AS });
  // Gleaming razor outer silhouette edge
  mb.addLoft([
    bladeRing(-0.028, 0.028, 0.094, 0.005, { edgeT: 0.0018 }),
    bladeRing(-0.023, 0.023, 0.195, 0.0045, { edgeT: 0.0018 }),
    bladeRing(-0.003, 0.003, 0.338, 0.0022, { edgeT: 0.0016 }),
  ], { capStart: true, capEnd: true, smooth: false, mat: AE });
  // Glowing etched cyan runes running inside the central fuller!
  for (const sx of [-0.0072, 0.0072]) {
    for (const rz of [0.125, 0.165, 0.205, 0.242]) {
      mb.addChamferBox([0.0035, 0.006, 0.022], { pos: [sx, 0, rz], bevel: 0.001, mat: RN });
    }
  }
  // Twin serrated guard notches at base
  for (const sy of [-0.028, 0.028]) {
    mb.addChamferBox([0.008, 0.012, 0.014], { pos: [0, sy, 0.115], rot: [sy > 0 ? -25 : 25, 0, 0], bevel: 0.002, mat: SL });
  }

  return { name: "knife_aether", mb, mats };
}

function buildKnifeSunsteel(m) {
  // ~0.50 m: curved frost-gilded royal stiletto + swan-wing gold guard + sapphire pommel
  const mats = [m.leatherBlue, m.sunGold, m.sunGoldDark, m.frostSilver, m.frostEdge, m.sapphire, m.frostGem];
  const [LB, SG, GD, FS, FE, SA, FG] = [0, 1, 2, 3, 4, 5, 6];
  const mb = new MeshBuilder();

  // Sapphire-blue velvet/leather grip caged in gilded rings
  mb.addCylinder(0.016, 0.014, 0.165, 10, { pos: [0, 0, -0.012], mat: LB, scale: [0.76, 1.12, 1.0] });
  addGripWraps(mb, -0.068, 0.045, 6, 0.016, 0.004, SG, { segs: 10, tubeSegs: 5 });
  // Crowned sunburst gold pommel + sapphire gem
  mb.addCylinder(0.026, 0.016, 0.032, 8, { pos: [0, 0, -0.105], mat: SG, bevel: 0.004 });
  addGem(mb, [0, 0, -0.132], 0.016, 0.016, 0.024, FG, { segs: 6 });

  // Ornate swan-wing gilded crossguard curving gracefully upward
  for (const sy of [-1, 1]) {
    const wPts = sampleCatmullRom([
      [0, 0, 0.072],
      [0, sy * 0.042, 0.078],
      [0, sy * 0.075, 0.102],
      [0, sy * 0.062, 0.132],
    ], 3);
    mb.addTube(wPts, wPts.map((_, i) => lerp(0.015, 0.0045, i / Math.max(1, wPts.length - 1))), 6, { mat: SG, ellipX: 0.72, ellipY: 1.25 });
  }
  mb.addChamferBox([0.028, 0.046, 0.032], { pos: [0, 0, 0.082], bevel: 0.006, mat: SA });
  for (const sx of [-0.015, 0.015]) {
    addGem(mb, [sx, 0, 0.082], 0.006, 0.012, 0.014, FG, { segs: 4 });
  }

  // Graceful curved royal frost-silver stiletto blade (sleek falcon curve!)
  const curvePts = [
    [0, 0.000, 0.092],
    [0, 0.008, 0.148],
    [0, 0.022, 0.212],
    [0, 0.042, 0.280],
    [0, 0.056, 0.358],
  ];
  addCurvedSpike(mb, curvePts, [0.046, 0.038, 0.028, 0.016, 0.004], [0.010, 0.009, 0.0075, 0.0052, 0.0022], { mat: FS });
  // Razor ice-edge outer glint curve (+Y leading curve)
  const edgePts = curvePts.map((p, i) => [0, p[1] + lerp(0.016, 0.002, i / 4), p[2]]);
  addCurvedSpike(mb, edgePts, [0.015, 0.013, 0.010, 0.006, 0.003], [0.005, 0.0045, 0.0038, 0.003, 0.0018], { mat: FE });
  // Gilded spine rib running flush along the back edge (-Y)
  const spineRib = curvePts.slice(0, 4).map((p, i) => [0, p[1] - lerp(0.015, 0.004, i / 3), p[2]]);
  mb.addTube(spineRib, [0.0085, 0.0072, 0.0058, 0.0035], 6, { mat: SG });

  return { name: "knife_sunsteel", mb, mats };
}

// ===========================================================================
// 3. SPEARS (4)
// ===========================================================================

function buildSpearFlint(m) {
  // ~1.88 m: long tapered ash pole + lashed knapped leaf tip + bone butt cap
  const mats = [m.ashWood, m.leatherWrap, m.rope, m.flintDark, m.flintMid, m.flintEdge, m.bone];
  const [AS, LE, RP, FD, FM, FE, BN] = [0, 1, 2, 3, 4, 5, 6];
  const mb = new MeshBuilder();

  // Long ash shaft centered around grip (0,0,0): butt -0.72, socket +0.76
  mb.addCylinder(0.019, 0.022, 1.48, 10, { pos: [0, 0, 0.02], mat: AS });
  // Carved bone butt ferrule
  mb.addCylinder(0.022, 0.014, 0.065, 10, { pos: [0, 0, -0.72], mat: BN, bevel: 0.004 });
  // Leather mid-grip wrap centered at (0,0,0)
  addGripWraps(mb, -0.14, 0.14, 13, 0.023, 0.005, LE, { segs: 10, tubeSegs: 5 });
  mb.addCylinder(0.025, 0.025, 0.018, 10, { pos: [0, 0, 0.16], mat: RP });
  mb.addCylinder(0.025, 0.025, 0.018, 10, { pos: [0, 0, -0.16], mat: RP });

  // Rawhide lashing collar anchoring flint leaf blade to notched pole tip
  addCrossLashing(mb, [0, 0, 0.74], 0.026, 0.032, 0.13, RP, 4);

  // Knapped flint leaf spearhead (0.76 -> 1.16)
  const leaf = [
    { z: 0.74, w: 0.026, t: 0.014 },
    { z: 0.80, w: 0.056, t: 0.014 },
    { z: 0.88, w: 0.062, t: 0.012 },
    { z: 0.99, w: 0.044, t: 0.009 },
    { z: 1.09, w: 0.020, t: 0.006 },
    { z: 1.16, w: 0.004, t: 0.0026 },
  ];
  mb.addLoft(leaf.map(s => bladeRing(-s.w, s.w, s.z, s.t, { edgeT: 0.0024 })), { capStart: true, capEnd: true, smooth: false, mat: FD });
  // Faceted flint cheek flake core & bright cutting edge
  mb.addLoft(leaf.slice(1, 5).map(s => bladeRing(-s.w * 0.72, s.w * 0.72, s.z, s.t * 1.12, { edgeT: 0.003 })), { capStart: true, capEnd: true, smooth: false, mat: FM });
  mb.addLoft([
    bladeRing(-0.059, 0.059, 0.80, 0.007, { edgeT: 0.0022 }),
    bladeRing(-0.066, 0.066, 0.88, 0.0065, { edgeT: 0.0022 }),
    bladeRing(-0.046, 0.046, 0.99, 0.005, { edgeT: 0.0020 }),
    bladeRing(-0.0045, 0.0045, 1.165, 0.0024, { edgeT: 0.0018 }),
  ], { capStart: true, capEnd: true, smooth: false, mat: FE });

  return { name: "spear_flint", mb, mats };
}

function buildSpearCopper(m) {
  // ~2.02 m: winged bronze spearhead + leather mid-grip + conical bronze butt cap
  const mats = [m.oakWood, m.leatherWrap, m.bronze, m.bronzeDark, m.bronzeBright, m.copperEdge];
  const [OA, LE, BR, BD, BB, CE] = [0, 1, 2, 3, 4, 5];
  const mb = new MeshBuilder();

  // Turned oak pole (-0.70 .. +0.76)
  mb.addCylinder(0.020, 0.023, 1.48, 12, { pos: [0, 0, 0.03], mat: OA });
  // Conical bronze butt-spike ferrule (-0.82 .. -0.68)
  mb.addCylinder(0.006, 0.025, 0.14, 12, { pos: [0, 0, -0.75], mat: BR, bevel: 0.003 });
  mb.addCylinder(0.028, 0.028, 0.024, 12, { pos: [0, 0, -0.67], mat: BB, bevel: 0.004 });

  // Ribbed leather mid-grip + brass accent collars
  addGripWraps(mb, -0.16, 0.16, 14, 0.024, 0.0052, LE, { segs: 12, tubeSegs: 5 });
  for (const rz of [-0.18, 0.18, 0.44]) {
    mb.addCylinder(0.027, 0.027, 0.022, 12, { pos: [0, 0, rz], mat: BR, bevel: 0.004 });
  }

  // Tapered bronze socket with boar-lug side wings!
  mb.addCylinder(0.030, 0.021, 0.16, 12, { pos: [0, 0, 0.78], mat: BD, bevel: 0.004 });
  mb.addCylinder(0.035, 0.032, 0.024, 12, { pos: [0, 0, 0.71], mat: BB, bevel: 0.004 });
  // Twin sculpted side lugs/wings protruding at socket top
  for (const sy of [-1, 1]) {
    addCurvedSpike(mb,
      [[0, sy * 0.022, 0.815], [0, sy * 0.068, 0.835], [0, sy * 0.105, 0.812]],
      [0.034, 0.024, 0.006],
      [0.014, 0.010, 0.003],
      { mat: BB }
    );
  }

  // Broad winged bronze leaf spearhead (0.84 -> 1.24)
  const leaf = [
    { z: 0.84, w: 0.038, t: 0.016 },
    { z: 0.90, w: 0.072, t: 0.014 },
    { z: 1.00, w: 0.056, t: 0.011 },
    { z: 1.12, w: 0.030, t: 0.008 },
    { z: 1.24, w: 0.004, t: 0.0026 },
  ];
  mb.addLoft(leaf.map(s => bladeRing(-s.w, s.w, s.z, s.t, { edgeT: 0.0022 })), { capStart: true, capEnd: true, smooth: false, mat: BR });
  mb.addLoft([
    bladeRing(-0.076, 0.076, 0.90, 0.0065, { edgeT: 0.002 }),
    bladeRing(-0.060, 0.060, 1.00, 0.0055, { edgeT: 0.002 }),
    bladeRing(-0.0045, 0.0045, 1.246, 0.0022, { edgeT: 0.0018 }),
  ], { capStart: true, capEnd: true, smooth: false, mat: CE });
  // Raised central spine rib
  mb.addCylinder(0.014, 0.005, 0.34, 6, { pos: [0, 0, 1.01], mat: BB });

  return { name: "spear_copper", mb, mats };
}

function buildSpearAether(m) {
  // ~2.14 m: fluted silver-cyan crystal partisan spear
  const mats = [m.darkWood, m.leatherBlue, m.aetherSteel, m.aetherEdge, m.aetherSlate, m.aetherRune];
  const [DW, LB, AS, AE, SL, RN] = [0, 1, 2, 3, 4, 5];
  const mb = new MeshBuilder();

  // Dark reinforced ash shaft
  mb.addCylinder(0.020, 0.022, 1.56, 12, { pos: [0, 0, 0.02], mat: DW });
  // Faceted silver & crystal counterweight butt spike
  mb.addCylinder(0.028, 0.024, 0.065, 8, { pos: [0, 0, -0.76], mat: AS, bevel: 0.005 });
  addGem(mb, [0, 0, -0.82], 0.018, 0.018, 0.055, RN, { segs: 4 });

  // Blue leather grip & silver ferrule collars
  addGripWraps(mb, -0.17, 0.17, 14, 0.024, 0.005, LB, { segs: 12, tubeSegs: 5 });
  for (const rz of [-0.19, 0.19, 0.48, 0.72]) {
    mb.addCylinder(0.029, 0.029, 0.026, 8, { pos: [0, 0, rz], mat: AS, bevel: 0.004 });
  }

  // Fluted partisan socket housing glowing crystal core
  mb.addCylinder(0.036, 0.026, 0.14, 8, { pos: [0, 0, 0.80], mat: SL, bevel: 0.005 });
  addGem(mb, [0, 0, 0.87], 0.028, 0.044, 0.072, RN, { segs: 6 });

  // Sweeping twin crescent partisan side-wings
  for (const sy of [-1, 1]) {
    addCurvedSpike(mb,
      [[0, sy * 0.028, 0.84], [0, sy * 0.105, 0.88], [0, sy * 0.155, 0.96], [0, sy * 0.165, 1.05]],
      [0.054, 0.048, 0.032, 0.006],
      [0.014, 0.011, 0.008, 0.003],
      { mat: AS }
    );
    // Razor edge flare on outer wing curve
    addCurvedSpike(mb,
      [[0, sy * 0.115, 0.875], [0, sy * 0.168, 0.955], [0, sy * 0.172, 1.055]],
      [0.018, 0.014, 0.004],
      [0.005, 0.004, 0.002],
      { mat: AE }
    );
  }

  // Tall fluted cyan-crystal core blade framed by silver partisan edges (0.88 -> 1.32)
  const core = [
    { z: 0.88, w: 0.032, t: 0.016 },
    { z: 0.98, w: 0.042, t: 0.015 },
    { z: 1.12, w: 0.032, t: 0.012 },
    { z: 1.24, w: 0.016, t: 0.008 },
    { z: 1.32, w: 0.0035, t: 0.0026 },
  ];
  mb.addLoft(core.map(s => bladeRing(-s.w, s.w, s.z, s.t, { edgeT: 0.0022 })), { capStart: true, capEnd: true, smooth: false, mat: RN });
  // Twin silver fluted frame ribs flanking the crystal spine
  for (const sy of [-1, 1]) {
    addCurvedSpike(mb,
      [[0, sy * 0.034, 0.88], [0, sy * 0.048, 0.98], [0, sy * 0.034, 1.12], [0, sy * 0.008, 1.30]],
      [0.022, 0.020, 0.014, 0.005],
      [0.012, 0.010, 0.007, 0.003],
      { mat: AE }
    );
  }

  return { name: "spear_aether", mb, mats };
}

function buildSpearSunsteel(m) {
  // ~2.26 m: ornate frost-gold dragon-wing spear
  const mats = [m.leatherBlue, m.sunGold, m.sunGoldDark, m.frostSilver, m.frostEdge, m.sapphire, m.frostGem];
  const [LB, SG, GD, FS, FE, SA, FG] = [0, 1, 2, 3, 4, 5, 6];
  const mb = new MeshBuilder();

  // Regal frost-gold ringed pole
  mb.addCylinder(0.021, 0.024, 1.62, 8, { pos: [0, 0, 0.04], mat: GD });
  addGripWraps(mb, -0.18, 0.18, 15, 0.025, 0.005, LB, { segs: 12, tubeSegs: 5 });
  for (const rz of [-0.21, 0.0, 0.21, 0.50, 0.74]) {
    mb.addCylinder(0.032, 0.032, 0.028, 8, { pos: [0, 0, rz], mat: SG, bevel: 0.005 });
  }
  // Ornate butt finial with glowing sapphire orb
  mb.addCylinder(0.036, 0.022, 0.072, 8, { pos: [0, 0, -0.78], mat: SG, bevel: 0.005 });
  addGem(mb, [0, 0, -0.84], 0.022, 0.022, 0.056, FG, { segs: 6 });

  // Sculpted golden dragon-throat socket + sapphire heart crystal
  mb.addChamferBox([0.052, 0.076, 0.16], { pos: [0, 0, 0.84], bevel: 0.010, mat: SA });
  mb.addChamferBox([0.058, 0.068, 0.068], { pos: [0, 0, 0.86], rot: [45, 0, 0], bevel: 0.007, mat: SG });
  addGem(mb, [0, 0, 0.89], 0.034, 0.048, 0.076, FG, { segs: 6 });

  // Sweeping layered DRAGON-WING side blades (primary outer wing + secondary lower pinion!)
  for (const sy of [-1, 1]) {
    addCurvedSpike(mb,
      [[0, sy * 0.036, 0.86], [0, sy * 0.125, 0.90], [0, sy * 0.205, 0.99], [0, sy * 0.225, 1.12]],
      [0.062, 0.058, 0.038, 0.006],
      [0.016, 0.013, 0.009, 0.003],
      { mat: SG }
    );
    addCurvedSpike(mb,
      [[0, sy * 0.042, 0.82], [0, sy * 0.125, 0.81], [0, sy * 0.175, 0.74]],
      [0.040, 0.032, 0.006],
      [0.012, 0.009, 0.003],
      { mat: FS }
    );
    // Razor frost-silver crest inside upper wing
    addCurvedSpike(mb,
      [[0, sy * 0.132, 0.915], [0, sy * 0.215, 1.005], [0, sy * 0.232, 1.125]],
      [0.022, 0.016, 0.004],
      [0.006, 0.0045, 0.002],
      { mat: FE }
    );
  }

  // Soaring broad royal spear blade (0.92 -> 1.40)
  const blade = [
    { z: 0.92, w: 0.052, t: 0.016, f: 0.0045 },
    { z: 1.02, w: 0.068, t: 0.014, f: 0.0040 },
    { z: 1.16, w: 0.046, t: 0.011, f: 0.0028 },
    { z: 1.30, w: 0.022, t: 0.007, f: 0.0 },
    { z: 1.40, w: 0.004, t: 0.0026, f: 0.0 },
  ];
  mb.addLoft(blade.map(s => bladeRing(-s.w, s.w, s.z, s.t, { fuller: s.f, edgeT: 0.0022 })), { capStart: true, capEnd: true, smooth: false, mat: FS });
  mb.addLoft([
    bladeRing(-0.072, 0.072, 1.02, 0.0065, { edgeT: 0.0020 }),
    bladeRing(-0.050, 0.050, 1.16, 0.0055, { edgeT: 0.0020 }),
    bladeRing(-0.0045, 0.0045, 1.408, 0.0024, { edgeT: 0.0018 }),
  ], { capStart: true, capEnd: true, smooth: false, mat: FE });
  // Central gilded spine spear-ridge
  mb.addCylinder(0.015, 0.005, 0.34, 6, { pos: [0, 0, 1.09], mat: SG });

  return { name: "spear_sunsteel", mb, mats };
}

// ===========================================================================
// 4. TOOLS (4: 3 Authentic Twin-Spike Pickaxes + Heavy Builder's Mallet)
// ===========================================================================

function buildPickaxeFlint(m) {
  // ~0.84 m: authentic twin-spike curved knapped flint mining pickaxe
  const mats = [m.ashWood, m.oakWood, m.leatherWrap, m.rope, m.flintDark, m.flintMid, m.flintEdge];
  const [AS, OA, LE, RP, FD, FM, FE] = [0, 1, 2, 3, 4, 5, 6];
  const mb = new MeshBuilder();

  // Slightly gnarled ash haft
  const haftPts = sampleCatmullRom([
    [0, -0.008, -0.24],
    [0, 0.002, 0.0],
    [0, -0.004, 0.28],
    [0, 0.002, 0.56],
  ], 4);
  mb.addTube(haftPts, haftPts.map((_, i) => lerp(0.023, 0.027, i / (haftPts.length - 1)) * (i === 0 ? 1.18 : 1.0)), 10, { mat: AS, ellipX: 0.80, ellipY: 1.12 });
  addGripWraps(mb, -0.10, 0.10, 9, 0.026, 0.006, LE);
  mb.addChamferBox([0.048, 0.072, 0.115], { pos: [0, 0, 0.51], bevel: 0.008, mat: OA });

  // Heavy flint central socket boss
  mb.addChamferBox([0.058, 0.110, 0.095], { pos: [0, 0, 0.51], bevel: 0.012, mat: FD });

  // Front long curved flint mining spike (+Y curving down toward shaft)
  addCurvedSpike(mb,
    [[0, 0.02, 0.525], [0, 0.12, 0.525], [0, 0.22, 0.495], [0, 0.30, 0.440]],
    [0.068, 0.056, 0.036, 0.008],
    [0.024, 0.019, 0.012, 0.004],
    { mat: FM }
  );
  // Crisp knapped front tip cap
  addCurvedSpike(mb,
    [[0, 0.21, 0.498], [0, 0.312, 0.432]],
    [0.034, 0.006],
    [0.012, 0.003],
    { mat: FE }
  );

  // Rear curved flint wedge/pick spike (-Y curving down symmetrically!)
  addCurvedSpike(mb,
    [[0, -0.02, 0.525], [0, -0.11, 0.520], [0, -0.20, 0.488], [0, -0.27, 0.435]],
    [0.066, 0.054, 0.034, 0.010],
    [0.023, 0.018, 0.012, 0.005],
    { mat: FD }
  );
  addCurvedSpike(mb,
    [[0, -0.19, 0.492], [0, -0.282, 0.428]],
    [0.032, 0.008],
    [0.012, 0.004],
    { mat: FE }
  );

  // Dense criss-cross sinew lashings around flint socket
  addCrossLashing(mb, [0, 0, 0.51], 0.036, 0.052, 0.13, RP, 3);

  return { name: "pickaxe_flint", mb, mats };
}

function buildPickaxeAether(m) {
  // ~0.94 m: authentic twin-spike curved aether-silver pickaxe + glowing cyan crystal core
  const mats = [m.darkWood, m.leatherBlue, m.aetherSteel, m.aetherEdge, m.aetherSlate, m.aetherRune];
  const [DW, LB, AS, AE, SL, RN] = [0, 1, 2, 3, 4, 5];
  const mb = new MeshBuilder();

  mb.addCylinder(0.022, 0.025, 0.90, 12, { pos: [0, 0, 0.18], mat: DW, bevel: 0.004 });
  mb.addCylinder(0.032, 0.024, 0.058, 8, { pos: [0, 0, -0.28], mat: AS, bevel: 0.005 });
  addGripWraps(mb, -0.11, 0.11, 10, 0.025, 0.0055, LB, { segs: 12, tubeSegs: 5 });
  for (const rz of [-0.13, 0.13, 0.44]) {
    mb.addCylinder(0.031, 0.031, 0.024, 8, { pos: [0, 0, rz], mat: AS, bevel: 0.004 });
  }
  // Vertical langets + rune-lit central head block
  for (const sx of [-0.024, 0.024]) {
    mb.addChamferBox([0.009, 0.028, 0.16], { pos: [sx, 0, 0.45], bevel: 0.002, mat: AS });
  }
  mb.addChamferBox([0.060, 0.115, 0.115], { pos: [0, 0, 0.56], bevel: 0.011, mat: SL });
  addGem(mb, [0.034, 0, 0.56], 0.010, 0.028, 0.030, RN, { segs: 4 });
  addGem(mb, [-0.034, 0, 0.56], 0.010, 0.028, 0.030, RN, { segs: 4 });
  addGem(mb, [0, 0, 0.65], 0.020, 0.024, 0.044, RN, { segs: 4 });

  // Twin sweeping curved aether-silver mining spikes!
  for (const sy of [-1, 1]) {
    const reach = sy > 0 ? 0.34 : 0.30;
    const drop = sy > 0 ? 0.12 : 0.10;
    addCurvedSpike(mb,
      [[0, sy * 0.03, 0.575], [0, sy * (reach * 0.40), 0.580], [0, sy * (reach * 0.74), 0.545], [0, sy * reach, 0.575 - drop]],
      [0.074, 0.060, 0.040, 0.006],
      [0.024, 0.019, 0.013, 0.003],
      { mat: AS }
    );
    // Gleaming razor outer top rib along curved pick spike
    addCurvedSpike(mb,
      [[0, sy * (reach * 0.35), 0.598], [0, sy * (reach * 0.72), 0.562], [0, sy * (reach + 0.012), 0.572 - drop]],
      [0.018, 0.014, 0.004],
      [0.008, 0.006, 0.0025],
      { mat: AE }
    );
    // Glowing cyan rune bar inlaid along pick cheek
    for (const sx of [-0.019, 0.019]) {
      mb.addChamferBox([0.005, 0.068, 0.010], { pos: [sx, sy * 0.13, 0.574], rot: [sy * -8, 0, 0], bevel: 0.001, mat: RN });
    }
  }

  return { name: "pickaxe_aether", mb, mats };
}

function buildPickaxeSunsteel(m) {
  // ~1.00 m: ornate frost-forged royal twin-spike curved mining pickaxe
  const mats = [m.leatherBlue, m.sunGold, m.sunGoldDark, m.frostSilver, m.frostEdge, m.sapphire, m.frostGem];
  const [LB, SG, GD, FS, FE, SA, FG] = [0, 1, 2, 3, 4, 5, 6];
  const mb = new MeshBuilder();

  mb.addCylinder(0.023, 0.026, 0.96, 8, { pos: [0, 0, 0.20], mat: GD, bevel: 0.004 });
  mb.addCylinder(0.036, 0.024, 0.066, 8, { pos: [0, 0, -0.30], mat: SG, bevel: 0.006 });
  addGem(mb, [0, 0, -0.34], 0.022, 0.022, 0.032, FG, { segs: 6 });

  addGripWraps(mb, -0.12, 0.12, 11, 0.026, 0.0055, LB, { segs: 12, tubeSegs: 5 });
  for (const rz of [-0.15, 0.15, 0.45]) {
    mb.addCylinder(0.033, 0.033, 0.026, 8, { pos: [0, 0, rz], mat: SG, bevel: 0.004 });
  }
  // Ornate winged golden head housing + sapphire jewel
  mb.addChamferBox([0.064, 0.130, 0.126], { pos: [0, 0, 0.59], bevel: 0.012, mat: SA });
  mb.addChamferBox([0.070, 0.088, 0.088], { pos: [0, 0, 0.59], rot: [45, 0, 0], bevel: 0.008, mat: SG });
  addGem(mb, [0.038, 0, 0.59], 0.012, 0.030, 0.034, FG, { segs: 6 });
  addGem(mb, [-0.038, 0, 0.59], 0.012, 0.030, 0.034, FG, { segs: 6 });
  addCurvedSpike(mb, [[0, 0, 0.65], [0, 0, 0.72]], [0.044, 0.006], [0.016, 0.003], { mat: SG });

  // Sweeping gilded collar fins cradling both curved frost-silver spikes!
  for (const sy of [-1, 1]) {
    const reach = sy > 0 ? 0.36 : 0.32;
    const drop = sy > 0 ? 0.135 : 0.115;
    addCurvedSpike(mb,
      [[0, sy * 0.035, 0.605], [0, sy * (reach * 0.40), 0.612], [0, sy * (reach * 0.75), 0.572], [0, sy * reach, 0.605 - drop]],
      [0.074, 0.058, 0.038, 0.006],
      [0.024, 0.018, 0.012, 0.003],
      { mat: FS }
    );
    // Razor ice-edge outer arc
    addCurvedSpike(mb,
      [[0, sy * (reach * 0.34), 0.634], [0, sy * (reach * 0.72), 0.592], [0, sy * (reach + 0.014), 0.602 - drop]],
      [0.020, 0.016, 0.004],
      [0.008, 0.006, 0.0025],
      { mat: FE }
    );
    // Gilded upper dragon-fin crest flanking socket
    addCurvedSpike(mb,
      [[0, sy * 0.045, 0.620], [0, sy * 0.130, 0.642], [0, sy * 0.195, 0.618]],
      [0.034, 0.026, 0.005],
      [0.014, 0.010, 0.003],
      { mat: SG }
    );
  }

  return { name: "pickaxe_sunsteel", mb, mats };
}

function buildHammer(m) {
  // ~0.62 m: heavy timber-and-iron Valheim builder's mallet!
  const mats = [m.oakWood, m.plankLight, m.walnutWood, m.leatherWrap, m.ironDark, m.ironBright, m.bronze];
  const [OA, PL, WA, LE, ID, IB, BR] = [0, 1, 2, 3, 4, 5, 6];
  const mb = new MeshBuilder();

  // Stout flared oak builder's handle
  mb.addCylinder(0.029, 0.026, 0.54, 10, { pos: [0, 0, 0.09], mat: OA, scale: [0.84, 1.08, 1.0], bevel: 0.005 });
  // Flared pommel heel cap + brass end plate
  mb.addCylinder(0.035, 0.029, 0.036, 10, { pos: [0, 0, -0.19], mat: WA, bevel: 0.005 });
  mb.addCylinder(0.032, 0.032, 0.015, 10, { pos: [0, 0, -0.211], mat: BR, bevel: 0.003 });

  // Ribbed leather grip right around (0,0,0)
  addGripWraps(mb, -0.088, 0.088, 8, 0.029, 0.006, LE, { segs: 12, tubeSegs: 5 });
  // Heavy iron neck collar + wood wedges protruding out top
  mb.addCylinder(0.034, 0.036, 0.044, 10, { pos: [0, 0, 0.21], mat: ID, bevel: 0.005 });
  mb.addChamferBox([0.048, 0.056, 0.046], { pos: [0, 0, 0.398], bevel: 0.008, mat: PL });
  mb.addChamferBox([0.056, 0.016, 0.036], { pos: [0, 0, 0.408], bevel: 0.003, mat: ID });

  // Chunky heavy octagonal-cylinder timber mallet head running along Y (-0.175..+0.175, height center Z=0.31)
  mb.addCylinder(0.088, 0.088, 0.32, 10, { pos: [0, 0, 0.31], rot: [90, 0, 0], mat: PL, bevel: 0.010 });
  // Darker center socket block reinforcement
  mb.addCylinder(0.092, 0.092, 0.096, 10, { pos: [0, 0, 0.31], rot: [90, 0, 0], mat: WA, bevel: 0.006 });

  // Twin thick forged iron hoop bands clamping both ends of the mallet head + brass radial rivets!
  for (const sy of [-0.118, 0.118]) {
    mb.addCylinder(0.095, 0.095, 0.038, 10, { pos: [0, sy, 0.31], rot: [90, 0, 0], mat: ID, bevel: 0.005 });
    for (let i = 0; i < 6; i++) {
      const a = (i / 6) * Math.PI * 2 + 0.25;
      mb.addSphere(0.0085, 6, 5, { pos: [Math.cos(a) * 0.098, sy, 0.31 + Math.sin(a) * 0.098], mat: BR });
    }
  }
  // Raised bright forged iron striking face caps (+Y & -Y)
  for (const sy of [-0.168, 0.168]) {
    mb.addCylinder(0.082, 0.086, 0.024, 10, { pos: [0, sy, 0.31], rot: [sy > 0 ? 90 : -90, 0, 0], mat: IB, bevel: 0.006 });
  }
  // Iron reinforcement side straps looping down onto neck collar
  for (const sx of [-0.036, 0.036]) {
    mb.addChamferBox([0.010, 0.044, 0.145], { pos: [sx, 0, 0.27], bevel: 0.003, mat: ID });
    mb.addSphere(0.008, 6, 5, { pos: [sx + Math.sign(sx) * 0.007, 0, 0.23], mat: BR });
  }

  return { name: "build_hammer", mb, mats };
}

// ===========================================================================
// 5. SHIELDS (3) — Centered at grip (0,0,0), front pointing Blender -Y (Godot +Z)!
// ===========================================================================

function buildShieldWoodBuckler(m) {
  // 0.56 m diameter: planked round timber buckler with iron boss & rim hoop
  const mats = [m.plankLight, m.plankMid, m.oakWood, m.ironDark, m.ironBright, m.leatherWrap];
  const [PL, PM, OA, ID, IB, LE] = [0, 1, 2, 3, 4, 5];
  const mb = new MeshBuilder();

  const R = 0.28;
  // 7 vertical chamfered timber planks trimmed cleanly to circular arc
  const plankCount = 7;
  const pw = (R * 1.92) / plankCount;
  for (let i = 0; i < plankCount; i++) {
    const x = -R * 0.96 + pw * (i + 0.5);
    const edgeX = Math.abs(x) + pw * 0.48;
    const rIn = R - 0.024;
    const h = 2 * Math.sqrt(Math.max(0.006, rIn * rIn - Math.min(edgeX * edgeX, (rIn - 0.01) * (rIn - 0.01))));
    const mat = i % 2 === 0 ? PL : PM;
    mb.addChamferBox([pw - 0.005, 0.032, Math.max(0.11, h)], {
      pos: [x, 0.0, 0],
      bevel: 0.005,
      mat,
    });
  }

  // Thick forged iron outer perimeter rim hoop
  addLashingRing(mb, [0, -0.002, 0], [0, 1, 0], R - 0.014, 0.022, ID, 24, 8);
  // 12 radial iron rim rivets facing -Y
  addShieldRivets(mb, 12, R - 0.016, -0.022, 0.009, IB);

  // Flanged iron center boss collar + bright hemispherical umbe dome pointing -Y!
  mb.addCylinder(0.098, 0.094, 0.022, 16, { pos: [0, -0.020, 0], rot: [90, 0, 0], mat: ID, bevel: 0.004 });
  addShieldRivets(mb, 6, 0.082, -0.031, 0.0075, IB, Math.PI / 6);
  mb.addSphere(0.068, 16, 10, { pos: [0, -0.024, 0], scale: [1.0, 0.92, 1.0], mat: IB });

  // Rear braces + leather strap + iron hand grip centered at (0,0,0)
  addShieldBackHarness(mb, R * 1.8, OA, ID, LE);

  return { name: "shield_wood_buckler", mb, mats };
}

function buildShieldCopperRound(m) {
  // 0.78 m diameter: copper-rimmed roundshield with radial spokes, painted planks & rivets
  const mats = [m.plankTeal, m.plankCream, m.oakWood, m.copper, m.copperDark, m.copperEdge, m.bronzeBright, m.leatherWrap];
  const [PT, PC, OA, CU, CD, CE, BB, LE] = [0, 1, 2, 3, 4, 5, 6, 7];
  const mb = new MeshBuilder();

  const R = 0.39;
  // 9 alternating teal & cream painted timber planks (Viking storyboard look!)
  const plankCount = 9;
  const pw = (R * 1.92) / plankCount;
  for (let i = 0; i < plankCount; i++) {
    const x = -R * 0.96 + pw * (i + 0.5);
    const edgeX = Math.abs(x) + pw * 0.48;
    const rIn = R - 0.026;
    const h = 2 * Math.sqrt(Math.max(0.008, rIn * rIn - Math.min(edgeX * edgeX, (rIn - 0.01) * (rIn - 0.01))));
    const mat = i % 2 === 0 ? PT : PC;
    mb.addChamferBox([pw - 0.005, 0.034, Math.max(0.14, h)], {
      pos: [x, 0.0, 0],
      bevel: 0.006,
      mat,
    });
  }

  // Heavy rolled copper outer rim hoop + inner accent ring
  addLashingRing(mb, [0, -0.004, 0], [0, 1, 0], R - 0.014, 0.026, CU, 28, 8);
  addLashingRing(mb, [0, -0.017, 0], [0, 1, 0], R - 0.046, 0.008, CD, 28, 6);
  // 16 bright radial brass rivets around outer rim
  addShieldRivets(mb, 16, R - 0.015, -0.028, 0.011, BB);

  // 8 sculpted radial copper/bronze strengthening spokes radiating from boss to rim!
  for (let i = 0; i < 8; i++) {
    const a = (i / 8) * Math.PI * 2;
    const r0 = 0.115, r1 = R - 0.026;
    const mx = Math.cos(a) * lerp(r0, r1, 0.5);
    const mz = Math.sin(a) * lerp(r0, r1, 0.5);
    mb.addChamferBox([r1 - r0, 0.014, 0.028], {
      pos: [mx, -0.020, mz],
      rot: [0, -(a * 180) / Math.PI, 0],
      bevel: 0.004,
      mat: i % 2 === 0 ? CU : CD,
    });
    // Mid-spoke radial stud rivet!
    const rx = Math.cos(a) * lerp(r0, r1, 0.62);
    const rz = Math.sin(a) * lerp(r0, r1, 0.62);
    mb.addSphere(0.010, 7, 5, { pos: [rx, -0.028, rz], scale: [1, 0.6, 1], mat: BB });
  }

  // Heavy domed hammered copper center boss + brass flange collar & 8 rivets
  mb.addCylinder(0.125, 0.118, 0.026, 20, { pos: [0, -0.022, 0], rot: [90, 0, 0], mat: CD, bevel: 0.005 });
  addShieldRivets(mb, 8, 0.104, -0.035, 0.009, BB, Math.PI / 8);
  mb.addSphere(0.088, 18, 10, { pos: [0, -0.026, 0], scale: [1.0, 0.90, 1.0], mat: CE });

  // Rear braces + leather strap + grip centered at (0,0,0)
  addShieldBackHarness(mb, R * 1.85, OA, CD, LE);

  return { name: "shield_copper_round", mb, mats };
}

function buildShieldFrostAegis(m) {
  // ~0.94 m tall × 0.64 m wide: faceted convex frost-gold & sapphire kite aegis!
  const mats = [m.sapphire, m.sapphireDeep, m.frostSilver, m.frostEdge, m.sunGold, m.sunGoldDark, m.frostGem, m.leatherBlue];
  const [SA, SD, FS, FE, SG, GD, FG, LB] = [0, 1, 2, 3, 4, 5, 6, 7];
  const mb = new MeshBuilder();

  // Parametric convex royal kite contour: row stations from pointed bottom (-0.49) to arched crown (+0.43)
  const rows = [
    { z: -0.49, hw: 0.016, yRim: -0.004, yCenter: -0.028 },
    { z: -0.34, hw: 0.118, yRim: -0.008, yCenter: -0.056 },
    { z: -0.14, hw: 0.228, yRim: -0.012, yCenter: -0.082 },
    { z: 0.08,  hw: 0.296, yRim: -0.014, yCenter: -0.098 },
    { z: 0.28,  hw: 0.308, yRim: -0.012, yCenter: -0.094 },
    { z: 0.38,  hw: 0.215, yRim: -0.008, yCenter: -0.072 },
    { z: 0.43,  hw: 0.072, yRim: -0.004, yCenter: -0.044 },
  ];

  // Build watertight faceted convex kite body (left/right angled planes meeting at crisp spine!)
  const thick = 0.036;
  const kiteRings = rows.map(r => [
    [-r.hw, r.yRim, r.z],                  // left rim front
    [-r.hw * 0.45, lerp(r.yRim, r.yCenter, 0.72), r.z], // left mid-facet
    [0.0, r.yCenter, r.z],                 // crisp raised center ridge
    [r.hw * 0.45, lerp(r.yRim, r.yCenter, 0.72), r.z],  // right mid-facet
    [r.hw, r.yRim, r.z],                   // right rim front
    [r.hw, r.yRim + thick, r.z],           // right rim back
    [r.hw * 0.45, lerp(r.yRim, r.yCenter, 0.55) + thick, r.z],
    [0.0, r.yCenter + thick, r.z],         // center ridge back
    [-r.hw * 0.45, lerp(r.yRim, r.yCenter, 0.55) + thick, r.z],
    [-r.hw, r.yRim + thick, r.z],          // left rim back
  ]);
  mb.addLoft(kiteRings, { capStart: true, capEnd: true, smooth: false, mat: SA });

  // Slightly proud inner beveled sapphire chevron panels for layered anime relief
  const innerRings = rows.slice(1, 6).map(r => {
    const sc = 0.80;
    const hw = r.hw * sc;
    return [
      [-hw, lerp(r.yRim, r.yCenter, 0.25) - 0.008, r.z],
      [0.0, r.yCenter - 0.010, r.z],
      [hw, lerp(r.yRim, r.yCenter, 0.25) - 0.008, r.z],
      [hw, r.yRim + 0.012, r.z],
      [0.0, r.yCenter + 0.018, r.z],
      [-hw, r.yRim + 0.012, r.z],
    ];
  });
  mb.addLoft(innerRings, { capStart: true, capEnd: true, smooth: false, mat: SD });

  // Sculpted frost-gold perimeter bevel border hugging entire kite shield (both front & back)!
  const perimLeft = rows.map(r => [-r.hw - 0.010, r.yRim + 0.012, r.z]);
  const perimRight = rows.slice().reverse().map(r => [r.hw + 0.010, r.yRim + 0.012, r.z]);
  const perimClosed = [...perimLeft, ...perimRight, perimLeft[0]];
  mb.addTube(perimClosed, 0.026, 8, { mat: SG, ellipX: 0.95, ellipY: 1.38 });
  // Outer gleaming frost-silver corner finials & lower point chape
  for (const sx of [-1, 1]) {
    addGem(mb, [sx * 0.312, -0.016, 0.285], 0.028, 0.024, 0.044, FS, { segs: 4 });
  }
  addGem(mb, [0, -0.012, -0.505], 0.026, 0.022, 0.052, FS, { segs: 4 });
  addGem(mb, [0, -0.046, 0.445], 0.030, 0.022, 0.046, SG, { segs: 4 });

  // Crisp raised central frost-silver & gold vertical spine ridge
  const spinePts = rows.map(r => [0, r.yCenter - 0.016, r.z]);
  mb.addTube(spinePts, [0.014, 0.018, 0.022, 0.024, 0.022, 0.018, 0.014], 6, { mat: FS, ellipX: 1.2, ellipY: 0.7 });

  // Sweeping winged frost-gold chevron rays framing the centerpiece sapphire gem!
  for (const sx of [-1, 1]) {
    mb.addTube(
      [[0, -0.118, 0.09], [sx * 0.145, -0.090, 0.15], [sx * 0.265, -0.036, 0.24]],
      [0.022, 0.017, 0.010],
      6,
      { mat: SG, ellipX: 1.0, ellipY: 1.3 }
    );
    mb.addTube(
      [[0, -0.112, 0.02], [sx * 0.125, -0.084, 0.05], [sx * 0.235, -0.038, 0.10]],
      [0.018, 0.014, 0.008],
      6,
      { mat: FE, ellipX: 1.0, ellipY: 1.2 }
    );
    mb.addTube(
      [[0, -0.106, -0.05], [sx * 0.105, -0.076, -0.14], [sx * 0.165, -0.038, -0.26]],
      [0.016, 0.012, 0.008],
      6,
      { mat: SG, ellipX: 1.0, ellipY: 1.2 }
    );
  }

  // Radiant centerpiece glowing frost-sapphire star crystal & gold bezel ring!
  addLashingRing(mb, [0, -0.116, 0.10], [0, 1, 0], 0.082, 0.014, SG, 8, 6);
  addGem(mb, [0, -0.126, 0.10], 0.056, 0.044, 0.086, FG, { segs: 6 });

  // Rivets accenting the golden rim border
  for (const [rx, rz, ry] of [
    [-0.275, 0.12, -0.026], [0.275, 0.12, -0.026],
    [-0.205, -0.14, -0.022], [0.205, -0.14, -0.022],
    [-0.105, -0.34, -0.018], [0.105, -0.34, -0.018],
    [-0.185, 0.36, -0.020], [0.185, 0.36, -0.020],
  ]) {
    mb.addSphere(0.012, 6, 5, { pos: [rx, ry - 0.010, rz], scale: [1, 0.65, 1], mat: FE });
  }

  // Rear harness centered right at (0,0,0)
  addShieldBackHarness(mb, 0.46, GD, FS, LB);

  return { name: "shield_frost_aegis", mb, mats };
}

// ===========================================================================
// BUILD, VALIDATE & EXPORT ALL 19 .GLB FILES
// ===========================================================================

clearScene();
const wMats = makeWeaponMats();
const col = makeCollection("Weapons");

const builders = [
  // Axes (4)
  () => buildAxeFlint(wMats),
  () => buildAxeCopper(wMats),
  () => buildAxeAether(wMats),
  () => buildAxeSunsteel(wMats),
  // Knives (4)
  () => buildKnifeFlint(wMats),
  () => buildKnifeCopper(wMats),
  () => buildKnifeAether(wMats),
  () => buildKnifeSunsteel(wMats),
  // Spears (4)
  () => buildSpearFlint(wMats),
  () => buildSpearCopper(wMats),
  () => buildSpearAether(wMats),
  () => buildSpearSunsteel(wMats),
  // Tools (4)
  () => buildPickaxeFlint(wMats),
  () => buildPickaxeAether(wMats),
  () => buildPickaxeSunsteel(wMats),
  () => buildHammer(wMats),
  // Shields (3)
  () => buildShieldWoodBuckler(wMats),
  () => buildShieldCopperRound(wMats),
  () => buildShieldFrostAegis(wMats),
];

const report = [];
for (const fn of builders) {
  const { name, mb, mats } = fn();
  mb.build({ name, collection: col, materials: mats });

  const glbPath = `${OUT_DIR}/${name}.glb`;
  const res = await ba.export.glb({
    objects: [name],
    path: glbPath,
    apply_modifiers: true,
  });

  report.push({
    name,
    tris: res.triangles,
    verts: res.vertices,
    bytes: res.bytes,
    degen: res.degenerate_tris,
    non_manifold: res.non_manifold_edges,
    bounds_yup: res.bounds_yup,
    warnings: res.warnings?.length ?? 0,
  });
}

// Render crisp preview contact sheets (CPU Cycles, clean studio lighting — NOT exported in GLBs)
const previewPaths = [];
if (!params?.skip_previews) {
  const w = C.scene.world ?? D.worlds.new("WeaponPreviewWorld");
  C.scene.world = w;
  w.use_nodes = true;
  const bg = w.node_tree.nodes.get("Background");
  if (bg) {
    bg.inputs.get("Color").default_value = [0.22, 0.26, 0.33, 1.0];
    bg.inputs.get("Strength").default_value = 1.1;
  }
  const keyData = D.lights.new("WKey", "SUN");
  keyData.energy = 3.6;
  keyData.color = [1.0, 0.96, 0.90];
  const keyOb = D.objects.new("WKey", keyData);
  keyOb.rotation_euler = [0.75, 0.28, 0.95];
  C.scene.collection.objects.link(keyOb);

  const fillData = D.lights.new("WFill", "SUN");
  fillData.energy = 1.4;
  fillData.color = [0.70, 0.85, 1.0];
  const fillOb = D.objects.new("WFill", fillData);
  fillOb.rotation_euler = [1.15, -0.30, -2.05];
  C.scene.collection.objects.link(fillOb);

  const rimData = D.lights.new("WRim", "SUN");
  rimData.energy = 1.2;
  rimData.color = [0.85, 0.95, 1.0];
  const rimOb = D.objects.new("WRim", rimData);
  rimOb.rotation_euler = [0.55, 0.0, 3.0];
  C.scene.collection.objects.link(rimOb);

  // Side-3/4 view highlights Y-Z weapon silhouettes; front-3/4 view highlights -Y shield faces!
  const sheets = [
    {
      file: "sheet_axes_tools.png",
      cols: 4,
      items: [
        { name: "axe_flint",      loc: [1.35, -0.58, 0.32], tgt: [0, 0.06, 0.22] },
        { name: "axe_copper",     loc: [1.50, -0.65, 0.36], tgt: [0, 0.06, 0.24] },
        { name: "axe_aether",     loc: [1.68, -0.72, 0.42], tgt: [0, 0.06, 0.28] },
        { name: "axe_sunsteel",   loc: [1.82, -0.78, 0.44], tgt: [0, 0.06, 0.30] },
        { name: "pickaxe_flint",  loc: [1.35, -0.58, 0.32], tgt: [0, 0.02, 0.22] },
        { name: "pickaxe_aether", loc: [1.52, -0.64, 0.36], tgt: [0, 0.02, 0.26] },
        { name: "pickaxe_sunsteel", loc: [1.64, -0.68, 0.40], tgt: [0, 0.02, 0.28] },
        { name: "build_hammer",   loc: [1.02, -0.45, 0.24], tgt: [0, 0.0, 0.14] },
      ],
    },
    {
      file: "sheet_knives_spears_shields.png",
      cols: 4,
      items: [
        { name: "knife_flint",        loc: [0.68, -0.32, 0.16], tgt: [0, 0.0, 0.08] },
        { name: "knife_copper",       loc: [0.72, -0.32, 0.16], tgt: [0, 0.0, 0.10] },
        { name: "knife_aether",       loc: [0.78, -0.34, 0.18], tgt: [0, 0.0, 0.10] },
        { name: "knife_sunsteel",     loc: [0.84, -0.36, 0.20], tgt: [0, 0.02, 0.11] },
        { name: "spear_flint",        loc: [2.80, -1.05, 0.42], tgt: [0, 0.0, 0.24] },
        { name: "spear_copper",       loc: [2.95, -1.10, 0.44], tgt: [0, 0.0, 0.24] },
        { name: "spear_aether",       loc: [3.10, -1.15, 0.46], tgt: [0, 0.0, 0.26] },
        { name: "spear_sunsteel",     loc: [3.25, -1.20, 0.48], tgt: [0, 0.0, 0.28] },
        { name: "shield_wood_buckler", loc: [0.46, -1.08, 0.18], tgt: [0, 0.0, 0.0] },
        { name: "shield_copper_round", loc: [0.62, -1.42, 0.22], tgt: [0, 0.0, 0.0] },
        { name: "shield_frost_aegis",  loc: [0.74, -1.66, 0.22], tgt: [0, 0.0, -0.02] },
        { name: "shield_frost_aegis_back", src: "shield_frost_aegis", loc: [-0.66, 1.54, 0.24], tgt: [0, 0.0, -0.02] },
      ],
    },
  ];

  for (const sh of sheets) {
    const imgs = [];
    for (const it of sh.items) {
      const targetName = it.src ?? it.name;
      const fp = `${PREVIEW_DIR}/${it.name}.png`;
      await ba.render.frame({
        path: fp,
        isolate: [targetName, "WKey", "WFill", "WRim"],
        engine: "CYCLES",
        samples: 8,
        width: 384,
        height: 384,
        attach: "none",
        view: {
          location: it.loc,
          target: it.tgt,
          lens: 42,
        },
      });
      imgs.push(fp);
    }
    const sp = `${PREVIEW_DIR}/${sh.file}`;
    await ba.render.contact_sheet({
      path: sp,
      cols: sh.cols,
      tile_width: 384,
      tile_height: 384,
      label_position: "above",
      images: imgs,
    });
    previewPaths.push(sp);
  }
}

return { count: report.length, report, previewPaths };
