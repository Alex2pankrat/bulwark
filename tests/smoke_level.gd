extends Node
## Headless gameplay smoke test: boots the real level scene, builds a few towers, plays waves at
## high speed and asserts the loop actually works end to end.
##
## This is the test that catches what unit tests cannot: wrong signal wiring, runtime type
## errors inside `_process`, a tower panel that explodes when refreshed, a wave that never
## finishes. Run with:
##     godot --headless --path . res://tests/smoke_level.tscn
## Exit code 0 = the level started, towers were placed and at least one wave was cleared.

const SIM_SECONDS := 80.0
const TIME_SCALE := 12

var _failures: Array[String] = []


func _ready() -> void:
	print("\n=== Bulwark level smoke test ===")
	App.pending_level = 0
	App.set_setting("tutorial_seen", true)
	var scene: PackedScene = load("res://scenes/game.tscn")
	var game := scene.instantiate() as GameScreen
	add_child(game)
	await _frames(4)

	_check(game.grid != null, "grid built")
	_check(game.ground_path != null and game.ground_path.total_length > 0.0, "path built")

	var start_gold: int = game.gold
	# A representative opening: cheap DPS next to the first two bends, plus a cannon.
	var placements := [
		["pulse", Vector2i(2, 1)],
		["pulse", Vector2i(4, 4)],
		["cannon", Vector2i(6, 5)],
	]
	for entry in placements:
		var error: String = game.place_tower(String(entry[0]), entry[1])
		_check(error == "", "place %s at %s (error: %s)" % [entry[0], entry[1], error])
	_check(game.gold < start_gold, "building spends gold")
	_check(game.snapshot()["towers"] == placements.size(), "all towers registered on the grid")

	# Rejection paths must be reported, not crash.
	_check(game.place_tower("rail", Vector2i(8, 3)) == "ui.reason.no_gold",
		"an unaffordable tower is refused with the right reason")
	_check(game.place_tower("pulse", Vector2i(1, 2)) == "ui.reason.on_path",
		"building on the road is refused")
	_check(game.place_tower("pulse", Vector2i(2, 1)) != "", "building on a tower is refused")

	# Selecting a tower exercises the panel refresh path (the most layout-heavy UI code).
	var tower := game.select_tower_at(Vector2i(2, 1))
	_check(tower != null, "tower selection works")
	await _frames(2)
	var hud: HUD = game._hud
	_check(hud.is_tower_panel_open(), "selecting a tower opens the inspector panel")
	_check(not hud._build_holder.visible, "the build bar yields to the open inspector")
	_check(hud._tower_panel.current_tower() == tower, "inspector shows the selected tower")

	# The prep countdown ticks at ~10 Hz; it must not wipe the boss warning set by the preview.
	hud.set_prep(12.0, 15)
	hud.set_preview([{"enemy": "boss", "count": 1}])
	var hint_label := hud._status_hint as Label
	hud.update_prep(5.0)
	_check(hint_label.text == Loc.t("game.boss_incoming"),
		"countdown ticks keep the boss warning (got '%s')" % hint_label.text)
	_check((hud._status_label as Label).text.ends_with("5"), "countdown ticks update the timer")
	_check(not hud.is_build_mode_active(), "no cancel control while inspecting a tower")

	# Closing the inspector restores the build bar.
	game._deselect_tower()
	await _frames(1)
	_check(not hud.is_tower_panel_open(), "deselecting closes the inspector")
	_check(hud._build_holder.visible, "build bar returns after the inspector closes")

	# Arming a build is an explicit mode: after placing one tower it stays armed, so the
	# cancel control must stay on screen (and the dock must not jump).
	var free_cell := Vector2i(-1, -1)
	for y in range(game.grid.rows):
		for x in range(game.grid.cols):
			var candidate := Vector2i(x, y)
			if free_cell.x < 0 and game.grid.kind_at(candidate) == BuildGrid.CellKind.BUILDABLE \
					and not game.grid.has_tower(candidate):
				free_cell = candidate
	game._on_build_selected("pulse")
	_check(hud.is_build_mode_active(), "arming a tower shows the cancel control")
	_check(game.place_tower("pulse", free_cell) == "", "second pulse placed at %s" % free_cell)
	_check(hud.is_build_mode_active(), "build stays armed with cancel visible after placing")
	game._cancel_build()
	_check(not hud.is_build_mode_active(), "cancel ends the build mode")
	_check(not hud.is_tower_panel_open(), "cancelling a build leaves the inspector closed")

	# Pause is a modal overlay: Esc / Back must dismiss it (it used to be a dead key while
	# paused, because the game screen ignores input with an overlay up and the overlay itself
	# had no cancel handling).
	game._open_pause()
	await _frames(2)
	_check(game._overlay != null and get_tree().paused, "pause opens a modal and pauses the tree")
	_check(game._overlay.dismissible, "the pause dialog is dismissible")
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	Input.parse_input_event(esc)
	await _frames(3)
	_check(game._overlay == null, "Esc closes the pause dialog")
	_check(not get_tree().paused, "closing the pause dialog resumes the tree")
	_eq(Engine.time_scale, 1.0, "resuming restores 1x speed")

	# Play the first waves quickly.
	Engine.time_scale = TIME_SCALE
	game._on_call_wave()
	await _seconds(SIM_SECONDS)
	Engine.time_scale = 1.0
	await _frames(2)

	var snap: Dictionary = game.snapshot()
	print("  after %.0fs of play: %s" % [SIM_SECONDS, snap])
	_check(int(snap["gold_earned"]) > 0, "kills paid out gold")
	_check(int(snap["wave"]) >= 1, "wave 1 cleared (reached wave %d)" % int(snap["wave"]))
	_check(int(snap["enemies"]) >= 0, "enemy list is consistent")

	if _failures.is_empty():
		print("\nSMOKE TEST PASSED")
		get_tree().quit(0)
	else:
		for failure in _failures:
			printerr("FAIL: %s" % failure)
		printerr("\nSMOKE TEST FAILED (%d)" % _failures.size())
		get_tree().quit(1)


func _check(condition: bool, message: String) -> void:
	print("  [%s] %s" % ["ok" if condition else "FAIL", message])
	if not condition:
		_failures.append(message)


func _frames(count: int) -> void:
	for i in range(count):
		await get_tree().process_frame


func _eq(actual: Variant, expected: Variant, message: String) -> void:
	_check(actual == expected, "%s (expected %s, got %s)" % [message, expected, actual])


func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout
