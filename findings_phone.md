# Nento Village — Phone / Touch / HUD Bug Findings

Agent 2/5 (read-only/testing, no source edits). Date: 2026-12-02.
Scope: `ui/touch/touch_controls.gd`, `ui/hud/survival_hud.gd`, `ui/settings/settings_panel.gd`,
`core/game_manager.gd` (graphics/input), `scenes/main.gd`, prompts in player/interactables.

## Method / evidence

- Code inspection of all files above (line numbers cited).
- Geometry computed deterministically from the layout code in the game's canvas space
  (project.godot: viewport 1600×900, stretch `canvas_items`/`expand` — this canvas space is
  what both Boss's phone and the captures render).
- Fresh captures run with Godot 4.7.2 under Xvfb, touch forced via `--touch`:
  - `tools/capture_v101.gd -- --tag=phone854 --touch` at `--resolution 854x480`
    → `screenshots/phone854_spawn_field.png`, `phone854_village.png`, `phone854_pond.png`
  - `tools/capture_v101.gd -- --tag=phone1280 --touch` at `--resolution 1280x720`
    → `screenshots/phone1280_spawn_field.png`, `phone1280_village.png`, `phone1280_pond.png`
  (llvmpipe is slow: each run hit its timeout after 3 shots — spawn shot is the key evidence.)
- Existing captures: `screenshots/ui_settings_phone.png`, `screenshots/ui_lobby_phone.png`
  (from `tools/capture_ui.gd`, 854×480).
- Boss's real-phone evidence:
  `~/workspace/user/media_library/image/021b9fae-692f-473e-807b-5fe1cef1ba3d.jpg` and
  `~/workspace/user/media_library/image/d93e7352-09eb-4d46-9e55-793001dbe23f.jpg`
  — both show the same defects found below (zoom "−" on JUMP, PACK sliver, PC hint line).

Canvas-space layout used for all geometry below (from `touch_controls.gd:_layout_buttons`,
W=1600, H=900, bx=W−210=1390, by=H−230=670):

| Control | Rect (canvas) | Size |
|---|---|---|
| USE | x 1390–1482, y 740–832 | 92×92 |
| E | x 1500–1572, y 760–832 | 72×72 |
| JUMP | x 1495–1567, y 665–737 | 72×72 |
| RUN | x 1295–1359, y 765–829 | 64×64 |
| PACK | x 1300–1358, y 18–76 | 58×58 |
| MAP | x 1368–1426, y 18–76 | 58×58 |
| II (pause) | x 1436–1494, y 18–76 | 58×58 |
| Zoom + | x 1516–1572, y 580–636 | 56×56 |
| Zoom − | x 1516–1572, y 648–704 | 56×56 |
| HUD minimap card | x 1346–1584, y 16–268 | 238×252 |
| HUD vitals card | x 18–328, y 724–882 | 310×158 |
| Joystick base | x 36–226, y 674–864 | 190×190 |
| HUD notification box | x 1268–1584, y 474–820 | 316×346 |

Layer order matters throughout: TouchControls `layer = 4`, SurvivalHUD `layer = 5`,
GameMenus `layer = 10`, Settings `layer = 30`. HUD panels are drawn **over** touch buttons,
and HUD `PanelContainer`s use the default `MOUSE_FILTER_STOP`, so they also swallow touches.

---

## CRITICAL / HIGH

### P1 — HIGH — Zoom "−" button sits on top of JUMP (63% overlap)
- `ui/touch/touch_controls.gd:_layout_buttons()` — Zoom − rect (x 1516–1572, y 648–704)
  overlaps JUMP rect (x 1495–1567, y 665–737) by **1,989 of 3,136 px² ≈ 63% of the zoom
  button's area**. The two buttons are stacked so the "−" box covers JUMP's upper portion;
  tapping that area hits whichever control is on top, not the one the player aims at.
- Evidence: Boss photo `021b9fae…jpg` and `d93e7352…jpg` (bottom right: "−" box over JUMP,
  JUMP label pushed/hidden); reproduced in `screenshots/phone854_spawn_field.png` and
  `screenshots/phone1280_spawn_field.png` (same overlap at both sizes).
- Bonus defect in the same code: the zoom buttons are raw `Button.new()` with **no custom
  stylebox/font** (unlike `_make_button()`), so they render in the default Godot theme —
  visually inconsistent with every other touch button.

### P2 — HIGH — MAP and pause ("II") touch buttons are 100% hidden behind the minimap; PACK is clipped
- MAP (x 1368–1426, y 18–76) and II (x 1436–1494, y 18–76) lie **entirely** inside the HUD
  minimap card rect (x 1346–1584, y 16–268). Touch layer (4) is below HUD layer (5), so both
  buttons are invisible, and the minimap `PanelContainer` (default `MOUSE_FILTER_STOP`)
  consumes touches there — **on a phone there is no visible/working pause button and no
  MAP button in gameplay**.
- PACK (x 1300–1358) overlaps the minimap card by 696/3,364 px² (~21%): its right edge and
  the end of its label are hidden behind the card.
- Evidence: Boss photos (only a "PACK" sliver peeks out left of the minimap; no MAP/II
  anywhere); reproduced in `phone854_spawn_field.png` and `phone1280_spawn_field.png`
  (PACK sliver behind minimap card, MAP/II absent).

### P3 — HIGH — Joystick is 74% covered by the Survival Vitals panel
- Joystick base (x 36–226, y 674–864, `touch_controls.gd:_build_joystick`) overlaps the HUD
  vitals card (x 18–328, y 724–882, `survival_hud.gd:_build_vitals`) by
  **26,600 of 36,100 px² ≈ 74%**. HUD layer 5 draws over touch layer 4, so most of the stick
  base — and the knob whenever the thumb pushes down/left — disappears **under** the vitals
  panel. The knob is also a square `ColorRect`, not a circle, and the stick is fixed-position
  (no floating/dynamic origin).
- Evidence: Boss photos (faint joystick arc peeking out above/behind the SURVIVAL VITALS
  card, lower half gone); `phone854_spawn_field.png` bottom-left (white arc visible only
  above the vitals card).

### P4 — HIGH — Build mode is unusable on touch: no Rotate, no Cancel button
- Touch buttons are exactly: USE, E, JUMP, RUN, PACK, MAP (hidden, P2), II (hidden, P2),
  zoom +/−. There is **no touch button** for `rotate_build`, build cancel, crouch,
  flashlight, camera, or journal anywhere in `touch_controls.gd`.
- Building is reachable only via PACK → inventory → "BUILDING BLUEPRINTS / Click to place",
  but once in build mode the prompt says `"[LMB] Place … | [R] Rotate | [B] Cancel"`
  (`entities/player/player_controller.gd:_update_interaction_ray`). Place happens to work
  via USE (`primary_action` → `_place_building`), but **Rotate has no touch equivalent at
  all** and Cancel has none either. Quest q3 ("Craft a Stone Axe [Tab] and build a
  Campfire [B]", `core/game_manager.gd`) requires building.

### P5 — HIGH — E vs USE duplication/confusion, and prompts contradict the touch buttons
- Two adjacent thumb buttons do near-identical-sounding jobs
  (`touch_controls.gd:_layout_buttons`):
  - **USE** → `primary_action` (PC left-mouse): gather/chop, eat/drink the equipped item,
    fish, place building (`player_controller.gd:_perform_primary_action`).
  - **E** → `interact` (PC keyboard key E): talk, ride cycle, sit, search, harvest, sleep,
    collect water (`player_controller.gd:_perform_interact`).
- "E" is a **PC keyboard-key label on a phone button**; nothing on screen explains that
  "E" ≠ "USE". The prompts make it worse — they are all written for PC and never remapped
  for touch (no touch-aware prompt code exists anywhere):
  - `world/interactables/interactable_props.gd:get_prompt` returns `"[LMB] Chop %s"` for one
    action and `"[E] Gather %s"` for a similar one — on the phone "[LMB] Chop" is actually
    the **USE** button, "[E] Gather" is the **E** button.
  - `player_controller.gd`: `"[E] Collect Untreated Water"` with sub-prompt
    `"Press [LMB] with Fishing Rod to Catch Fish"` — one prompt pair, two different buttons.
  - NPCs: `"[E] Talk to …"` / `"Press [E] to speak"` (`entities/npcs/npc_character.gd`);
    cycle: `"[E] Ride …"`, `"Riding … [W/S] Pedal · [A/D] Steer · [Space] Bell · [E] Dismount"`.
  - The one touch-aware text (help in `ui/menus/game_menus.gd`) says
    "USE gather · E interact", which directly contradicts the "[E] Gather" prompts.

---

## MEDIUM

### P6 — MEDIUM — PC key-hint line is always shown on the touch layout
- `survival_hud.gd:_build_hotbar` unconditionally adds
  `"[M] Map · [J] Journal · [TAB] Pack & Craft · [B] Build · [V] Camera · [F] Light"`.
  `survival_hud.gd` contains **zero** platform/size adaptation (no `DisplayServer`,
  no touch check, no visible-rect logic — verified by grep). Same for the minimap header
  keycap `"M"` + `"MAP"` and the quest route line `"◆ Open the map [M] to set a route"`.
- Evidence: Boss photo `d93e7352…jpg` (hint line legible under the hotbar, partially covered
  by RUN/USE); `phone854_spawn_field.png` and `phone1280_spawn_field.png` (same line).

### P7 — MEDIUM — HUD has no phone layout at all; elements clip at 854×480
- The HUD is one fixed 1600×900 design at every size. In `phone854_spawn_field.png` the
  quest card's objective text runs off the right edge of the screen (single unwrapped line,
  card border off-screen) and the minimap header's "MAP" text is clipped; in
  `phone1280_spawn_field.png` the quest text wraps and fits — i.e. clipping depends on
  size/aspect with no compact phone variant to fall back on.
- Hotbar slot labels clip too (both captures): item names are 7px, truncated
  ("Boiled Clean…", "Green Coconut…"), and the count label overlaps the name in slot 2
  ("Cloth Band…" + "×2" collide). Hotbar slot key numbers (1–8) are also PC-only concepts
  shown on touch.
- Screen real-estate on phone: character card + compass + location pill + minimap + quest
  card + vitals + hotbar + 9 touch buttons leave very little visible world in the centre.

### P8 — MEDIUM — Notifications stack down the right edge over the touch cluster
- `survival_hud.gd:_build_notifications`: box anchored top-right at y 474–820, x 1268–1584 —
  the same column as zoom +/− (y 580–704), JUMP (665–737), RUN (765–829) and USE/E
  (740–832). Up to 5 notifications stack downward from y 474 on HUD layer 5 (above touch
  layer 4); a few notifications already cover the zoom/JUMP area, a full stack reaches
  USE/E. (Code-geometry proven; no notification was on screen in the captures — they fade
  after ~4.5 s in `_on_notification`.)

### P9 — MEDIUM — No safe-area / notch handling anywhere
- Zero references to `DisplayServer.get_display_safe_area()` or cutout APIs in the whole
  project (grep over `ui/`, `core/`, `scenes/`), while `export_presets.cfg` sets
  `screen/immersive_mode=true`. Edge-anchored UI sits 16–18 canvas units from the screen
  edge (character card x=18, minimap right offset −16, PACK/MAP/II at y=18, zoom at
  right −84) — on phones with a punch-hole/notch in landscape or a gesture bar, those
  elements and buttons will sit under the cutout/gesture area. Not reproducible in Xvfb;
  flagged from code absence + immersive mode.

### P10 — MEDIUM — Touch layout is computed once; it never re-layouts on resize
- `touch_controls.gd:_build_buttons` only does `call_deferred("_layout_buttons")`;
  `_layout_buttons` reads `get_viewport().get_visible_rect().size` once. There is no
  `size_changed` signal connection and no `NOTIFICATION_RESIZED` handling in the file
  (also a dead `var vp := Vector2(1600, 900)` left in `_build_buttons`). Rotation,
  foldables, split-screen or any window resize leaves every touch button at its old
  position — potentially off-screen. Settings/lobby have the same build-once problem (P12).

### P11 — MEDIUM — Joystick/look input depends on mouse emulation; pinch and look fight
- `_on_joy_input` handles **only** `InputEventMouseButton`/`InputEventMouseMotion` — no
  `InputEventScreenTouch`/`InputEventScreenDrag`. The look area (`_on_look_input`) does
  handle touch events, but a single-finger `InputEventScreenDrag` falls through unhandled
  there too: real-touch look and joystick movement only work because Godot's
  emulate-mouse-from-touch default is on (`project.godot` sets neither emulate flag).
  During a two-finger pinch, the emulated mouse stream can simultaneously rotate the
  camera. Fragile, duplicated input path; `_joy_touch_id` is also hard-coded to `1`
  instead of tracking the actual touch index.

### P12 — MEDIUM — Settings panel: mis-centred card, fixed height, layout frozen at build
- `ui/settings/settings_panel.gd:_build`:
  `card.position = -Vector2(cw, 330) * 0.5` (= −165 vertically) but `card.size =
  Vector2(cw, 660)` — the card is centred as if it were 330 tall, so it sits **165 canvas
  units too low**; at 900 canvas height its bottom is at y 945 (45 units off-screen), and
  the fixed 660 height never adapts to the viewport.
  Evidence: `screenshots/ui_settings_phone.png` — card runs off the bottom edge, no bottom
  border visible.
- `is_phone_layout()` is evaluated **once** in `_build()` (from `_ready`). Resizing after
  launch never switches layout: in `capture_ui.gd`'s flow (build at desktop size, then
  resize to 854×480) the phone settings shot still shows desktop-compact rows, not the
  tall phone rows. Same build-once pattern in the lobby.

