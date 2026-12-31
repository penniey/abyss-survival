// Builds all 20 Slime-Style-ready watertight .glb assets for Abyssal Vale via Baku v0.7.5.
// Run with:
//   BAKU_RUNTIME_DIR=/tmp/baku /home/antigravity/.local/bin/ba --session baku_props script \
//     /home/antigravity/abyss_survival/tools/baku/build_survival_props.js \
//     --root /home/antigravity/abyss_survival/assets/models/props \
//     --module_paths '["/home/antigravity/abyss_survival/tools/baku"]'
//
// Orientation contract:
//   Blender (+X right, +Y forward, +Z up) -> glTF / Godot (+X right, -Z forward, +Y up).
//   Standard Blender outward CCW winding everywhere (NO global .reverse()!).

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
  smoothstep,
} from "./lib.js";

const OUT_DIR = "/home/antigravity/abyss_survival/assets/models/props";
const PREVIEW_DIR = "/tmp/baku/scratch/props_previews";

// ---------------------------------------------------------------------------
// Shared Material Sets
// ---------------------------------------------------------------------------

function makeCommonMats() {
  return {
    woodDark:    makeMat("WoodDark",    PALETTE.woodDark,    { roughness: 0.84 }),
    woodBeam:    makeMat("WoodBeam",    PALETTE.woodBeam,    { roughness: 0.82 }),
    woodPlank:   makeMat("WoodPlank",   PALETTE.woodPlank,   { roughness: 0.80 }),
    woodLight:   makeMat("WoodLight",   PALETTE.woodLight,   { roughness: 0.78 }),
    woodAcacia:  makeMat("WoodAcacia",  PALETTE.woodAcacia,  { roughness: 0.80 }),
    woodChar:    makeMat("WoodChar",    PALETTE.woodChar,    { roughness: 0.90 }),
    woodGnarl:   makeMat("WoodGnarl",   PALETTE.woodGnarl,   { roughness: 0.82 }),
    bark:        makeMat("Bark",        PALETTE.bark,        { roughness: 0.86 }),
    stoneDark:   makeMat("StoneDark",   PALETTE.stoneDark,   { roughness: 0.90 }),
    stoneBase:   makeMat("StoneBase",   PALETTE.stoneBase,   { roughness: 0.88 }),
    stoneWarm:   makeMat("StoneWarm",   PALETTE.stoneWarm,   { roughness: 0.88 }),
    stoneTrim:   makeMat("StoneTrim",   PALETTE.stoneTrim,   { roughness: 0.86 }),
    mossSoft:    makeMat("MossSoft",    PALETTE.mossSoft,    { roughness: 0.88 }),
    clayOven:    makeMat("ClayOven",    PALETTE.clayOven,    { roughness: 0.86 }),
    clayRim:     makeMat("ClayRim",     PALETTE.clayRim,     { roughness: 0.84 }),
    iron:        makeMat("Iron",        PALETTE.iron,        { metallic: 0.86, roughness: 0.34 }),
    ironLight:   makeMat("IronLight",   PALETTE.ironLight,   { metallic: 0.88, roughness: 0.28 }),
    bronze:      makeMat("Bronze",      PALETTE.bronze,      { metallic: 0.88, roughness: 0.28 }),
    bronzeDark:  makeMat("BronzeDark",  PALETTE.bronzeDark,  { metallic: 0.82, roughness: 0.34 }),
    sunsteel:    makeMat("Sunsteel",    PALETTE.sunsteel,    { metallic: 0.88, roughness: 0.24 }),
    aetherSteel: makeMat("AetherSteel", PALETTE.aetherSteel, { metallic: 0.85, roughness: 0.26 }),
    hideTan:     makeMat("HideTan",     PALETTE.hideTan,     { roughness: 0.84 }),
    hideCream:   makeMat("HideCream",   PALETTE.hideCream,   { roughness: 0.82 }),
    leather:     makeMat("Leather",     PALETTE.leather,     { roughness: 0.78 }),
    clothCream:  makeMat("ClothCream",  PALETTE.clothCream,  { roughness: 0.86 }),
    clothMoss:   makeMat("ClothMoss",   PALETTE.clothMoss,   { roughness: 0.86 }),
    clothTeal:   makeMat("ClothTeal",   PALETTE.clothTeal,   { roughness: 0.84 }),
    parchment:   makeMat("Parchment",   PALETTE.parchment,   { roughness: 0.82 }),
    rope:        makeMat("Rope",        PALETTE.rope,        { roughness: 0.88 }),
    roast:       makeMat("Roast",       PALETTE.roast,       { roughness: 0.65 }),
    ash:         makeMat("Ash",         PALETTE.ash,         { roughness: 0.94 }),
    ember:       makeMat("Ember",       PALETTE.ember,       { roughness: 0.70, emission: PALETTE.ember, emissionStrength: 1.4 }),
    emberCore:   makeMat("EmberCore",   PALETTE.emberCore,   { roughness: 0.60, emission: PALETTE.emberCore, emissionStrength: 1.9 }),
    crystal:     makeMat("Crystal",     PALETTE.crystal,     { roughness: 0.22, emission: PALETTE.crystal, emissionStrength: 1.25 }),
  };
}

// Helper for glider handle harness & twin grip bars (shared ergonomic base under keel)
function addGliderHarness(mb, matFrame, matTrim, width = 0.24, dropZ = -0.22, leadY = 0.20) {
  // Shoulder harness saddle bar
  mb.addChamferBox([0.34, 0.26, 0.08], { pos: [0, 0.0, 0.01], bevel: 0.02, mat: matTrim, smooth: true });
  // Twin diagonal down-struts from keel to grip bar
  for (const s of [-1, 1]) {
    mb.addTube(
      [[s * 0.08, leadY * 0.45, 0.0], [s * width, leadY * 0.75, dropZ]],
      [0.020, 0.018],
      8,
      { mat: matFrame }
    );
    mb.addTube(
      [[s * 0.08, -0.18, 0.0], [s * width, leadY * 0.15, dropZ]],
      [0.018, 0.016],
      8,
      { mat: matFrame }
    );
    // Longitudinal grip handle
    mb.addTube(
      [[s * width, leadY + 0.12, dropZ], [s * width, leadY - 0.14, dropZ]],
      [0.022, 0.022],
      10,
      { mat: matTrim }
    );
    // Grip end ferrules
    mb.addSphere(0.026, 8, 6, { pos: [s * width, leadY + 0.12, dropZ], mat: matFrame });
    mb.addSphere(0.026, 8, 6, { pos: [s * width, leadY - 0.14, dropZ], mat: matFrame });
  }
  // Front cross control bar linking twin grips
  mb.addTube(
    [[-width, leadY + 0.09, dropZ], [0, leadY + 0.12, dropZ], [width, leadY + 0.09, dropZ]],
    [0.018, 0.021, 0.018],
    8,
    { mat: matFrame }
  );
}

// ===========================================================================
// 1. THREE SCULPTED ANIME GLIDERS (Named materials: Fabric, Trim, Frame)
// ===========================================================================

function buildGliderT1() {
  // Hide Wing Glider (~3.4 m span, curved scalloped cream hide wings, wooden spine & twin grip bars)
  const mats = [
    makeMat("Fabric", PALETTE.hideCream, { roughness: 0.80 }),
    makeMat("Trim",   PALETTE.hideTan,   { roughness: 0.78 }),
    makeMat("Frame",  PALETTE.woodBeam,  { roughness: 0.76 }),
  ];
  const M_FAB = 0, M_TRIM = 1, M_FRM = 2;
  const mb = new MeshBuilder();

  const spanHalf = 1.70;
  const wingEval = (u, v) => {
    const x = 0.04 + u * (spanHalf - 0.04);
    // Forward arched leading edge sweeping gently back toward tip
    const yLead = 0.44 + Math.sin(u * Math.PI * 0.65) * 0.12 - u * u * 0.50;
    // Broad root chord tapering gracefully with 3 crisp scalloped arcs along trailing edge
    const baseChord = lerp(1.06, 0.34, Math.pow(u, 0.92)) + Math.sin(u * Math.PI) * 0.10;
    const scallop = -0.14 * Math.abs(Math.sin(u * Math.PI * 3.0)) * Math.pow(v, 1.8) * (1 - 0.15 * u);
    const yTrail = yLead - baseChord - scallop;
    const y = lerp(yLead, yTrail, v);
    // Gull-wing dihedral arch lifting gracefully mid-span
    const zArch = 0.06 + Math.sin(u * Math.PI * 0.78) * 0.28 - u * u * 0.08;
    const camber = Math.sin(v * Math.PI) * 0.10 * (1 - 0.45 * u);
    const halfT = lerp(0.022, 0.011, u) * (0.55 + 0.45 * Math.sin(v * Math.PI));
    return { x, y, zTop: zArch + camber + halfT, zBot: zArch + camber - halfT };
  };

  for (const side of [-1, 1]) {
    mb.addAirfoilWing(side, 16, 6, wingEval, { mat: M_FAB });

    // Stitched leather leading-edge welt (Trim)
    const leadPts = [];
    const leadR = [];
    for (let i = 0; i <= 14; i++) {
      const u = i / 14;
      const s = wingEval(u, 0.01);
      leadPts.push([side * s.x, s.y + 0.015, (s.zTop + s.zBot) * 0.5]);
      leadR.push(lerp(0.036, 0.018, u));
    }
    mb.addTube(leadPts, leadR, 8, { mat: M_TRIM });

    // Sculpted wooden leading-edge spar tucked cleanly along the front (Frame)
    const sparPts = leadPts.map(p => [p[0], p[1] + 0.024, p[2] - 0.008]);
    mb.addTube(sparPts, leadR.map(r => r * 0.78), 8, { mat: M_FRM });

    // Scalloped trailing-edge hide welt (Trim)
    const trailPts = [];
    const trailR = [];
    for (let i = 0; i <= 18; i++) {
      const u = i / 18;
      const s = wingEval(u, 0.99);
      trailPts.push([side * s.x, s.y, (s.zTop + s.zBot) * 0.5]);
      trailR.push(lerp(0.024, 0.012, u));
    }
    mb.addTube(trailPts, trailR, 6, { mat: M_TRIM });

    // 3 radial wooden wing ribs curving from spine to each scallop point
    for (const uTip of [0.33, 0.66, 0.97]) {
      const ribPts = [];
      const ribR = [];
      for (let k = 0; k <= 6; k++) {
        const t = k / 6;
        const u = lerp(0.04, uTip, t);
        const v = lerp(0.08, 0.98, t);
        const s = wingEval(u, v);
        ribPts.push([side * s.x, s.y, s.zBot - 0.010]);
        ribR.push(lerp(0.022, 0.011, t));
      }
      mb.addTube(ribPts, ribR, 6, { mat: M_FRM });
    }

    // Leather reinforcement gusset tab at wing root shoulder
    mb.addChamferBox([0.24, 0.36, 0.06], { pos: [side * 0.16, 0.20, 0.10], rot: [0, side * -6, side * 12], bevel: 0.018, mat: M_TRIM, smooth: true });
    // Wingtip wood ferrule cap
    const tip = wingEval(1.0, 0.05);
    mb.addSphere(0.032, 8, 6, { pos: [side * tip.x, tip.y, (tip.zTop + tip.zBot) * 0.5], mat: M_FRM });
  }

  // Central carved wooden keel spine (forward nose at +Y!)
  const spinePts = sampleCatmullRom([
    [0, -0.78, 0.04], [0, -0.35, 0.07], [0, 0.10, 0.08], [0, 0.52, 0.07], [0, 0.64, 0.04],
  ], 5);
  const spineR = spinePts.map((_, i) => {
    const t = i / (spinePts.length - 1);
    return t > 0.85 ? lerp(0.048, 0.018, (t - 0.85) / 0.15) : lerp(0.028, 0.056, Math.sin(t * Math.PI * 0.72));
  });
  mb.addTube(spinePts, spineR, 10, { mat: M_FRM });

  // Lashings along spine
  addLashingRing(mb, [0, 0.36, 0.08], [0, 1, 0], 0.062, 0.015, M_TRIM);
  addLashingRing(mb, [0, 0.12, 0.08], [0, 1, 0], 0.064, 0.014, M_TRIM);
  addLashingRing(mb, [0, -0.22, 0.07], [0, 1, 0], 0.054, 0.013, M_TRIM);

  // Compact vertical tail stabilizer fin
  const finPoly = [[-0.01, -0.36], [-0.01, -0.76], [0.22, -0.82], [0.06, -0.44]];
  mb.addExtrudePoly(finPoly.map(([z, y]) => [y, z]), -0.022, 0.022, { rot: [90, 0, 90], pos: [0, 0, 0.06], bevel: 0.008, mat: M_FAB, smooth: true });
  mb.addTube([[0, -0.36, 0.06], [0, -0.78, 0.28]], [0.018, 0.012], 6, { mat: M_TRIM });

  addGliderHarness(mb, M_FRM, M_TRIM, 0.24, -0.22, 0.20);
  return { name: "glider_t1", mb, mats };
}

