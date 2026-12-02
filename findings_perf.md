# Nento Village — Performance Findings (Bug-Find Agent 4/5, READ-ONLY)

Date: 2026-12-02 · Project: `~/workspace/nento-village/` · Engine: Godot **4.7.2.stable**
(`~/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64`) · No source files edited.

## Method & limits (read this first)

- Probe: `tools/v102_perf.gd`, run as instructed for each preset:
  `godot --headless --path . -s res://tools/v102_perf.gd -- --preset=<Low|Medium|High>`
  (240 measured frames after 60 settle frames, full world build + lobby → single player).
- **Draw calls / objects rendered = 0 in every run.** `--headless` uses Godot's dummy
  RenderingServer, so `RENDER_TOTAL_DRAW_CALLS_IN_FRAME` / `RENDER_TOTAL_OBJECTS_IN_FRAME`
  never populate. The probe's own header says it expects llvmpipe (a real display).
- A non-headless retry under Xvfb (`xvfb-run … --rendering-driver opengl3`, Low) was attempted:
  it hit the 240 s timeout with **no PERF line** (Compatibility/OpenGL path against a
  Mobile-renderer project on llvmpipe is too slow / mismatched on this VM). **No draw-call
  number is obtainable on this VM** — draw calls must be measured on a real phone/PC build.
- `avg_frame_ms` below is therefore a **CPU-side proxy only** (script + scene-tree + physics,
  no GPU render cost), on a shared 1.5-CPU VM. It varies wildly between identical runs
  (Low: 6.97 ms vs 24.52 ms) — treat it as "same order of magnitude", never as phone FPS.
- Every run also printed the pre-existing non-perf error
  `game_menus.gd:339 Parse JSON failed` in `_read_save_summary` (noted for completeness).

## BEFORE numbers per tier

| Metric | Low | Medium | High | Source |
|---|---|---|---|---|
| Nodes in main scene tree | 13,102 / 13,090 (2 runs) | 13,090 | 13,102 / 13,102 (2 runs) | probe `nodes=` |
| MultiMesh instances (total) | **48,942** | **48,942** | **48,942** | probe `multimesh_instances=` |
| MultiMesh nodes | 16 | 16 | 16 | probe `multimesh_nodes=` |
| avg_frame_ms (headless CPU proxy, per run) | 6.97, 24.52 | 17.05 | 13.44, 12.22 | probe `avg_frame_ms=` |
| max_draw_calls | 0 (dummy renderer — invalid) | 0 (invalid) | 0 (invalid) | probe |
| objects_rendered | 0 (invalid) | 0 (invalid) | 0 (invalid) | probe |
| render_scale (`game_manager.gd:225-231`) | 0.70 | 0.85 | 1.00 | code |
| 3D scaling mode on Mobile renderer | Bilinear (FSR ignored) | Bilinear | Bilinear | `game_manager.gd:328-338` |
| MSAA 3D | Off | Off | 2× | `game_manager.gd:339` |
| Shadow atlas / mode / max distance | 1024 / Orthogonal / 70 m | 2048 / Parallel 2-split / 130 m | 4096 / Parallel 4-split / 250 m | `combined_world.gd:91-160` |
| Shadows on Low | **still enabled** (`shadow_enabled = true`) | enabled | enabled | `combined_world.gd` Low branch |
| Camera far plane | 360 m | 620 m | 920 m | `player_controller.gd:598-606` |
| Foliage visibility_range_end | 560 × 0.52 ≈ **291 m** | 560 × 0.80 = **448 m** | 560 × 1.0 = **560 m** | `combined_world.gd:152-155` |
| Rain particles (when raining) | 350 | 850 | 1,400 | `combined_world.gd` |
| Terrain shader detail_level | 0.0 | 1.0 | 1.0 | `combined_world.gd` |
| Interior OmniLights | only within 28 m of player visible | all visible | all visible | `combined_world.gd:156-158` |

Node count wobbles by ±12 between identical-preset runs (13,090 vs 13,102) — random
ambient spawns, not a tier effect.

## Static counts (codebase / assets)

