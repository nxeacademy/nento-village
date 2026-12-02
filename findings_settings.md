# Nento Village — Bug/Gap Findings: SETTINGS / QUALITY TIERS / EXPORT

Agent 5/5, READ-ONLY inspection (no source edits), 2026-12-02.
Files inspected: `core/game_manager.gd`, `ui/settings/settings_panel.gd`,
`ui/menus/game_menus.gd` (legacy settings), `world/combined_world.gd`,
`entities/player/player_controller.gd`, `core/time_weather.gd`,
`export_presets.cfg`, `project.godot`, `scenes/main.gd`,
`tools/v101_regression.gd`, `tools/v102_perf.gd`.
Binaries inspected: `build/NentoVillage.apk` (v1.0.1, 68,080,134 B) via zip listing,
`build/NentoVillage.exe` via string scan.
Headless runs (Godot 4.7.2, `~/workspace/tools/godot/…`, llvmpipe — relative proxy only, NOT phone FPS):
- This agent: `v102_perf --preset=Medium` → `PERF preset=Medium nodes=13090 multimesh_instances=48942 multimesh_nodes=16 avg_frame_ms=16.81`
- Prior run on disk (`/tmp/perf_before_low.log`): `PERF preset=Low nodes=13102 multimesh_instances=48942 multimesh_nodes=16 avg_frame_ms=6.90`

---

## A. Does Low actually optimise? — PARTIALLY. Render scale works; scatter/draw geometry does not change.

### What Low genuinely changes (verified in code)
| Knob | Low | Medium | High | Where |
|---|---|---|---|---|
| render_scale (`scaling_3d_scale`) | 0.70 | 0.85 | 1.00 | `game_manager.gd:224-233,328` |
| Shadow atlas / mode / max distance | 1024, ORTHOGONAL, 70 m | 2048, 2-splits, 130 m | 4096, 4-splits, 250 m | `combined_world.gd:102-157` |
| SSAO / SSIL / glow | off/off/off | SSAO on (Forward+ only), glow 0.28 | SSAO+SSIL, glow 0.35 | `combined_world.gd` (no-ops on Mobile renderer by design) |
| Rain particles | 350 | 850 | 1400 | `combined_world.gd` |
| Camera far | 360 m | 620 m | 920 m | `player_controller.gd:598-607` |
| Terrain shader `detail_level` | 0.0 | 1.0 | 1.0 | `combined_world.gd:100` |
| Interior lights | only within 28 m of player | all on | all on | `combined_world.gd:156-158` |
| MSAA | off | off | 2X | `game_manager.gd:336` |
| Foliage visibility range | 560×0.52 ≈ 291 m | ×0.80 ≈ 448 m | 560 m | `combined_world.gd:152-155` |

The Low frame-time win in llvmpipe (6.90 ms vs 16.81 ms) is consistent with render scale 0.70 doing real work. Render scale is NOT a label-only change.

### BUG A1 — Low does NOT reduce scatter / instance counts / node counts at all
- Evidence (headless, above): **Low and Medium both build exactly 48,942 MultiMesh instances in 16 MultiMesh nodes, ~13.1k nodes.** Identical geometry load.
- `apply_quality_preset` only sets `visibility_range_end` on the group `foliage_lod` — and that group contains exactly **2 nodes** (forest trunk + crown MultiMeshes, `world_builder.gd:3294,3346`). The other 14 MultiMesh scatter systems (grass, flowers, pebbles, stems, lily pads, road ruts/edges…) are in no group and are never touched by any preset.
- No preset reduces NPC/animal counts, tree instance counts, physics bodies, or texture resolution. On a low-end phone the vertex/draw load at Low ≈ Medium ≈ High; only pixel load (render scale) and shadow-atlas size drop.
- This matches Boss's v1.0.2 complaint ("Low doesn't feel smoother"): the biggest CPU/vertex costs are preset-invariant.

### BUG A2 — Low keeps shadows fully ON
- Every branch of `combined_world.apply_quality_preset` sets `sun_light.shadow_enabled = true` (lines 105, 120, 137), including Low. Low only shrinks the atlas (1024) and distance (70 m).
- Shadow rendering is usually the single largest Mobile-renderer cost; a "Low" that never disables the sun shadow (unless the user separately finds the Shadows toggle) is not a real low-end tier.

### BUG A3 — Per-preset fog density is dead code
- `combined_world.apply_quality_preset` sets `env.fog_density` per preset (0.0019 / 0.00125 / 0.00095), but `core/time_weather.gd:180` overwrites `env.fog_density` **every frame** from rain/day factors. The preset fog values never survive a single frame of gameplay. (Fog-based culling feel at Low therefore does not exist; only `camera.far` + the 2 foliage ranges limit view distance.)

---

## B. Shadows toggle / persistence

### BUG B1 (HIGH) — Persisted `shadows=false` is silently undone on every world build
- Chain: `GameManager._ready → load_settings()` runs while `world_root == null`, so the saved shadow flag is applied to nothing. Later `combined_world.build_world_async` ends with a **direct** call `apply_quality_preset(GameManager.graphics_preset)` (`combined_world.gd:85`), whose every branch forces `sun_light.shadow_enabled = true`. Nothing after the build re-applies `GameManager.shadows_enabled` (`scenes/main.gd build_world_async` never calls `GameManager.apply_graphics_settings()`).
- Result: a user who turned Shadows OFF, quit, and relaunched gets shadows ON again until they open Settings and re-toggle. The v1.0.1 regression test (`tools/v101_regression.gd:29-35`) only tests the toggle *in-session after build* (where `GameManager.apply_graphics_settings` happens to run its sun-shadow line *after* `world_root.apply_quality_preset`, `game_manager.gd:337-340`) — it does not cover the restart path, so this slipped through.
- Same direct-call hazard exists for any future caller of `world_root.apply_quality_preset`.

### GAP B2 — Shadow toggle only affects the sun
- `game_manager.gd:339-340` toggles only `world_root.sun_light`. Hard-coded shadow-casting lights ignore the setting: flashlight + torch (`entities/player/imon_rig.gd:128,637`, `shadow_enabled = true`), campfire light (`world/interactables/interactable_props.gd:188`). "Shadows Off" is not fully off.

### BUG B3 (HIGH) — Two settings UIs desync `quality_mode` vs `graphics_preset`; choice can revert on restart
- There are **two** independent settings surfaces:
  - New panel (`ui/settings/settings_panel.gd`): quality_mode (Auto/Low/Medium/High), shadows, render scale, FPS cap, music, SFX, sensitivity.
  - Legacy menus (`ui/menus/game_menus.gd:283-291` title, `:1693-1701` pause): Low/Medium/High buttons + VSync + Show-FPS + render scale + sensitivity — these call `GameManager.set_graphics_preset()` directly, which **never updates `quality_mode`**.
- Failure case: user sets Quality=High in the new panel (saved `quality_mode=High`), later taps LOW in the pause menu (saved `preset=Low`, `quality_mode` still `High`). On relaunch, `load_settings` (`game_manager.gd:314-315`): `if quality_mode != "Auto": graphics_preset = quality_mode` → **silently back to High**. The in-session Settings panel also disagrees with the pause menu (panel shows High, game runs Low).
- Split coverage: VSync and Show-FPS exist *only* in the legacy menus; shadows, FPS cap and volumes exist *only* in the new panel. Neither UI shows the full persisted state.