function buildGliderT2() {
  // Spore Membrane Glider (~4.0 m span, sweeping crescent jade/leaf wings, forked ribs)
  const mats = [
    makeMat("Fabric", PALETTE.sporeFabric, { reuse: false, roughness: 0.48, emission: PALETTE.sporeFabric, emissionStrength: 0.28 }),
    makeMat("Trim",   PALETTE.sporeTrim,   { reuse: false, roughness: 0.58 }),
    makeMat("Frame",  PALETTE.woodGnarl,   { reuse: false, roughness: 0.78 }),
  ];
  const M_FAB = 0, M_TRIM = 1, M_FRM = 2;
  const mb = new MeshBuilder();

  const spanHalf = 2.00;
  const wingEval = (u, v) => {
    const x = 0.04 + u * (spanHalf - 0.04);
    // Graceful forward-arching crescent sweeping sharply back into leaf tips
    const yLead = 0.42 + Math.sin(u * Math.PI * 0.76) * 0.34 - Math.pow(u, 2.0) * 0.88;
    const baseChord = lerp(0.98, 0.14, Math.pow(u, 1.35)) + Math.sin(u * Math.PI * 0.85) * 0.28;
    // Smooth crescent twin-lobe botanical trailing cutout
    const lobe = 0.18 * Math.sin(u * Math.PI * 2.0) * v * v * (1 - 0.3 * u);
    const yTrail = yLead - baseChord + lobe;
    const y = lerp(yLead, yTrail, v);
    // Sweeping organic dihedral + gentle upturned crescent wingtips
    const zArch = 0.06 + Math.sin(u * Math.PI * 0.90) * 0.32 + Math.pow(u, 3.0) * 0.14;
    const camber = Math.sin(v * Math.PI) * 0.11 * (1 - 0.40 * u);
    const halfT = lerp(0.020, 0.010, u) * (0.5 + 0.5 * Math.sin(v * Math.PI));
    return { x, y, zTop: zArch + camber + halfT, zBot: zArch + camber - halfT };
  };

  for (const side of [-1, 1]) {
    mb.addAirfoilWing(side, 18, 6, wingEval, { mat: M_FAB });

    // Organic leading-edge gnarlwood crescent spar (Frame)
    const leadPts = [];
    const leadR = [];
    for (let i = 0; i <= 16; i++) {
      const u = i / 16;
      const s = wingEval(u, 0.0);
      leadPts.push([side * s.x, s.y + 0.02, (s.zTop + s.zBot) * 0.5]);
      leadR.push(lerp(0.038, 0.014, u));
    }
    mb.addTube(leadPts, leadR, 8, { mat: M_FRM });

    // Moss-teal outer membrane piping (Trim)
    const trailPts = [];
    const trailR = [];
    for (let i = 0; i <= 20; i++) {
      const u = i / 20;
      const s = wingEval(u, 1.0);
      trailPts.push([side * s.x, s.y, (s.zTop + s.zBot) * 0.5]);
      trailR.push(lerp(0.022, 0.010, u));
    }
    mb.addTube(trailPts, trailR, 6, { mat: M_TRIM });

    // Forked Y-ribs branching symmetrically outward like fungal leaf veins!
    const forkRoots = [
      { root: [0.06, 0.18], mid: [0.40, 0.36], a: [0.76, 0.24], b: [0.70, 0.88] },
      { root: [0.06, 0.42], mid: [0.28, 0.64], a: [0.46, 0.90], b: [0.22, 0.94] },
    ];
    for (const fk of forkRoots) {
      const r0 = wingEval(fk.root[0], fk.root[1]);
      const rm = wingEval(fk.mid[0], fk.mid[1]);
      const ra = wingEval(fk.a[0], fk.a[1]);
      const rb = wingEval(fk.b[0], fk.b[1]);
      const stem = sampleCatmullRom([
        [side * r0.x, r0.y, r0.zTop + 0.008],
        [side * rm.x, rm.y, rm.zTop + 0.006],
      ], 4);
      mb.addTube(stem, stem.map((_, i) => lerp(0.026, 0.019, i / stem.length)), 6, { mat: M_FRM });
      for (const end of [ra, rb]) {
        const br = sampleCatmullRom([
          [side * rm.x, rm.y, rm.zTop + 0.006],
          [side * lerp(rm.x, end.x, 0.52), lerp(rm.y, end.y, 0.52) + 0.02, lerp(rm.zTop, end.zTop, 0.5) + 0.008],
          [side * end.x, end.y, end.zTop + 0.004],
        ], 4);
        mb.addTube(br, br.map((_, i) => lerp(0.019, 0.011, i / br.length)), 6, { mat: M_TRIM });
      }
    }

    // Swept inner tail-leaf lobe (crescent swallow-tail silhouette!)
    const tailEval = (u, v) => {
      const x = 0.05 + u * 0.42;
      const yLead = -0.34 - u * 0.14;
      const len = lerp(0.56, 0.22, u) * Math.sin((1 - u * 0.5) * Math.PI * 0.65);
      const y = yLead - v * len;
      const z = 0.08 + u * 0.08 - v * 0.06;
      const halfT = lerp(0.016, 0.009, v);
      return { x, y, zTop: z + halfT, zBot: z - halfT };
    };
    mb.addAirfoilWing(side, 7, 4, tailEval, { mat: M_FAB });
    mb.addTube(
      [[side * 0.08, -0.34, 0.08], [side * 0.30, -0.66, 0.08], [side * 0.42, -0.86, 0.06]],
      [0.018, 0.014, 0.009],
      6,
      { mat: M_TRIM }
    );

    // Botanical spore-pod shoulder cuff
    mb.addSphere(0.095, 10, 8, { pos: [side * 0.14, 0.32, 0.10], scale: [1.1, 1.8, 0.68], mat: M_TRIM });
  }

  // Bowed organic gnarlwood spine with curled prow
  const spinePts = sampleCatmullRom([
    [0, -0.68, 0.04], [0, -0.25, 0.08], [0, 0.16, 0.10], [0, 0.56, 0.09], [0, 0.78, 0.17],
  ], 5);
  mb.addTube(spinePts, spinePts.map((_, i) => lerp(0.024, 0.056, Math.sin((i / (spinePts.length - 1)) * Math.PI * 0.8))), 10, { mat: M_FRM });
  // Glowing spore bud nose finial
  mb.addSphere(0.045, 10, 8, { pos: [0, 0.79, 0.19], mat: M_FAB });

  addGliderHarness(mb, M_FRM, M_TRIM, 0.24, -0.22, 0.20);
  return { name: "glider_t2", mb, mats };
}

function buildGliderT3() {
  // Gilded Sunwing Glider (~4.5 m span, dramatic swept eagle-manta golden-ivory wings w/ twin tail fins)
  const mats = [
    makeMat("Fabric", PALETTE.sunFabric, { reuse: false, roughness: 0.38, emission: [0.90, 0.74, 0.38], emissionStrength: 0.16 }),
    makeMat("Trim",   PALETTE.sunTrim,   { reuse: false, metallic: 0.88, roughness: 0.24 }),
    makeMat("Frame",  PALETTE.sunFrame,  { reuse: false, metallic: 0.74, roughness: 0.30 }),
  ];
  const M_FAB = 0, M_TRIM = 1, M_FRM = 2;
  const mb = new MeshBuilder();

  const spanHalf = 2.25;
  const wingEval = (u, v) => {
    const x = 0.05 + u * (spanHalf - 0.05);
    // Bold forward-swept eagle-manta shoulder sweeping sharply back to soaring winglets
    const yLead = 0.48 + Math.sin(u * Math.PI * 0.68) * 0.36 - Math.pow(u, 1.65) * 1.18;
    const baseChord = lerp(1.04, 0.18, Math.pow(u, 1.18)) + Math.sin(u * Math.PI) * 0.24;
    // Layered subtle eagle-feather trailing notches
    const notch = -0.10 * Math.abs(Math.sin(u * Math.PI * 4.0)) * Math.pow(v, 2.0) * smoothstep(0.2, 0.9, u);
    const yTrail = yLead - baseChord + notch;
    const y = lerp(yLead, yTrail, v);
    // Dramatic soaring wing arch + upturned aerodynamic winglets at tip!
    const zArch = 0.06 + Math.sin(u * Math.PI * 0.82) * 0.34 + Math.pow(u, 4.0) * 0.28;
    const camber = Math.sin(v * Math.PI) * 0.12 * (1 - 0.42 * u);
    const halfT = lerp(0.024, 0.011, u) * (0.5 + 0.5 * Math.sin(v * Math.PI));
    return { x, y, zTop: zArch + camber + halfT, zBot: zArch + camber - halfT };
  };

  for (const side of [-1, 1]) {
    mb.addAirfoilWing(side, 20, 6, wingEval, { mat: M_FAB });

    // Razor-swept gilded leading-edge blade trim
    const leadPts = [];
    const leadR = [];
    for (let i = 0; i <= 18; i++) {
      const u = i / 18;
      const s = wingEval(u, 0.0);
      leadPts.push([side * s.x, s.y + 0.022, (s.zTop + s.zBot) * 0.5 + 0.004]);
      leadR.push(lerp(0.046, 0.016, u));
    }
    mb.addTube(leadPts, leadR, 8, { mat: M_TRIM, ellipX: 0.72, ellipY: 1.25 });

    // Primary sunsteel structural spar beneath leading edge
    mb.addTube(leadPts.map(p => [p[0], p[1] - 0.03, p[2] - 0.024]), leadR.map(r => r * 0.65), 8, { mat: M_FRM });

    // Sculpted gilded shoulder armor chevron
    const chev = sampleCatmullRom([
      [side * 0.12, 0.46, 0.15],
      [side * 0.56, 0.54, 0.29],
      [side * 0.94, 0.28, 0.35],
      [side * 0.60, 0.08, 0.31],
      [side * 0.16, -0.10, 0.17],
    ], 4);
    mb.addTube(chev, chev.map((_, i) => lerp(0.036, 0.020, Math.abs(i / chev.length - 0.5))), 6, { mat: M_TRIM });

    // 4 sculpted flush gilded feather ribs arcing gracefully along the wing chord to trailing scallops
    for (const [u0, u1] of [[0.22, 0.34], [0.40, 0.55], [0.58, 0.74], [0.76, 0.94]]) {
      const p0 = wingEval(u0, 0.14);
      const pm = wingEval(lerp(u0, u1, 0.52), 0.55);
      const p1 = wingEval(u1, 0.98);
      const ribPts = sampleCatmullRom([
        [side * p0.x, p0.y, (p0.zTop + p0.zBot) * 0.5 + 0.012],
        [side * pm.x, pm.y, (pm.zTop + pm.zBot) * 0.5 + 0.010],
        [side * p1.x, p1.y, (p1.zTop + p1.zBot) * 0.5 + 0.004],
      ], 4);
      mb.addTube(ribPts, ribPts.map((_, i) => lerp(0.022, 0.011, i / (ribPts.length - 1))), 6, { mat: M_TRIM });
    }

    // Trailing gilded edge ribbon
    const trPts = [];
    for (let i = 0; i <= 18; i++) {
      const s = wingEval(i / 18, 0.99);
      trPts.push([side * s.x, s.y, (s.zTop + s.zBot) * 0.5]);
    }
    mb.addTube(trPts, trPts.map((_, i) => lerp(0.024, 0.013, i / 18)), 6, { mat: M_TRIM });

    // Dramatic TWIN swept tail fins (V-tail eagle-manta!)
    const finEval = (u, v) => {
      const x = 0.08 + u * 0.52;
      const yLead = -0.34 - u * 0.48;
      const chord = lerp(0.56, 0.16, u);
      const y = yLead - v * chord;
      const z = 0.10 + u * 0.24 + v * 0.02;
      const halfT = lerp(0.018, 0.009, u);
      return { x, y, zTop: z + halfT, zBot: z - halfT };
    };
    mb.addAirfoilWing(side, 9, 4, finEval, { mat: M_FAB });
    const fLead = [];
    const fTrail = [];
    for (let i = 0; i <= 8; i++) {
      const sL = finEval(i / 8, 0.0);
      const sT = finEval(i / 8, 1.0);
      fLead.push([side * sL.x, sL.y, (sL.zTop + sL.zBot) * 0.5]);
      fTrail.push([side * sT.x, sT.y, (sT.zTop + sT.zBot) * 0.5]);
    }
    mb.addTube(fLead, fLead.map((_, i) => lerp(0.026, 0.012, i / 8)), 6, { mat: M_TRIM });
    mb.addTube(fTrail, fTrail.map((_, i) => lerp(0.016, 0.008, i / 8)), 6, { mat: M_FRM });
  }

  // Sleek tapered aerodynamic fuselage keel + ornate sun-crest prow
  const keelPts = sampleCatmullRom([
    [0, -0.78, 0.06], [0, -0.25, 0.10], [0, 0.22, 0.12], [0, 0.66, 0.10], [0, 0.90, 0.06],
  ], 5);
  mb.addTube(keelPts, keelPts.map((_, i) => {
    const t = i / (keelPts.length - 1);
    return t > 0.8 ? lerp(0.062, 0.016, (t - 0.8) / 0.2) : lerp(0.028, 0.072, Math.sin(t * Math.PI * 0.72));
  }), 12, { mat: M_FRM, ellipX: 0.92, ellipY: 1.05 });

  // Sun-crest dorsal spine blade & nose diamond
  mb.addChamferBox([0.07, 0.86, 0.10], { pos: [0, 0.12, 0.17], rot: [-4, 0, 0], bevel: 0.022, mat: M_TRIM });
  mb.addSphere(0.075, 10, 8, { pos: [0, 0.58, 0.16], scale: [1.1, 1.5, 0.62], mat: M_TRIM });

  addGliderHarness(mb, M_FRM, M_TRIM, 0.26, -0.24, 0.22);
  return { name: "glider_t3", mb, mats };
}

