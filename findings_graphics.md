# Graphics Bug Hunt — Nento Village (BUG-FIND agent 1/5, READ-ONLY)

Date: 2026-12-02 · Engine: Godot 4.7.2 stable (`~/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64`)
Method: code audit of `world/world_builder.gd`, `world/combined_world.gd`, `core/mesh_factory.gd`,
`shaders/*.gdshader`, `world/terrain/world_terrain_data.gd` + visual audit of Boss phone screenshots
and the project's own v1.0.1 captures (`screenshots/after_*.png`) + fresh headless Xvfb captures
(`tools/capture_v101.gd --tag=gfxaudit`, results appended at the end).
STRICT GATE (Boss, 2026-12-02): anything flat / neon / paper-like / lollipop in captures = FAILING bug.

Evidence key:
- BOSS-PURPLE = `~/workspace/user/media_library/image/021b9fae-692f-473e-807b-5fe1cef1ba3d.jpg` (phone)
- BOSS-ROAD  = `~/workspace/user/media_library/image/d93e7352-09eb-4d46-9e55-793001dbe23f.jpg` (phone)
- BOSS-FIELD = `~/workspace/user/media_library/image/image-414bedc4.png` (desktop)
- BOSS-LOBBY = `~/workspace/user/media_library/image/image-cd2de785.png` (lobby vista)
- AFTER-*    = `~/workspace/nento-village/screenshots/after_{spawn_field,house_trees,village,market,pond,bridge}.png` (v1.0.1, current code)

---

## G1 — CRITICAL — Grass tufts render as black-and-white SPIKES, not grass
- Reproduced in: BOSS-FIELD, BOSS-ROAD, BOSS-PURPLE, AFTER-spawn_field, AFTER-house_trees,
  AFTER-village, AFTER-pond — i.e. every capture, desktop and phone. Thousands of instances:
  white/cream pointed tips, black bases, hard triangular silhouettes covering every field.
- Root cause (code): `world_builder.gd:_make_grass_tuft_mesh()` (line ~2436)
  - Blade tip vertex colour is `Color(1.0, 1.0, 0.94)` — near-WHITE; base is grey `(0.52,0.58,0.46)`.
    The mesh's own vertex colours, not green, dominate the look.
  - Every blade vertex normal is forced to `Vector3.UP` on a vertical triangle, material is a lit
    `StandardMaterial3D` with `cull_mode = CULL_DISABLED` (`_build_ground_cover`, line ~2497).
    Back-facing blades get their normal flipped by the renderer → sun dot ≈ 0 → they shade
    BLACK. ~Half of the 7 radiating blades per tuft face away from any camera → black spikes.
  - Blades are single flat triangles 0.30–0.43 m tall (× instance Y scale up to 1.3 ≈ 0.56 m),
    width 0.12–0.16 m, no bend/taper curve — a rigid paper spike by construction.
  - The v1.0.1 "brighten instance colour" fix (line 2492, `(0.62,0.92,0.38)`) did not fix it:
    AFTER-* captures taken after that fix still show white tips / black bases.
- Gate: FAIL. Tufts must read as soft green grass from all angles, no white, no black, no spikes.

## G2 — CRITICAL — PURPLE / violet terrain on phone (Boss screenshot)
- Reproduced in: BOSS-PURPLE — the entire left half of the world (field + road) is flat
  violet/purple; a hard straight boundary separates it from a sandy-beige patch (bottom right)
  and a dark-green rectangle sits under the player. Grass tufts on the purple area render
  yellow/black (their colours are also wrong there).
- Analysis: NO purple colour exists anywhere in terrain code/shaders (grep: no magenta/violet
  albedo). Terrain colour is driven by the splat map stored in vertex COLOR
  (`_build_single_chunk`, `arrays[Mesh.ARRAY_COLOR] = splats`, road= R, farm= G, sand= B) and
  decoded only by `shaders/terrain.gdshader` (`v_splat = COLOR`). Any path where that shader's
  decoding is not what the GPU executes — shader compile failure / fallback on the phone GPU,
  or splat channels being treated as albedo — produces exactly this kind of raw-channel colour
  (R+B = purple where road+sand overlap, solid channel blocks per chunk, straight chunk-edge
  boundaries as seen in the screenshot). The dark-green rectangle under the player is one
  terrain chunk (200 m grid, `_build_single_chunk`) rendering with a different blend than its
  neighbours — chunk-local state, straight edges = chunk boundary.
