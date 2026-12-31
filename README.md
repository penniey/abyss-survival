# Abyssal Vale — Co-op Playtest Guide

**Abyssal Vale** is a **1–8 player co-op survival & giant-hunting game** built in **Godot 4.8 (Vulkan Forward+)**. Drop into a sprawling `2400 m × 2400 m` **open-sky anime fantasy continent** ringed by mossy karst spires, floating ruin islands, and a sunlit sea of clouds. Gather resources, construct sheltered Valheim-style timber and stone bases, glide across canyon updrafts, and hunt towering **6 m–28 m** giants and colossal bosses using crisp physical melee, bow, and parry combat.

---

## Visual Direction: Slime-Style + Daylight Volumetric God-Rays

- **One cohesive art style:** Every character, monster, weapon, shield, prop, plant, pickup, and built piece shares the **Slime-Style** cel/rim finish — clean painted colors, soft specular highlights, **zero black outlines**, **zero raw PBR clutter**.
- **Bright anime sky & volumetric atmosphere:** Illuminated by a **single world `DirectionalLight3D`** (`WorldSunLight`, owned exclusively by `SubterraneanEnv`) angled diagonally through lush canopies over a `ProceduralSkyMaterial` sky and real **Forward+ Volumetric Fog** god-rays. Local crystals, campfires, braziers, lanterns, shrines, and boss cores add colorful contrast within a hard budget of `<= 8` shadow-casting lights for smooth frame rates.
- **Open-sky distant vista:** `48` monumental mossy karst spires, `18` floating ruin islands, and sunlit cloud banks ring the horizon across all three regions.

---

## Regions, Progression & Colossal Bosses

Explore three interconnected regions across a `2400 m × 2400 m` continent. Defeating each region's colossal boss unlocks the next crafting tier, pickaxe, furnace, and glider upgrade.

| Tier | Region | Mood & Landmarks | Key Monsters | Colossal Boss & Summon | Unlocks |
|---|---|---|---|---|---|
| **1** | **Forest Dungeon Ruins** *(HUD: `FOREST RUINS`)* | Bright sunlit cerulean sky, diagonal god-rays, Ghibli emerald grass & towering oak/ash canopies, moss-draped stone ruin arches & breach roots, glowing cyan crystal veins, Standing Stones | Cave Boar (1.6 m), Stone-Back Brute (6 m), Hollow Warlord (9 m), Cliff Stalker (12 m) | **Aether Colossus** (18 m) — Crown Altar (`3× aether_shard`) | `colossus_heartstone` — Smelter, Kiln, Forge, Aether Pickaxe, Glider T2 |
| **2** | **Mystic Spore Jungle** *(HUD: `SPORE JUNGLE`)* | Turquoise canopy mist & emerald shafts, organic moss shorelines, giant glowing jade/violet-magenta mushrooms, crimson exotic jungle flora, hanging vines, teal caustic pools | Sporeling (2.2 m), Rotcap Brute (10 m), Abyssal Moth (14 m), Splitjaw Serpent (28 m) | **Mycelia Sovereign** (20 m) — Spore Altar (`3× spore_crown`) | `sovereign_resin_core` — Blast Furnace, Masonry, Sunsteel Pickaxe, Glider T3 |
| **3** | **Frostbound Peaks** *(HUD: `FROST PEAKS`)* | Crisp alpine sky & glacial light, painted snow & blue-slate cliffs, snow-laden pines, ice-lotus & sapphire ice crystals, frosted ancient stone ruins with roaring amber fire braziers | Crypt Scarab (2.4 m), Ushabti Colossus (11 m), Scarab Juggernaut (10 m), Gilded Falcon Titan (16 m) | **Khafre, Sunless Colossus** (24 m) — Pharaoh Dais (`3× pharaoh_relic`) | `crown_of_khafre` — Crown Trophy boon |

**Content snapshot:** `140` items (`data/items.json`), `131` recipes (`data/recipes.json`, including `36` snap-together wood/stone/station/portal build pieces), `8` passive skills (`1–100`), `3` food slots, Rested comfort buffs, paired **Waystone Portals**, death **Gravestones**, and `3` sculpted anime gliders (`glider_t1`–`t3`, stowed compactly on foot and expanding full-span mid-air).

---

## Controls

> **Important:** Abyssal Vale has **NO mana bar, NO active ability slots, and NO ultimates.** Combat is pure stamina-managed melee combos, heavy attacks, directional blocking, **perfect parrying**, dodge rolling, bow weakpoint shots, and glider traversal.