// ===========================================================================
// 2. CORE CRAFTING STATIONS & BASE FURNITURE (10)
// ===========================================================================

function buildWorkbench(m) {
  // 1.90 x 1.00 x 1.05 m (front facing -Y, back tool rail at +Y)
  const mats = [m.woodDark, m.woodPlank, m.woodLight, m.bark, m.iron, m.bronze, m.parchment, m.leather];
  const [DK, PL, LT, BK, IR, BR, PA, LE] = [0, 1, 2, 3, 4, 5, 6, 7];
  const mb = new MeshBuilder();

  // 4 sturdy chamfered timber legs + foot pads
  for (const sx of [-0.76, 0.76]) {
    for (const sy of [-0.34, 0.34]) {
      mb.addChamferBox([0.16, 0.16, 0.07], { pos: [sx, sy, 0], anchor: "bottom", bevel: 0.016, mat: DK });
      mb.addChamferBox([0.13, 0.13, 0.76], { pos: [sx, sy, 0.05], anchor: "bottom", bevel: 0.016, mat: BK });
    }
    // Side tie stretchers
    mb.addChamferBox([0.10, 0.64, 0.09], { pos: [sx, 0, 0.22], anchor: "bottom", bevel: 0.012, mat: DK });
  }
  // Lower shelf planks
  mb.addChamferBox([1.58, 0.09, 0.10], { pos: [0, -0.30, 0.22], anchor: "bottom", bevel: 0.012, mat: DK });
  mb.addChamferBox([1.58, 0.09, 0.10], { pos: [0, 0.30, 0.22], anchor: "bottom", bevel: 0.012, mat: DK });
  for (let i = 0; i < 3; i++) {
    mb.addChamferBox([1.56, 0.19, 0.05], { pos: [0, -0.20 + i * 0.20, 0.29], anchor: "bottom", bevel: 0.010, mat: i === 1 ? LT : PL });
  }
  // Stacked timber billets under bench
  mb.addCylinder(0.055, 0.055, 0.38, 10, { pos: [-0.46, 0.06, 0.39], rot: [0, 90, 8], mat: BK });
  mb.addCylinder(0.050, 0.050, 0.36, 10, { pos: [-0.44, -0.06, 0.39], rot: [0, 90, -5], mat: PL });
  mb.addCylinder(0.048, 0.048, 0.34, 10, { pos: [-0.45, 0.0, 0.47], rot: [0, 90, 3], mat: LT });
  // Small iron-banded rivet box
  mb.addChamferBox([0.32, 0.24, 0.16], { pos: [0.42, 0.02, 0.34], anchor: "bottom", bevel: 0.014, mat: DK });
  mb.addChamferBox([0.34, 0.26, 0.03], { pos: [0.42, 0.02, 0.43], anchor: "bottom", bevel: 0.006, mat: IR });

  // Thick apron frame beneath tabletop
  mb.addChamferBox([1.68, 0.80, 0.10], { pos: [0, 0, 0.70], anchor: "bottom", bevel: 0.012, mat: DK });
  // 5 beveled tabletop planks!
  for (let i = 0; i < 5; i++) {
    mb.addChamferBox([1.88, 0.184, 0.095], { pos: [0, -0.376 + i * 0.188, 0.79], anchor: "bottom", bevel: 0.014, mat: i % 2 === 0 ? PL : LT });
  }

  // Back tool rail (+Y) with carved finials & shelf
  mb.addChamferBox([1.86, 0.09, 0.22], { pos: [0, 0.42, 0.84], anchor: "bottom", bevel: 0.014, mat: DK });
  mb.addChamferBox([1.72, 0.13, 0.05], { pos: [0, 0.36, 0.99], anchor: "bottom", bevel: 0.009, mat: PL });
  for (const sx of [-0.88, 0.88]) {
    mb.addChamferBox([0.11, 0.11, 0.26], { pos: [sx, 0.42, 0.84], anchor: "bottom", bevel: 0.014, mat: BK });
  }
  // Leather tool strap + small chisel silhouettes on back rail
  mb.addChamferBox([0.56, 0.03, 0.05], { pos: [0.32, 0.365, 0.94], anchor: "bottom", bevel: 0.006, mat: LE });
  for (let i = 0; i < 3; i++) {
    mb.addChamferBox([0.04, 0.03, 0.14], { pos: [0.16 + i * 0.15, 0.365, 0.92], anchor: "bottom", bevel: 0.006, mat: i === 1 ? IR : BR });
  }

  // Front-right carpenter's vise (-Y)
  mb.addChamferBox([0.36, 0.12, 0.16], { pos: [0.60, -0.51, 0.74], anchor: "bottom", bevel: 0.016, mat: DK });
  mb.addCylinder(0.030, 0.030, 0.22, 10, { pos: [0.60, -0.50, 0.81], rot: [90, 0, 0], mat: IR });
  mb.addCylinder(0.016, 0.016, 0.28, 8, { pos: [0.60, -0.59, 0.81], rot: [0, 90, 22], mat: BR });
  mb.addSphere(0.024, 8, 6, { pos: [0.47, -0.54, 0.81], mat: DK });
  mb.addSphere(0.024, 8, 6, { pos: [0.73, -0.64, 0.81], mat: DK });

  // Sculpted wooden mallet on tabletop
  mb.addCylinder(0.022, 0.026, 0.36, 8, { pos: [-0.46, -0.10, 0.905], rot: [0, 90, 28], mat: LT });
  mb.addCylinder(0.056, 0.056, 0.18, 10, { pos: [-0.62, -0.18, 0.925], rot: [90, 0, 28], mat: DK, bevel: 0.012 });

  // Rolled parchment blueprint tied with leather cord + ink/compass cup
  mb.addCylinder(0.044, 0.044, 0.44, 12, { pos: [0.22, 0.06, 0.928], rot: [0, 90, -16], mat: PA });
  mb.addCylinder(0.048, 0.048, 0.035, 12, { pos: [0.10, 0.095, 0.928], rot: [0, 90, -16], mat: LE });
  mb.addCylinder(0.048, 0.048, 0.035, 12, { pos: [0.34, 0.025, 0.928], rot: [0, 90, -16], mat: LE });
  // Partly unrolled flat sheet
  mb.addChamferBox([0.36, 0.28, 0.012], { pos: [0.24, -0.12, 0.888], rot: [0, 0, -16], anchor: "bottom", bevel: 0.003, mat: PA });
  // Brass inkpot / compass
  mb.addCylinder(0.048, 0.040, 0.075, 10, { pos: [0.64, 0.12, 0.885], anchor: "bottom", bevel: 0.008, mat: BR });

  return { name: "workbench", mb, mats };
}

