# Nento Village — v1.0 Plan, Audit & Completion Record

**Game:** Nento Village (Godot, 3D open-world village survival)
**Release:** v1.0.0 — Android APK + Windows .exe, GitHub Release
**Engine used:** Godot 4.7.2 stable (project was authored against a "4.8" dev
feature tag; 4.8 stable does not exist yet, so the closest stable, 4.7.2, is
used and `config/features` was updated to `"4.7", "Mobile"` — no project
format migration beyond that tag).

---

## 1. Project structure audit (as received)

```
project.godot          main scene res://scenes/main.tscn, 7 autoloads
core/                  EventBus, GameManager, SaveManager, TimeWeather,
                       AudioManager, Cartography, MeshFactory
entities/player/       player_controller, imon_rig (character), inventory,
                       vitals, progress
entities/npcs/         npc_character (dialogue, errands, schedules)
entities/threats/      wildlife_ai (boars/raiders)
entities/vehicles/     village_cycle (rideable bicycle)
world/                 combined_world, world_builder (3,124 lines),
                       terrain data (1600m x 1600m, HALF_SIZE 800),
                       interactable_props (harvest/loot/campfire/sleep)
systems/items/         item_database (items, recipes, buildables)
ui/                    UiKit, survival HUD, minimap, world map, menus
                       (title / pause / death / inventory / shop / journal)
assets/audio/          15 synthesized WAV effects + ambient loops
scenes/                main.tscn + main.gd coordinator
```

- ~13,700 lines of GDScript, ~8,800 nodes in the built world.
- All 7 autoloads present and wired; main menu → play flow, pause, death →
  respawn, save/load, shop, journal, quests (6 chapters) all exist.
- Export presets as received: **Windows only — no Android preset.**
- The game was almost runnable (author had played it). Audit confirmed this:
  it boots and plays. The bugs below are what the audit actually found.

## 2. Bug list — found with evidence, fixed, verified

| # | Bug | How reproduced | Fix | Verified |
|---|-----|----------------|-----|----------|
| B1 | **Parse error**: `village_cycle.gd:172` — `var arm_y := -0.14 * side` cannot infer type (loop var is Variant). Broke main scene load on Godot 4.7.2. | `godot --headless --import` → `SCRIPT ERROR: Parse Error … village_cycle.gd:172`, cascading compile failures in world_builder/combined_world/main. | Annotated `var arm_y: float`. | Import + run: zero script errors. |
| B2 | **Game freeze (infinite loop)**: HUD notification trim used `queue_free()` inside `while get_child_count() > 5` — queue_free is deferred, so the count never drops and the loop never exits. | Headless repro: fishing twice at the pond. The 6th rapid notification (2 quest/XP + welcome + catch…) hung the process inside `SurvivalHUD._on_notification` (traced with instrumentation; memory/CPU climbed until OOM-killed). | `remove_child()` the oldest panel before `queue_free()`. | 12 consecutive fishing catches + all validation suites pass, memory stable ~203 MB. |
| B3 | **No Android path at all**: Forward+ renderer + Jolt physics + Windows-only preset + PC-only controls. | Export preset inspection; project settings inspection. | Mobile renderer, GodotPhysics, Android preset, touch controls (below). | APK built, signed, verified (see report). |
| B4 | **Fonts missing on Android**: UiKit SystemFont only listed "Segoe UI"/"Arial". | Code inspection of `ui/common/ui_kit.gd`. | Added Roboto / Noto Sans / Droid Sans / sans-serif fallbacks. | Code-verified; Android uses Roboto natively. |

### Checked and found CORRECT (left alone)
- Collisions: player capsule (r 0.34 × h 1.76), NPC/wildlife/cycle
  CharacterBody colliders, terrain trimesh, building/prop StaticBodies,
  water areas — player walks, teleports to pond/market/far corners and
  respawns without falling through (validation suite A/B).
- Save/load round-trip incl. inventory restore; corrupt-save JSON rejected
  gracefully (returns false, no crash).
- Pause/resume, death → respawn with vitals reset.
- Eating (cooked fish +40 hunger path), fishing, cycling (mount/pedal/
  dismount, ~7–9 m travelled in test), building placement (campfire via
  build mode), crafting recipes, campfire cooking gates.

## 3. Physics

- Player/NPC/wildlife/cycle: CharacterBody3D + capsule shapes, floor snap
  0.35, max floor angle 48°. Terrain: trimesh StaticBody from the heightmap
  mesh. Props/buildings: box/cylinder StaticBodies. World is bounded by
  terrain/water design (no invisible-wall system existed; none added).
