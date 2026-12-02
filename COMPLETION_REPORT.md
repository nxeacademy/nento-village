# Nento Village v1.0.0 — Completion Report

**Date:** 2026-12-02 · **Engine:** Godot 4.7.2.stable (project tag said "4.8";
no 4.8 stable exists — closest stable used, `config/features` updated to
`"4.7", "Mobile"`, no format migration) · **JDK:** Temurin 17.0.21 ·
**Android SDK:** platform 35, build-tools 35.0.0 (template targetSdk 36)

## What was incomplete / broken — and what was done

1. **Parse error (game would not load on 4.7.2)** — `village_cycle.gd:172`
   un-inferable `:=` type. Fixed with explicit `float` annotation.
   *Repro:* headless `--import` script errors → after fix, zero errors.
2. **Freeze bug (serious, gameplay-reachable)** — HUD notification trim loop
   called deferred `queue_free()` while counting children, so the 6th rapid
   notification looped forever and froze the game. Reproduced headlessly by
   fishing twice at the pond (traced with instrumentation to
   `SurvivalHUD._on_notification`). Fixed with `remove_child()` before
   `queue_free()`. *Verified:* 12 consecutive catches, stable memory.
3. **No Android support** — added: Mobile renderer (was Forward+), physics
   switched **Jolt → GodotPhysics** (Jolt is not in Godot's Android
   templates), Android export preset, landscape, ETC2/ASTC import, touch
   controls, Android font fallbacks.
