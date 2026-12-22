extends Node
## Development tool: renders scenes to PNG so the visual design can be reviewed without a
## human at a desktop. Used to produce `docs/screenshots/*` and the visual-QA review sets.
##
## Usage (needs a display; on CI use `xvfb-run`):
##     godot --path . res://tools/screenshot.tscn -- --out=/tmp/shots --level=0 --lang=en
##
## Locale + profile isolation — the capture never depends on the machine or the developer:
##   * the developer's save files are backed up first (`*.screenshot_backup`) and restored on
##     exit, so running the tool never touches real progress;
##   * the capture runs on a clean profile in `--lang` (English by default), never the
##     developer's language or progress;
##   * a small, honest showcase is seeded through the public `App.record_result()` API
##     (missions 1–6 cleared with a mix of 2–3 stars, mission 7 next, missions 8 + Endless
##     locked), so menus show completed / next / locked states instead of an empty save.
##
## It drives the real scenes — no mock data — so what lands in the PNG is what a player sees.

const SHOT_SIZE := Vector2i(1280, 720)
const SAVE_FILES: Array[String] = ["bulwark_save.json", "bulwark_save.json.bak",
	"bulwark_save.json.tmp"]
const BACKUP_SUFFIX := ".screenshot_backup"

var _out_dir := "user://screenshots"
var _level := 0
var _language := "en"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.get_slice("=", 1)
		elif arg.begins_with("--level="):
			_level = int(arg.get_slice("=", 1))
		elif arg.begins_with("--lang="):
			_language = arg.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_prepare_profile()
	Engine.time_scale = 1.0

	await _shot_menu()
	await _shot_level_select()
	await _shot_settings()
	await _shot_credits()
	await _shot_achievements()
	await _shot_results()
	await _shot_game()
	await _shot_maxed_inspector()
	await _shot_colorblind()
	await _shot_mobile()
	_restore_profile()
	print("screenshots written to %s" % _out_dir)
	get_tree().quit(0)


# --- Profile isolation -----------------------------------------------------------------------

func _profile_path(file_name: String) -> String:
	return "user://" + file_name


## Restores the developer's save files from the backup copies (if any exist). Safe to call at
## startup too: a leftover backup means a previous capture crashed and the real save is in it.
func _restore_profile() -> void:
	if App._save_timer != null:
		App._save_timer.stop()
	var any_backup := false
	for file_name in SAVE_FILES:
		if FileAccess.file_exists(_profile_path(file_name) + BACKUP_SUFFIX):
			any_backup = true
	if not any_backup:
		return
	for file_name in SAVE_FILES:
		var dst := _profile_path(file_name)
		var bak := dst + BACKUP_SUFFIX
		if FileAccess.file_exists(dst):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(dst))
		if FileAccess.file_exists(bak):
			DirAccess.rename_absolute(ProjectSettings.globalize_path(bak),
				ProjectSettings.globalize_path(dst))


## Deterministic capture profile: English, default settings, seeded campaign showcase.
func _prepare_profile() -> void:
	_restore_profile()
	for file_name in SAVE_FILES:
		var src := _profile_path(file_name)
		if FileAccess.file_exists(src):
			DirAccess.copy_absolute(ProjectSettings.globalize_path(src),
				ProjectSettings.globalize_path(src + BACKUP_SUFFIX))
			DirAccess.remove_absolute(ProjectSettings.globalize_path(src))

	# App loaded the developer's save at startup; replace the in-memory state with defaults.
	App.settings = SettingsModel.new()
	App.progress = SaveStore.empty_progress()
	App._achievements = Achievements.new()
	App.set_setting("language", _language)
	App.set_setting("tutorial_seen", true)
	App.set_setting("difficulty", Balance.Difficulty.NORMAL)
	# Showcase progress via the real result-recording path (also unlocks achievements):
	# missions 1–6 cleared (3/3/2/3/2/3 stars = 16), mission 7 is next, 8 + Endless locked.
	var showcase := [
		{"stars": 3, "lives": 0, "towers": 10, "bosses": ["boss"]},
		{"stars": 3, "lives": 1, "towers": 12, "bosses": []},
		{"stars": 2, "lives": 2, "towers": 14, "bosses": []},
		{"stars": 3, "lives": 0, "towers": 16, "bosses": ["boss"]},
		{"stars": 2, "lives": 3, "towers": 13, "bosses": []},
		{"stars": 3, "lives": 1, "towers": 15, "bosses": ["boss"]},
	]
	for i in range(showcase.size()):
		var entry: Dictionary = showcase[i]
		App.record_result(i, int(entry["stars"]), 15, true, {
			"towers_built": int(entry["towers"]),
			"bosses_killed": entry["bosses"],
			"lives_lost": int(entry["lives"]),
			"ability_uses": 0,
		})
	App._apply_all_settings()


# --- Capture helpers ---------------------------------------------------------------------------