- **Engine change for Android:** project used **Jolt Physics**. Jolt is not
  shipped in Godot's Android export templates for 4.7, so physics was
  switched to the built-in **GodotPhysics** (`3d/physics_engine`), which is
  fully supported on Android/Windows. All validation re-run green after the
  switch.

## 4. Features — existing verified + added for v1.0

### Existing (verified working end-to-end headlessly)
Survival vitals (health/stamina/hunger/thirst/warmth/wetness/sickness) ·
inventory + hotbar + weight · items/recipes/buildables database · eating &
drinking · cooking/boiling at campfires · fishing at pond/river · gathering
& chopping · crafting · building (ghost + placement + persistence) · quests
(6 chapters) + NPC errands · NPC dialogue/shop/trading · wildlife threats ·
day/night + weather (rain/wind/thunder) · minimap + world map + waypoints ·
journal/progress (levels, XP, coins, reputation, skills) · cycle vehicle ·
sleep spots · save/load · title/pause/death menus · settings (graphics
presets, sensitivity) · ambient animals + positional audio.

### Added in v1.0 (the genuinely missing essentials)
1. **Blocky character rebuild** — the sculpted humanoid rig was replaced
   with a crisp Minecraft-like cube character (big cube head with pixel
   face, blocky torso/arms/legs/boots) on the *same* pivot hierarchy and
   animation API (`create_character`, `update_animation`,
   `update_cycling_animation`, `set_equipped_tool`, swing/first-person/
   flashlight). Player + all NPCs use it; hair styles, headwear (topi,
   turban, dupatta, straw hat, cap, scarf), outfits (kurta, vest, apron,
   sari, shawl), accessories and held tools preserved.
2. **Farming loop** — new `FARM_PLOT` interactable: plant 1 Harvested Rice
   as seed → grows (90 s, visible sprout stages) → harvest +3 rice. 8 plots:
   6 at the Eastern Terraces farm, 2 by the village well. (Before, rice
   could only be gathered wild — there was no plant/grow cycle.)
3. **Mobile touch controls** — virtual joystick (left), look-drag (right
   side), USE / E / JUMP / RUN-latch / PACK / MAP / pause buttons; shown
   only on touchscreen devices while playing; PC controls untouched.
   Buttons inject real input actions so all existing handlers work.
4. **UI polish** — blocky square-corner theme (radius 4/3, 2 px borders)
   matching the new character style; Android font fallbacks; title-screen
   help text switches to touch instructions on touchscreen devices.
5. **Android build configuration** — Mobile renderer (Forward+ does not
   run on most Android GPUs), ETC2/ASTC texture import enabled, landscape
   orientation, render-scale/graphics presets already in-game apply.

## 5. Build & release (v1.0.0)

- Android preset: package `com.nentovillage.game`, version 1.0.0 (code 1),
  arm64-v8a, landscape, app name **"Nento Village"**.
- Release keystore generated locally (`keystore/`, git-ignored; credentials
  in `KEYSTORE.txt` next to it, also git-ignored). APK is exported by Godot
  and then signed with the release key via `apksigner` so no password ever
  lands in the committed preset file.
- Windows preset kept from the original project; .exe exported with the
  same templates.
- Verification: headless import + full gameplay validation suites (35
  checks) with zero script errors; `apksigner verify`; `aapt dump badging`
  (package, version, label); APK contents inspected.

## 6. Roadmap — v1.1 multiplayer (planned, NOT in v1.0)

Per the project owner's direction (2026-12-02): v1.0 ships stable
single-player. Multiplayer is a separate, later release — no untested
netcode ships.

- **Tech (final decision, 2026-12-02):** Godot's **built-in** multiplayer
  support only — high-level MultiplayerAPI over ENet. No third-party
  netcode or game backend.
- **NO public servers** — the public-server idea (30 players, VPS-hosted)
  was evaluated and **cancelled** by the project owner. **Private,
  player-hosted servers only**: a player hosts from inside their own game
  (listen server) or runs the dedicated-server build themselves; friends
  join by IP / invite code.
- **Cap:** max **20 players per server, hard cap**. The server owner sets
  a custom server name / branding.
- **World:** expand the world from 1600 m to **4000 m** total for
  multiplayer; Minecraft-style **chunk-based rendering** — only chunks
  within render distance are fully rendered, with **fog** (কুয়াশা)
  beyond the render distance so far areas fade instead of popping in.
