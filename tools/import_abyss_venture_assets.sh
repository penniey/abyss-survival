#!/usr/bin/env bash
set -euo pipefail

# Read-only copy of approved shaders, textures, models, and audio from Abyss Venture
# into Abyssal Vale (/home/antigravity/abyss_survival). Never writes to SRC.

SRC="${ABYSS_VENTURE_SRC:-/home/antigravity/penniey/Isekai/godot_combat}"
DST="${ABYSS_SURVIVAL_DST:-/home/antigravity/abyss_survival}"

if [[ ! -d "$SRC" ]]; then
  echo "ERROR: Source directory not found: $SRC" >&2
  exit 1
fi

mkdir -p "$DST/shaders" "$DST/assets/textures" "$DST/assets/models" "$DST/assets/audio"

copy_file() {
  local src_file="$1"
  local dst_file="$2"
  mkdir -p "$(dirname "$dst_file")"
  cp -p "$src_file" "$dst_file"
}

copy_tree_filtered() {
  local src_dir="$1"
  local dst_dir="$2"
  shift 2
  if [[ ! -d "$src_dir" ]]; then
    echo "WARNING: Missing directory: $src_dir" >&2
    return 0
  fi
  mkdir -p "$dst_dir"
  (
    cd "$src_dir"
    find . -type f \
      ! -name '*.import' \
      ! -name '*.uid' \
      ! -path '*/Meshy_AI_*' \
      ! -path '*/mixamo65*' \
      "$@" \
      -print0
  ) | while IFS= read -r -d '' rel; do
    copy_file "$src_dir/$rel" "$dst_dir/$rel"
  done
}

# 1. Shaders + automatic transitive #include resolution
echo "[1/4] Copying shaders..."
SHADER_PATTERNS=(
  "slime_light.gdshaderinc"
  "slime_finish.gdshaderinc"
  "anime_cel.gdshader"
  "anime_cel_hero.gdshader"
  "f1_common.gdshaderinc"
  "arena_terrain.gdshader"
  "arena_grass.gdshader"
  "arena_foliage_leaf.gdshader"
  "arena_foliage_plant.gdshader"
  "e_common.gdshaderinc"
  "e_stone.gdshader"
  "e_fungus.gdshader"
  "e_water.gdshader"
  "d_common.gdshaderinc"
  "d_stone.gdshader"
  "d_vfx_fade.gdshaderinc"
  "f1_fire.gdshader"
  "f1_fire_coals.gdshader"
  "f1_crystal_cartoon.gdshader"
  "portal_vortex.gdshader"
  "vfx_surface_project.gdshaderinc"
  "vfx_ground_ring_proj_*.gdshader"
  "slash_arc*.gdshader"
  "vfx_dodge_3d*.gdshader"
  "vfx_parry_burst*.gdshader"
  "vfx_weapon_trail*.gdshader"
)