### P13 — MEDIUM — Settings quality vs render-scale fight; displayed value goes stale
- `core/game_manager.gd:set_graphics_preset` **overwrites** `render_scale`
  (Low 0.70 / Medium 0.85 / High 1.0). In `settings_panel.gd`, changing Graphics Quality
  calls `set_quality_mode()` → preset → scale is silently replaced, but the Render Scale
  slider/label are only refreshed in `_refresh()` when the panel is (re)opened — during
  the same session the panel displays a scale that is no longer in effect.
- Conversely, dragging Render Scale after picking a quality leaves a saved state where
  e.g. quality = Low but scale = 100%; `load_settings()` restores `graphics_preset =
  quality_mode` together with the unrelated saved `render_scale`, so "Low" after a restart
  is not the same "Low" as before. The two controls fight over one variable with no
  single source of truth.

---

## LOW

### P14 — LOW — Shadows "Off" can be silently overridden at world build
- `world/combined_world.gd:apply_quality_preset` sets `sun_light.shadow_enabled = true`
  for Low/Medium and is called directly at build-complete (`combined_world.gd:85`),
  bypassing `GameManager.shadows_enabled`. `GameManager.apply_graphics_settings` applies
  the user's choice after the world preset, but the world's own build-time call does not —
  shadows can come back on after (re)building the world until the next settings apply.

