extends Screen
## Title screen. Calm music, one primary action, everything else one tap away.
##
## Composition: a left-aligned brand block (accent rule, wordmark, tagline, primary action,
## then secondary/tertiary actions grouped by emphasis) paired with code-drawn key art on the
## right and a star-count pill in the top-right corner. On narrow / portrait-ish viewports the
## art steps aside and the brand block stays the whole screen.

const ART_MIN_ASPECT := 1.2

var _column: VBoxContainer


func _build() -> void:
	Audio.play_music("calm")
	var compact := UIKit.is_compact()
	var insets := UIKit.safe_insets(self)

	var backdrop := MenuBackdrop.new()
	add_child(backdrop)
	move_child(backdrop, 0)

	var hpad := 28 if compact else 60
	# The taller top margin keeps the key art clear of the star pill in the top-right corner.
	var top_pad := 24 if compact else 56
	var bottom_pad := 24 if compact else 36
	var frame := MarginContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.add_theme_constant_override("margin_left", int(hpad + insets.x))
	frame.add_theme_constant_override("margin_right", int(hpad + insets.z))
	frame.add_theme_constant_override("margin_top", int(top_pad + insets.y))
	frame.add_theme_constant_override("margin_bottom", int(bottom_pad + insets.w))
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_content(frame)

	var row := UIKit.hbox(24 if not compact else 32)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(row)

	# Left: brand block, vertically centred inside its half.
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 0.6
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(left)

	_column = UIKit.vbox(12)
	_column.custom_minimum_size.x = 372 if not compact else 440
	_column.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	left.add_child(_column)
	_build_brand(compact)
	_build_actions(compact)

	# Right: key art (skipped on square-ish viewports, where the brand block owns the screen).
	if UIKit.viewport_aspect() >= ART_MIN_ASPECT:
		var art := MenuMotif.new()
		art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		art.size_flags_vertical = Control.SIZE_EXPAND_FILL
		art.size_flags_stretch_ratio = 1.4
		row.add_child(art)

	_build_corner_chrome(insets, compact)
	UIKit.focus_first(_column)


func _build_brand(compact: bool) -> void:
	var rule := ColorRect.new()
	rule.color = Palette.ACCENT
	rule.custom_minimum_size = Vector2(52, 4)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_child(rule)

	var title := UIKit.label(Loc.t("app.title"), "DisplayLabel")
	title.add_theme_font_override("font", ThemeFactory.font(800, 2))
	title.add_theme_font_size_override("font_size", 60 if compact else 82)
	_column.add_child(title)

	var tagline := UIKit.label(Loc.t("app.tagline"), "SmallLabel")
	tagline.add_theme_font_size_override("font_size", 19 if not compact else 21)
	_column.add_child(tagline)

	var gap := UIKit.spacer(false, false)
	gap.custom_minimum_size.y = 22 if not compact else 26
	_column.add_child(gap)


func _build_actions(compact: bool) -> void:
	var play := UIKit.button(_play_label(), "PrimaryButton", _on_play)
	play.custom_minimum_size.y = 60 if not compact else 68
	play.add_theme_font_size_override("font_size", 19 if not compact else 22)
	_column.add_child(play)

	var row_gap := UIKit.spacer(false, false)
	row_gap.custom_minimum_size.y = 2
	_column.add_child(row_gap)

	var main_row := UIKit.hbox(10)
	var levels := _nav_button(Loc.t("menu.levels"), "", func() -> void:
		Audio.play_sfx("ui_click", -6.0)
		App.goto_scene(App.LEVEL_SELECT_SCENE), 48 if not compact else 56)
	main_row.add_child(levels)
	var achievements := _nav_button(Loc.t("menu.achievements"), "GhostButton", func() -> void:
		Audio.play_sfx("ui_click", -6.0)
		App.goto_scene(App.ACHIEVEMENTS_SCENE), 48 if not compact else 56)
	main_row.add_child(achievements)
	_column.add_child(main_row)

	var more_row := UIKit.hbox(10)
	more_row.add_child(_nav_button(Loc.t("menu.settings"), "GhostButton", func() -> void:
		App.open_settings(App.MENU_SCENE), 44 if not compact else 52, 14 if not compact else 16))
	more_row.add_child(_nav_button(Loc.t("menu.credits"), "GhostButton", func() -> void:
		App.open_credits(), 44 if not compact else 52, 14 if not compact else 16))
	if not OS.has_feature("web") and not OS.has_feature("mobile"):
		more_row.add_child(_nav_button(Loc.t("menu.quit"), "GhostButton", func() -> void:
			App.quit(), 44 if not compact else 52, 14 if not compact else 16))
	_column.add_child(more_row)


func _nav_button(text: String, variation: String, action: Callable, height: float,
		font_size: int = 15) -> Button:
	var button := UIKit.button(text, variation, action)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = height
	button.add_theme_font_size_override("font_size", font_size)
	return button


## Top-right star tally (same pill language as the in-level HUD) and the version footer.
func _build_corner_chrome(insets: Vector4, compact: bool) -> void:
	var stars := UIKit.stat_pill("star", str(App.total_stars()), Palette.GOLD,
		16 if not compact else 19)
	stars.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	stars.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	stars.grow_vertical = Control.GROW_DIRECTION_END
	stars.offset_left = -(22.0 + insets.z)
	stars.offset_right = -(22.0 + insets.z)
	stars.offset_top = 20.0 + insets.y
	stars.offset_bottom = 20.0 + insets.y
	add_child(stars)

	var version := UIKit.label("v%s · CC0 art · MIT code" % str(ProjectSettings.get_setting(
		"application/config/version", "1.0.0")), "TinyLabel")
	# Anchored to the screen corner, but inset by the safe area: on phones the bottom-right
	# corner is exactly where the camera cutout / gesture bar lives.
	version.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	version.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	version.grow_vertical = Control.GROW_DIRECTION_BEGIN
	version.offset_left = -(22.0 + insets.z)
	version.offset_right = -(22.0 + insets.z)
	version.offset_top = -(14.0 + insets.w)
	version.offset_bottom = -(14.0 + insets.w)
	add_child(version)


func _play_label() -> String:
	# "Continue" when a run is already unlocked, "Play" on a fresh profile.
	for i in range(GameData.level_count()):
		if App.level_progress(String(GameData.level(i).get("id", ""))).get("best_wave", 0):
			# Returning players resume at their furthest unlocked mission.
			for j in range(GameData.level_count() - 1, -1, -1):
				if App.is_level_unlocked(j) and not bool(
						App.level_progress(String(GameData.level(j).get("id", ""))).get("cleared", false)):
					App.pending_level = j
					return Loc.t("menu.continue")
	return Loc.t("menu.play")


func _on_play() -> void:
	if App.pending_level <= 0:
		Audio.play_sfx("ui_click", -6.0)
	App.start_level(App.pending_level)


func on_back() -> void:
	if OS.has_feature("mobile") or OS.has_feature("web"):
		App.quit()
