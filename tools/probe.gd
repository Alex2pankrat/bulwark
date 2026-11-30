extends Node
## Diagnostic probe for the adaptive-UI rework. Drives the REAL player flow on a real
## (xvfb) display and writes a plain-text report plus screenshots:
##
##     godot --path . res://tools/probe.tscn -- --out=/tmp/probe_out
##
## Unlike tests/smoke_level.gd (which instantiates scenes as children) this probe goes
## through `change_scene_to_file` from the main menu and presses the real Play button —
## the exact path a player takes — because that is the path the v1.2.0 crash report
## pointed at. Every step appends to the report, so a crash mid-way still leaves the
## trace of everything that ran before it.

var _out_dir := "user://probe"
var _report := ""


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	# The driver must survive `change_scene_to_file`, so it lives directly under the tree
	# root instead of being the current scene.
	var driver := Driver.new()
	driver.out_dir = _out_dir
	get_tree().root.add_child.call_deferred(driver)


class Driver:
	extends Control
	## Control (not Node) because UIKit.safe_insets() takes a Control; the driver is
	## invisible and never intercepts input.

	var out_dir := "user://probe"
	var _report: PackedStringArray = []
	var _step := 0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_run()
		# Watchdog: if any step aborts the driver coroutine (a script error kills the async
		# chain, so `_finish` would never run), quit anyway with whatever the report holds.
		# Without this the engine idles forever and the CI job times out, losing the report.
		get_tree().create_timer(90.0).timeout.connect(func() -> void:
			_log("WATCHDOG fired - a step hung or aborted; dumping what ran")
			_finish(2))


	func _log(line: String) -> void:
		_report.append("[probe %02d] %s" % [_step, line])
		_step += 1
		_flush()

	func _flush() -> void:
		var file := FileAccess.open("%s/report.txt" % out_dir, FileAccess.WRITE)
		if file != null:
			file.store_string("\n".join(_report) + "\n")
			file.close()

	func _frames(count: int) -> void:
		for _i in range(count):
			await get_tree().process_frame

	func _shot(name: String) -> void:
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		var err := image.save_png("%s/%s.png" % [out_dir, name])
		_log("shot %s -> %s" % [name, error_string(err)])

	func _env_line() -> String:
		var window := DisplayServer.window_get_size()
		var viewport := get_viewport().get_visible_rect().size
		return "window=%s viewport=%s dpi=%d compact=%s aspect=%.3f ui_scale=%.2f stretch=%.3f" % [
			window, viewport, DisplayServer.screen_get_dpi(), UIKit.is_compact(),
			UIKit.viewport_aspect(), float(App.get_setting("ui_scale")),
			minf(float(window.x) / 1280.0, float(window.y) / 720.0),
		]

	func _find_settings_panel(node: Node) -> SettingsPanel:
		if node is SettingsPanel:
			return node
		for child in node.get_children():
			var found := _find_settings_panel(child)
			if found != null:
				return found
		return null

	func _run() -> void:
		App.set_setting("reduce_motion", true)
		Engine.time_scale = 1.0
		_log("env desktop: %s safe=%s" % [_env_line(), UIKit.safe_insets(self)])

		# --- 0. FRESH-INSTALL play flow: the tutorial is ON, exactly like a player's first
		# run. No other test or screenshot drives this path, so if the first-run tutorial
		# breaks the level boot, only this probe sees it.
		App.set_setting("tutorial_seen", false)
		get_tree().change_scene_to_file(App.MENU_SCENE)
		await _frames(10)
		var menu := get_tree().current_scene
		_log("menu loaded: %s script=%s" % [menu.name, menu.get_script().resource_path
			if menu.get_script() != null else "<none>"])
		await _shot("01_menu")

		var play_button := _find_primary_button(menu)
		if play_button == null:
			_log("FAIL: no primary button found in menu")
			_finish(1)
			return
		# Push a REAL click through the input pipeline at the button's centre, exactly
		# like a mouse press would arrive.
		var center := play_button.get_global_rect().get_center()
		_log("pressing play at %s (%s)" % [center, play_button.text])
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = true
		press.position = center
		press.global_position = center
		Input.parse_input_event(press)
		var release := InputEventMouseButton.new()
		release.button_index = MOUSE_BUTTON_LEFT
		release.pressed = false
		release.position = center
		release.global_position = center
		Input.parse_input_event(release)
		_log("click dispatched")

		await _frames(5)
		_log("5 frames after click")
		await get_tree().create_timer(2.0).timeout
		_log("2 s after click")
		var current := get_tree().current_scene
		if current == null or not is_instance_valid(current):
			_log("FAIL: current scene freed after play press")
			_finish(1)
			return
		var game := current as GameScreen
		_log("after play: scene=%s is_game=%s initialised=%s tutorial_banner=%s" % [
			current.name, game != null,
			game.is_initialised() if game != null else false,
			_find_tutorial_banner(game) != null if game != null else false])
		if game == null or not game.is_initialised():
			_log("FAIL: game screen did not come up")
			_finish(1)
			return
		await _shot("02_game_fresh_tutorial")

		# Skip the onboarding, then exercise the in-level HUD with the tutorial out of the way.
		game._on_tutorial_skip()
		await _frames(4)
		game.place_tower("pulse", Vector2i(2, 1))
		game.place_tower("cannon", Vector2i(4, 4))
		game.select_tower_at(Vector2i(2, 1))
		await _frames(6)
		var hud := _hud_of(game)
		if hud != null:
			_log("hud: side_reserve=%.0f bottom_reserve=%.0f" % [hud.side_reserve(),
				hud.bottom_reserve()])
		else:
			_log("FAIL: HUD not found among the game children")
		await _shot("03_game_desktop")

		# --- 1b. Resize WHILE the game is live (phones fire these on rotation/DPI changes; a
		# layout loop here would freeze the app exactly like the player reports).
		_log("resizing window to 800x360 during live game")
		DisplayServer.window_set_size(Vector2i(800, 360))
		await _frames(20)
		_log("survived live-game resize; %s" % _env_line())
		await _shot("03b_game_live_resize")
		_log("resizing back to 1280x720")
		DisplayServer.window_set_size(Vector2i(1280, 720))
		await _frames(20)
		_log("survived resize back")

		# --- 1. Settings screen (desktop size) ----------------------------------------------
		get_tree().change_scene_to_file(App.SETTINGS_SCENE)
		await _frames(10)
		await get_tree().create_timer(0.3).timeout
		await _log_settings("desktop")

		# --- 2. Phone-landscape size: dock switch + compact settings -------------------------
		DisplayServer.window_set_size(Vector2i(1200, 540))
		await _frames(10)
		await get_tree().create_timer(0.3).timeout
		_log("env phone-ish: %s" % _env_line())
		await _log_settings("phone-window")
		await _shot("04_settings_phone")

		# --- 3. Game at phone size (the compact in-level layout) -----------------------------
		get_tree().change_scene_to_file(App.GAME_SCENE)
		await _frames(10)
		var game2 := get_tree().current_scene as GameScreen
		if game2 != null and game2.is_initialised():
			game2.place_tower("pulse", Vector2i(2, 1))
			await _frames(4)
			await _shot("05_game_phone")
			var hud2 := _hud_of(game2)
			if hud2 != null:
				_log("hud phone: side_reserve=%.0f bottom_reserve=%.0f" % [hud2.side_reserve(),
					hud2.bottom_reserve()])
		else:
			_log("FAIL: game at phone size did not boot")

		# --- 4. The settings panel embedded in the pause overlay (the in-game entry point) ---
		DisplayServer.window_set_size(Vector2i(1280, 720))
		if game2 != null and is_instance_valid(game2):
			game2._open_pause()
			await _frames(6)
			await _shot("06_pause")
			# The pause overlay itself is dismissed by the settings button press below, so
			# open the settings overlay the way the pause menu does.
			game2._resume()
			await _frames(2)
			game2._open_settings_overlay()
			await _frames(10)
			await get_tree().create_timer(0.3).timeout
			await _log_settings("embedded-overlay")
			await _shot("07_settings_embedded")
			if is_instance_valid(game2):
				game2._resume()

		# --- 5. Big ui_scale sanity (the phone default) ---------------------------------------
		App.set_setting("ui_scale", 1.75)
		get_tree().change_scene_to_file(App.SETTINGS_SCENE)
		await _frames(12)
		await get_tree().create_timer(0.3).timeout
		_log("env ui_scale=1.75: %s" % _env_line())
		await _log_settings("ui-scale-175")
		# A scale change re-lays the whole window out; the immediate shot above may catch a
		# transitional frame, so take a settled one after the tree stops moving.
		await _frames(30)
		await get_tree().create_timer(0.4).timeout
		_log("settled after 30 more frames")
		await _log_settings("ui-scale-175-settled")
		await _shot("08_settings_scale175")

		App.set_setting("ui_scale", 1.0)
		_log("DONE all steps")
		_finish(0)

	func _find_tutorial_banner(node: Node) -> Node:
		if node == null or not is_instance_valid(node):
			return null
		for child in node.get_children():
			if child.get_script() != null and child.get_script().resource_path.ends_with(
					"tutorial_banner.gd"):
				return child
			var found := _find_tutorial_banner(child)
			if found != null:
				return found
		return null

	func _hud_of(game: GameScreen) -> HUD:
		for child in game.get_children():
			if child is HUD:
				return child
		return null

	func _find_primary_button(node: Node) -> Button:
		if node is Button and (node as Button).theme_type_variation == "PrimaryButton":
			return node
		for child in node.get_children():
			var found := _find_primary_button(child)
			if found != null:
				return found
		return null

	func _log_settings(tag: String) -> void:
		var current := get_tree().current_scene
		var panel := _find_settings_panel(current) if current != null else null
		if panel == null:
			_log("settings(%s): FAIL no SettingsPanel found in %s" % [tag,
				current.name if current != null else "NULL"])
			return
		_log("settings(%s): panel_size=%s columns(int)=%s aspect=%.3f viewport=%s" % [tag,
			panel.size, panel.get("_columns"), UIKit.viewport_aspect(),
			get_viewport().get_visible_rect().size])
		# Ground truth for layout bugs: the whole host chain with sizes, size flags and the
		# panel's current offsets, so a report pinpoints which node never received its size.
		var host := panel.get_parent() as Control
		if host != null:
			var sc := host.get_parent() as Control
			var chain := "host_size=%s flags=%d min=%s scroll_size=%s offsets=(l=%.0f t=%.0f r=%.0f b=%.0f)"
			_log("settings-chain(%s): %s" % [tag, chain % [host.size,
				int(host.size_flags_horizontal), host.get_combined_minimum_size(),
				sc.size if sc != null else Vector2.ZERO,
				panel.offset_left, panel.offset_top, panel.offset_right, panel.offset_bottom]])
		var body := panel.get("_body") as Control
		if body != null:
			_log("settings-body(%s): body_min=%s body_size=%s panel=%s" % [tag,
				body.get_combined_minimum_size(), body.size, panel.size])
		await _shot("settings_%s" % tag)

	func _finish(code: int) -> void:
		_log("exit=%d" % code)
		_flush()
		get_tree().quit(code)
