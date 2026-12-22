# Architecture

## The one rule

> **`src/core` never touches the scene tree.**

Every gameplay rule — pathing, placement, targeting, damage, economy, wave composition,
persistence, localisation — is a plain `RefCounted` or `static` class that operates on
dictionaries and vectors. Nodes exist only to *draw* those results and to relay input. This
single constraint buys the entire test strategy: 268 assertions run headlessly in ~200 ms, no
scene has to be booted, and a balance change can be validated before it is ever rendered.

The second rule is that **content lives in `data/`, not in code.** A tower, an enemy or a wave
is a JSON entry; adding one is a data change plus two localisation strings.

## Layers

```
                 scenes/*.tscn           (6 thin scenes: they only .instantiate a script)
                       │
┌──────────────────────┴───────────────────────────────────────────────────────┐
│ src/ui        screens & widgets — Theme, layout, input, no game rules        │
│  screen.js ─ main_menu ─ level_select ─ settings_screen ─ credits_screen     │
│  hud ─ tower_panel ─ build_button ─ ability_button ─ overlay ─ ui_kit        │
│  theme_factory ─ icons ─ glyph ─ value_slider ─ toggle_switch ─ backdrop     │
├──────────────────────────────────────────────────────────────────────────────┤
│ src/game      scene-tree gameplay: entities & orchestration                  │
│  game_screen (the level controller) ─ board ─ wave_director ─ abilities      │
│  tower ─ enemy ─ projectile ─ fx                                             │
├──────────────────────────────────────────────────────────────────────────────┤
│ src/core      engine-free rules (pure data in → data out)                    │
│  game_data ─ balance ─ tower_stats ─ path_model ─ build_grid ─ targeting     │
│  damage ─ wave_plan ─ save_store ─ settings_model ─ l10n ─ palette           │
├──────────────────────────────────────────────────────────────────────────────┤
│ src/autoload  App (state, routing, pause) · Loc (strings) · Audio (buses)    │
└──────────────────────────────────────────────────────────────────────────────┘
```

Dependencies point **downwards only**. `core` knows nothing about any other layer; `game`
may read `core`; `ui` reads both but never mutates game state directly — it calls the public
API of `GameScreen` and reacts to signals.

## Files, and why each exists