func _frames(count: int = 2) -> void:
	for i in range(count):
		await get_tree().process_frame


func _capture(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [_out_dir, name]
	var err := image.save_png(path)
	print("  %s -> %s" % [name, error_string(err) if err != OK else path])


func _open(scene_path: String) -> Node:
	for child in get_children():
		child.queue_free()
	await _frames(2)
	var scene: PackedScene = load(scene_path)
	var instance := scene.instantiate()
	add_child(instance)
	await _frames(6)
	return instance


# --- Shots -------------------------------------------------------------------------------------

func _shot_menu() -> void:
	await _open("res://scenes/main_menu.tscn")
	await _frames(10)
	await _capture("01_main_menu")


func _shot_level_select() -> void:
	await _open("res://scenes/level_select.tscn")
	await _frames(6)
	await _capture("02_level_select")


func _shot_settings() -> void:
	await _open("res://scenes/settings_screen.tscn")
	await _frames(6)
	await _capture("03_settings")


func _shot_credits() -> void:
	await _open("res://scenes/credits_screen.tscn")
	await _frames(6)
	await _capture("04_credits")


func _shot_achievements() -> void:
	await _open("res://scenes/achievements_screen.tscn")
	await _frames(6)
	await _capture("09_achievements")


## End-of-run cards: victory with three stars + new best + "next mission", and defeat.
func _shot_results() -> void:
	App.set_paused(false)
	var won := await _open("res://scenes/game.tscn") as GameScreen
	won.gold_earned = 1485
	won.lives = 18
	won._director.wave_index = WavePlan.wave_count(won.level)
	won._bosses_killed = 1
	await _frames(2)
	_stage_battle_fx(won)
	await _frames(1)  # let Fx repaint once so the staged effects are on screen when the card opens
	won._show_result(true, 3, {"new_best_stars": true})
	await _frames(8)
	await _capture("10_result_victory")
	App.set_paused(false)

	var lost := await _open("res://scenes/game.tscn") as GameScreen
	lost.gold_earned = 640
	lost.lives = 0
	lost._director.wave_index = 8
	await _frames(2)
	_stage_battle_fx(lost)
	await _frames(1)
	lost._show_result(false, 0, {})
	await _frames(8)
	await _capture("11_result_defeat")
	App.set_paused(false)


## QA staging for the B4 regression (results modal vs. battle layers): real in-flight battle
## effects and real projectiles exist at the exact frame the results card opens. Before the
## overlay moved to its own top CanvasLayer they froze ABOVE the modal; `_show_result` now
## clears them, so the backdrop behind the dim is calm. Nothing here is drawn by hand — every
## effect goes through the real Fx / Projectile APIs.
func _stage_battle_fx(game: GameScreen) -> void:
	var center := game.grid.board_size() * 0.5
	game._spawn_enemy("grunt")
	var enemies := game.get_enemies()
	var target: Enemy = enemies[0] if not enemies.is_empty() else null
	for i in range(3):
		var projectile := Projectile.new()
		game._projectile_layer.add_child(projectile)
		projectile.setup(center + Vector2(-340.0 + float(i) * 46.0, -120.0 - float(i) * 24.0),
			target, {"damage": 9.0, "element": "energy", "damage_type": "energy", "splash": 0.0},
			120.0, game)
	# Kept left of the board centre so they sit beside the results card, not only behind it.
	game._fx.explosion(center + Vector2(-250.0, 70.0), 72.0, Palette.GOLD)
	game._fx.beam(PackedVector2Array([center + Vector2(-370.0, -190.0), center + Vector2(-170.0, -70.0)]),
		Palette.ARC, 4.0, 6.0)
	game._fx.number(center + Vector2(-170.0, -130.0), "42", Palette.ACCENT)
	game._fx.impact(center + Vector2(-120.0, 150.0), Palette.FROST, 1.6)
	game._fx.ring(center + Vector2(-300.0, 140.0), 46.0, Palette.DANGER, 6.0)


## High-contrast markers (`colorblind_mode`) in a live level: enemy class badges (flyer =
## triangle, brute = diamond, mender = plus, boss = double chevron + diamond), outline health
## bar with threshold notches, build-hover check badge, and (second capture) tower selection
## brackets + square/ring level pips. Toggled live through App.set_setting(), exactly like
## the settings toggle.
func _shot_colorblind() -> void:
	App.set_paused(false)
	App.pending_level = _level
	var game := await _open("res://scenes/game.tscn") as GameScreen
	game.gold = 600
	game._hud.set_gold(game.gold)
	game.place_tower("pulse", Vector2i(2, 1))
	game.place_tower("pulse", Vector2i(4, 4))
	game.place_tower("cannon", Vector2i(6, 5))
	game._on_call_wave()
	# One of each special class so the capture shows every class cue on the board.
	for enemy_id in ["flyer", "brute", "medic", "boss"]:
		game._spawn_enemy(String(enemy_id))
	App.set_setting("colorblind_mode", true)
	await get_tree().create_timer(2.2).timeout
	# Arm a tower and show a legal placement cell: hover border + range ring + check badge.
	game._on_build_selected("frost")
	var cell := Vector2i(-1, -1)
	for y in range(game.grid.rows):
		for x in range(game.grid.cols):
			var candidate := Vector2i(x, y)
			if cell.x < 0 and game.grid.kind_at(candidate) == BuildGrid.CellKind.BUILDABLE \
					and not game.grid.has_tower(candidate) and x >= 1 and x <= 4 and y >= 2 and y <= 4:
				cell = candidate
	if cell.x >= 0:
		var reach := float(TowerStats.resolve(GameData.tower("frost"), 1).get("range", 2.0))
		game._board.set_hover(cell, true, reach * game.grid.cell_size, game.grid.center_of(cell))
	await _frames(4)
	await _capture("14_colorblind_build_hover")
	game._cancel_build()
	game.select_tower_at(Vector2i(2, 1))
	await _frames(4)
	await _capture("15_colorblind_selected")
	App.set_setting("colorblind_mode", false)


## Renders the game scene at a 19.5:9 phone viewport (landscape — the orientation the game
## ships with) to check that the HUD survives a very wide aspect ratio.
func _shot_mobile() -> void:
	# Godot ignores window_set_size for the *content* viewport under `keep` aspect, so this
	# shot is taken by resizing a real window (see docs/ARCHITECTURE.md).
	var viewport_size := get_viewport().get_visible_rect().size
	if viewport_size.x / viewport_size.y < 1.9:
		DisplayServer.window_set_size(Vector2i(1170, 540))
		await _frames(6)
		viewport_size = get_viewport().get_visible_rect().size
	print("   phone shot viewport: %s" % viewport_size)
	App.set_paused(false)
	App.pending_level = _level
	var game := await _open("res://scenes/game.tscn") as GameScreen
	game.place_tower("pulse", Vector2i(2, 1))
	game.place_tower("cannon", Vector2i(4, 4))
	game._on_call_wave()
	await get_tree().create_timer(3.0).timeout
	game.select_tower_at(Vector2i(2, 1))
	await _frames(3)
	await _capture("08_phone_wide")

	# B4: the results modal on the 19.5:9 phone viewport — dim covers the whole viewport and the
	# card fits above the same staged battle FX that used to sit on top of it.
	_stage_battle_fx(game)
	await _frames(1)
	game._show_result(true, 3, {"new_best_stars": true})
	await _frames(8)
	await _capture("08b_phone_result")
	App.set_paused(false)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await _frames(2)


func _shot_game() -> void:
	App.set_paused(false)
	App.pending_level = _level
	var game := await _open("res://scenes/game.tscn") as GameScreen
	# A representative opening the starting gold actually affords (300 on Normal: 55+55+95 =
	# 205, leaving 95 — so the bar shows both affordable and unaffordable cards and no
	# "not enough gold" toast lands in the frame).
	var build := [
		["pulse", Vector2i(2, 1)], ["pulse", Vector2i(4, 4)], ["cannon", Vector2i(6, 5)],
	]
	for entry in build:
		game.place_tower(String(entry[0]), entry[1])
	await _frames(4)
	await _capture("05_game_prepare")

	# Mid-wave action shot with the tower inspector open.
	game._on_call_wave()
	Engine.time_scale = 1.0
	await get_tree().create_timer(4.0).timeout
	game.select_tower_at(Vector2i(4, 4))
	await _frames(3)
	await _capture("06_game_wave")

	# Pause dialog (with the inspector open behind the dim).
	game._open_pause()
	await _frames(8)
	await _capture("07_pause")
	App.set_paused(false)


## Max-level tower with its two module offers open: the tallest state of the inspector. It is
## captured in whichever dock the running window uses — side column at 1280x720, bottom strip
## on 4:3 windows (run the tool with `--resolution 1024x768` for that variant).
func _shot_maxed_inspector() -> void:
	App.set_paused(false)
	App.pending_level = _level
	var game := await _open("res://scenes/game.tscn") as GameScreen
	game.gold = 6000
	game._hud.set_gold(game.gold)
	game.place_tower("pulse", Vector2i(2, 1))
	game.place_tower("cannon", Vector2i(6, 5))
	var tower := game.select_tower_at(Vector2i(2, 1))
	if tower != null:
		game.upgrade_tower(tower)
		game.upgrade_tower(tower)
	game.select_tower_at(Vector2i(2, 1))
	await _frames(6)
	await _capture("12_inspector_maxed")

	# The module chooser modal that the "Choose a module…" action opens (full descriptions,
	# costs, Cancel). Closing it returns to the inspector untouched.
	game._open_module_menu()
	await _frames(8)
	await _capture("13_module_chooser")
	if game._overlay != null:
		game._overlay.close()
	await _frames(2)
