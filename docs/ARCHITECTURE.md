# Architecture

## The one rule

> **`src/core` never touches the scene tree.**

Every gameplay rule — pathing, placement, targeting, damage, economy, wave composition,
persistence, localisation — is a plain `RefCounted` or `static` class that operates on
dictionaries and vectors. Nodes exist only to *draw* those results and to relay input. This
single constraint buys the entire test strategy: 225 assertions run headlessly in ~200 ms, no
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
| `core/tower_stats.gd` | 141 | Resolves tower definition + level + module + beacon auras → final derived stats |
| `core/path_model.gd` | 84 | Waypoint walking with **leftover-distance carry** between segments; corner-cut air route |
| `core/build_grid.gd` | 166 | Marks path/reserved cells, `can_place()` returning a **reason key** rather than a bool |
| `core/targeting.gd` | 139 | Five priorities (first/last/closest/strongest/weakest) over a pre-filtered candidate list |
| `core/damage.gd` | 71 | Armour, resistances, min-damage floor, splash falloff, chain falloff, mark bonus |
| `core/wave_plan.gd` | 81 | Turns a level's wave list into spawn events + gold rewards; expansion preview; **endless mode generator** |
| `core/save_store.gd` | 150 | Versioned `user://` save with atomic write, backup recovery, migration, **export/import** |
| `core/settings_model.gd` | 82 | Defaults, clamping and validation for the settings dictionary (incl. `ui_scale`) |
| `core/l10n.gd` | 305 | EN string table (the `.po` msgid source) + `Translation`-backed `tf()`/`translate()` |
| `core/achievements.gd` | 165 | Defined achievements + passive snapshot evaluator; unlocks persisted in the save |
| `core/perf_overlay.gd` | 95 | Optional debug CanvasLayer: live FPS, frame time, draw calls and objects |
| `game/game_screen.gd` | 1170 | The level controller: wires everything, owns the public API the tests drive, drives onboarding |
| `game/tutorial.gd` | 95 | First-run onboarding stepper: context-driven tips with per-step completion conditions |
| `game/enemy.gd` | 230 | Movement along the path, status effects, menders, splitting, leak handling |
| `game/tower.gd` | 177 | Cooldown, targeting query, fire → projectile/beam/chain, aura application |
| `game/projectile.gd` | ~110 | Homing or ballistic travel, impact, splash and chain resolution |
| `game/board.gd` | 231 | Draws terrain/path/grid procedurally (grout-seam tiles, slate road, spawn/goal gates), maps screen ⇄ cell, decorations |
| `game/wave_director.gd` | 140 | Countdown, early call, spawn scheduling, wave completion detection |
| `game/abilities.gd` | 104 | Airstrike + overclock: targeting cursor, cooldown timers, effects |
| `game/fx.gd` | 180 | **One node** for all transient effects, drawn in a single pass, no per-hit node churn |
| `ui/theme_factory.gd` | 295 | Builds the whole visual identity as a `Theme` in code (cached, invalidated on exit): ink surfaces, bordered control styles, card/HUD/modal panels, tracked caption labels |
| `ui/ui_kit.gd` | 316 | Shared builders: cards, chips, buttons, stat rows, icon badges and stat pills, plus the adaptive-layout primitives (compact detection, viewport aspect, safe-area insets) |
| `ui/hud.gd` | 769 | Docked in-level HUD (side column on wide viewports, bottom bar on squarer ones), labelled stat cards, floating status card, wave preview, speed and pause; the side column scrolls only when a max-level inspector offers modules, the bottom dock measures the open inspector |
| `ui/tower_panel.gd` | 438 | Inspector (DPS + caption, level bars, stats, *next* level delta, upgrade / priority / sell, modules) in two shapes: narrow side-column stack and wide two-column bottom-dock card |
| `ui/tutorial_banner.gd` | 80 | Dismissible onboarding tip card shown above the board during the first run |
| `ui/achievements_screen.gd` | 90 | Achievements gallery: progress pill + a flowing card grid (locked/unlocked) |
| `ui/menu_motif.gd` | 161 | Code-drawn title-screen key art (winding lane, tower emplacements, range rings, contacts); freezes under `reduce_motion` |
| `ui/menu_backdrop.gd` | 67 | Layered menu backdrop: ink gradient, accent glow, drifting dot grid, orbit rings |
| `core/palette.gd` | 96 | Colour tokens (ink surfaces, teal/gold/coral accents, board terrain) and WCAG luminance/contrast helpers |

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
- Cooldowns are decremented by `delta` and accumulate leftover time, so fire rate is not
  quantised to the frame rate.