function buildForge(m) {
  // 1.90 x 1.25 x 2.10 m (stone hearth front -Y, bellows chimney hood +Y, anvil horn & ingot trough)
  const mats = [m.stoneDark, m.stoneBase, m.stoneTrim, m.woodDark, m.woodPlank, m.hideTan, m.iron, m.bronze, m.ember, m.emberCore];
  const [SD, SB, ST, WD, WP, HT, IR, BR, EM, EC] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9];
  const mb = new MeshBuilder();

  // Broad stepped hearth plinth (left/center hearth mass)
  mb.addChamferBox([1.22, 1.06, 0.18], { pos: [-0.28, 0.04, 0], anchor: "bottom", bevel: 0.024, mat: SD });
  mb.addChamferBox([1.14, 0.98, 0.70], { pos: [-0.28, 0.04, 0.16], anchor: "bottom", bevel: 0.026, mat: SB });
  // Hearth stone table lip with forged iron trim rail
  mb.addChamferBox([1.26, 1.08, 0.12], { pos: [-0.28, 0.04, 0.84], anchor: "bottom", bevel: 0.020, mat: ST });
  mb.addChamferBox([1.28, 0.05, 0.05], { pos: [-0.28, -0.49, 0.94], anchor: "bottom", bevel: 0.008, mat: IR });
  mb.addChamferBox([0.05, 1.08, 0.05], { pos: [-0.89, 0.04, 0.94], anchor: "bottom", bevel: 0.008, mat: IR });

  // Recessed arched ash-pit glow on front face (-Y)
  for (let i = 0; i < 5; i++) {
    const a0 = Math.PI * (0.1 + i * 0.16);
    const a1 = a0 + Math.PI * 0.16;
    mb.addArchVoussoir(0.22, 0.34, 0.14, a0, a1, { cx: -0.28, cz: 0.30, pos: [0, -0.46, 0], bevel: 0.012, mat: i % 2 === 0 ? ST : SB });
  }
  mb.addChamferBox([0.40, 0.12, 0.24], { pos: [-0.28, -0.42, 0.22], anchor: "bottom", bevel: 0.014, mat: EM });

  // Glowing recessed coal & ember hearth bed with iron curb & chunky charred coal stones
  mb.addChamferBox([0.82, 0.56, 0.08], { pos: [-0.28, -0.02, 0.94], anchor: "bottom", bevel: 0.014, mat: SD });
  mb.addCylinder(0.32, 0.25, 0.07, 12, { pos: [-0.28, -0.02, 0.99], anchor: "bottom", mat: EM });
  mb.addSphere(0.14, 10, 6, { pos: [-0.28, -0.02, 1.04], scale: [1.2, 1.0, 0.45], mat: EC });
  for (const [ox, oy, r] of [[-0.22, -0.10, 0.075], [0.20, -0.12, 0.07], [-0.14, 0.14, 0.08], [0.16, 0.12, 0.07], [0.02, -0.18, 0.065]]) {
    mb.addSphere(r, 8, 6, { pos: [-0.28 + ox, -0.02 + oy, 1.05], scale: [1.25, 0.95, 0.72], mat: SD });
  }

  // Towering stone chimney hood at back (+Y) rising to 2.10 m
  mb.addChamferBox([1.02, 0.42, 0.56], { pos: [-0.28, 0.34, 0.94], anchor: "bottom", bevel: 0.022, mat: SB });
  mb.addLoft([
    [[-0.78, 0.16, 1.46], [0.22, 0.16, 1.46], [0.22, 0.56, 1.46], [-0.78, 0.56, 1.46]],
    [[-0.58, 0.24, 1.84], [0.02, 0.24, 1.84], [0.02, 0.56, 1.84], [-0.58, 0.56, 1.84]],
    [[-0.52, 0.26, 2.02], [-0.04, 0.26, 2.02], [-0.04, 0.55, 2.02], [-0.52, 0.55, 2.02]],
  ], { capStart: true, capEnd: true, smooth: false, mat: SB });
  // Cornice chimney crown cap
  mb.addChamferBox([0.58, 0.38, 0.09], { pos: [-0.28, 0.405, 2.01], anchor: "bottom", bevel: 0.016, mat: ST });
  // Forged iron hood collar band
  mb.addChamferBox([0.92, 0.44, 0.06], { pos: [-0.28, 0.34, 1.44], anchor: "bottom", bevel: 0.008, mat: IR });

  // Accordion leather bellows mounted at left rear angled into hearth
  mb.addChamferBox([0.38, 0.28, 0.06], { pos: [-0.72, 0.30, 1.00], rot: [0, 14, -18], anchor: "bottom", bevel: 0.010, mat: WP });
  mb.addChamferBox([0.32, 0.24, 0.16], { pos: [-0.70, 0.29, 1.06], rot: [0, 22, -18], anchor: "bottom", bevel: 0.018, mat: HT });
  mb.addChamferBox([0.40, 0.28, 0.06], { pos: [-0.68, 0.28, 1.19], rot: [0, 30, -18], anchor: "bottom", bevel: 0.010, mat: WP });
  mb.addTube([[-0.55, 0.24, 1.08], [-0.40, 0.14, 1.06]], [0.046, 0.028], 8, { mat: BR });

  // Right side: Anvil horn on timber stump!
  mb.addCylinder(0.24, 0.21, 0.46, 12, { pos: [0.64, -0.22, 0], anchor: "bottom", bevel: 0.018, mat: WD });
  mb.addCylinder(0.235, 0.235, 0.04, 12, { pos: [0.64, -0.22, 0.34], anchor: "bottom", mat: IR });
  mb.addChamferBox([0.32, 0.22, 0.09], { pos: [0.64, -0.22, 0.45], anchor: "bottom", bevel: 0.014, mat: IR });
  mb.addChamferBox([0.20, 0.16, 0.15], { pos: [0.64, -0.22, 0.53], anchor: "bottom", bevel: 0.014, mat: IR });
  mb.addChamferBox([0.42, 0.18, 0.11], { pos: [0.60, -0.22, 0.66], anchor: "bottom", bevel: 0.014, mat: IR });
  // Tapered anvil horn pointing outward (+X)
  mb.addLoft([
    [[0.80, -0.30, 0.67], [0.80, -0.14, 0.67], [0.80, -0.14, 0.76], [0.80, -0.30, 0.76]],
    [[0.94, -0.26, 0.70], [0.94, -0.18, 0.70], [0.94, -0.18, 0.75], [0.94, -0.26, 0.75]],
    [[1.02, -0.23, 0.725], [1.02, -0.21, 0.725], [1.02, -0.21, 0.745], [1.02, -0.23, 0.745]],
  ], { capStart: true, capEnd: true, smooth: true, mat: IR });

  // Ingot trough behind anvil (+X, +Y)
  mb.addChamferBox([0.46, 0.42, 0.34], { pos: [0.62, 0.28, 0], anchor: "bottom", bevel: 0.016, mat: WD });
  mb.addChamferBox([0.38, 0.34, 0.05], { pos: [0.62, 0.28, 0.31], anchor: "bottom", bevel: 0.008, mat: IR });
  // Pair of bronze ingots stacked beside trough
  mb.addChamferBox([0.18, 0.08, 0.06], { pos: [0.54, 0.28, 0.35], rot: [0, 0, 12], anchor: "bottom", bevel: 0.010, mat: BR });
  mb.addChamferBox([0.18, 0.08, 0.06], { pos: [0.69, 0.26, 0.35], rot: [0, 0, -8], anchor: "bottom", bevel: 0.010, mat: BR });

  return { name: "forge", mb, mats };
}

function buildSmelter(m) {
  // 2.00 x 1.75 x 2.75 m (beehive clay-stone furnace dome, arched ore door -Y, top flue, ingot trough)
  const mats = [m.stoneDark, m.stoneBase, m.stoneTrim, m.clayOven, m.clayRim, m.iron, m.bronze, m.ember, m.emberCore];
  const [SD, SB, ST, CO, CR, IR, BR, EM, EC] = [0, 1, 2, 3, 4, 5, 6, 7, 8];
  const mb = new MeshBuilder();

  // Heavy octagonal stepped stone foundation plinth
  mb.addCylinder(0.96, 0.90, 0.20, 10, { pos: [0, 0.04, 0], anchor: "bottom", bevel: 0.025, mat: SD });
  mb.addCylinder(0.86, 0.80, 0.16, 10, { pos: [0, 0.04, 0.18], anchor: "bottom", bevel: 0.020, mat: ST });

  // Smooth beehive clay-stone furnace dome (addLathe!)
  const domeProfile = [
    [0.0, 0.32],
    [0.74, 0.32],
    [0.78, 0.62],
    [0.74, 1.02],
    [0.64, 1.40],
    [0.48, 1.76],
    [0.34, 2.06],
    [0.27, 2.30],
    [0.32, 2.66],
    [0.28, 2.74],
    [0.19, 2.74],
    [0.18, 2.48],
    [0.0, 2.46],
  ];
  mb.addLathe(domeProfile, 18, { pos: [0, 0.04, 0], mat: CO, smooth: true });

  // Flared stone flue crown rim
  mb.addCylinder(0.35, 0.39, 0.12, 14, { pos: [0, 0.04, 2.62], anchor: "bottom", bevel: 0.018, mat: ST });

  // Forged iron reinforcing bands with bronze rivet bosses
  for (const [z, r] of [[0.78, 0.785], [1.42, 0.655], [2.04, 0.365]]) {
    mb.addCylinder(r, r * 0.985, 0.085, 18, { pos: [0, 0.04, z], anchor: "bottom", bevel: 0.012, mat: IR });
    for (let i = 0; i < 6; i++) {
      const a = (i / 6) * Math.PI * 2 + 0.2;
      mb.addSphere(0.026, 8, 6, { pos: [Math.cos(a) * (r + 0.008), 0.04 + Math.sin(a) * (r + 0.008), z + 0.042], mat: BR });
    }
  }

  // Projecting arched ore door facing -Y with 7 sculpted voussoirs
  mb.addChamferBox([0.74, 0.44, 0.56], { pos: [0, -0.58, 0.30], anchor: "bottom", bevel: 0.022, mat: SB });
  for (let i = 0; i < 7; i++) {
    const a0 = Math.PI * (0.04 + i * 0.131);
    const a1 = a0 + Math.PI * 0.131;
    mb.addArchVoussoir(0.24, 0.38, 0.20, a0, a1, { cx: 0, cz: 0.58, pos: [0, -0.74, 0], bevel: 0.012, mat: i % 2 === 0 ? ST : CR });
  }
  // Glowing recessed firebox core + iron grate bars
  mb.addChamferBox([0.44, 0.16, 0.38], { pos: [0, -0.72, 0.34], anchor: "bottom", bevel: 0.018, mat: EM });
  mb.addSphere(0.18, 10, 6, { pos: [0, -0.74, 0.48], scale: [1.0, 0.55, 0.85], mat: EC });
  for (const gx of [-0.12, 0.0, 0.12]) {
    mb.addCylinder(0.016, 0.016, 0.40, 6, { pos: [gx, -0.80, 0.34], anchor: "bottom", mat: IR });
  }

  // Side slag / ingot pour trough (+X)
  mb.addChamferBox([0.48, 0.28, 0.10], { pos: [0.74, -0.10, 0.54], rot: [0, 14, -10], anchor: "bottom", bevel: 0.014, mat: IR });
  mb.addChamferBox([0.36, 0.32, 0.22], { pos: [0.80, -0.12, 0.18], anchor: "bottom", bevel: 0.018, mat: SD });
  mb.addChamferBox([0.20, 0.10, 0.06], { pos: [0.80, -0.12, 0.39], anchor: "bottom", bevel: 0.010, mat: BR });
  // Small bronze ore pile beside plinth (-X)
  mb.addSphere(0.14, 8, 6, { pos: [-0.74, -0.34, 0.24], scale: [1.1, 0.9, 0.72], mat: BR });
  mb.addSphere(0.11, 8, 6, { pos: [-0.62, -0.46, 0.22], scale: [1.0, 1.1, 0.68], mat: SB });

  return { name: "smelter", mb, mats };
}