### GAP B4 — Settings persistence: what is/isn't verified
- Persisted to `user://nento_settings.cfg` (`game_manager.gd:281-296`): quality_mode, shadows, fps_cap, music/sfx volume, preset, render_scale, use_fsr, vsync, show_fps, mouse_sensitivity. In-session persistence of quality_mode is covered by `v101_regression.gd:46` (PASS in v1.0.1 runs).
- NOT covered by any test: restart persistence of shadows (broken, B1), custom render_scale, volumes, fps_cap.
- Minor: render-scale ranges disagree between UIs — new panel slider 0.55–1.00 (`settings_panel.gd:86-88`) vs legacy slider 0.65–1.00 (`game_menus.gd:1728-1730`). A 0.55 set in the panel is clamped differently when the legacy slider re-renders.
- Minor: `settings_panel._refresh()` assigns `HSlider.value` / `CheckBox.button_pressed` directly (lines 178-185), which fires the `value_changed` handlers → each open of the panel re-runs apply+save for every control. Harmless values-wise, but it means opening Settings rewrites the cfg and re-applies graphics several times.
- Minor: FPS-cap refresh maps any `fps_cap >= 60` to the "60 FPS" entry (`settings_panel.gd:181`); a future/other cap value would display wrong.

---

## C. Android / platform defaults

### GAP C1 — Auto defaults are right for Android, fragile on desktop
- First run: `quality_mode="Auto"` → `resolve_quality_preset()` (`game_manager.gd:252-256`) = Low on mobile, Medium on desktop. Correct intent, and Android gets Low + render_scale 0.70 + bilinear scaling (Mobile renderer branch, `game_manager.gd:331-333`).
- BUT `is_mobile_platform()` (`game_manager.gd:298-299`) is `android OR mobile feature OR DisplayServer.is_touchscreen_available()`. A touchscreen Windows laptop is classified "mobile" → Auto=Low, and the lobby/settings also switch to phone layout via the same touchscreen test (`settings_panel.gd:22`, `lobby.gd`). Touch ≠ phone.
- Field defaults before `load_settings()` runs are desktop-flavoured (`graphics_preset="Medium"`, `render_scale=0.85`, `shadows_enabled=true`, `game_manager.gd:14-22`); only the load path corrects them. Any code reading GameManager before its `_ready` sees Medium/0.85.

### GAP C2 — FSR warning on non-Mobile renderers
- Prior headless log (`/tmp/perf_before_low.log`) shows `WARNING: FSR2 3D scaling is only available when using the Forward+ renderer … apply_graphics_settings (game_manager.gd:335)` at startup. The code checks `get_current_rendering_method() == "mobile"`; under headless/Compatibility fallback the method isn't "mobile", so it takes the FSR2 branch and warns. Harmless on-device (project is locked to Mobile renderer, `project.godot` `[rendering]`), but the guard should treat Compatibility as bilinear too.

### GAP C3 — Android export arch / min-version reality
- `export_presets.cfg` Android: `arm64-v8a=true, x86_64=true, armeabi-v7a=false`. 32-bit-only Android 7/8 devices (armeabi-v7a) cannot install at all, despite the "Android 7+" support story (minSdk comes from the template, not the preset). x86_64 also ships a second native lib set in every APK (size).

---

## D. Export hygiene

### BUG D1 (confirmed, quantified) — `screenshots/*.png` ARE exported into the v1.0.1 APK (and EXE); presets still exclude nothing
- Both presets: `export_filter="all_resources"`, `exclude_filter=""` (`export_presets.cfg:9,57`). Still unfixed for 1.0.2.
- APK zip listing (this inspection): 12 `assets/screenshots/*.png.import` stubs **plus their imported textures** in `assets/.godot/imported/`:
  `after_bridge 476,754 · after_house_trees 793,248 · after_market 548,528 · after_pond 722,566 · after_spawn_field 873,258 · after_village 873,002 · before_spawn_field 479,472 · ui_loading 952,648 · ui_lobby_desktop 956,014 · ui_lobby_phone 459,714 · ui_settings_desktop 443,986 · ui_settings_phone 219,464` = **7,798,673 B of `.ctex` + 2,422 B of `.import` stubs = 7,801,095 B (~7.4 MiB, ~11.5% of the 68,080,134 B APK)** of pure dev screenshots shipped to players.
