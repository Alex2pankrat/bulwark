class_name UIKit
extends RefCounted
## Small declarative helpers for building the interface in code.
##
## Screens stay readable ("vbox of header + buttons") and every control automatically follows
## the shared theme, minimum touch size and focus rules. Anything that needs more than a couple
## of lines gets its own widget class instead (Glyph, ValueSlider, ToggleSwitch, TowerButton…).

## Minimum finger target on a phone, scaled by the UI stretch factor.
## Rationale: Apple HIG recommends >= 44x44pt and Material Design >= 48x48dp (~9 mm) per
## touch target; a mouse pointer needs far less, so the enlarged floor applies only where
## fingers are the input (mobile / small touch-first windows).
const TOUCH := Vector2(48, 48)
## Enlarged finger target used on phones and small windows, where the layout is compact and
## the larger sizes stay comfortably tappable without dominating the screen.
const TOUCH_COMPACT := Vector2(58, 58)
## The HUD docks to the side of the screen when the viewport is wider than this aspect and
## docks to the bottom when it is narrower. Geometry behind the number: on a 16:9+ viewport
## height is the scarce dimension, so a horizontal bottom bar costs the board more area than
## a side column (a 176-220 px column beats a ~170 px tall bottom bar at aspect >= ~1.4);
## on squarer viewports (4:3 tablets, portrait-ish windows) the trade-off flips.
const DOCK_SIDE_ASPECT := 1.4


## True when the UI should use the enlarged phone layout: mobile builds, or a window too small
## for the desktop insets. One source of truth shared by the game screen and every widget.
static func is_compact() -> bool:
	if OS.has_feature("mobile") or OS.has_feature("web_mobile"):
		# Phones get the enlarged layout, tablets keep the desktop one — decided by the
		# screen's physical diagonal, not the pixel count (a 1080p phone and a 1080p desktop
		# window are very different devices). < 8" diagonal = phone-sized.
		var window := DisplayServer.window_get_size()
		var dpi := DisplayServer.screen_get_dpi()
		if dpi > 0 and window.x > 0 and window.y > 0:
			var diag_inches := sqrt(pow(float(window.x) / float(dpi), 2.0)
				+ pow(float(window.y) / float(dpi), 2.0))
			return diag_inches < 8.0
		# No usable DPI reading (older emulators, some web views): stay on the safe side.
		return true
	var window_size := DisplayServer.window_get_size()
	if window_size.x <= 0.0 or window_size.y <= 0.0:
		# Headless or not-yet-created window: treat as compact so touch sizes stay safe.
		return true
	return window_size.x < 900.0 or window_size.y < 560.0


## Aspect ratio of the *rendered* viewport. Under the "expand" stretch aspect the base
## viewport always matches the window's aspect, so the window ratio is exact here and
## independent of UI scale or resolution.
static func viewport_aspect() -> float:
	var window := DisplayServer.window_get_size()
	if window.x <= 0 or window.y <= 0:
		return 16.0 / 9.0
	return float(window.x) / float(window.y)


## Which dock the in-level HUD should use: a side column on wide viewports, a bottom bar on
## squarer ones (see DOCK_SIDE_ASPECT for the geometry).
static func docks_to_side() -> bool:
	return viewport_aspect() >= DOCK_SIDE_ASPECT


## Safe-area insets (notches, rounded corners, gesture bars) as (left, top, right, bottom)
## converted into this control's viewport coordinates. Shared by the full-screen Screen base
## and the in-level HUD, which is not a Screen and would otherwise ignore the notch entirely.
static func safe_insets(for_control: Control) -> Vector4:
	var window_size := Vector2(DisplayServer.window_get_size())
	if window_size.x <= 0.0 or window_size.y <= 0.0:
		return Vector4.ZERO
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if safe.size.x <= 0.0 or safe.size.y <= 0.0:
		return Vector4.ZERO
	var window := Rect2(Vector2.ZERO, window_size)
	var inner := safe.intersection(window)
	if inner.size.x <= 0.0 or inner.size.y <= 0.0:
		return Vector4.ZERO
	var viewport_size := for_control.get_viewport_rect().size
	var scale := Vector2(viewport_size.x / window_size.x, viewport_size.y / window_size.y)
	return Vector4(
		maxf(inner.position.x * scale.x, 0.0),
		maxf(inner.position.y * scale.y, 0.0),
		maxf((window_size.x - inner.end.x) * scale.x, 0.0),
		maxf((window_size.y - inner.end.y) * scale.y, 0.0))


