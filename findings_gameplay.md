# Nento Village — Gameplay Regression Findings (BUG-FIND agent 3/5)

**Date:** 2026-12-02 · **Mode:** READ-ONLY / testing only — no source edits made.
**Engine:** Godot 4.7.2.stable.official (`~/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64`), all runs `--headless --path .`
**Verdict: ALL SUITES PASS — 68 PASS / 0 FAIL total. Zero script errors. No new gameplay-breaking bugs found.**
One minor cosmetic/log-noise issue found (F1 below), plus harness side-effects worth knowing about (F2, F3).

---

## Results exactly as printed

### 1. `tools/interact_repro.gd` (cycle E-interact) — exit 0
- `PASS: E beside cycle (facing away) mounts via proximity`
- `PASS: after dismount, cycle is targetable again (no stale ray exception)`
- `PASS: E re-mounts after dismount`
- Final line: **`INTERACT_REPRO failures=0`** → **3 PASS / 0 FAIL**

### 2. `tools/v101_regression.gd` (bench, forest collision, lobby, settings) — exit 0
13 PASS / 0 FAIL. Final line: **`V101 failures=0`**
- lobby exists after build · settings panel exists · multiplayer countdown target in future
- shadow toggle OFF/ON · FPS cap applies (30) · quality mode Low applies · settings persist to user:// cfg
- sittable bench exists · E on bench sits player · stand_from_bench clears sitting
- physics ray hits something in forest area · forest collision cell bodies exist (82)
- Countdown samples printed: `8 দিন 06:11:11 / 8d 06h 11m 11s` (target still in future, consistent with the 2026-12-10 18:00 target)

### 3. `tools/v101_stage3.gd` (weather, shelter, bridges, market, zombies) — exit 0
17 PASS / 0 FAIL. Final line: **`V101 STAGE3 DONE: fail=0`**
- weather: rain spell ends (next is dry) · no instant rain restart (lockout 1) · no instant rain restart (lockout 2) · rain intensity decays below particle threshold after clear
- shelter: open field NOT sheltered · inside a house IS sheltered (rain hidden + muffled)
- bridge(wooden): walks full span (progress 30.0), never falls (min_y 4.40) · bridge(concrete): full span, min_y 4.33
- market: buying burger spends coins · burger lands in inventory · burger flow executed
- zombie: world spawns zombies · chases the player · dies from sword-level damage · loot granted (coins/cloth)

### 4. `tools/validation_run.gd` — all three parts run, exit 0 each
- **Part A** (`--part=a`): **`VALIDATION RESULT A: failures=0 []`** → **17 PASS / 0 FAIL**
  - player exists/on floor/y sane at spawn (4.87) · eating cooked fish restores hunger (80.0) + consumes item
  - **farming:** plot exists · planting sets farm_state=growing · planting consumes 1 rice seed · crop ripens to ready · harvest resets plot to empty · harvest yields >=3 rice (got 3)
  - **fishing:** fishing at pond catches raw fish
  - **cycling:** cycle exists · mount attaches rider · cycle moves with pedal input (**38.80 m**) · dismount works
  - **building:** placement records a structure (0->1)
- **Part A2** (`--part=a2`): **`VALIDATION RESULT A2: failures=0 []`** → **7 PASS / 0 FAIL**
  - crop ripens · harvest yields >=3 rice · fishing catches raw fish · cycle exists · cycle moves (**32.84 m**) · dismount works · building placed
- **Part B** (`--part=b`): **`VALIDATION RESULT B: failures=0 []`** → **11 PASS / 0 FAIL**
  - **save/load:** save_game returns true · has_save after save · load_game returns true · inventory restored by load (bamboo==3)
  - pause engages · pause resumes · death state on lethal damage · respawn returns to PLAYING · respawn restores health · player grounded after respawn
  - corrupt save rejected gracefully

**Grand total across all suites: 68 PASS / 0 FAIL.**

---

## Script errors

- **`SCRIPT ERROR` count: 0 in every log.** No parse errors, no runtime GDScript errors.
- `ERROR:` lines seen (7× total, all the same root cause — see F1):
  `ERROR: Parse JSON failed. Error at line 0: Expected key` — 6× at boot from the title menu, 1× inside validation B's intentional corrupt-save test (from `core/save_manager.gd:48` `load_game`) where it is **expected and correct behaviour** (load returns false, no crash, check passes).