function buildKiln(m) {
  // 1.80 x 1.80 x 2.20 m (domed charcoal oven w/ stacked wood mouth -Y)
  const mats = [m.stoneDark, m.stoneBase, m.stoneTrim, m.clayOven, m.woodPlank, m.woodDark, m.bark, m.ember, m.emberCore];
  const [SD, SB, ST, CO, WP, WD, BK, EM, EC] = [0, 1, 2, 3, 4, 5, 6, 7, 8];
  const mb = new MeshBuilder();

  // Broad circular stone ring foundation
  mb.addCylinder(0.88, 0.84, 0.24, 16, { pos: [0, 0, 0], anchor: "bottom", bevel: 0.024, mat: SD });
  // Sculpted plump domed charcoal oven
  const kilnProfile = [
    [0.0, 0.22],
    [0.78, 0.22],
    [0.82, 0.56],
    [0.78, 0.96],
    [0.68, 1.32],
    [0.50, 1.62],
    [0.28, 1.82],
    [0.22, 2.06],
    [0.26, 2.18],
    [0.16, 2.18],
    [0.15, 1.98],
    [0.0, 1.96],
  ];
  mb.addLathe(kilnProfile, 18, { pos: [0, 0, 0], mat: CO, smooth: true });
  // Decorative masonry waist ring & flue cap collar
  mb.addCylinder(0.835, 0.82, 0.09, 18, { pos: [0, 0, 0.78], anchor: "bottom", bevel: 0.014, mat: ST });
  mb.addCylinder(0.27, 0.30, 0.10, 14, { pos: [0, 0, 2.10], anchor: "bottom", bevel: 0.016, mat: ST });

  // Arched mouth facing -Y with 7 sculpted voussoirs
  mb.addChamferBox([0.74, 0.36, 0.54], { pos: [0, -0.62, 0.22], anchor: "bottom", bevel: 0.022, mat: SB });
  for (let i = 0; i < 7; i++) {
    const a0 = Math.PI * (0.04 + i * 0.131);
    const a1 = a0 + Math.PI * 0.131;
    mb.addArchVoussoir(0.25, 0.40, 0.20, a0, a1, { cx: 0, cz: 0.48, pos: [0, -0.76, 0], bevel: 0.012, mat: i % 2 === 0 ? ST : SB });
  }
  // Glowing charcoal heart deep inside oven mouth
  mb.addChamferBox([0.46, 0.16, 0.40], { pos: [0, -0.70, 0.24], anchor: "bottom", bevel: 0.016, mat: EM });
  mb.addSphere(0.16, 10, 6, { pos: [0, -0.73, 0.38], scale: [1.1, 0.55, 0.78], mat: EC });

  // Stacked split firewood logs right at the mouth threshold & small side stack!
  const logRow = [
    [-0.14, -0.84, 0.26, 0.055], [0.0, -0.85, 0.26, 0.052], [0.14, -0.84, 0.26, 0.056],
    [-0.07, -0.83, 0.34, 0.048], [0.07, -0.83, 0.34, 0.050],
  ];
  for (let i = 0; i < logRow.length; i++) {
    const [lx, ly, lz, r] = logRow[i];
    mb.addCylinder(r, r * 0.94, 0.34, 8, { pos: [lx, ly, lz], rot: [90, 0, (i % 2 === 0 ? 4 : -5)], mat: i % 2 === 0 ? BK : WP });
  }
  // Side kindling stack (+X)
  for (let row = 0; row < 2; row++) {
    for (let col = 0; col < 3 - row; col++) {
      const lx = 0.72 + col * 0.09 + row * 0.045;
      const lz = 0.05 + row * 0.085;
      mb.addCylinder(0.044, 0.042, 0.42, 8, { pos: [lx, -0.36, lz], rot: [90, 0, 26], mat: col % 2 === 0 ? WD : BK });
    }
  }

  return { name: "kiln", mb, mats };
}

function buildCookingSpit(m) {
  // Forked timber tripod + horizontal iron spit over compact stone ring
  const mats = [m.stoneBase, m.stoneTrim, m.ash, m.ember, m.bark, m.woodDark, m.rope, m.iron, m.roast, m.woodLight];
  const [SB, ST, AS, EM, BK, WD, RP, IR, RO, WL] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9];
  const mb = new MeshBuilder();

  // Compact ring of 10 sculpted rounded hearth stones
  for (let i = 0; i < 10; i++) {
    const a = (i / 10) * Math.PI * 2;
    const rad = 0.39 + (i % 2 === 0 ? 0.015 : -0.012);
    mb.addSphere(0.105, 10, 6, {
      pos: [Math.cos(a) * rad, Math.sin(a) * rad, 0.068],
      scale: [1.15, 0.92, 0.68],
      rot: [0, 0, (a * 180) / Math.PI],
      mat: i % 3 === 0 ? ST : SB,
    });
  }
  // Ash bed + warm ember dome + crossed charred logs
  mb.addCylinder(0.32, 0.28, 0.06, 12, { pos: [0, 0, 0], anchor: "bottom", mat: AS });
  mb.addSphere(0.18, 10, 6, { pos: [0, 0, 0.06], scale: [1.15, 1.05, 0.38], mat: EM });
  for (const ang of [18, 138, -102]) {
    mb.addCylinder(0.036, 0.042, 0.50, 8, { pos: [0, 0, 0.11], rot: [72, 0, ang], mat: WD });
  }

  // Twin forked timber tripods at X = ±0.56 m
  for (const sx of [-0.56, 0.56]) {
    // 3 splayed poles meeting tightly at fork apex (sx, 0, 0.72)
    mb.addTube([[sx, -0.22, 0], [sx, 0.0, 0.72], [sx, 0.06, 0.92]], [0.034, 0.028, 0.022], 7, { mat: BK });
    mb.addTube([[sx, 0.22, 0], [sx, 0.0, 0.72], [sx, -0.06, 0.92]], [0.034, 0.028, 0.022], 7, { mat: BK });
    mb.addTube([[sx + (sx > 0 ? 0.18 : -0.18), 0.0, 0], [sx, 0.0, 0.72]], [0.030, 0.024], 7, { mat: WD });
    // Braided rope lashing collar right at apex
    addLashingRing(mb, [sx, 0.0, 0.70], [0, 0, 1], 0.056, 0.015, RP);
    addLashingRing(mb, [sx, 0.0, 0.66], [0, 0, 1], 0.058, 0.014, RP);
  }

  // Horizontal forged iron spit rod + wooden crank handle
  mb.addCylinder(0.020, 0.020, 1.36, 10, { pos: [0, 0, 0.735], rot: [0, 90, 0], mat: IR });
  mb.addTube([[0.68, 0, 0.735], [0.68, 0, 0.86], [0.80, 0, 0.86]], [0.018, 0.016, 0.016], 8, { mat: IR });
  mb.addCylinder(0.028, 0.028, 0.12, 8, { pos: [0.80, 0, 0.86], rot: [0, 90, 0], mat: WL });

  // Sculpted roasted haunch centered on spit!
  mb.addSphere(0.14, 12, 8, { pos: [0, 0, 0.735], scale: [1.55, 0.92, 0.86], mat: RO });
  mb.addCylinder(0.035, 0.026, 0.12, 8, { pos: [-0.24, 0, 0.735], rot: [0, 90, 0], mat: ST });

  return { name: "cooking_spit", mb, mats };
}

function buildBed(m) {
  // 1.15 x 2.15 x 0.85 m (carved timber frame, headboard +Y, footboard -Y, draped blanket & pillow)
  const mats = [m.woodDark, m.woodPlank, m.woodLight, m.clothCream, m.clothMoss, m.hideTan, m.bronze];
  const [DK, PL, LT, CC, CM, HT, BR] = [0, 1, 2, 3, 4, 5, 6];
  const mb = new MeshBuilder();

  // 4 carved corner posts with rounded finial caps
  for (const sx of [-0.50, 0.50]) {
    // Headboard posts (+Y)
    mb.addChamferBox([0.13, 0.13, 0.78], { pos: [sx, 0.96, 0], anchor: "bottom", bevel: 0.018, mat: DK });
    mb.addSphere(0.072, 10, 8, { pos: [sx, 0.96, 0.80], mat: BR });
    // Footboard posts (-Y)
    mb.addChamferBox([0.12, 0.12, 0.52], { pos: [sx, -0.96, 0], anchor: "bottom", bevel: 0.016, mat: DK });
    mb.addSphere(0.062, 10, 8, { pos: [sx, -0.96, 0.54], mat: LT });
  }

  // Carved bed rails & slatted platform
  mb.addChamferBox([0.96, 1.92, 0.19], { pos: [0, 0, 0.14], anchor: "bottom", bevel: 0.016, mat: PL });
  // Arched headboard panel (+Y)
  mb.addChamferBox([0.96, 0.09, 0.44], { pos: [0, 0.96, 0.24], anchor: "bottom", bevel: 0.014, mat: PL });
  mb.addSphere(0.46, 14, 8, { pos: [0, 0.96, 0.66], scale: [1.0, 0.11, 0.34], mat: DK });
  // Footboard panel (-Y)
  mb.addChamferBox([0.96, 0.08, 0.26], { pos: [0, -0.96, 0.18], anchor: "bottom", bevel: 0.014, mat: PL });

  // Plump cream linen mattress
  mb.addChamferBox([0.94, 1.84, 0.20], { pos: [0, 0, 0.29], anchor: "bottom", bevel: 0.048, mat: CC, smooth: true });

  // Sculpted draped moss-teal blanket curving smoothly over mattress sides!
  const blankRings = [];
  for (let iy = 0; iy <= 6; iy++) {
    const t = iy / 6;
    const y = lerp(-0.92, 0.34, t);
    const fold = Math.sin(t * Math.PI * 2.0) * 0.010;
    blankRings.push([
      [-0.525, y, 0.24 + fold],
      [-0.505, y, 0.505 + fold],
      [-0.24,  y, 0.548 + fold],
      [0.0,    y, 0.556 + fold],
      [0.24,   y, 0.548 + fold],
      [0.505,  y, 0.505 + fold],
      [0.525,  y, 0.24 + fold],
      [0.475,  y, 0.24 + fold],
      [0.45,   y, 0.46 + fold],
      [0.0,    y, 0.495 + fold],
      [-0.45,  y, 0.46 + fold],
      [-0.475, y, 0.24 + fold],
    ]);
  }
  mb.addLoft(blankRings, { capStart: true, capEnd: true, smooth: true, mat: CM });

  // Rolled cream cuff fold at top of blanket
  mb.addTube([[-0.49, 0.34, 0.52], [0, 0.34, 0.57], [0.49, 0.34, 0.52]], [0.046, 0.054, 0.046], 10, { mat: CC });
  // Fur/hide throw runner across foot of bed
  mb.addChamferBox([1.08, 0.42, 0.055], { pos: [0, -0.58, 0.535], anchor: "bottom", bevel: 0.018, mat: HT, smooth: true });

  // Plump sculpted pillow angled slightly against headboard
  mb.addChamferBox([0.68, 0.36, 0.16], { pos: [0, 0.66, 0.46], rot: [-14, 0, 3], anchor: "bottom", bevel: 0.058, mat: CC, smooth: true });

  return { name: "bed", mb, mats };
}

function buildCampChair(m) {
  // 0.62 x 0.62 x 0.95 m storybook tavern chair (seat opens toward -Y)
  const mats = [m.woodDark, m.woodPlank, m.woodLight, m.clothMoss, m.bronze];
  const [DK, PL, LT, CM, BR] = [0, 1, 2, 3, 4];
  const mb = new MeshBuilder();

  // Slightly splayed front legs (-Y)
  for (const sx of [-0.21, 0.21]) {
    mb.addTube([[sx * 1.12, -0.23, 0], [sx, -0.20, 0.44]], [0.036, 0.032], 8, { mat: DK });
    // Tall gently reclined backrest stiles (+Y)
    mb.addTube([[sx * 1.10, 0.24, 0], [sx, 0.21, 0.44], [sx, 0.27, 0.93]], [0.038, 0.034, 0.028], 8, { mat: DK });
    mb.addSphere(0.034, 8, 6, { pos: [sx, 0.27, 0.94], mat: BR });
  }
  // Cross-stretchers for crisp tavern silhouette
  mb.addChamferBox([0.44, 0.045, 0.05], { pos: [0, -0.22, 0.16], anchor: "bottom", bevel: 0.008, mat: DK });
  mb.addChamferBox([0.44, 0.045, 0.05], { pos: [0, 0.23, 0.16], anchor: "bottom", bevel: 0.008, mat: DK });
  for (const sx of [-0.22, 0.22]) {
    mb.addChamferBox([0.045, 0.44, 0.05], { pos: [sx, 0, 0.20], anchor: "bottom", bevel: 0.008, mat: DK });
  }

  // Contoured beveled seat plank + soft moss cushion pad
  mb.addChamferBox([0.56, 0.52, 0.075], { pos: [0, -0.01, 0.42], anchor: "bottom", bevel: 0.020, mat: PL });
  mb.addChamferBox([0.44, 0.40, 0.055], { pos: [0, -0.02, 0.485], anchor: "bottom", bevel: 0.022, mat: CM, smooth: true });

  // Twin curved arched backrest slats
  mb.addTube([[-0.22, 0.24, 0.68], [0, 0.28, 0.69], [0.22, 0.24, 0.68]], [0.030, 0.036, 0.030], 8, { mat: LT, ellipX: 0.55, ellipY: 1.4 });
  mb.addTube([[-0.22, 0.26, 0.84], [0, 0.30, 0.88], [0.22, 0.26, 0.84]], [0.034, 0.046, 0.034], 8, { mat: LT, ellipX: 0.55, ellipY: 1.5 });

  return { name: "camp_chair", mb, mats };
}