- **Hosting cost: zero by design.** With no public servers, no VPS is
  needed at all — public-server hosting options (Linux VPS, Oracle Cloud
  Always Free, Render) were evaluated and are no longer part of the plan
  (Render additionally cannot serve UDP/ENet traffic at all). Firebase is
  **optional support only** (accounts, server list, cloud saves) if a
  future feature needs it — it is not required by the core plan and
  cannot host the game server itself.
- **Scope to build then:** player replication (blocky rigs already share
  one API), shared building placement, host-authoritative survival state
  (time/weather, NPCs, wildlife, farming growth), chat, join by IP/code.

---

## v1.0.1 (2026-12-02) — shipped changes
Phone-load fix (async world build + boot splash + loading screen), locked
shield-emblem logo, E-interact fix (ray exception + proximity fallback),
cycle seat fix, collision pass (forest/benches), bench sitting, textured
map (grass/dirt/asphalt/plaster/brick/wood/stone/leaf), optimized shaders
(terrain/water/wind_foliage), tree rebuild (bark/branches/layered canopy),
lobby + settings (both platforms, 8-day multiplayer countdown), NPC Bangla
voice greetings, market food (burger etc.) + stall keepers, rain fixes
(bounded spells + indoor shelter), zombies + iron sword, +6 houses
(16 total), dogs/cats added to ambient animals, ~19 NPCs.

## v1.0.2 — tracked next items
- More NPC role-specific Bangla voice lines (fisherman/elder/weaver/etc.)
  and animal ambient sounds (dog bark, cat meow, cow moo).
- Farm crop growth persistence across save/load (known v1.0 limitation).
- Deeper tree variety pass (banana/jackfruit shapes) + LOD check on device.
- Real-device FPS profiling on a mid-range phone; tune Auto preset.
- v1.1 multiplayer per plan above (private hosted, max 20).

## v1.0.2 (2026-12-02) — shipped changes (team build: 5 design + 5 bug-find + 10 implementers)
- PURPLE TERRAIN (Android GPU): terrain shader simplified (fbm loop removed,
  3 texture calls, tints <=1.0), mipmaps enabled on all terrain textures,
  free CC0 textures wired (ambientCG grass/dirt, Poly Haven asphalt),
  VRAM-compressed with ETC2+ASTC variants, saturation 1.18->1.04.
  NOTE: purple was device-only; close-out needs Boss's phone capture.
- Grass tufts rebuilt (green gradient, bent normals, no white/black spikes),
  per-cell MultiMesh + tier cluster budgets (Low 2500 / Med 5000 / High 8000).
  Instances: 48,942 (all tiers, v1.0.1) -> Low 18,914 / Med 31,458 / High 46,065.
- Trees: Kenney Nature Kit GLBs (instanced forest + village shade trees),
  multi-lobe procedural fallback; palms no longer BoxMesh planks.
- Market: zone fixed to the actual pad (was 78m circle offset 30m — banner
  fired on empty fields), 15 themed stalls with Kenney shells + always-on
  themed colour canopies, shaped goods, centre well, food court, single-mesh
  pad (was 792 overlapping tiles); houses 7-16 added to map; yard kits on
  all houses.
- Water: natural blue-green (near-white pixels 54% -> 0% at pond), depth
  texture removed (Mobile risk), foam only at shoreline.
- Mobile touch: 2x2 grid of 92px buttons (RUN/JUMP/USE/E), zoom pill
  (24px clear of JUMP), PACK relocated (72px clear), pause visible,
  joystick 180px uncovered, build-mode Rotate/Cancel buttons, resize-safe
  anchored layout, zero overlaps (rect-verified).
- Mobile HUD diet: minimap 180 wide, quest one-liner (tap expands),
  player card 252x84, location pill hidden, hotbar 48px, no PC key hints,
  vitals slim beside joystick. PC HUD unchanged.
- Optimization: Low = sun shadows OFF + render scale 0.70 + foliage 200m
  + AI tick throttling (NPC/wildlife/ambient, distance-tiered) + light
  culling as player moves (56 lights); fog preset dead-code fixed;
  screenshots/tools excluded from exports (~7.8MB saved).
- Settings bugs: shadows OFF now survives restart (B1), quality<->render
  scale single source of truth, legacy menu desync fixed, corrupt-save
  JSON error silenced, touch prompts no longer cite PC keys.
- Free assets: 1.78MB CC0 (Kenney Nature/Fantasy Town/Foliage Sprites,
  ambientCG, Poly Haven) — assets/THIRD_PARTY_CREDITS.md. Quaternius
  download was itch-gated; Kenney covers it.
- Still pending (honest): role NPC voice lines + animal sounds (was the
  lowest-priority workstream, cut), farm persistence, on-device FPS and
  purple close-out — Boss retest on phone is the final gate.