- Dev tooling ships too: `assets/tools/capture_*.gdc`, `v101_regression.gdc`, `v101_stage3.gdc`, `validation_run.gdc` (+ `.remap`s) are in the APK.
- Windows EXE (embedded PCK) likewise contains the screenshots (24 `screenshots` string hits, incl. `after_village`, `ui_settings`).
- Fix for 1.0.2: set `exclude_filter="screenshots/*,tools/*"` on **both** presets (or move screenshots/tools out of `res://`). Expected saving ≈ 7.8 MB on the APK.

### GAP D2 — Android preset is unsigned by design; signing is a manual side-step
- Preset: `package/signed=false`, all `keystore/*` fields empty. The shipped APK was signed outside the export (a `NentoVillage.apk.idsig` sits next to it). Reproducible-release risk: anyone re-exporting from the preset alone produces an unsigned, uninstallable APK. (Keystore exists in-repo at `keystore/` — not referenced by the preset.)

### GAP D3 — `project.godot` carries no app version
- No `application/config/version` (or equivalent) in `project.godot`; version lives only in the export preset + one hard-coded UI label (see §E). Easy to desync — and already desynced in docs: `README.md` still advertises "Downloads (v1.0.0)".

---

## E. Version strings to bump for 1.0.2 (complete list)

Must bump (shipped binaries):
1. `export_presets.cfg` — Windows: `application/file_version="1.0.1.0"` → `"1.0.2.0"`; `application/product_version="1.0.1.0"` → `"1.0.2.0"`.
2. `export_presets.cfg` — Android: `version/code=2` → `3`; `version/name="1.0.1"` → `"1.0.2"`.
3. `ui/loading/loading_screen.gd:153` — `version.text = "v1.0.1"` → `"v1.0.2"` (the only in-game version label).

Check / decide (not strictly version strings):
4. `core/game_manager.gd:29` — `MULTIPLAYER_TARGET_DATETIME` = 2026-12-10 18:00 (the lobby countdown's single config value). Still in the future at inspection time, but if 1.0.2 ships near/after it the countdown hits 0; note `tools/v101_regression.gd` asserts the target is in the future and will FAIL after that datetime.
5. Docs (not shipped, currently stale): `README.md` ("Downloads (v1.0.0)"), `PLAN.md` / `COMPLETION_REPORT.md` v1.0.1 headers — update or add a v1.0.2 addendum.

Do NOT bump: `core/save_manager.gd:24` `"version": 1` — that is the save-file format version, unrelated to the release version (bump only if the save format changes).

---

## Summary for the 1.0.2 fix list
1. **B1** Re-apply `GameManager` settings (or at least `shadows_enabled`) after world build; stop `combined_world.apply_quality_preset` from unconditionally forcing `shadow_enabled=true`.
2. **A1/A2** Make Low real: cut MultiMesh scatter instance counts (or at least hide whole scatter groups beyond a short range), and default sun shadows OFF at Low (atlas/distance cuts alone are not enough).
3. **A3** Reconcile preset fog with TimeWeather's per-frame fog control (apply preset fog as a base/multiplier there, or drop the dead preset lines).
4. **B3** Single source of truth: legacy menu buttons should call `set_quality_mode()` (or `set_graphics_preset` should sync `quality_mode`); merge VSync/Show-FPS into the new panel.
5. **D1** Add `exclude_filter="screenshots/*,tools/*"` to both export presets (≈7.8 MB APK saving) and re-verify the APK listing at the ship gate.
6. **E** Bump the three shipped version locations in §E (preset ×2 platforms + loading label; Android code 2→3).
7. **C1/C3** Tighten `is_mobile_platform()` (don't treat any touchscreen as a phone) and decide armeabi-v7a support vs the Android 7+ claim.