### P15 — LOW — Touch targets below recommended size; three different "is phone" tests
- Smallest touch targets in canvas units: zoom 56×56, PACK/MAP/II 58×58, RUN 64×64.
  Mapped onto a typical ~170 mm-wide landscape phone screen, 56/1600 ≈ 3.5% of width
  ≈ 6 mm — below the ~44–48dp (≈7–9 mm) minimum touch-target guidance. RUN is also a
  latch/toggle (`toggle_mode`) with no persistent visual state difference beyond the
  generic pressed style, and `_sprint_latched` in `touch_controls.gd` is dead code.
- "Is this a phone/touch device" is defined three different ways:
  `TouchControls.should_enable()` (`--touch` OR touchscreen OR mobile feature),
  `settings_panel/lobby.is_phone_layout()` (touchscreen OR mobile OR width < 900),
  `game_menus` help text (touchscreen only). A touchscreen laptop, or a desktop window
  narrowed below 900px, gets inconsistent combinations (touch buttons with PC help text,
  phone settings with no touch controls, etc.).

### P16 — LOW — Quality does apply on the main paths (verified, with one log warning)
- For balance: quality changes are **not** a no-op. `GameManager.apply_graphics_settings`
  sets viewport `scaling_3d_scale`, MSAA (High only) and vsync, forwards the preset to
  `world_root.apply_quality_preset` (shadow atlas size/mode/distance, fog, rain amount,
  foliage multiplier, terrain detail) and to the player (camera far 360/620/920), and the
  shadows flag is applied to the sun after the world preset. Settings persist via
  `user://nento_settings.cfg`.
- One anomaly from the capture log: at boot, `load_settings → apply_all_settings →
  apply_graphics_settings` emitted
  `WARNING: FSR2 3D scaling is only available when using the Forward+ renderer`
  (Mobile renderer project) — a Forward+-only scaling mode is being requested at least
  once on the mobile path. Log-only, not reproduced as a visual defect; worth a look
  alongside P13.

---

## Not reproduced / not in scope
- Real-device notch geometry, real-finger tap accuracy and Android gesture conflicts
  cannot be tested in Xvfb — P9/P11 are code-proven absences, not device observations.
- The purple/wrong-colour terrain in Boss photo `021b9fae…jpg` is a graphics/world issue,
  outside this agent's phone/touch/HUD area.
- Captures `phone854_market/bridge/house_trees/cycle_ride` etc. were not produced: each
  Xvfb run hit its timeout after 3 shots under llvmpipe. The spawn/village/pond shots at
  both sizes show identical HUD/touch layout, so no finding depends on the missing shots.