- `Balance.FIXED_TICK` and the autoplay harness's `--fixed-fps 480` make the balance
  regression reproducible run-to-run; the harness is the only place frame timing is faked.
- Tower/enemy counts are capped (`MAX_ENEMIES = 140`) and FX/damage numbers are pooled, so
  worst-case late waves do not allocate.

## Input model

Named actions only (`build`, `cancel`, `pause`, `speed`, `ability_1`, `ability_2`) declared in
`project.godot`, so Android touch, mouse and gamepad share one code path. The board is a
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
| Board framing | computed from `HUD.side_reserve()`/`bottom_reserve()` + safe-area insets | the board is never covered by persistent controls; on 1280×720 it renders at ~1.10× of design size (the old fixed 78+172 px margins squeezed it to ~0.73×). The bottom dock measures the open tower inspector instead of guessing, and re-frames via `dock_changed` |
| Settings columns | two when panel ≥ 700 px wide, or ≥ 620 px on landscape-shaped viewports | a landscape phone is ~360 base px tall; one column means the whole screen is scrollbar |
| Overlay cards | scroll inside the viewport; buttons in a flow container | the results card (stars + rows + buttons) does not fit a 360 px landscape viewport without a scroll cap, and three buttons overflow a narrow card |
| Text contrast | every text token (TEXT, TEXT_MUTED, TEXT_DIM, ACCENT, GOLD, DANGER) ≥ 4.5:1 on every surface including SURFACE_ALT and SURFACE_HI; filled accent/coral buttons use ON_ACCENT (≥ 7:1) | WCAG 2.1 AA (1.4.3) for all captions, including the 12–13 px tracked HUD captions |
| Touch controls | buttons ≥ 44 px (48–58 compact); tower-inspector close 44/48, tutorial skip 44/48, ToggleSwitch hit area 44/48 | Apple HIG 44 pt / Material 48 dp; the old 34 px tutorial skip and 40 px inspector close were below the floor |
| Side column overflow | scrolls vertically only when content is taller than the dock (max-level inspector with module offers) | the inspector fits under the stat cards at 720 px viewport height in both EN and RU without scrolling |
| Safe area | applied by `Screen` *and* by the in-game HUD/board | the game scene is not a `Screen`; without its own insets, notch and gesture bar overlap HUD chips |


## Testing strategy

| Harness | What it protects |
|---|---|
| `tests/test_core.tscn` | Rules: pathing carry-over, placement reasons, targeting order, damage maths, economy monotonicity, JSON/l10n parity (every key referenced actually exists in both languages), save round-trip + migration, **save export/import**, **achievement unlock logic**, boolean-setting sanitising, App profile import/reset clearing and rebuilding the in-memory achievement set (the developer's profile is restored afterwards) |
| `tests/smoke_level.tscn` | Wiring: the real level scene boots, towers can be placed on legal cells and are refused on illegal ones *with the right reason key*, selecting a tower opens the inspector (and hides the build bar, closing restores it), build mode stays armed with a visible cancel control after placing, prep countdown ticks keep the boss warning, Esc dismisses the pause modal, 80 s of simulation runs without errors |
| `tests/autoplay.tscn` | Balance: a scripted competent player must clear all three missions on Normal, and survive to the endgame on Hard. Runs at a fixed timestep so numbers are comparable across commits |

The screenshots in `docs/screenshots/` are produced by `tools/screenshot.tscn` under
`xvfb-run` at 1280×720 and 1600×900, plus a real 844×390 phone-landscape capture from the web
build, so layout regressions are visible rather than argued about.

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