| Action | Key / Mouse | Notes |
|---|---|---|
| Move | `W` `A` `S` `D` | Camera-relative movement |
| Sprint | `Shift` | Uses stamina |
| Light Attack / Harvest / Place | `Left Mouse` | Combos, chopping trees, mining ore, placing builds |
| Heavy Attack | `F` | High poise damage against giants |
| Block / Perfect Parry / Bow Aim | `Right Mouse` | Timed block triggers **Perfect Parry** stun & rally reclaim; draws bow when equipped |
| Jump / Deploy Glider | `Space` | Jump on ground; press mid-air to deploy glider and ride canyon updrafts |
| Slide | `C` | Momentum slope slide |
| Dodge Roll | `Ctrl` / `Alt` | I-frames + stamina refund on perfect dodge |
| Interact / Pickup / Summon | `E` | Forage, loot gravestones, open chests, use portals, summon bosses |
| Build Menu | `B` | Opens hammer piece picker (36 pieces across 6 tabs) |
| Inventory & Crafting | `Tab` or `I` | 32-slot backpack, 7 gear slots, stations & upgrades |
| Progression Codex | `H` | Tracks the 3 boss tiers & 8 passive skills (`1–100`) |
| World Map | `M` | Pan/zoom `2400 m × 2400 m` fog-of-war map, pins & co-op pings (`P` / middle-click) |
| Hotbar Slots | `1`–`8` | Quick-equip weapons, tools, food, build hammer |
| Pause Menu | `Esc` | Closes open panel, or opens Save, Settings, Controls, Copy Host Info, Leave / Quit |

---

## How to Play With Friends (Co-op, 2–8 Players)

Abyssal Vale uses **host-authoritative ENet networking** on **UDP port `2456`** with optional server password and automatic co-op monster scaling (`1–8` players).

### Option A: LAN (Same Home Network)
1. **Host:** Launch Abyssal Vale -> **Host Co-op World** -> choose World & Character (pick one of 8 Slime-Style dye palettes!) -> keep port `2456` -> start.
2. Share your local LAN IP (e.g. `192.168.1.42`).
3. **Friends:** Launch -> **Join Friend** -> enter Host's LAN IP, port `2456`, and optional password -> connect.

### Option B: Virtual LAN (Easiest Online — Zero Port Forwarding)
Recommended tools: **Tailscale** (free & fast), **ZeroTier**, or **Radmin VPN**.
1. Host and all friends install the VPN tool and join the **same network / tailnet**.
2. Host copies their virtual LAN IP (e.g. Tailscale `100.x.y.z`) from **Pause Menu -> Copy Host Info**.
3. Friends enter that virtual IP, port `2456`, and password in **Join Friend**.

### Option C: Direct Internet (Port Forwarding)
1. Forward **UDP port `2456`** on the host router to the host PC's LAN IP.
2. Allow `AbyssalVale.exe` / `AbyssalVale.x86_64` through Windows Defender Firewall / `ufw` for UDP `2456`.
3. Friends connect to the host's public IP on port `2456`.

---

## World Saves vs. Portable Character Saves

Abyssal Vale uses Valheim-style **split persistence** stored atomically (`.tmp` -> rename + `.bak` backup) under Godot's user data directory (`Abyssal Vale`):

- **Worlds (`user://worlds/<name>.json`):** Seed, harvested trees/ores, placed build pieces & chest contents, paired Waystone Portal tags, defeated boss keys, placed trophies, and map pins/fog-of-war. Owned by the **host**.
- **Characters (`user://characters/<name>.json`):** Inventory, equipped gear, glider tier, skill progress, dye palette, and appearance. Portable — bring your character into any friend's hosted world!

*(Custom user dir set by `config/use_custom_user_dir=true` in `project.godot`: `Godot/app_userdata/Abyssal Vale`.)*

---

## Graphics Preset Tips (Lower-End GPUs & Laptops)

Open **Pause -> Settings** (saved to `user://settings.cfg`):
- **High:** Full Volumetric Fog density & resolution, SDFGI enabled (best visual mood on RTX/RX desktop GPUs).
- **Medium:** Balanced Volumetric Fog without SDFGI (great default for mid-range laptops).
- **Low:** Reduced fog quality and lighter post-processing (recommended for integrated GPUs / older laptops).
- Lowering display resolution or keeping MSAA modest also helps significantly since Forward+ Volumetric Fog scales with screen pixels.

---

## Building & Running Automated Tests

### Run from Source (Godot 4.8-stable)
```bash
godot --path .
```

### Run the Full 4-Shard Headless Test Suite
```bash
bash tools/run_tests.sh
```
Override the Godot binary path with `GODOT_BIN=/path/to/godot bash tools/run_tests.sh`.

All 4 shards must exit `0` with `0` failures and zero `SCRIPT ERROR`, `Parse Error`, `SHADER ERROR`, or `PUSH_ERROR` lines:
- **Shard 0:** World generation, regions, Slime-Style shaders, environment (`BG_SKY`, single sun, Volumetric Fog), chunks, foliage & stones
- **Shard 1:** Player movement, melee/bow/glider combat, all 12 giant monsters & 3 colossal bosses
- **Shard 2:** Data (`items.json`, `recipes.json`), inventory, saves, networking & survival/building/POI systems
- **Shard 3:** Loopback 2-peer ENet co-op integration, full Tier 0 -> Boss 3 E2E progression & 600-frame soak stability

### Playtest Export Builds (CI)
Trigger `.github/workflows/build-playtest.yml` via **Actions -> Build Playtest Packages -> Run workflow** (or push a `v*` tag) to produce downloadable **Windows Desktop** (`AbyssalVale.exe`) and **Linux/X11** (`AbyssalVale.x86_64`) zip artifacts.
