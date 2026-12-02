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