4. **Character rebuild (owner's main request)** — sculpted rig replaced
   with a Minecraft-like blocky cube character on the identical rig API;
   player + NPCs, all hair/headwear/outfit/accessory variants preserved.
5. **Farming loop added** — plant rice (1 seed) → grow 90 s with visible
   stages → harvest +3. 8 farm plots (Eastern Terraces + village well).
   Eating, fishing and cycling already existed and were verified working.
6. **UI polish** — blocky square-corner theme matching the new characters,
   2 px borders, Roboto/Noto font fallbacks, touch-aware title help text.

## Verification (all headless, real game code)

- `godot --headless --import`: zero script/parse errors.
- Gameplay validation suites (`tools/validation_run.gd`, parts A/A2/B):
  **35/35 checks passed** — boot, movement, terrain grounding at spawn/
  pond/market/far corners, eating, farming full cycle, fishing, cycle
  mount/ride/dismount, building placement, save/load round-trip, corrupt
  save handling, pause, death → respawn.
- Long idle run: memory stable ~203 MB over 3,600 frames.

## APK

- Path: `build/NentoVillage.apk` (copy in `~/workspace/your_files/nento-village/`)
- Size: 51 MB · Package: `com.nentovillage.game` · versionName 1.0.0,
  versionCode 1 · minSdk 24 (Android 7+) · label **"Nento Village"**
- ABIs: arm64-v8a + x86_64; contains Godot engine libs + full game assets.
- Signing: exported unsigned by Godot, then signed with the release
  keystore via `apksigner` — `apksigner verify` OK, signer
  `CN=Nento Village, OU=Games, O=Nento, C=BD`.
- Keystore: `keystore/nento-village-release.keystore`, credentials in
  `KEYSTORE.txt` (both git-ignored, kept locally with the project).
- Windows: `build/NentoVillage.exe` (105 MB, embedded PCK) also built.

## GitHub

- New public repo **nxeacademy/nento-village** with full source (no
  `.godot/` cache, no build artifacts, no keystore).
- Release **v1.0.0** with `NentoVillage.apk` + `NentoVillage.exe` assets.

## Honestly unverified

- **No real Android device / emulator test** — the APK is statically
  verified (signature, badging, contents) and the identical game code is
  validated headlessly on desktop, but first launch on a physical phone
  should still be checked by the owner.
- Farm plot growth state is session-based (not written into the save file);
  everything else (inventory, vitals, buildings, quests) persists.
- NX Cloud Storage upload was skipped: no working NX tooling/credentials
  were available in the workspace; GitHub Release (the required
  destination) carries both binaries.

---

## v1.0.1 addendum (2026-12-02)
Release: https://github.com/nxeacademy/nento-village/releases/tag/v1.0.1
Assets: NentoVillage.apk 68,080,134 B (signed, v2 scheme verified, versionCode 2 / 1.0.1, minSdk 24) + NentoVillage.exe 123,400,648 B.
Root causes fixed: synchronous world build blocking phone launch (now async + boot splash + loading screen); E-interact dead after first cycle ride (stale raycast exception + no proximity fallback); giant logo overlay (TextureRect EXPAND_KEEP_SIZE forcing 1024 px — now EXPAND_IGNORE_SIZE); rain never stopping (memoryless weather re-roll — now bounded spells + dry lockout); rain indoors (shelter raycast hides particles + muffles audio); green spikes (cone crowns + unclamped wind sway — trees rebuilt, sway clamped); floating wooden bridge (36 m deck over 56 m crossing — completed to 52 m + ramps + piers); concrete bridge ramp lip (flush-aligned); grass on roads (splat-masked scatter); terrain chunk seams (uniform 24-seg chunks).
Verification: validation A+B 0 failures; interact_repro 3/3; v101_regression 13/13; v101_stage3 17/17 (weather, shelter, both bridges walked end-to-end, burger purchase E2E, zombie chase/kill/loot). Visual proof in screenshots/: ui_loading (lobby), ui_lobby_desktop, ui_settings_desktop, ui_settings_phone, after_village (in-game, NO logo overlay), after_market, after_bridge, after_house_trees, after_spawn_field, after_pond.
Ship-gate notes: exported .gdc string tables are compressed, so in-binary text markers are not greppable; gate evidence = export timestamps after final source edits, new assets present in APK (voice oggs, logo ctex, textures), badging version 1.0.1/code 2, signature verified. Screenshots/ folder PNGs were also exported into the APK (minor bloat; exclude in v1.0.2). No physical phone test available on this VM — Boss to retest on device.

---

## v1.0.2 addendum (2026-12-02)
Release: https://github.com/nxeacademy/nento-village/releases/tag/v1.0.2
Assets: NentoVillage.apk 63,371,752 B (signed, v2 verified, versionCode 3 / 1.0.2, minSdk 24) + NentoVillage.exe 118,684,296 B. APK is ~4.7 MB SMALLER than v1.0.1 despite new assets (screenshots/tools excluded from exports; verified 0 screenshot entries in APK; ETC2 texture variants verified inside).
Team: 20 agents — 5 design-watch, 5 bug-find, 10 implementers by file ownership, coordinator integration.
Fixes: purple terrain (terrain shader simplified — fbm loop removed, 3 texture calls, tints <=1.0; mipmaps on; CC0 ambientCG/Poly Haven textures VRAM-compressed; saturation 1.18->1.04); grass spikes (gradient+normals rebuild, per-cell MultiMesh, tier budgets); lollipop trees (Kenney Nature GLBs + multi-lobe fallback); market zone geometry (78m offset circle -> pad rect) + 15 themed stalls + colour canopies + single-mesh pad; water white-sheet (near-white 54%->0%); mobile touch (92px 2x2 grid, zoom pill, zero overlaps rect-verified); mobile HUD diet (PC untouched); Low tier real (shadows off, scale 0.70, instances Low 18,914 / Med 31,458 / High 46,065 vs 48,942 all-tier before); AI throttling; settings B1/B3 fixes; corrupt-save JSON silenced.
Gates: interact 3/3, v101_regression failures=0, stage3 fail=0, validation A failures=0 (full suites re-run post-integration), import 0 errors, captures v102final_* visually inspected by coordinator.
Limits: captures are llvmpipe/Compatibility — distant Kenney tree tint reads pale teal there; purple terrain was device-only and is closed by construction (mipmap/spec defects removed) but final proof = Boss's phone capture. No physical phone test on this VM. Cut from v1.0.2 (tracked in PLAN.md): role NPC voice lines, animal sounds (lowest-priority workstream J went to free assets instead).