- `interact_repro.gd` only: exit-teardown noise — `WARNING: 11 ObjectDB instances were leaked at exit` + `ERROR: 5 resources still in use at exit`. Harness quits without freeing the instantiated main scene; not observed in the other suites' exits and not a gameplay defect.

## Findings

### F1 — MINOR (cosmetic / log noise): title menu logs a JSON parse ERROR + backtrace on every boot when the save file is corrupt
- Every suite run printed at boot:
  ```
  ERROR: Parse JSON failed. Error at line 0: Expected key
     at: parse_string (core/io/json.cpp:629)
  GDScript backtrace: _read_save_summary (res://ui/menus/game_menus.gd:339) ← _build_title_menu ← _ready ← build_world_async
  ```
- Root cause (verified by inspection, read-only): `game_menus.gd::_read_save_summary()` calls `JSON.parse_string()` on the save file without suppressing the engine error. Functionally it degrades correctly — non-Dictionary result → returns `{}`, title screen shows no save summary, game continues, all suites pass. Impact is limited to a scary ERROR + backtrace in logs (and, on a real device, a corrupt save would print this on every launch).
- Why the save was corrupt during these runs: validation part B deliberately writes `{not json` into `user://nento_village_save.json` as its last step and never restores a valid save (see F2), so the corrupt file persisted across all subsequent runs. Confirmed on disk: `~/.local/share/godot/app_userdata/NentoVillage/nento_village_save.json` contains exactly `{not json`.
- Suggested fix direction (NOT applied — read-only task): parse via `JSON.new()` / `parse()` and check the error code, or pre-validate, in both `_read_save_summary()` and `SaveManager.load_game()` so a corrupt save fails silently instead of logging an engine ERROR.

### F2 — HARNESS SIDE-EFFECT (not a game bug): validation part B leaves the player's save file corrupted
- Part B's final check overwrites `user://nento_village_save.json` with `{not json` and the suite ends there. Anyone (or any automated run) launching the game afterwards inherits a corrupt save until they start a new game / save again. This also poisons later test runs' logs with the F1 boot error, which can mask real regressions. Worth a cleanup step at the end of part B (re-save a valid game or delete the file) — test-harness change only.

### F3 — OBSERVATION (not a bug): cycle travel distance differs from the v1.0 record
- PLAN.md recorded ~7–9 m travelled in the v1.0 cycling test; validation A now reports 38.80 m and A2 32.84 m under pedal input. Both checks pass with large margin and dismount works; this reads as a longer/different test drive rather than a physics regression (no falling-through, rider attach/detach correct). Flagged only so it isn't mistaken for unnoticed physics drift.

## Gameplay areas — regression status
| Area | Status | Evidence |
|---|---|---|
| Farming (plant→grow→harvest) | ✅ Pass | Validation A + A2 (state transitions, seed consumed, +3 rice) |
| Fishing | ✅ Pass | Validation A + A2 (pond catch); no HUD freeze recurrence |
| Cycling | ✅ Pass | interact_repro 3/3 + validation A/A2 (mount, 38.8 m / 32.8 m travel, dismount, re-target after dismount) |
| Building | ✅ Pass | Validation A (records 0→1) + A2 |
| Save / load | ✅ Pass | Validation B round-trip + corrupt-save graceful reject (but see F1/F2) |
| Weather | ✅ Pass | Stage3: bounded rain, dry lockout ×2, intensity decay |
| Rain shelter (indoor) | ✅ Pass | Stage3 house shelter check |
| Zombies / combat loot | ✅ Pass | Stage3: spawn, chase, sword kill, loot |
| Market | ✅ Pass | Stage3: burger purchase spends coins, item in inventory |
| Bench sitting / collisions / bridges | ✅ Pass | Regression (sit/stand, 82 forest collision cells) + stage3 bridge walks |
| Lobby / settings / countdown | ✅ Pass | Regression 13/13 |

## Raw logs
Full run logs were captured during this pass at `/tmp/nv_logs/` (`interact_repro.log`, `v101_regression.log`, `v101_stage3.log`, `validation_a.log`, `validation_a2.log`, `validation_b.log`) — /tmp is ephemeral; the counts and error lines above are reproduced verbatim from them.