function buildStandingBrazier(m) {
  // 0.75 x 0.75 x 1.55 m (stone pedestal + bronze fire bowl + glowing ember coal bed)
  const mats = [m.stoneDark, m.stoneBase, m.stoneTrim, m.bronze, m.bronzeDark, m.ember, m.emberCore, m.woodChar];
  const [SD, SB, ST, BR, BD, EM, EC, WC] = [0, 1, 2, 3, 4, 5, 6, 7];
  const mb = new MeshBuilder();

  // Stepped octagonal stone pedestal base
  mb.addCylinder(0.37, 0.34, 0.16, 8, { pos: [0, 0, 0], anchor: "bottom", bevel: 0.020, mat: SD });
  mb.addCylinder(0.30, 0.26, 0.12, 8, { pos: [0, 0, 0.14], anchor: "bottom", bevel: 0.016, mat: ST });
  // Tapered fluted shaft
  mb.addCylinder(0.20, 0.14, 0.68, 8, { pos: [0, 0, 0.24], anchor: "bottom", bevel: 0.014, mat: SB });
  // Decorative shaft collar ring + flared stone capital
  mb.addCylinder(0.21, 0.21, 0.07, 8, { pos: [0, 0, 0.56], anchor: "bottom", bevel: 0.012, mat: ST });
  mb.addCylinder(0.16, 0.28, 0.18, 8, { pos: [0, 0, 0.88], anchor: "bottom", bevel: 0.018, mat: ST });

  // Sculpted bronze fire bowl (addLathe with flanged rolled rim!)
  const bowlProfile = [
    [0.0, 1.04],
    [0.16, 1.04],
    [0.26, 1.12],
    [0.34, 1.24],
    [0.37, 1.36],
    [0.39, 1.40],
    [0.34, 1.42],
    [0.30, 1.34],
    [0.24, 1.22],
    [0.0, 1.19],
  ];
  mb.addLathe(bowlProfile, 16, { pos: [0, 0, 0], mat: BR, smooth: true });

  // 4 forged bronze scroll lugs gripping bowl & capital
  for (let i = 0; i < 4; i++) {
    const a = (i / 4) * Math.PI * 2 + Math.PI * 0.25;
    const ca = Math.cos(a), sa = Math.sin(a);
    mb.addTube([
      [ca * 0.23, sa * 0.23, 0.96],
      [ca * 0.35, sa * 0.35, 1.14],
      [ca * 0.38, sa * 0.38, 1.35],
    ], [0.026, 0.022, 0.026], 6, { mat: BD });
  }

  // Heaped glowing coal bed & dark charred ember chunks inside bowl
  mb.addSphere(0.27, 12, 8, { pos: [0, 0, 1.33], scale: [1.0, 1.0, 0.36], mat: EM });
  mb.addSphere(0.14, 10, 6, { pos: [0, 0, 1.40], scale: [1.1, 1.0, 0.55], mat: EC });
  for (const [cx, cy, cz, r] of [[-0.12, 0.08, 1.41, 0.055], [0.11, -0.06, 1.41, 0.05], [0.03, 0.12, 1.40, 0.048]]) {
    mb.addSphere(r, 8, 6, { pos: [cx, cy, cz], scale: [1.2, 0.9, 0.65], mat: WC });
  }

  return { name: "standing_brazier", mb, mats };
}

function buildWallTorch(m) {
  // Wall flush at Y = 0, bracket projects out toward -Y (Godot +Z).
  const mats = [m.iron, m.ironLight, m.bronze, m.bark, m.leather, m.ember, m.emberCore];
  const [IR, IL, BR, BK, LE, EM, EC] = [0, 1, 2, 3, 4, 5, 6];
  const mb = new MeshBuilder();

  // Forged iron shield/diamond backplate flush against wall at Y = 0
  mb.addExtrudePoly(
    [[0, 0.02], [0.085, 0.11], [0.085, 0.27], [0, 0.34], [-0.085, 0.27], [-0.085, 0.11]],
    0.0, 0.038,
    { rot: [90, 0, 0], pos: [0, 0.0, 0], bevel: 0.008, mat: IR }
  );
  // 4 bronze mounting rivets
  for (const [rx, rz] of [[-0.052, 0.14], [0.052, 0.14], [-0.052, 0.25], [0.052, 0.25]]) {
    mb.addSphere(0.014, 8, 6, { pos: [rx, -0.042, rz], mat: BR });
  }

  // Scrolled wrought-iron bracket arm + decorative lower curl
  mb.addTube([[0, -0.03, 0.18], [0, -0.15, 0.20], [0, -0.24, 0.28]], [0.020, 0.018, 0.020], 8, { mat: IR });
  mb.addTube([[0, -0.03, 0.08], [0, -0.10, 0.08], [0, -0.17, 0.14], [0, -0.17, 0.20]], [0.014, 0.013, 0.013, 0.013], 6, { mat: IL });

  // Tilted timber torch shaft + cloth/pitch wrap + iron sconce cup w/ 4 cage prongs
  mb.addTube([[0, -0.18, 0.10], [0, -0.24, 0.30], [0, -0.29, 0.46]], [0.022, 0.030, 0.038], 10, { mat: BK });
  mb.addCylinder(0.048, 0.064, 0.065, 12, { pos: [0, -0.255, 0.34], rot: [17, 0, 0], mat: IR, bevel: 0.008 });
  mb.addCylinder(0.040, 0.045, 0.095, 10, { pos: [0, -0.28, 0.42], rot: [17, 0, 0], mat: LE, bevel: 0.008 });
  mb.addCylinder(0.042, 0.042, 0.020, 10, { pos: [0, -0.268, 0.38], rot: [17, 0, 0], mat: BR });
  for (let i = 0; i < 4; i++) {
    const a = (i / 4) * Math.PI * 2 + Math.PI * 0.25;
    const ox = Math.cos(a) * 0.056, oy = Math.sin(a) * 0.056;
    mb.addTube([
      [ox * 0.9, -0.26 + oy * 0.9, 0.36],
      [ox * 1.1, -0.30 + oy * 1.1, 0.48],
      [ox * 0.95, -0.315 + oy * 0.95, 0.51],
    ], [0.011, 0.009, 0.008], 6, { mat: IR });
  }

  // Compact glowing resin-soaked ember crown tucked cleanly inside iron cage!
  mb.addSphere(0.038, 10, 8, { pos: [0, -0.298, 0.485], scale: [1.0, 1.0, 0.72], mat: EM });
  mb.addSphere(0.022, 8, 6, { pos: [0, -0.302, 0.502], scale: [1.0, 1.0, 0.65], mat: EC });

  return { name: "wall_torch", mb, mats };
}

function buildTrophyShrine(m) {
  // 2.10 x 1.15 x 2.35 m (carved mossy pedestal w/ 3 recessed emblem sockets facing -Y)
  const mats = [m.stoneDark, m.stoneBase, m.stoneTrim, m.mossSoft, m.bronze, m.crystal];
  const [SD, SB, ST, MO, BR, CR] = [0, 1, 2, 3, 4, 5];
  const mb = new MeshBuilder();

  // Broad stepped mossy stone pedestal plinth
  mb.addChamferBox([2.06, 1.10, 0.22], { pos: [0, 0, 0], anchor: "bottom", bevel: 0.032, mat: SD });
  mb.addChamferBox([1.84, 0.90, 0.24], { pos: [0, 0.02, 0.20], anchor: "bottom", bevel: 0.028, mat: SB });
  mb.addChamferBox([1.92, 0.94, 0.09], { pos: [0, 0.02, 0.42], anchor: "bottom", bevel: 0.020, mat: ST });

  // Carved 3-bay monolith stele rising behind altar ledge
  // Left & right flanking bays
  for (const sx of [-0.58, 0.58]) {
    mb.addChamferBox([0.52, 0.34, 1.18], { pos: [sx, 0.16, 0.49], anchor: "bottom", bevel: 0.028, mat: SB });
    mb.addChamferBox([0.58, 0.38, 0.12], { pos: [sx, 0.16, 1.63], anchor: "bottom", bevel: 0.022, mat: ST });
  }
  // Proud taller center bay
  mb.addChamferBox([0.66, 0.40, 1.44], { pos: [0, 0.16, 0.49], anchor: "bottom", bevel: 0.030, mat: SB });
  mb.addChamferBox([0.74, 0.44, 0.13], { pos: [0, 0.16, 1.88], anchor: "bottom", bevel: 0.024, mat: ST });

  // 3 deep recessed circular bronze-rimmed emblem sockets facing -Y!
  const sockets = [
    [-0.58, 1.24, 0.18, -0.02],
    [0.0,   1.42, 0.21, -0.05],
    [0.58,  1.24, 0.18, -0.02],
  ];
  for (const [sx, sz, rad, yFace] of sockets) {
    // Raised bronze bezel frame ring (true closed watertight torus!)
    addLashingRing(mb, [sx, yFace - 0.025, sz], [0, 1, 0], rad, 0.030, BR, 16, 8);
    // Deep recessed dark-slate socket backplate
    mb.addCylinder(rad * 0.90, rad * 0.90, 0.05, 16, { pos: [sx, yFace + 0.005, sz], rot: [90, 0, 0], mat: SD });
    // Subtle carved inner socket crest stud
    mb.addCylinder(rad * 0.28, rad * 0.18, 0.03, 6, { pos: [sx, yFace - 0.012, sz], rot: [90, 0, 0], mat: BR });
  }

  // Soft storybook moss pads draped across pedestal corners & top ledges
  const mossPads = [
    [-0.86, -0.44, 0.22, [0.22, 0.16, 0.06]],
    [0.82,  -0.38, 0.22, [0.26, 0.18, 0.07]],
    [-0.78,  0.16, 0.50, [0.20, 0.18, 0.06]],
    [0.72,  -0.12, 0.50, [0.24, 0.14, 0.05]],
    [-0.64,  0.16, 1.74, [0.18, 0.14, 0.05]],
    [0.62,   0.18, 1.74, [0.16, 0.13, 0.05]],
  ];
  for (const [mx, my, mz, sc] of mossPads) {
    mb.addSphere(1.0, 10, 6, { pos: [mx, my, mz], scale: sc, mat: MO });
  }

  // Bronze cradle + faceted floating aether crystal at apex
  mb.addCylinder(0.14, 0.19, 0.09, 8, { pos: [0, 0.16, 1.99], anchor: "bottom", bevel: 0.014, mat: BR });
  mb.addLathe([[0, 2.09], [0.13, 2.24], [0, 2.40]], 6, { pos: [0, 0.16, 0], mat: CR, smooth: false });

  return { name: "trophy_shrine", mb, mats };
}

// ===========================================================================
// 3. HERO WOOD & STONE ARCHITECTURAL MODULES (7)
// ===========================================================================