- NOT reproduced on desktop Mesa in AFTER-* captures (terrain is green there) → device/GPU-path
  specific. Cannot be reproduced on this VM's renderer; needs the fix + a real-device recheck.
- Gate: FAIL (release-blocking). Any non-green/non-road terrain colour on device = fail.

## G3 — HIGH — Lollipop trees: instanced forest is a ball on a stick
- Reproduced in: AFTER-pond, AFTER-bridge, AFTER-market, AFTER-house_trees, BOSS-FIELD —
  rows of perfect green spheres on thin straight trunks, all identical silhouette.
- Root cause (code): `_build_instanced_forest` (line ~3246): crown = ONE `SphereMesh`
  (radius 2.5, height 4.2, only 10 radial segs × 6 rings) per tree at `y + 6.2*sc`; trunk = one
  7-segment cylinder (height 5.2). Only 2 token branches per tree. One sphere + one cylinder
  is a lollipop by construction; low segment counts make the ball faceted/flat-shaded.
  Leaf texture on the crown uses non-triplanar `uv1_scale (2.5,2.5,2.5)` on a sphere → texture
  pinches at the poles and stretches at the equator (see G7).
- Gate: FAIL. Forest must not read as balls-on-sticks at village/pond/bridge distances.

## G4 — HIGH — Terrain is NEON green with visible tiling stripes / contour banding
- Reproduced in: AFTER-spawn_field, AFTER-village, AFTER-pond, AFTER-bridge, BOSS-LOBBY
  (whole-world vista is covered in regular mowing-stripe bands), BOSS-FIELD (lime/neon field).
- Root cause (code): `shaders/terrain.gdshader` — grass texture sampled at world scale 0.055
  (one tile ≈ 18 m) plus a second far sample at 0.011, tinted by saturated multipliers
  (`grass_b (0.95,1.08,0.62)`, dry `(1.25,1.18,0.62)` — values >1.0 push channels into
  clipping/neon), then ACES tonemap + `adjustment_saturation = 1.18` + exposure 1.07 in
  `combined_world.gd:_setup_environment`. The two repeating scales beat against each other
  into visible stripes/moiré, and the 24-seg / 200 m chunk grid (8.33 m per vertex) prints
  contour bands on slopes (pond shore, hills in AFTER-bridge are smooth neon blobs).
- Gate: FAIL. Grass must look like natural varied ground, no stripes, no neon, at lobby-vista
  distance as well as on foot.

## G5 — HIGH — Water renders WHITE / icy, not water (pond + river)
- Reproduced in: AFTER-pond (pond is a white sheet with pale swirls — reads as ice/snow),
  AFTER-bridge (river is a flat cyan-white gradient slab), BOSS-LOBBY (pond white at distance).
- Root cause (code): `shaders/water.gdshader` — `SPECULAR 0.8`, `ROUGHNESS 0.08` under a
  high sun gives a broad blown-out glint across the whole surface on the Mobile renderer;
  fresnel mixes 50 % toward light sky colour `(0.55,0.68,0.78)` at grazing angles (the normal
  view from shore), and shoreline foam `smoothstep(0.45,0.03,depth)*0.6` whitens edges.
  Combined effect: deep/shallow teal colours (`0.05,0.16,0.19` / `0.14,0.42,0.39`) almost
  never visible. One 1600×1600 plane (`build_water_plane`, subdiv 32) also means one flat
  sheet with vertex waves ±~0.05 m (see G10).
- Gate: FAIL. Pond/river must read as water (teal/deep, moving sparkle), not ice or plastic.

## G6 — HIGH — Palm fronds and hardwood crowns are flat PAPER
- Reproduced in: BOSS-ROAD / BOSS-LOBBY (palms read as T-shaped windmills: bare pole + flat
  cross planks), AFTER-spawn_field (acacia/palm silhouettes are flat discs on poles).
- Root cause (code): `_build_village_palms` (line ~3170): each frond is a `BoxMesh`
  0.45 × 0.06 × 2.8 m — a flat plank, no taper, no droop curve, 6 per palm.
  Hardwood crowns (`_build_village_trees` area, line ~3113): 9 flattened `SphereMesh` lobes
  (radius 1 / height 1, scaled y ×0.84) — flat blobs. Wind shader colours are flat
  base→tip mixes with no texture.