## Minimum control height for the current screen (buttons, chips, ...).
static func touch_min() -> float:
	return TOUCH_COMPACT.y if is_compact() else TOUCH.y


## Physical-size-aware default for the player-facing interface scale (`ui_scale` setting).
##
## The whole UI is dimensioned on a 720p design basis, which matches a ~96 dpi screen —
## there a 44 px control is 44/96 in ≈ 11.6 mm, comfortably over the 9 mm touch target
## (Material) and the 44 pt iOS one. Anywhere the *ratio of density to stretch* is higher,
## the same 44 px renders physically smaller: a 420 dpi phone fullscreen (stretch 1.5)
## draws it at ~4 mm, and a 1280x720 window on a 144 dpi (Windows 150 %) desktop at
## ~7.8 mm — both under target. One formula covers every platform: suggested scale =
## (dpi / 96) / stretch, clamped to the setting's range, which lands one control at the
## intended physical size everywhere and stays 1.0 on classic 96 dpi screens. A missing
## DPI reading (headless, some web views) keeps 1.0 so nothing changes blindly.
static func suggested_ui_scale() -> float:
	var window := DisplayServer.window_get_size()
	var dpi := DisplayServer.screen_get_dpi()
	if window.x <= 0 or window.y <= 0 or dpi <= 0:
		return 1.0
	var stretch := minf(float(window.x) / 1280.0, float(window.y) / 720.0)
	if stretch <= 0.0:
		return 1.0
	return clampf((float(dpi) / 96.0) / stretch, SettingsModel.UI_SCALE_MIN,
		SettingsModel.UI_SCALE_MAX)


static func vbox(separation: int = 10) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	return box


static func hbox(separation: int = 10) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	return box


static func label(text: String, variation: String = "") -> Label:
	var node := Label.new()
	node.text = text
	if variation != "":
		node.theme_type_variation = variation
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func wrapped(text: String, variation: String = "", min_width: float = 0.0) -> Label:
	var node := label(text, variation)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if min_width > 0.0:
		node.custom_minimum_size.x = min_width
	return node


static func icon(glyph: String, px: float = 20.0, color: Color = Palette.TEXT) -> Glyph:
	return Glyph.of(glyph, px, color)


## Tinted rounded-square icon tile used by HUD chips, list rows and cards. The glyph fills the
## badge, so `size` controls the tile, the glyph and its stroke weight together.
static func badge(glyph_name: String, color: Color, size: float = 30.0) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size = Vector2(size, size)
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var box := StyleBoxFlat.new()
	box.bg_color = Palette.with_alpha(color, 0.14)
	box.set_corner_radius_all(maxi(6, int(size * 0.3)))
	box.set_border_width_all(1)
	box.border_color = Palette.with_alpha(color, 0.32)
	box.anti_aliasing = true
	panel.add_theme_stylebox_override("panel", box)
	panel.add_child(Glyph.of(glyph_name, size, color))
	return panel