function buildWoodFloor(m) {
  // 2.00 x 2.00 x 0.16 m (top flat at Z = 0.16)
  const mats = [m.woodDark, m.woodPlank, m.woodLight, m.iron];
  const [DK, PL, LT, IR] = [0, 1, 2, 3];
  const mb = new MeshBuilder();

  // Perimeter joists & cross-bearers underneath
  mb.addChamferBox([2.00, 0.14, 0.09], { pos: [0, -0.93, 0], anchor: "bottom", bevel: 0.012, mat: DK });
  mb.addChamferBox([2.00, 0.14, 0.09], { pos: [0, 0.93, 0], anchor: "bottom", bevel: 0.012, mat: DK });
  for (const sx of [-0.92, 0.0, 0.92]) {
    mb.addChamferBox([0.12, 1.98, 0.085], { pos: [sx, 0, 0], anchor: "bottom", bevel: 0.010, mat: DK });
  }
  // 6 beveled deck planks (Z: 0.075..0.16)
  const plankCount = 6;
  const pW = 1.99 / plankCount;
  for (let i = 0; i < plankCount; i++) {
    const sy = -0.995 + (i + 0.5) * pW;
    const h = i % 3 === 1 ? 0.085 : 0.082;
    mb.addChamferBox([1.99, pW - 0.010, h], { pos: [0, sy, 0.075], anchor: "bottom", bevel: 0.012, mat: i % 2 === 0 ? PL : LT });
    // Forged iron peg heads near both plank ends
    for (const sx of [-0.88, 0.88]) {
      mb.addSphere(0.016, 6, 4, { pos: [sx, sy, 0.075 + h - 0.002], scale: [1, 1, 0.45], mat: IR });
    }
  }
  return { name: "wood_floor", mb, mats };
}

function buildWoodWall(m) {
  // 2.00 x 0.18 x 2.00 m
  const mats = [m.woodDark, m.bark, m.woodPlank, m.woodLight, m.iron];
  const [DK, BK, PL, LT, IR] = [0, 1, 2, 3, 4];
  const mb = new MeshBuilder();

  // Bottom sill & top plate
  mb.addChamferBox([2.00, 0.18, 0.15], { pos: [0, 0, 0], anchor: "bottom", bevel: 0.016, mat: DK });
  mb.addChamferBox([2.00, 0.18, 0.15], { pos: [0, 0, 1.85], anchor: "bottom", bevel: 0.016, mat: DK });
  // Corner timber posts
  for (const sx of [-0.91, 0.91]) {
    mb.addChamferBox([0.18, 0.18, 1.76], { pos: [sx, 0, 0.12], anchor: "bottom", bevel: 0.018, mat: BK });
  }
  // 6 vertical chamfered wall planks
  const pCount = 6;
  const pW = 1.66 / pCount;
  for (let i = 0; i < pCount; i++) {
    const sx = -0.83 + (i + 0.5) * pW;
    mb.addChamferBox([pW - 0.008, 0.115, 1.74], { pos: [sx, 0, 0.13], anchor: "bottom", bevel: 0.012, mat: i % 2 === 0 ? PL : LT });
  }
  // Mid horizontal waist rail + diagonal knee braces
  mb.addChamferBox([1.74, 0.145, 0.10], { pos: [0, 0, 0.94], anchor: "bottom", bevel: 0.012, mat: DK });
  mb.addChamferBox([0.46, 0.135, 0.085], { pos: [-0.66, 0, 1.64], rot: [0, 42, 0], bevel: 0.010, mat: DK });
  mb.addChamferBox([0.46, 0.135, 0.085], { pos: [0.66, 0, 1.64], rot: [0, -42, 0], bevel: 0.010, mat: DK });
  // Iron corner strap brackets
  for (const sx of [-0.82, 0.82]) {
    for (const sz of [0.16, 1.80]) {
      mb.addChamferBox([0.22, 0.195, 0.055], { pos: [sx, 0, sz], anchor: "bottom", bevel: 0.006, mat: IR });
    }
  }
  return { name: "wood_wall", mb, mats };
}

function buildWoodRoof26(m) {
  // 2.00 x 2.00 x 1.00 m slope: from eave (Y = -1.0, Z = 0.0) UP to ridge (Y = +1.0, Z = 1.0)!
  const mats = [m.woodDark, m.bark, m.woodPlank, m.woodLight];
  const [DK, BK, PL, LT] = [0, 1, 2, 3];
  const mb = new MeshBuilder();

  const rise = 1.0, depth = 2.0;
  const slopeLen = Math.sqrt(rise * rise + depth * depth);
  const angleDeg = (Math.atan2(rise, depth) * 180) / Math.PI; // ~26.565 deg

  // Underside rafters marching along slope
  for (const sx of [-0.82, 0.0, 0.82]) {
    mb.addChamferBox([0.13, slopeLen + 0.04, 0.13], { pos: [sx, 0, rise * 0.5 - 0.04], rot: [angleDeg, 0, 0], bevel: 0.014, mat: BK });
  }
  // Eave fascia board & upper ridge purlin
  mb.addChamferBox([2.04, 0.11, 0.15], { pos: [0, -0.97, 0.02], bevel: 0.012, mat: DK });
  mb.addChamferBox([2.04, 0.11, 0.15], { pos: [0, 0.96, 0.98], bevel: 0.012, mat: DK });

  // Solid watertight sloped roof decking substrate
  mb.addChamferBox([2.02, slopeLen + 0.06, 0.075], { pos: [0, 0, rise * 0.5 + 0.03], rot: [angleDeg, 0, 0], bevel: 0.010, mat: DK });

  // 5 overlapping pitched shingle courses (storybook layered roof!)
  const courses = 5;
  const cols = 6;
  const cW = 2.04 / cols;
  const courseStep = (slopeLen + 0.08) / courses;
  for (let r = 0; r < courses; r++) {
    const t = (r + 0.5) / courses;
    const cy = lerp(-1.02, 0.98, t);
    const cz = lerp(0.0, 1.0, t) + 0.092;
    const stagger = (r % 2 === 1) ? cW * 0.25 : 0;
    for (let c = 0; c < cols; c++) {
      let sx = -1.02 + (c + 0.5) * cW + (r % 2 === 1 ? -0.02 : 0.02);
      sx = clamp(sx, -0.96, 0.96);
      const sw = cW - 0.014 + (c === 0 || c === cols - 1 ? 0.04 : 0);
      const matIdx = (r + c) % 3 === 0 ? DK : ((r + c) % 2 === 0 ? PL : LT);
      mb.addChamferBox([sw, courseStep + 0.10, 0.052], {
        pos: [sx, cy, cz],
        rot: [angleDeg + 3.2, 0, 0],
        bevel: 0.009,
        mat: matIdx,
      });
    }
  }
  return { name: "wood_roof_26", mb, mats };
}

function buildWoodDoor(m) {
  // 2.00 x 0.22 x 2.00 m (framed timber doorway, stone threshold, recessed plank door leaf w/ iron hinges & bronze pull ring)
  const mats = [m.woodDark, m.bark, m.woodPlank, m.woodLight, m.stoneTrim, m.iron, m.bronze];
  const [DK, BK, PL, LT, ST, IR, BR] = [0, 1, 2, 3, 4, 5, 6];
  const mb = new MeshBuilder();

  // Chamfered stone threshold sill
  mb.addChamferBox([2.00, 0.24, 0.08], { pos: [0, 0, 0], anchor: "bottom", bevel: 0.016, mat: ST });
  // Left & right thick framed doorway wall panels
  for (const sx of [-0.77, 0.77]) {
    mb.addChamferBox([0.46, 0.16, 1.90], { pos: [sx, 0, 0.06], anchor: "bottom", bevel: 0.016, mat: PL });
    mb.addChamferBox([0.16, 0.21, 1.94], { pos: [sx * 1.18, 0, 0.04], anchor: "bottom", bevel: 0.016, mat: BK });
  }
  // Inner jamb posts flanking door opening (meet underside of lintel cleanly at Z=1.76)
  for (const sx of [-0.56, 0.56]) {
    mb.addChamferBox([0.13, 0.215, 1.70], { pos: [sx, 0, 0.06], anchor: "bottom", bevel: 0.016, mat: DK });
  }
  // Heavy lintel header & corner braces tucked cleanly below header
  mb.addChamferBox([2.02, 0.22, 0.24], { pos: [0, 0, 1.76], anchor: "bottom", bevel: 0.018, mat: DK });
  mb.addChamferBox([0.24, 0.12, 0.075], { pos: [-0.43, 0, 1.69], rot: [0, 42, 0], bevel: 0.010, mat: DK });
  mb.addChamferBox([0.24, 0.12, 0.075], { pos: [0.43, 0, 1.69], rot: [0, -42, 0], bevel: 0.010, mat: DK });

  // Recessed timber plank door leaf (4 vertical beveled planks!)
  const dCount = 4;
  const dW = 1.00 / dCount;
  for (let i = 0; i < dCount; i++) {
    const sx = -0.50 + (i + 0.5) * dW;
    mb.addChamferBox([dW - 0.008, 0.085, 1.66], { pos: [sx, 0, 0.085], anchor: "bottom", bevel: 0.010, mat: i % 2 === 0 ? PL : LT });
  }
  // Forged iron strap hinges across front & back faces with rivets
  for (const sz of [0.42, 1.38]) {
    mb.addChamferBox([0.92, 0.115, 0.085], { pos: [-0.03, 0, sz], anchor: "bottom", bevel: 0.008, mat: IR });
    for (const rx of [-0.40, -0.14, 0.14, 0.36]) {
      mb.addSphere(0.018, 6, 4, { pos: [rx, -0.06, sz + 0.042], scale: [1, 0.6, 1], mat: BR });
    }
  }
  // Bronze pull ring handle on front face (-Y)
  mb.addCylinder(0.044, 0.044, 0.03, 10, { pos: [0.34, -0.055, 0.92], rot: [90, 0, 0], mat: IR });
  addLashingRing(mb, [0.34, -0.075, 0.87], [0, 1, 0], 0.045, 0.012, BR, 10);
  // Subtle latch bar on inside (+Y)
  mb.addChamferBox([0.42, 0.045, 0.055], { pos: [0.22, 0.068, 0.90], anchor: "bottom", bevel: 0.006, mat: DK });

  return { name: "wood_door", mb, mats };
}

function buildStoneFloor(m) {
  // 2.00 x 2.00 x 0.28 m (solid foundation slab + interlocking beveled flagstones, top at Z = 0.28)
  const mats = [m.stoneDark, m.stoneBase, m.stoneWarm, m.stoneTrim];
  const [SD, SB, SW, ST] = [0, 1, 2, 3];
  const mb = new MeshBuilder();

  // Solid beveled base substrate
  mb.addChamferBox([2.00, 2.00, 0.21], { pos: [0, 0, 0], anchor: "bottom", bevel: 0.022, mat: SD });

  // Complete gap-free interlocking ashlar flagstones tiling X:[-1..1], Y:[-1..1]
  // Row -Y (y: -1.00..-0.34, d=0.66), Row mid (y: -0.34..+0.34, d=0.68), Row +Y (y: +0.34..+1.00, d=0.66)
  const slabs = [
    // Front row (y = -0.67, d = 0.66)
    [-0.65, -0.67, 0.70, 0.66, SB],
    [0.05,  -0.67, 0.70, 0.66, ST],
    [0.70,  -0.67, 0.60, 0.66, SW],
    // Middle row (y = 0.00, d = 0.68)
    [-0.72,  0.00, 0.56, 0.68, ST],
    [-0.08,  0.00, 0.72, 0.68, SB],
    [0.64,   0.00, 0.72, 0.68, SW],
    // Back row (y = +0.67, d = 0.66)
    [-0.54,  0.67, 0.92, 0.66, SW],
    [0.24,   0.67, 0.64, 0.66, SB],
    [0.78,   0.67, 0.44, 0.66, ST],
  ];
  for (let i = 0; i < slabs.length; i++) {
    const [sx, sy, w, d, mat] = slabs[i];
    const h = i % 3 === 0 ? 0.088 : 0.085;
    mb.addChamferBox([w - 0.024, d - 0.024, h], { pos: [sx, sy, 0.195], anchor: "bottom", bevel: 0.022, mat });
  }
  return { name: "stone_floor", mb, mats };
}

