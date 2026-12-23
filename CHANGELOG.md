# Changelog

All notable changes to Bulwark. Versions match `project.godot` `config/version`,
`export_presets.cfg` `version/name` and the release tags (`vX.Y.Z`).

## 1.2.0 — 2026-12-23

### Added

- **High-contrast markers** (`colorblind_mode`, Settings → Accessibility): the advertised toggle
  now works and applies live. Enemy classes and statuses get white-on-ink badges (air ▲, armour ◆,
  healer ✚, boss double chevron, slow ❄, burn droplet, mark crosshair); health bars switch to a
  white fill on ink with 35 % / 70 % notches; tower level pips become solid squares vs hollow
  rings; the selected tower gets corner brackets; the placement hover gets a ✓ / ✕ badge; the
  selected build card gets a check badge. Rules live in `src/core/markers.gd` and are unit-tested.
- **Module chooser modal** — a max-level tower offers one "Choose a module…" action that opens a
  dialog with both modules (name · cost · full description); the inspector no longer overflows
  the side dock.
- `src/ui/menu_motif.gd` (code-drawn title-screen key art), `src/ui/result_card.gd`,
  `tools/extract_zip.sh` (Windows CI archive extraction), `CHANGELOG.md`.
- `FontVariation` glyph tracking for caption / eyebrow labels.

### Changed

- **Visual refresh (milestone 1)**: cool ink surfaces with hairline borders and a deliberate
  surface hierarchy, brighter teal / coral / gold accents meeting WCAG AA on every surface, a
  rebuilt theme (bordered buttons, cards, HUD panels, modal, settings cards, scrollbars), a new
  main menu composition (brand block + key art + ambient backdrop + star pill), labelled HUD stat
  cards (`LIVES / GOLD / WAVE`), a redesigned tower inspector (`22 DPS` with caption, level bars,
  stack of full-width actions), card-style build buttons, ability buttons with captions, a refined
  board (grout-seam tiles, slate road, contact shadows, new gates), mission-select cards,
  achievements grid, settings cards and results/pause dialogs.
- **Mission select** is now an 8-card 4×2 grid with Endless as its own wide banner below (no more
  clipped ninth card); Achievements and Credits got page margins.
- **Autoplay harness** rewritten to be an honest, deterministic gate: seeded RNG, 1/30 s
  simulation steps (`--fixed-fps 480` + `time_scale 16`), per-level simulation-time horizon,
  `TIMEOUT` fails, wall-clock only as an `ABORTED` crash guard; prints a per-mission table
  (result, waves, lives, sim time, towers/upgrades/modules, tower mix). The scripted player builds
  a planned 16-tower board instead of falling back to pulse towers. All three difficulties run in
  about 4–5 minutes.
- Tower cooldowns carry the overshoot of the firing frame (`TowerStats.next_cooldown`): 2.4/s is
  exactly 144 shots per 60 s at 30 fps instead of 139; idle towers drop the debt and the carry is
  capped at one interval.
- Screenshots (`docs/screenshots/*.jpg`) are captured by `tools/screenshot.tscn` in English on an
  isolated profile (the developer's save is backed up and restored).
- Docs: accurate counts (268 assertions, 8 campaign missions + Endless, real input bindings,
  src line count), `README` "What's new in 1.2.0", dynamic APK name in `tools/build.sh`.

### Fixed

- **Results / pause / module dialogs rendered under projectiles and hit effects** (in-flight
  projectiles z 10, FX z 20, debug overlay layer 30). Every `Overlay` now lives on its own
  `CanvasLayer` (layer 100); finishing a level clears in-flight projectiles, all FX, dissolving
  enemies, residual shake and toasts, and battle entry points refuse to spawn once `_finished`.
- **Tower inspector never opened** — selecting a tower only drew its range ring.
- Tapping off the board while an ability was armed cast it at the board edge (burning the
  cooldown); it now disarms like the build cancel zone.
- Prep countdown ticks wiped the "Boss incoming" hint after ~0.1 s.
- Esc / Back did not close the pause dialog (and confirm dialogs).
- "Reset progress" kept achievements unlocked in memory; save import ignored the imported
  achievement set.
- `SettingsModel` did not coerce `perf_overlay` to bool on load/import.
- Tower inspector refresh left stale level pips for a frame.
- Achievements screen defaulted to a single column.
- Tower matches/build FX above the results card could spawn after victory (last-kill impact,
  boss splits resolving into a finished level).
- macOS installer job: the `if not echo …` version fallback was not valid shell (`!` instead).
- Windows installer job: `unzip` is not available in Git Bash on `windows-latest`; the Godot zip,
  `templates.tpz` and WiX zip are extracted with System32 bsdtar (PowerShell `Expand-Archive`
  fallback).

### Testing

- `tests/test_core.tscn`: 268 assertions (markers, cooldown carry-over, air route, profile
  import/reset, boolean-setting sanitising, …).
- `tests/smoke_level.tscn`: 77 checks, including overlay layering, FX/projectile clearing on
  finish, no-spawn-after-finish, armed-ability cancel, live colour-blind markers, module chooser.
- `tests/test_screens.tscn`: 20 checks (screens + confirm overlay on the top layer).
- `tests/autoplay.tscn`: Easy/Normal — every campaign mission CLEARED + Endless 10 waves alive;
  Hard — 12 of 15 waves alive per mission; baseline at 1.2.0: 9/9 PASS on all three with full
  lives.

## 1.1.7 and earlier

See the GitHub releases (tags `v1.1.7`, `v1.1.6`, …) for earlier history.