| Item | Value | Evidence |
|---|---|---|
| World size | 1600 × 1600 m, single scene, no chunk streaming/unloading | `world_builder.gd:144` plane 1600², `cartography.gd:7-8` |
| GDScript files | 41 (incl. tools) | `find -name "*.gd"` |
| `_process`/`_physics_process` definitions | 25 total, ~17 in runtime code (rest are tools) | grep |
| World textures | 10 × PNG, all **512×512** (grass, dirt, stone, asphalt, brick, wood, plaster, tin, roof_tile, leaf) | `assets/textures/` |
| Texture import mode | **compress/mode=0 (Lossless), `vram_texture: false`, mipmaps/generate=false** for the world textures checked (grass + screenshots) | `assets/textures/grass.png.import` |
| Project VRAM-compression flag | `textures/vram_compression/import_etc2_astc=true` — **inert**, because no texture uses VRAM-compressed import mode | `project.godot` [rendering] |
| Largest imported texture in APK | branding logo WebP → **1,544,188 B `.ctex`** (source WebP only 375,206 B) | APK listing |
| `assets/` total | 7.0 MB, 77 files | `du` |
| `screenshots/` total (source) | **11 MB**, 12 PNGs + `.import` files (so they are imported resources) | `ls screenshots/` |
| Export presets | both Windows + Android: `exclude_filter=""` — **nothing excluded** | `export_presets.cfg` |

## APK audit — `build/NentoVillage.apk` (68,080,134 B, v1.0.1)

317 zip entries, 169,063,853 B uncompressed.

| Component | Stored in APK | Notes |
|---|---|---|
| **TOTAL APK file** | **68,080,134 B (65 MiB)** | |
| Native libs `lib/` (4 files) | 50.31 MB (**~77 % of the APK**) | **Two ABIs**: `arm64-v8a` godot .so 71.1 MB + `x86_64` godot .so 74.1 MB (uncompressed) + libc++ ×2. x86_64 alone ≈ half of this — it serves emulators/Chromebooks, not phones. |
| `assets/` (game PCK content) | 14.09 MB | 200 entries |
| **↳ screenshots bloat (CONFIRMED)** | **7.80 MB stored, 12 `.ctex` files** | `after_bridge / after_house_trees / after_market / after_pond / after_spawn_field / after_village / before_spawn_field / ui_loading / ui_lobby_desktop / ui_lobby_phone / ui_settings_desktop / ui_settings_phone` — dev screenshots from `screenshots/` shipped inside the game APK, uncompressed (stored = uncompressed size). ≈ **11.5 % of the whole APK** is screenshots. This is the v1.0.1 leak noted in PLAN.md, still present in this build. |
| ↳ all imported `.ctex` | 12.84 MB of the 14.09 MB assets | 29 files |
| ↳ logo WebP `.ctex` | 1.54 MB | single largest game asset in the APK |
| `classes.dex` | 1.79 MB stored (5.14 MB raw) | |

The Windows build has the same leak: `build/NentoVillage.exe` (123,400,648 B, embedded PCK)
contains the screenshot resource names (`after_village` etc. found in the binary) — expected,
since both presets share `exclude_filter=""`.

## Top bottlenecks (ranked, with evidence)

### P1 — "Low" does not reduce scene/CPU cost at all; it only turns GPU knobs
All three tiers build the **identical** world: 13,090–13,102 nodes and exactly **48,942
MultiMesh instances** on Low, Medium and High (probe table above). `apply_quality_preset`
(`combined_world.gd:91-160`, `game_manager.gd:219-342`) changes only render_scale, shadow
atlas/distance, camera far, foliage visibility range, rain count and light visibility.
Node count, instance count, physics bodies, NPC/animal/threat AI and per-frame scripts are
untouched. On a low-end phone the CPU side (scene tree, physics, ~17 `_process` scripts) is
often the bottleneck — Low gives it **zero** relief. This matches the standing complaint
that "Low graphics doesn't actually optimize / run smooth, it just changes a label"
(the GPU half does change; the CPU half does not).

### P2 — Whole 1600×1600 m world is always resident; MultiMesh gives no per-instance culling
One scene holds everything (no chunk load/unload). The 48,942 instances live in just 16
`MultiMeshInstance3D` nodes; Godot culls a MultiMesh as **one unit** (its whole AABB), so a
forest/grass MultiMesh that is even partly in view submits **all** its instances every frame,
on every tier. Mitigations present: tree trunk/crown MMIs are in group `foliage_lod` with
visibility ranges. Gaps found:
- Tree **branch** MMI (`world_builder.gd` ~3340s): no `foliage_lod` group, no
  `visibility_range_end` — branches render out to camera far (920 m on High) always.
- `apply_quality_preset` overwrites every `foliage_lod` node's range with the single uniform
  `560 × mult` value, discarding the per-type ranges set at build time (trunk 480 m,
  crown 520 m — `world_builder.gd:3295,3347`).
- Trunk + crown MMIs keep default `cast_shadow = ON` (only the branch MMI explicitly sets
  `SHADOW_CASTING_SETTING_OFF`), so the shadow pass re-renders the instanced forest;
  on Low the shadow map is still rendered every frame (1024 atlas, 70 m ortho).

### P3 — Textures are not VRAM-compressed and have no mipmaps (phone GPU bandwidth/memory)
World textures import with `compress/mode=0` (Lossless) and `mipmaps/generate=false`
(`grass.png.import`; same pattern on the screenshot imports). Consequences on a phone:
each 512×512 texture occupies **1 MiB of VRAM uncompressed** (RGBA8) instead of ~0.13–0.25 MiB
ETC2/ASTC, and with no mipmaps the GPU samples full-resolution textures at every distance —
more bandwidth, more cache misses, visible shimmer. The project's
`import_etc2_astc=true` flag does nothing until the textures' import mode is switched to
VRAM Compressed. 10 world textures + 1024×1024 logo (4 MiB VRAM) + UI textures all pay this.

### P4 — APK size: 7.80 MB screenshots + dual-ABI native libs
See APK audit above. Two independent, cheap wins: (a) exclude `screenshots/**` from exports
(preset `exclude_filter` is empty) → −7.8 MB (~11.5 % of APK); (b) the x86_64 ABI roughly
doubles the native-lib payload (50.3 MB stored total) — an arm64-only phone build would
drop ≈ 25 MB stored. (Trade-off: x86_64 is needed for most Android emulators/Chromebooks;
that is a shipping decision, but it should be a conscious one.)

### P5 — Per-frame full redraws and per-frame group scans in gameplay scripts
- `ui/hud/minimap.gd:22-24`: `_process` calls `queue_redraw()` **every frame**; `_draw`
  re-plots markers/edge pointers each time. `ui/map/world_map_canvas.gd:26-28` does the
  same pattern.
- `entities/player/player_controller.gd`: in the per-frame path, `_check_near_campfire()`
  (line 325) iterates `get_nodes_in_group("lit_fire")`, and `_update_interaction_ray()`
  (line 338 → 375) falls back **every frame the ray misses** to
  `_find_nearby_interactable(2.8)` (line 406/428), which scans the full
  `cycles` + `interactables` groups with a `distance_to` per node. `get_nodes_in_group`
  allocates a fresh array per call. Individually small, but it runs at frame rate forever,
  on top of P1's fixed CPU load, and none of it is throttled (e.g. to 10 Hz) or cached.

### P6 — Lights: many OmniLights, tier handling is visibility-only
11 `OmniLight3D.new()` creation sites (`world_builder.gd`: porch, stall, campfire, lamp,
garden, house interiors ×N, market…). On Medium/High **all** are visible simultaneously;
on Low, distant ones are hidden only at the moment the preset is applied
(`combined_world.gd:156-158` checks player distance once — it is not re-evaluated as the
player moves, so walking into a new area on Low does not re-enable/disable lights until
the preset is re-applied). Mobile renderer forward lighting pays per-light cost per object.

### P7 — The perf probe itself cannot measure rendering (tooling gap)
As detailed under Method: headless ⇒ draw calls/objects always 0, and frame-time variance
between identical runs is >3× (6.97 vs 24.52 ms for Low). There is currently **no trustworthy
before/after FPS or draw-call baseline** for the v1.0.2 "Low must actually optimize" work.
A baseline needs a windowed run (real GPU or llvmpipe with matching renderer) or an
on-device capture; until then, claims about tier FPS differences are unverifiable from
this probe.

## Suggested fix order (for the fixing agents — not done here, read-only run)

1. Exclude `screenshots/**` in both export presets; re-export → verify APK drops ≈ 7.8 MB.
2. Switch world/branding textures to VRAM-compressed import + generate mipmaps.
3. Make Low a real tier: reduce MultiMesh instance counts at build/preset time (grass tufts,
   shrubs, flower heads are the big instanced sets), disable tree shadow casting on Low,
   and consider `shadow_enabled = false` on Low instead of a 1024 atlas.
4. Add `foliage_lod`/visibility ranges to the branch MMI (and audit the other 13 MMIs);
   stop `apply_quality_preset` from flattening per-type ranges.
5. Throttle minimap redraw and the player's group scans (cache group arrays, 5–10 Hz
   proximity checks); re-evaluate interior-light visibility as the player moves.
6. Decide the ABI story deliberately (arm64-only phone APK vs keeping x86_64).
7. Get one real rendered baseline (device or windowed llvmpipe with the Mobile renderer)
   before claiming tier FPS gains.