## Small icon + number pill used for totals in screen headers (stars, achievement count).
static func stat_pill(glyph_name: String, text: String, color: Color,
		font_size: int = 16) -> PanelContainer:
	var panel := panel("HudPanel")
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var row := hbox(8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	row.add_child(badge(glyph_name, color, 24))
	var value := label(text, "NumberLabel")
	value.add_theme_font_size_override("font_size", font_size)
	value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(value)
	return panel


static func spacer(expand_horizontal: bool = false, expand_vertical: bool = false) -> Control:
	var node := Control.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if expand_horizontal:
		node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if expand_vertical:
		node.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return node


static func button(text: String, variation: String = "", on_pressed: Callable = Callable()) -> Button:
	var node := Button.new()
	node.text = text
	if variation != "":
		node.theme_type_variation = variation
	node.custom_minimum_size.y = touch_min()
	node.focus_mode = Control.FOCUS_ALL
	if on_pressed.is_valid():
		node.pressed.connect(on_pressed)
	_sfx(node)
	return node


static func icon_button(glyph: String, color: Color = Palette.TEXT, on_pressed: Callable = Callable(),
		size: float = 48.0) -> Button:
	var node := Button.new()
	node.theme_type_variation = "IconButton"
	node.custom_minimum_size = Vector2(size, size)
	node.focus_mode = Control.FOCUS_ALL
	var glyph_node := Glyph.of(glyph, size * 0.5, color)
	glyph_node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	node.add_child(glyph_node)
	if on_pressed.is_valid():
		node.pressed.connect(on_pressed)
	_sfx(node)
	return node


static func panel(variation: String = "") -> PanelContainer:
	var node := PanelContainer.new()
	if variation != "":
		node.theme_type_variation = variation
	return node


## Creates the vertical body inside an existing panel and returns it.
static func card_body(container: PanelContainer, separation: int = 12) -> VBoxContainer:
	var box := vbox(separation)
	container.add_child(box)
	return box


static func separator() -> HSeparator:
	return HSeparator.new()


## Horizontal row of mutually exclusive chips (styling only — call `wire_chips` to react).
## 44 px minimum height: the WCAG 2.2 AA floor (2.5.8) is 24 px, Apple HIG 44 pt — a chip is a
## primary selector on touch devices, so it gets the full 44 even with a mouse attached.
static func chip_row(options: Array[Dictionary], selected: int) -> HBoxContainer:
	var row := hbox(6)
	for i in range(options.size()):
		var option: Dictionary = options[i]
		var chip := button(String(option.get("label", "")),
			"ChipSelected" if i == selected else "ChipButton")
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.custom_minimum_size.y = 44
		row.add_child(chip)
	return row


## Connects every chip in `row` to `on_select(index)` and keeps the visual selection in sync.
static func wire_chips(row: HBoxContainer, on_select: Callable) -> void:
	for i in range(row.get_child_count()):
		var chip := row.get_child(i) as Button
		if chip == null:
			continue
		chip.pressed.connect(func() -> void:
			on_select.call(i)
			style_chips(row, i))


## Re-applies chip styling after the selection changed.
static func style_chips(row: HBoxContainer, selected: int) -> void:
	var index := 0
	for child in row.get_children():
		if child is Button:
			(child as Button).theme_type_variation = "ChipSelected" if index == selected else "ChipButton"
			index += 1


## Label + icon pair used across the HUD and info panels.
static func stat(icon_name: String, text: String, value_variation: String = "Label",
		icon_color: Color = Palette.TEXT_MUTED) -> HBoxContainer:
	var row := hbox(6)
	row.add_child(icon(icon_name, 16, icon_color))
	row.add_child(label(text, value_variation))
	return row


static func margin(child: Control, left: int, top: int, right: int, bottom: int) -> MarginContainer:
	var box := MarginContainer.new()
	box.add_theme_constant_override("margin_left", left)
	box.add_theme_constant_override("margin_top", top)
	box.add_theme_constant_override("margin_right", right)
	box.add_theme_constant_override("margin_bottom", bottom)
	box.add_child(child)
	return box


static func full_rect(node: Control) -> void:
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Gives keyboard/gamepad users something to focus as soon as a screen opens.
static func focus_first(root: Node) -> bool:
	for child in root.get_children():
		if child is Control:
			var control := child as Control
			if control.focus_mode != Control.FOCUS_NONE and control.visible:
				control.grab_focus()
				return true
			if focus_first(control):
				return true
	return false


## Click/hover feedback for every button without repeating the wiring everywhere.
static func _sfx(button_node: Button) -> void:
	button_node.mouse_entered.connect(func() -> void:
		if button_node.focus_mode != Control.FOCUS_NONE:
			Audio.play_sfx("ui_hover", -16.0))
	button_node.pressed.connect(func() -> void: Audio.play_sfx("ui_click", -6.0))