shopt -s nullglob
for pat in "${SHADER_PATTERNS[@]}"; do
  matches=("$SRC/shaders/"$pat)
  if [[ ${#matches[@]} -eq 0 ]]; then
    echo "WARNING: No shader match for pattern: $pat" >&2
    continue
  fi
  for f in "${matches[@]}"; do
    copy_file "$f" "$DST/shaders/$(basename "$f")"
  done
done
shopt -u nullglob

# Resolve transitive #include "res://shaders/..." references
python3 - "$SRC" "$DST" <<'PY'
import os, re, shutil, sys
src, dst = sys.argv[1], sys.argv[2]
inc_re = re.compile(r'#include\s+"res://shaders/([^"]+)"')
checked = set()
while True:
    pending = []
    for name in sorted(os.listdir(os.path.join(dst, "shaders"))):
        path = os.path.join(dst, "shaders", name)
        if not os.path.isfile(path) or name in checked:
            continue
        checked.add(name)
        text = open(path, "r", encoding="utf-8", errors="ignore").read()
        for inc in inc_re.findall(text):
            dst_inc = os.path.join(dst, "shaders", inc)
            if not os.path.isfile(dst_inc):
                src_inc = os.path.join(src, "shaders", inc)
                if os.path.isfile(src_inc):
                    os.makedirs(os.path.dirname(dst_inc), exist_ok=True)
                    shutil.copy2(src_inc, dst_inc)
                    print(f"  + transitive include: {inc} (from {name})")
                    pending.append(inc)
                else:
                    print(f"ERROR: Missing shader include {inc} (from {name})", file=sys.stderr)
                    sys.exit(1)
    if not pending:
        break
PY

# 2. Textures
echo "[2/4] Copying textures..."
copy_tree_filtered "$SRC/textures/arena" "$DST/assets/textures/arena"
copy_tree_filtered "$SRC/textures/stratum_e" "$DST/assets/textures/stratum_e"
copy_tree_filtered "$SRC/textures/stratum_d" "$DST/assets/textures/stratum_d"
copy_tree_filtered "$SRC/textures/floor1/trees" "$DST/assets/textures/floor1/trees"

# floor1 selective files: nb3_*, f1_shared_noise.png, leaf_cluster.png
mkdir -p "$DST/assets/textures/floor1"
shopt -s nullglob
for f in "$SRC/textures/floor1/"nb3_* "$SRC/textures/floor1/f1_shared_noise.png" "$SRC/textures/floor1/leaf_cluster.png"; do
  [[ "$f" == *.import || "$f" == *.uid ]] && continue
  [[ -f "$f" ]] && copy_file "$f" "$DST/assets/textures/floor1/$(basename "$f")"
done
shopt -u nullglob

# 3. Models
echo "[3/4] Copying models..."
copy_tree_filtered "$SRC/models/arena/foliage" "$DST/assets/models/arena/foliage"
copy_tree_filtered "$SRC/models/floor1/trees" "$DST/assets/models/floor1/trees"

mkdir -p "$DST/assets/models/arena/terraced"
shopt -s nullglob
for pat in \
  "T_CliffRock_*.glb" \
  "T_CrystalCluster.glb" \
  "T_LanternShrine.glb" \
  "T_BrazierAltar.glb" \
  "T_CrownAltarDais.glb" \
  "T_RuinArch.glb" \
  "T_Viaduct*.glb" \
  "T_DomedChest.glb"; do
  for f in "$SRC/models/arena/terraced/"$pat; do
    copy_file "$f" "$DST/assets/models/arena/terraced/$(basename "$f")"
  done
done

mkdir -p "$DST/assets/models/arena/centre"
for pat in "AC_E_Rock*.glb" "AC_D_StepSlab*.glb"; do
  for f in "$SRC/models/arena/centre/"$pat; do
    copy_file "$f" "$DST/assets/models/arena/centre/$(basename "$f")"
  done
done
shopt -u nullglob

V3_DIRS=(
  hero_vanguard
  aether_silver_longsword
  ruinwake_greatsword
  sunsteel_blade
  weapons
  gear
  f_ore_chunk_pickup
  e_aether_silver_ore_chunk_pickup
  goblin_warlord
  aether_colossus
  fungal
  mycelia
  crypt
  khafre
)
for d in "${V3_DIRS[@]}"; do
  # Skip extracted *_4k.jpg sidecars (GLBs embed their textures internally)
  copy_tree_filtered "$SRC/models/v3/$d" "$DST/assets/models/v3/$d" ! -name '*_4k.jpg'
done

# 4. Audio
echo "[4/4] Copying audio..."
copy_tree_filtered "$SRC/audio/sfx" "$DST/assets/audio/sfx"
copy_tree_filtered "$SRC/audio/music" "$DST/assets/audio/music"

chmod -R u+rw,go+r "$DST/shaders" "$DST/assets"

echo "=== Import Summary ==="
for sub in shaders assets/textures assets/models assets/audio/sfx assets/audio/music; do
  count="$(find "$DST/$sub" -type f | wc -l)"
  size="$(du -sh "$DST/$sub" | cut -f1)"
  echo "  $sub: $count files ($size)"
done
echo "  TOTAL shaders+assets: $(find "$DST/shaders" "$DST/assets" -type f | wc -l) files ($(du -shc "$DST/shaders" "$DST/assets" | tail -n 1 | cut -f1))"