function buildStoneWall(m) {
  // 2.00 x 0.42 x 2.00 m (beveled plinth, staggered pale ashlar courses, molded cornice top)
  const mats = [m.stoneDark, m.stoneBase, m.stoneWarm, m.stoneTrim];
  const [SD, SB, SW, ST] = [0, 1, 2, 3];
  const mb = new MeshBuilder();

  // Solid recessed mortar core so zero daylight leaks between blocks!
  mb.addChamferBox([1.96, 0.34, 1.88], { pos: [0, 0, 0.06], anchor: "bottom", bevel: 0.014, mat: SD });
  // Projecting plinth base
  mb.addChamferBox([2.00, 0.44, 0.26], { pos: [0, 0, 0], anchor: "bottom", bevel: 0.026, mat: ST });

  // 5 staggered ashlar masonry courses (Z: 0.24..1.80)
  const courses = [
    { z: 0.24, h: 0.31, blocks: [[-0.67, 0.66, SB], [0.0, 0.66, SW], [0.67, 0.66, SB]] },
    { z: 0.55, h: 0.31, blocks: [[-0.78, 0.44, ST], [-0.22, 0.66, SB], [0.44, 0.64, SW], [0.88, 0.24, SB]] },
    { z: 0.86, h: 0.32, blocks: [[-0.56, 0.88, SW], [0.16, 0.56, ST], [0.72, 0.56, SB]] },
    { z: 1.18, h: 0.31, blocks: [[-0.76, 0.48, SB], [-0.14, 0.74, ST], [0.58, 0.84, SW]] },
    { z: 1.49, h: 0.31, blocks: [[-0.62, 0.76, SW], [0.08, 0.62, SB], [0.70, 0.60, ST]] },
  ];
  for (let r = 0; r < courses.length; r++) {
    const c = courses[r];
    for (let i = 0; i < c.blocks.length; i++) {
      const [bx, bw, mat] = c.blocks[i];
      const depth = 0.39 + ((r + i) % 2 === 0 ? 0.025 : -0.008);
      mb.addChamferBox([bw - 0.014, depth, c.h - 0.008], { pos: [bx, 0, c.z + 0.004], anchor: "bottom", bevel: 0.024, mat });
    }
  }
  // Molded cornice coping top flush at Z = 2.00
  mb.addChamferBox([2.02, 0.46, 0.20], { pos: [0, 0, 1.80], anchor: "bottom", bevel: 0.024, mat: ST });

  return { name: "stone_wall", mb, mats };
}

function buildStoneArch(m) {
  // 2.00 x 0.42 x 2.00 m (stepped plinth piers, springer capitals, 9 voussoirs + proud keystone, cornice)
  const mats = [m.stoneDark, m.stoneBase, m.stoneWarm, m.stoneTrim];
  const [SD, SB, SW, ST] = [0, 1, 2, 3];
  const mb = new MeshBuilder();

  // Left & right stepped piers
  for (const sx of [-0.79, 0.79]) {
    mb.addChamferBox([0.48, 0.48, 0.20], { pos: [sx, 0, 0], anchor: "bottom", bevel: 0.024, mat: ST });
    mb.addChamferBox([0.42, 0.42, 0.32], { pos: [sx, 0, 0.19], anchor: "bottom", bevel: 0.022, mat: SB });
    mb.addChamferBox([0.41, 0.41, 0.32], { pos: [sx, 0, 0.50], anchor: "bottom", bevel: 0.022, mat: SW });
    mb.addChamferBox([0.42, 0.42, 0.32], { pos: [sx, 0, 0.81], anchor: "bottom", bevel: 0.022, mat: SB });
    // Molded springer capital
    mb.addChamferBox([0.50, 0.48, 0.14], { pos: [sx, 0, 1.11], anchor: "bottom", bevel: 0.022, mat: ST });
    // Spandrel corner masonry shoulder blocks above springer
    mb.addChamferBox([0.38, 0.38, 0.62], { pos: [sx * 1.03, 0, 1.24], anchor: "bottom", bevel: 0.022, mat: SD });
  }

  // 9 sculpted wedge voussoirs curving over arch crown with proud apex keystone!
  const segs = 9;
  for (let i = 0; i < segs; i++) {
    const a0 = Math.PI * (0.0 + i / segs);
    const a1 = Math.PI * ((i + 1) / segs);
    const isKey = i === 4;
    const rOut = isKey ? 0.88 : 0.81;
    const depth = isKey ? 0.48 : 0.43;
    mb.addArchVoussoir(0.56, rOut, depth, a0, a1, {
      cx: 0,
      cz: 1.16,
      bevel: isKey ? 0.022 : 0.016,
      gap: 0.008,
      mat: isKey ? ST : (i % 2 === 0 ? SB : SW),
    });
  }

  // Flat beveled top cornice beam resting cleanly across keystone & shoulders
  mb.addChamferBox([2.02, 0.46, 0.16], { pos: [0, 0, 1.84], anchor: "bottom", bevel: 0.022, mat: ST });

  return { name: "stone_arch", mb, mats };
}

// ===========================================================================
// BUILD, VALIDATE & EXPORT ALL 20 .GLB FILES
// ===========================================================================

clearScene();
const commonMats = makeCommonMats();
const col = makeCollection("SurvivalProps");

const builders = [
  buildGliderT1,
  buildGliderT2,
  buildGliderT3,
  () => buildWorkbench(commonMats),
  () => buildForge(commonMats),
  () => buildSmelter(commonMats),
  () => buildKiln(commonMats),
  () => buildCookingSpit(commonMats),
  () => buildBed(commonMats),
  () => buildCampChair(commonMats),
  () => buildStandingBrazier(commonMats),
  () => buildWallTorch(commonMats),
  () => buildTrophyShrine(commonMats),
  () => buildWoodFloor(commonMats),
  () => buildWoodWall(commonMats),
  () => buildWoodRoof26(commonMats),
  () => buildWoodDoor(commonMats),
  () => buildStoneFloor(commonMats),
  () => buildStoneWall(commonMats),
  () => buildStoneArch(commonMats),
];

const report = [];
const builtObjs = [];

for (const fn of builders) {
  const { name, mb, mats } = fn();
  // Ensure fresh gliders claim exact canonical names ("Fabric", "Trim", "Frame") before export
  const ob = mb.build({ name, collection: col, materials: mats });
  builtObjs.push(ob);

  const glbPath = `${OUT_DIR}/${name}.glb`;
  const res = await ba.export.glb({
    objects: [name],
    path: glbPath,
    apply_modifiers: true,
  });

  // Rename exported glider materials afterwards so next glider gets exact Fabric/Trim/Frame names
  if (name.startsWith("glider_")) {
    for (const mat of mats) {
      if (mat && !mat.name.startsWith(`_${name}_`)) {
        mat.name = `_${name}_${mat.name}`;
      }
    }
  }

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

// Render fast CPU Cycles previews + stitch contact sheets (optional via --params '{"skip_previews":true}')
const previewPaths = [];
if (!params?.skip_previews) {
  // Clean soft storybook lighting for preview inspection (not exported in GLBs!)
  const w = C.scene.world ?? D.worlds.new("PreviewWorld");
  C.scene.world = w;
  w.use_nodes = true;
  const bg = w.node_tree.nodes.get("Background");
  if (bg) {
    bg.inputs.get("Color").default_value = [0.22, 0.25, 0.31, 1.0];
    bg.inputs.get("Strength").default_value = 1.0;
  }
  const sunData = D.lights.new("PreviewKey", "SUN");
  sunData.energy = 3.2;
  sunData.color = [1.0, 0.96, 0.90];
  const sunOb = D.objects.new("PreviewKey", sunData);
  sunOb.rotation_euler = [0.85, 0.25, 0.65];
  C.scene.collection.objects.link(sunOb);

  const fillData = D.lights.new("PreviewFill", "SUN");
  fillData.energy = 1.0;
  fillData.color = [0.70, 0.84, 1.0];
  const fillOb = D.objects.new("PreviewFill", fillData);
  fillOb.rotation_euler = [1.15, -0.35, -2.35];
  C.scene.collection.objects.link(fillOb);

  const previewGroups = [
    { file: "sheet_gliders.png", items: ["glider_t1", "glider_t2", "glider_t3"], dist: 5.0, elev: 2.5, topToo: true },
    { file: "sheet_stations_a.png", items: ["workbench", "forge", "smelter", "kiln"], dist: 4.0, elev: 2.0 },
    { file: "sheet_stations_b.png", items: ["cooking_spit", "bed", "camp_chair", "standing_brazier", "wall_torch", "trophy_shrine"], dist: 3.1, elev: 1.5 },
    { file: "sheet_arch.png", items: ["wood_floor", "wood_wall", "wood_roof_26", "wood_door", "stone_floor", "stone_wall", "stone_arch"], dist: 3.8, elev: 1.9 },
  ];

  for (const grp of previewGroups) {
    const imgs = [];
    for (const name of grp.items) {
      const isGlider = name.startsWith("glider");
      const isTorch = name === "wall_torch";
      const isFloor = name === "wood_floor" || name === "stone_floor";
      const isRoof = name === "wood_roof_26";
      const isChair = name === "camp_chair";
      const isShrine = name === "trophy_shrine";
      const isTall = name === "smelter" || name === "kiln" || isShrine || name === "forge";
      const tz = isGlider ? 0.08 : (isTorch ? 0.28 : (isFloor ? 0.12 : (isRoof ? 0.45 : (isChair ? 0.48 : (isShrine ? 1.24 : (isTall ? 1.05 : 0.65))))));
      const d = isTorch ? 0.95 : (isChair ? 1.85 : (isShrine ? 4.8 : (name === "glider_t3" ? 5.9 : (name === "glider_t2" ? 5.3 : (name === "smelter" ? 5.0 : grp.dist)))));
      const el = isTorch ? 0.55 : (isChair ? 0.95 : (isShrine ? 2.1 : (name === "smelter" ? 2.4 : grp.elev)));
      const p34 = `${PREVIEW_DIR}/${name}_34.png`;
      await ba.render.frame({
        path: p34,
        isolate: [name, "PreviewKey", "PreviewFill"],
        engine: "CYCLES",
        samples: 8,
        width: 384,
        height: 288,
        attach: "none",
        view: {
          location: [d * 0.58, -d * 0.80, el],
          target: [0, 0, tz],
          lens: 36,
        },
      });
      imgs.push(p34);
      if (grp.topToo) {
        const pTop = `${PREVIEW_DIR}/${name}_top.png`;
        await ba.render.frame({
          path: pTop,
          isolate: [name, "PreviewKey", "PreviewFill"],
          engine: "CYCLES",
          samples: 8,
          width: 384,
          height: 288,
          attach: "none",
          view: {
            location: [0.01, -0.35, d * 1.15],
            target: [0, -0.05, 0.08],
            lens: 38,
          },
        });
        imgs.push(pTop);
      }
    }
    const sheetPath = `${PREVIEW_DIR}/${grp.file}`;
    await ba.render.contact_sheet({
      path: sheetPath,
      cols: grp.topToo ? 2 : (grp.items.length <= 4 ? 2 : 3),
      tile_width: 384,
      tile_height: 288,
      label_position: "above",
      images: imgs,
    });
    previewPaths.push(sheetPath);
  }
}

return { count: report.length, report, previewPaths };
