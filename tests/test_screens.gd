extends Node
## Headless UI-screen regression test.
##
## Run with:  godot --headless --path . res://tests/test_screens.tscn
## Exit code 0 when every screen builds, 1 otherwise (CI friendly).
##
## This guards the bug class that the core unit tests cannot see: a screen whose `_build()` is
## skipped (a parse error, a missing API, a bad layout call) renders EMPTY at runtime while the
## engine-free core layer still passes. Instantiating the real scenes here turns "the window is
## blank" into a hard CI failure instead of a player-reported regression.

const MIN_DESCENDANTS := 10

const SCREENS: Array[Dictionary] = [
	{"name": "MainMenu", "scene": "res://scenes/main_menu.tscn", "min": 10},
	{"name": "SettingsScreen", "scene": "res://scenes/settings_screen.tscn", "min": 30},
	{"name": "LevelSelectScreen", "scene": "res://scenes/level_select.tscn", "min": 30},
	{"name": "AchievementsScreen", "scene": "res://scenes/achievements_screen.tscn", "min": 40},
	{"name": "CreditsScreen", "scene": "res://scenes/credits_screen.tscn", "min": 10},
]

var _passed := 0
var _failed := 0


func _ready() -> void:
	print("\n=== Bulwark UI screen tests ===")
	for entry in SCREENS:
		await _test_screen(String(entry["name"]), String(entry["scene"]), int(entry["min"]))
	await _test_confirm_overlay()
	print("\n%d passed, %d failed" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _test_screen(name: String, scene_path: String, min_descendants: int) -> void:
	var scene: PackedScene = load(scene_path)
	_check(scene != null, "%s: scene loads" % name)
	if scene == null:
		return

	var screen = scene.instantiate() as Node
	_check(screen != null, "%s: instantiates" % name)
	if screen == null:
		return

	add_child(screen)
	# Let _ready / _build (and any open animation setup) run before counting.
	await _frames(6)

	var count := _count_descendants(screen)
	_check(count >= min_descendants,
		"%s: builds content (%d descendants, need >= %d)" % [name, count, min_descendants])

	remove_child(screen)
	screen.queue_free()


## B4: dialogs opened outside the game scene (here the "reset progress" confirmation on the
## settings screen) use the same top Overlay CanvasLayer, cover the viewport and free the
## layer again when closed.
func _test_confirm_overlay() -> void:
	var scene: PackedScene = load("res://scenes/settings_screen.tscn")
	var screen := scene.instantiate()
	add_child(screen)
	await _frames(4)
	var panel := _find_settings_panel(screen)
	_check(panel != null, "Settings: panel found for the confirm-overlay check")
	if panel == null:
		screen.queue_free()
		return
	panel._confirm_reset()
	await _frames(2)
	var overlay: Overlay = null
	var layer: CanvasLayer = null
	for child in get_children():
		if child is CanvasLayer and child.get_child_count() > 0 and child.get_child(0) is Overlay:
			layer = child as CanvasLayer
			overlay = child.get_child(0) as Overlay
	_check(overlay != null, "Settings: reset confirmation opens an Overlay")
	_check(layer != null and layer.layer == Overlay.LAYER,
		"Settings: confirm overlay lives on the top Overlay CanvasLayer (%d)" % Overlay.LAYER)
	if overlay != null:
		var viewport_size := overlay.get_viewport_rect().size
		var dim_size := overlay._dim.get_global_rect().size
		_check(dim_size.is_equal_approx(viewport_size),
			"Settings: confirm dim covers the viewport (%s vs %s)" % [dim_size, viewport_size])
		overlay.close()
		await _frames(2)
	_check(not is_instance_valid(layer), "Settings: confirm overlay frees its CanvasLayer on close")
	screen.queue_free()
	await _frames(1)


func _find_settings_panel(node: Node) -> SettingsPanel:
	if node is SettingsPanel:
		return node as SettingsPanel
	for child in node.get_children():
		var found := _find_settings_panel(child)
		if found != null:
			return found
	return null


func _count_descendants(node: Node) -> int:
	var total := node.get_child_count()
	for i in range(node.get_child_count()):
		total += _count_descendants(node.get_child(i))
	return total


func _frames(count: int) -> void:
	for _i in range(count):
		await get_tree().process_frame


func _check(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
		print("  [ok] %s" % message)
	else:
		_failed += 1
		printerr("  [FAIL] %s" % message)