- Gate: FAIL (paper-like, per Boss's strict rule).

## G7 — MEDIUM — Texture stretching / wrong texture scale
- Crown leaf texture: non-triplanar UV on spheres → pole pinch + equator stretch (G3 code ref).
- `MeshFactory.make_mat` applies ONE triplanar scale per detail kind (0.32–0.5) to every box
  part regardless of part size: a 24 m warehouse wall, a 0.35 m paddy bund and a 44 m bridge
  deck all get the same texture density; BoxMesh UVs + triplanar on long thin parts
  (bridge rails 0.45×1.0×44 m, bunting line 64 m) smear the texture along the long axis.
- Terrain grass/dirt/asphalt textures repeat every ~14–18 m over a 1600 m world (G4) —
  repetition is visible as pattern, especially on roads (AFTER-village road shows a woven
  mat-like repeating pattern instead of dirt).
- Evidence: AFTER-village (road), AFTER-bridge (deck), AFTER-market (stall wood).

## G8 — MEDIUM — Z-fighting / coplanar-surface risks (thin overlays on terrain)
All of these sit within millimetres of a curved terrain surface whose height is only sampled
at the object's centre point; on slopes the ends must either float or sink, and coplanar
faces flicker:
- Road ruts: `BoxMesh` height **0.004 m** at `terrain + 0.004` (`_build_roadside_detail`,
  line ~2669) — 4 mm thick, 2.15 m long, single centre height sample. (The pale dashed
  strips visible down the dirt road in AFTER-village and BOSS-ROAD are this road-detail
  layer reading as painted lane dashes on a village dirt road — wrong look either way.)
- Market pad tiles: 792 boxes 2.55 m wide on a 2.52 m grid scaled ×1.045 (= 2.66 m) →
  neighbours OVERLAP by ~0.14 m at `terrain + 0.018` with 0.06 m thickness and per-tile
  height samples → stepped, overlapping tile edges (visible grid of seams in AFTER-market,
  where the pad also renders flat pale cream — its instance colour `(0.57,0.48,0.34)` packed
  earth does not come through; the plaza reads as a bleached paper sheet, no dirt texture).
- Puddles: cylinder height 0.006 m at `terrain + 0.012` (line ~2730s).
- Fountain plaza pad (cylinder h 0.25 at +0.08) and warehouse floors (0.25 at +0.1) overlap
  terrain similarly but are thick enough to mostly hide it.
- Window glass/trim stacks in `_build_rural_house` (lines 757–760): glass at z −0.035 and
  cross bars at z −0.06 in front of a frame front face — 25–35 mm offsets, low risk but the
  same pattern.
- Gate: FAIL for ruts + market pad (visible in captures); others = watch items.

## G9 — MEDIUM — Floating / unsupported objects
- Market bunting (line ~1634): a 64 m string is a 0.025 m box at a SINGLE height
  (`get_height(96, line_z) + 3.15`) spanning x 64→128 while terrain/stall heights vary;
  the string is invisible at normal distances, so the 48 paper-triangle flags per row hang
  in mid-air, detached from any visible support — confirmed in AFTER-market (row of coloured
  triangles across the top of frame, no line, not touching the stalls).
- Bunting flags themselves: `PrismMesh` 0.02 m thick — paper triangles (see G6 rule).
- Lily pads at `WATER_LEVEL + 0.025` and the boat at `WATER_LEVEL + 0.02` (lines ~1999,
  2074) sit on a water plane whose vertex shader displaces ±~0.05 m — pads/boat alternately
  float above and sink under the animated surface.
- Instanced-forest branches (line ~3279): branch transform origin offset `+ bdir * 1.05*sc`
  from `y + 4.9*sc` with a 2.6 m cylinder — placement is approximate; some branches detach
  from the trunk/crown silhouette at distance (minor, watch item).
- Scatter pickups (herbs/rice/coconuts/stones, line ~3218): single spheres at `py + 0.18`
  with radius 0.26 — half-buried orbs on the ground; read as coloured balls, not plants
  (paper/flat rule — LOW-MEDIUM, listed for the gate).

## G10 — MEDIUM — Flat / plastic look of built structures (strict-gate failures)
- AFTER-market: stall goods are flat coloured slabs (red/green/yellow boxes), canopies are
  single flat 0.12 m slabs — toy-block look, no cloth/wood grain visible at play distance
  despite textures existing in `MeshFactory.make_mat` (triplanar scale washes them out, G7).
- AFTER-bridge: bridge is a flat brown plank deck on posts; underside/side faces are one
  flat colour. Hills behind are smooth neon blobs (G4).
- Houses in AFTER-house_trees / AFTER-village: flat pastel boxes with flat roofs at distance;
  acceptable silhouette up close, but wall texture is not readable beyond ~20 m.
- Gate: FAIL for market stalls + bridge at current quality bar.

## Checked and NOT found / already fixed (do not re-report)
- Green cone SPIKE trees (v1.0 bug): fixed in v1.0.1 — cones replaced by spheres; the sphere
  replacement is itself G3, but no cone spikes remain in AFTER-* captures.
- Giant logo overlay in gameplay (BOSS image-bea90e78.png): UI bug, already fixed in v1.0.1
  (not a world-graphics bug; not counted here).
- No magenta placeholder materials, missing-texture checkerboards, or null-material meshes
  found in code (grep) — all textures in `assets/textures/` exist and import (512×512 RGB).
- Terrain chunk T-junction cracks: uniform 24-seg grid on all chunks (line ~30) — no seam
  cracks visible in AFTER-* captures; the straight-edged colour block in BOSS-PURPLE is G2.

## Fresh-capture run (this agent)
- Command: `xvfb-run -a -s "-screen 0 1600x900x24" Godot_v4.7.2 --path . --resolution 1600x900
  -s res://tools/capture_v101.gd -- --tag=gfxaudit` → `screenshots/gfxaudit_*.png`
- Attempt 1 (300 s timeout): FAILED to produce shots — log `/tmp/gfx_capture.log`: Vulkan
  unavailable on this VM → fell back to OpenGL/Compatibility on Mesa llvmpipe (software);
  world build did not reach `world_ready` within 300 s under software rendering (other
  parallel test agents were running Godot simultaneously). No script errors in the log
  beyond known ones (FSR2-on-Mobile warning, empty-save JSON parse in title menu).
  NOTE: VM captures therefore render via Compatibility/llvmpipe, not the phone's Mobile
  renderer — colour bugs that are GPU-path specific (G2 purple) cannot be settled here.
- Attempt 2 (`--tag=gfxaudit2`, 900 s): SUCCEEDED — all 6 shots saved (only the bonus
  cycle close-up stage ran past the timeout; irrelevant here):
  `screenshots/gfxaudit2_{spawn_field,village,pond,market,bridge,house_trees}.png`
  (2026-12-02 11:58–12:07, log `/tmp/gfx_capture2.log`).
- FRESH-CAPTURE VERDICT (current code, this agent's own run): G1, G3, G4, G5, G6, G8, G9, G10
  ALL REPRODUCED again in gfxaudit2_* —
  - gfxaudit2_spawn_field: black/white grass spikes everywhere; neon striped terrain;
    white lane-dashes on the dirt road; palm = bare pole with thin cross fronds (windmill);
    the hedge/bund row reads as a dark-green scalloped "caterpillar" wall of half-balls.
  - gfxaudit2_pond: pond is a WHITE sheet (ice), lollipop ball-trees ring it, black spike
    tufts line the shore, contour-striped neon grass.
  - gfxaudit2_market: plaza pad is bleached flat cream with tile seams (no dirt texture);
    stall goods are flat coloured slabs; right stall front renders near-black; bunting
    string renders as a heavy black bar spanning the whole 64 m width whose ends hang in
    open sky beyond the stalls (unsupported/floating), paper-triangle flags beneath it.
  - G2 (purple) NOT reproduced in VM captures (Compatibility/llvmpipe) — remains a
    device-only reproduction from Boss's phone screenshot; treat as open until a real-device
    capture after the fix shows clean terrain.
- The AFTER-* captures used as evidence above are the project's own v1.0.1 captures of the
  CURRENT code (taken 2026-12-02 11:00–11:05), so G1/G3–G10 are reproduced on current code
  regardless of attempt-2 outcome.