| File | Lines | Responsibility |
|---|---:|---|
| `core/game_data.gd` | 165 | Loads `data/*.json` once, validates it (fail loudly, not silently), exposes typed accessors |
| `core/balance.gd` | 113 | Every global tuning curve and difficulty preset, in one reviewable place |
| `core/tower_stats.gd` | 153 | Resolves tower definition + level + module + beacon auras → final derived stats; `next_cooldown()` (fire-rate carry-over arithmetic) |
| `core/path_model.gd` | 84 | Waypoint walking with **leftover-distance carry** between segments; corner-cut air route |
| `core/build_grid.gd` | 186 | Marks path/reserved cells, `can_place()` returning a **reason key** rather than a bool, and `air_route()` (the fliers' shortcut corridor) |
| `core/targeting.gd` | 139 | Five priorities (first/last/closest/strongest/weakest) over a pre-filtered candidate list |
| `core/damage.gd` | 71 | Armour, resistances, min-damage floor, splash falloff, chain falloff, mark bonus |
| `core/wave_plan.gd` | 81 | Turns a level's wave list into spawn events + gold rewards; expansion preview; **endless mode generator** |
| `core/save_store.gd` | 150 | Versioned `user://` save with atomic write, backup recovery, migration, **export/import** |
| `core/settings_model.gd` | 82 | Defaults, clamping and validation for the settings dictionary (incl. `ui_scale`) |
| `core/l10n.gd` | 305 | EN string table (the `.po` msgid source) + `Translation`-backed `tf()`/`translate()` |
| `core/achievements.gd` | 165 | Defined achievements + passive snapshot evaluator; unlocks persisted in the save |
| `core/perf_overlay.gd` | 95 | Optional debug CanvasLayer: live FPS, frame time, draw calls and objects |
| `game/game_screen.gd` | 1198 | The level controller: wires everything, owns the public API the tests drive, drives onboarding, opens the module chooser modal; `_show_result` clears in-flight projectiles / FX / dissolving enemies before the results card opens, and battle entry points refuse to spawn anything once `_finished` is set |
| `game/tutorial.gd` | 103 | First-run onboarding stepper: context-driven tips with per-step completion conditions |
| `game/enemy.gd` | 309 | Movement along the path, status effects, menders, splitting, leak handling; high-contrast health bar + class/status cue badges in colorblind mode |
| `game/tower.gd` | 213 | Cooldown (carries the frame overshoot via `TowerStats.next_cooldown`; idle towers drop the debt), targeting query, fire → projectile/beam/chain, aura application; selection brackets and square/ring level pips in colorblind mode |
| `game/projectile.gd` | ~110 | Homing or ballistic travel, impact, splash and chain resolution |
| `game/board.gd` | 252 | Draws terrain/path/grid procedurally (grout-seam tiles, slate road, spawn/goal gates), maps screen ⇄ cell, decorations, check/cross placement badge in colorblind mode |
| `game/wave_director.gd` | 140 | Countdown, early call, spawn scheduling, wave completion detection |
| `game/abilities.gd` | 104 | Airstrike + overclock: targeting cursor, cooldown timers, effects |
| `game/fx.gd` | 210 | **One node** for all transient effects, drawn in a single pass, no per-hit node churn; `stop_all()` switches the emitter off for good on finish, `active_count()` for tests |
| `ui/theme_factory.gd` | 295 | Builds the whole visual identity as a `Theme` in code (cached, invalidated on exit): ink surfaces, bordered control styles, card/HUD/modal panels, tracked caption labels |
| `ui/ui_kit.gd` | 316 | Shared builders: cards, chips, buttons, stat rows, icon badges and stat pills, plus the adaptive-layout primitives (compact detection, viewport aspect, safe-area insets) |
| `ui/hud.gd` | 780 | Docked in-level HUD (side column on wide viewports, bottom bar on squarer ones), labelled stat cards, floating status card, wave preview, speed and pause, high-contrast marker refresh, `dismiss_toast()` for the results hand-over; the side column scrolls only as a fallback, the bottom dock reserves a constant height while the inspector is open |
| `ui/tower_panel.gd` | 444 | Inspector (DPS + caption, level bars, stats, *next* level delta, upgrade / priority / sell, and a "Choose a module…" action that opens the module chooser modal) in two shapes: narrow side-column stack and wide two-column bottom-dock card |
| `ui/tutorial_banner.gd` | 84 | Dismissible onboarding tip card shown above the board during the first run |
| `ui/achievements_screen.gd` | 95 | Achievements gallery: progress pill + a flowing card grid (locked/unlocked) |
| `ui/menu_motif.gd` | 161 | Code-drawn title-screen key art (winding lane, tower emplacements, range rings, contacts); freezes under `reduce_motion` |
| `ui/menu_backdrop.gd` | 67 | Layered menu backdrop: ink gradient, accent glow, drifting dot grid, orbit rings |
| `ui/level_select.gd` | 237 | Mission select: eight campaign cards in a flow grid, Endless as its own wide banner below, next mission highlighted, locked cards muted |
| `ui/overlay.gd` | 254 | Modal dialog (pause, results, in-game settings, module chooser, reset confirm): every `Overlay.open()` parents the dialog on its own top `CanvasLayer` (`Overlay.LAYER = 100`, above Fx z 20 / projectiles z 10 / the perf CanvasLayer 30) and frees that layer on close; scroll-capped card, full-rect input-blocking dim, dismissible with Esc/Back when it is a cancel-safe dialog |
| `ui/module_menu.gd` | 50 | "Choose a module" modal for a max-level tower: options with name · cost + full description, focus on the first affordable option, Cancel/Esc/backdrop dismisses; reports the pick / close through callbacks |
| `ui/result_card.gd` | 34 | Victory / defeat results modal: title, stars, wave / lives / gold rows (plus "new best" row), Next (when a next mission exists) / Retry / Missions buttons; opened by `GameScreen._show_result` on the Overlay layer |
| `core/palette.gd` | 96 | Colour tokens (ink surfaces, teal/gold/coral accents, board terrain) and WCAG luminance/contrast helpers |
| `core/markers.gd` | 96 | Pure rules for the **High-contrast markers** setting (`colorblind_mode`): which non-colour cue (enemy class/status, health-bar fill, level pip, selection, placement hover, build-card badge) each state gets when it is on; renderers only draw what it returns |

## The level lifecycle

```
MainMenu ──▶ LevelSelect ──▶ GameScreen(level_id, difficulty) ──▶ Overlay(win/lose)
                 ▲                    │                              │
                 └──── retry / next ◀──┴──────────────────────────────┘
```

`GameScreen` runs a small explicit state machine — `IDLE → BUILD → WAVE → RESOLVED` — and
never uses implicit flags for it. During `BUILD` the wave director counts down (`prep_time`,
shorter than the previous wave's downtime at higher difficulties); calling early pays
`2 gold × seconds skipped` (minimum 3). During `WAVE` the tower panel stays available but the
"call" button is disabled. When the last spawn of the last wave dies or leaks, the run is
`RESOLVED`, `App` records stars and best wave, and the overlay reports the numbers.

## Frame loop and determinism

- One `_process(delta)` per subsystem, each clamping `delta` to `MAX_DELTA` (100 ms) so a
  phone waking from sleep cannot teleport enemies through the board.
- Simulation order is fixed: **director → enemies → towers → projectiles → effects → HUD**.
- Cooldowns are decremented by `delta`; the overshoot of the frame that fires is carried into
  the next interval (`TowerStats.next_cooldown`), so the average fire rate equals the data
  value at any frame rate (the old `_cooldown = 1 / rate` quantised every shot up to the next
  frame: 2.4/s became 2.31/s at 30 fps and 4.8/s became 4.30/s). An idle tower drops the debt
  and the carry is capped at one interval, so a weapon faster than the frame rate can never
  bank a burst.
- `--fixed-fps 480` plus a seeded RNG make the autoplay regression reproducible run-to-run:
  the harness sets `Engine.time_scale = 16` (1/30 s steps at 480 fixed fps, inside the
  0.1 s `MAX_DELTA` clamp) so the whole three-difficulty gate runs in about 4–5 minutes
  without changing any rule. The harness is the only place frame timing is faked.
- Tower/enemy counts are capped (`MAX_ENEMIES = 140`) and FX/damage numbers are pooled, so
  worst-case late waves do not allocate.

## Input model

Named actions only, declared in `project.godot`: `pause` (Esc, P, gamepad Start), `call_wave`
(N), `cycle_speed` (Space), `ability_1` (Q) and `ability_2` (W) — so Android touch, mouse and
gamepad share one code path. Buttons are regular focusable Controls (keyboard/gamepad
`ui_accept` / `ui_cancel` work everywhere), and tapping off the board is the cancel zone for
both an armed tower and an armed targeted ability. The board is a
single `Control` that maps a tap to a cell and forwards it; **every decorative panel sets
`MOUSE_FILTER_IGNORE`** (a root `Control` with the default `STOP` will silently swallow every
board tap — that bug cost an hour and is now covered by the smoke test).

## Persistence

`App` owns the state; `SaveStore` writes it.

```
user://bulwark_save.json      { "version": 2, "settings": {...}, "progress": {...} }
user://bulwark_save.bak       previous good file, used if the main one fails to parse
```

Writes go to a temp file and are then renamed over the target, so a crash mid-save cannot
corrupt progress. `SaveStore.migrate()` upgrades older versions field by field; anything
unparseable falls back to defaults and re-saves. Settings live in the same file, which keeps
"reset everything" a single delete.

**Save transfer** — `SaveStore.export_to()` writes the whole profile to an arbitrary `.json`
(atomic, like a normal save); `import_from()` reads one back. `App.export_save()` /
`App.import_save()` open a native file dialog on desktop and fall back to a fixed
`user://bulwark_save_<action>.json` path on headless/mobile. Import replaces settings and
progress and re-evaluates achievements against the imported profile.

**Achievements** — unlocked ids are stored in `progress["achievements"]`. `App` builds a
fact snapshot (`_build_achievement_snapshot`) from persisted progress plus per-run stats and
calls `Achievements.evaluate()` at level end and on load, so newly-met criteria unlock even
when the player returns after meeting them.

## Rendering and platform notes

- **High-contrast markers**: the advertised "High-contrast markers" setting is a real,
  live-toggleable mode now (see the adaptive-UI table); its rules are pure and unit-tested
  in `core/markers.gd`, and the renderers re-queue their draw when `settings_changed` fires.
- **Visual system** (milestone 1 refresh): cool ink surfaces (`BG < SURFACE < SURFACE_ALT < SURFACE_HI`)
  separated by 1 px `LINE` borders instead of heavy fills; one teal interaction accent (`#2dd4bf`),
  gold for currency/stars and coral for danger; Inter weights 500–800 with tracked `CaptionLabel` /
  `EyebrowLabel` styles. Every screen is still built from the one code-defined `Theme`; title-screen
  key art (`MenuMotif`), the menu backdrop and the board are drawn procedurally from the palette,
  so the refresh added no binary assets.
- **Compatibility (GLES3) renderer** on every target: one shader/feature set to verify, and it
  is the renderer that behaves best on cheap Android GPUs. No 2D MSAA (mobile), no post FX.
- Reference resolution **1280×720**, stretch `canvas_items` + `expand`: the base viewport grows
  in the wider dimension instead of letterboxing, so a 19.5:9 phone uses its whole screen (the
  old `keep` aspect burned ~25% of a phone's width on black bars) and every aspect ratio gets
  the same rule set. The window is `sensor landscape`, so a phone can be held either way up.
- **UI scale is a player setting** (`ui_scale`, 75–140%), wired to
  `Window.content_scale_factor` — the engine-documented way to let players correct the
  automatically determined scale. One fixed pixel size cannot be right on both a 4K monitor
  and a 5" phone.
- Tower Defense tiles are 64 px but the board cell is 64 px at reference scale, so sprites are
  never upscaled.
- Audio: three buses (`Master → Music`, `Master → SFX`) with an `AudioStreamPlayer` pool — no
  node creation on every shot. All streams are preloaded and imported with Vorbis settings
  appropriate for mobile.
- The game requests **no** runtime permissions and makes **no** network calls.

## Adaptive UI rules

Every UI decision below is tied to a measurable constraint, not to taste:

| Rule | Value | Why |
|---|---|---|
| Touch target floor | 44 px (48 px compact controls) | Apple HIG 44pt / Material 48dp ≈ 9 mm fingertip; WCAG 2.2 AA target size |
| Compact mode | mobile screens with < 8" diagonal (by DPI), else window < 900×560 | phone-class devices get enlarged rows; tablets keep the desktop layout |
| HUD dock | side column when viewport aspect ≥ 1.4, bottom bar below | on 16:9+ height is the scarce dimension, so a 208 px column costs the board less than a ~152 px bottom bar; on 4:3 tablets the trade-off flips (a side column would eat 20% of the width) |
| Board framing | computed from `HUD.side_reserve()`/`bottom_reserve()` + safe-area insets | the board is never covered by persistent controls; on 1280×720 it renders at ~1.10× of design size (the old fixed 78+172 px margins squeezed it to ~0.73×). The bottom dock reserves a constant taller strip while the inspector is open (244 px / 296 px compact) and re-frames via `dock_changed` |
| Settings columns | two when panel ≥ 700 px wide, or ≥ 620 px on landscape-shaped viewports | a landscape phone is ~360 base px tall; one column means the whole screen is scrollbar |
| Overlay cards | scroll inside the viewport; buttons in a flow container | the results card (stars + rows + buttons) does not fit a 360 px landscape viewport without a scroll cap, and three buttons overflow a narrow card |
| Modal layering | every Overlay lives on its own `CanvasLayer` at layer 100, above layer 0 (board / HUD z 0, projectiles z 10, Fx z 20) and above the debug PerfOverlay (CanvasLayer 30) | CanvasLayers are ordered before `z_index`, and z_index only orders items inside one layer: a dialog parented under the game scene used to render *under* projectiles and hit FX (and froze that way above the results card because the paused tree stops their animation). One mechanism covers results, pause, settings-in-pause, module chooser and the reset confirmation. On finish the Fx emitter is switched off and in-flight projectiles / dissolving enemies are freed, and every battle entry point refuses to spawn once `_finished` is set. The full-rect dim keeps `MOUSE_FILTER_STOP`, so the board stays untouchable behind the dialog. Tooltips are OS/engine popups and still float above dialogs |
| Text contrast | every text token (TEXT, TEXT_MUTED, TEXT_DIM, ACCENT, GOLD, DANGER) ≥ 4.5:1 on every surface including SURFACE_ALT and SURFACE_HI; filled accent/coral buttons use ON_ACCENT (≥ 7:1) | WCAG 2.1 AA (1.4.3) for all captions, including the 12–13 px tracked HUD captions |
| Touch controls | buttons ≥ 44 px (48–58 compact); tower-inspector close 44/48, tutorial skip 44/48, ToggleSwitch hit area 44/48 | Apple HIG 44 pt / Material 48 dp; the old 34 px tutorial skip and 40 px inspector close were below the floor |
| Side column overflow | scrolls vertically only as a fallback when content is taller than the dock | the inspector (including the "Choose a module…" action at max level) fits under the stat cards at 720 px viewport height in both EN and RU without scrolling; the module options live in a modal instead of inline buttons |
| Colour-blind markers (`colorblind_mode`, "High-contrast markers") | off: colour-coded cues. On: shape cues everywhere colour carries meaning | enemy classes/statuses get white-on-ink badges (air ▲, armour ◆, healer ✚, boss double-chevron, slow ❄, burn drop, mark ⌖), health bars switch to a white fill on ink with 35 %/70 % notches, tower level pips become solid bar / hollow ring, the selected tower gets corner brackets, the placement hover gets a ✓ / ✕ badge, the selected build card gets a check badge, and module/ability text labels carry state. Rules live in `core/markers.gd`, drawn live (no reload) when the setting changes |
| Safe area | applied by `Screen` *and* by the in-game HUD/board | the game scene is not a `Screen`; without its own insets, notch and gesture bar overlap HUD chips |


## Testing strategy

| Harness | What it protects |
|---|---|
| `tests/test_core.tscn` | Rules: pathing carry-over, air-route shortcuts, placement reasons, targeting order, damage maths, economy monotonicity, **cooldown carry-over arithmetic** (`TowerStats.next_cooldown`: exact shots per second at 30/60 fps, idle debt reset, one-shot-per-frame cap), JSON/l10n parity (every key referenced actually exists in both languages), save round-trip + migration, **save export/import**, **achievement unlock logic**, **high-contrast marker rules** (`Markers.*`: every special enemy class gets a non-colour cue, statuses in order, styles when on/off), boolean-setting sanitising, App profile import/reset clearing and rebuilding the in-memory achievement set (the developer's profile is restored afterwards) |
| `tests/smoke_level.tscn` | Wiring: the real level scene boots, towers can be placed on legal cells and are refused on illegal ones *with the right reason key*, selecting a tower opens the inspector (and hides the build bar, closing restores it), build mode stays armed with a visible cancel control after placing, an armed ability is disarmed by an off-board tap without spending its cooldown (and fires on a board tap), toggling `colorblind_mode` live adds/removes the HUD's marker cue, the max-level module action opens the chooser modal (cancel leaves the tower untouched, picking an option installs it), prep countdown ticks keep the boss warning, Esc dismisses the pause modal, 80 s of simulation runs without errors. **Overlay layering:** pause, module chooser and results dialogs are asserted to sit on their own CanvasLayer above Fx z 20, projectiles z 10 and the perf layer 30, with the dim covering the viewport and blocking input; with in-flight projectiles, all Fx kinds and a dissolving enemy staged at the finish, opening the results card leaves zero of them, mutes the Fx emitter, and firing / spawning / casting afterwards adds nothing |
| `tests/test_screens.tscn` | UI screens instantiate headlessly and build content (menu, settings, mission select, achievements, credits); the settings "reset progress" confirmation is asserted to open on the same top Overlay CanvasLayer, dim the viewport and free its layer on close |
| `tests/autoplay.tscn` | Balance gate: a scripted competent player plays every mission (8 campaign + Endless) at the selected difficulty (run for 0, 1 and 2 by `tools/test.sh`). The outcome is decided in simulation time only: fixed 1/30 s steps (`--fixed-fps 480` + `time_scale 16`), seeded RNG, a simulation-time horizon per level (1000 s campaign / 700 s Endless). **Easy and Normal** require every campaign mission CLEARED and Endless at 10 cleared waves alive; **Hard** requires 12 of 15 waves cleared alive per mission. `DEFEAT`, `TIMEOUT` and `ABORTED` all fail; the wall-clock watchdog (`300 s` per level / `1800 s` total) only aborts as a harness error and is never reported as a game result. The harness prints a per-mission table (result, waves, lives, sim seconds, towers, upgrades, modules, tower mix, PASS/FAIL), restores the developer's profile afterwards, and takes about 4–5 minutes for all three difficulties |

The screenshots in `docs/screenshots/` are produced by `tools/screenshot.tscn` (windowed,
or under `xvfb-run` on CI) at 1280×720, with the phone shot taken from a resized 1170×540
window (1560×720 base viewport, 19.5:9). The tool runs on an isolated, deterministic
English profile — it backs up and restores the developer's save, wipes to a clean profile,
forces `--lang` (default `en`) and seeds showcase progress through `App.record_result()` —
so captures never depend on the machine's locale or local save. Besides the README set it
captures the results overlays (victory/defeat), the max-level inspector, the module chooser
and the colour-blind marker states for visual QA; run it with `--resolution 1024x768` or
`800x600` to exercise the bottom-dock and compact layouts.

## Extension points

- **New tower** → `data/towers.json` + sprite + two l10n keys (the l10n parity test fails if
  either language is missing).
- **New enemy** → `data/enemies.json` + sprite + two l10n keys; special behaviour goes in
  `enemy.gd` behind a capability flag (`splits_into`, `heals_radius`, `is_air`).
- **New mission** → drop `data/levels/level_09.json` (any `level_*.json` is auto-discovered and
  ordered by filename) + `level.9.name` / `level.9.desc` in both l10n tables. Grids, paths,
  scenery and waves are all data. An **endless** mode entry uses `"mode": "endless"` and one
  seed wave; `WavePlan.endless_wave()` generates the escalating waves after it.
- **New achievement** → one entry in `Achievements.DEFINITIONS` (title/desc/icon keys) plus an
  `_check_<id>(snapshot)` predicate. The snapshot keys are listed in
  `App._build_achievement_snapshot`.
- **New ability** → one entry in `abilities.gd`'s table plus an icon glyph and a HUD button;
  the cooldown/targeting machinery is generic.
