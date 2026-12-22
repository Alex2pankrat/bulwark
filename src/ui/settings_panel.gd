class_name SettingsPanel
extends VBoxContainer
## The settings body, shown by the settings screen (reachable from the main menu and from the
## in-game pause menu).
##
## One implementation means a setting can never drift between the two entry points, and it
## makes the accessibility options reachable in the middle of a level — which is exactly when
## a player needs them.
##
## Every control writes straight through `App.set_setting()`, which applies, emits and saves.
##
## The layout is responsive: when the panel is wide enough (a desktop window, or a short
## phone-landscape viewport) the sections split into two columns so the panel uses the width
## instead of stacking into one tall strip; on a narrow/tall viewport they stack. The panel
## decides for itself from its own size, so the same code is correct on every screen.

signal closed()
## Emitted when the panel re-lays itself out (column count change), so a host screen can
## re-fit its scroll content to the new height.
signal layout_changed()

## Minimum panel width before the sections split into two columns.
const TWO_COLUMN_MIN_WIDTH := 700.0
## On wide-but-short viewports (a phone in landscape: ~800x360 base) two columns are used even
## below that width, because the limiting dimension there is *height*: stacking seven sections
## into one tall strip means most of the screen is scrollbar, while two ~380 px columns keep
## every control reachable and roughly half the content visible at once.
const TWO_COLUMN_WIDE_ASPECT := 1.6
const TWO_COLUMN_WIDE_MIN_WIDTH := 620.0

var _compact := false

var _shake_slider: ValueSlider
var _shake_value: Label
var _scale_slider: ValueSlider
var _scale_value: Label
var _body: Control
var _columns := 1
var _save_status_label: Label


func _ready() -> void:
	add_theme_constant_override("separation", 16)
	_compact = UIKit.is_compact()
	App.save_transfer_done.connect(_on_save_transfer)
	_build()


func _build() -> void:
	if _body == null:
		_body = UIKit.vbox(16)
		_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_child(_body)
	else:
		for child in _body.get_children():
			child.queue_free()
	_layout_sections()


## Rebuilds only when the column count actually changes, so dragging a window edge does not
## throw away a slider the player is dragging.
func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_node_ready():
		var desired := _desired_columns()
		if desired != _columns:
			_columns = desired
			_build()
			layout_changed.emit()
	# No `super._notification()` call: the parent (Control) defines no `_notification` in
	# GDScript, and calling it is a parse error on Godot 4.7.


func _desired_columns() -> int:
	var wide_aspect := UIKit.viewport_aspect() >= TWO_COLUMN_WIDE_ASPECT
	if size.x >= TWO_COLUMN_MIN_WIDTH or (wide_aspect and size.x >= TWO_COLUMN_WIDE_MIN_WIDTH):
		return 2
	return 1


func _layout_sections() -> void:
	var sections: Array = [
		_audio_section(),
		_display_section(),
		_gameplay_section(),
		_performance_section(),
		_accessibility_section(),
		_save_section(),
		_licence_section(),
	]
	var cards: Array[Control] = []
	for section in sections:
		cards.append(_card(section))
	if _columns >= 2 and cards.size() >= 2:
		var half: int = int((cards.size() + 1) / 2.0)
		var left := UIKit.vbox(16)
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var right := UIKit.vbox(16)
		right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for i in range(cards.size()):
			(left if i < half else right).add_child(cards[i])
		var row := UIKit.hbox(16)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(left)
		row.add_child(right)
		_body.add_child(row)
	else:
		var stack := UIKit.vbox(16)
		stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stack.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		for card in cards:
			stack.add_child(card)
		_body.add_child(stack)


## Wraps one section's rows in a raised card so groups read as objects on the screen.
func _card(section: Control) -> PanelContainer:
	var card := UIKit.panel("SettingsCard")
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(section)
	return card


# --- Sections ------------------------------------------------------------------------------------

## Section heading: accent tick + title, larger on compact screens to match the enlarged rows.
func _heading(text: String) -> Control:
	var row := UIKit.hbox(10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar := ColorRect.new()
	bar.color = Palette.ACCENT
	bar.custom_minimum_size = Vector2(3, 16)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bar)
	var label := UIKit.label(text, "HeadingLabel")
	label.add_theme_font_size_override("font_size", 22 if _compact else 19)
	row.add_child(label)
	return row


func _audio_section() -> VBoxContainer:
	var box := _section_box()
	box.add_child(_heading(Loc.t("settings.audio")))
	_slider_row(box, "sound", "settings.master", "master_volume")
	_slider_row(box, "music", "settings.music", "music_volume")
	_slider_row(box, "bolt", "settings.sfx", "sfx_volume")
	return box


func _gameplay_section() -> VBoxContainer:
	var box := _section_box()
	box.add_child(_heading(Loc.t("settings.gameplay")))
	_choice_row(box, "settings.difficulty", _difficulty_options(), App.difficulty(),
		func(index: int) -> void: App.set_setting("difficulty", index))
	_choice_row(box, "settings.language", _language_options(),
		SettingsModel.LANGUAGES.find(String(App.get_setting("language"))),
		func(index: int) -> void: App.set_setting("language", SettingsModel.LANGUAGES[index]))
	return box


## Interface scale: the automatic stretch scale is resolution-dependent, so a fixed pixel UI
## is always wrong on one end of the device spectrum. This exposes Window.content_scale_factor
## to the player, as the engine docs suggest, instead of guessing one value for everyone.
func _display_section() -> VBoxContainer:
	var box := _section_box()
	box.add_child(_heading(Loc.t("settings.display")))
	_scale_slider = ValueSlider.new()
	_scale_slider.value = _scale_to_slider(float(App.get_setting("ui_scale")))
	_scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scale_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_scale_slider.value_changed.connect(func(value: float) -> void:
		_on_scale_changed(value))
	var row := UIKit.hbox(10)
	row.add_child(Glyph.of("speed", 18 if not _compact else 22, Palette.TEXT_MUTED))
	var label := UIKit.label(Loc.t("settings.ui_scale"), "SmallLabel")
	label.custom_minimum_size.x = 150 if not _compact else 170
	if _compact:
		label.add_theme_font_size_override("font_size", 16)
	row.add_child(label)
	row.add_child(_scale_slider)
	_scale_value = UIKit.label(_scale_label(float(App.get_setting("ui_scale"))), "TinyLabel")
	_scale_value.custom_minimum_size.x = 44
	_scale_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_scale_value)
	box.add_child(row)
	return box


## Maps the UI_SCALE_MIN..UI_SCALE_MAX scale range onto the 0..1 slider.
func _scale_to_slider(scale: float) -> float:
	var span := SettingsModel.UI_SCALE_MAX - SettingsModel.UI_SCALE_MIN
	return clampf((scale - SettingsModel.UI_SCALE_MIN) / span, 0.0, 1.0)


func _slider_to_scale(value: float) -> float:
	var span := SettingsModel.UI_SCALE_MAX - SettingsModel.UI_SCALE_MIN
	return clampf(SettingsModel.UI_SCALE_MIN + value * span,
		SettingsModel.UI_SCALE_MIN, SettingsModel.UI_SCALE_MAX)


func _scale_label(scale: float) -> String:
	return "%d%%" % roundi(scale * 100.0)


func _on_scale_changed(slider_value: float) -> void:
	var scale := snappedf(_slider_to_scale(slider_value), 0.05)
	App.set_setting("ui_scale", scale)
	_scale_value.text = _scale_label(scale)


func _performance_section() -> VBoxContainer:
	var box := _section_box()
	box.add_child(_heading(Loc.t("settings.performance")))
	_toggle_row(box, "speed", "settings.perf_overlay", "perf_overlay")
	return box


func _accessibility_section() -> VBoxContainer:
	var box := _section_box()
	box.add_child(_heading(Loc.t("settings.accessibility")))
	_toggle_row(box, "grid", "settings.grid_overlay", "grid_overlay")
	_toggle_row(box, "target", "settings.damage_numbers", "damage_numbers")
	_toggle_row(box, "reset", "settings.reduce_motion", "reduce_motion")
	_toggle_row(box, "shield", "settings.colorblind", "colorblind_mode")
	_shake_row(box)
	return box


func _licence_section() -> VBoxContainer:
	var box := _section_box()
	box.add_child(_heading(Loc.t("credits.license")))
	_button_row(box, "settings.reset_progress", "DangerButton", _confirm_reset)
	return box


## Save transfer: export the current profile to a .json file, or import one.
func _save_section() -> VBoxContainer:
	var box := _section_box()
	box.add_child(_heading(Loc.t("settings.save_data")))
	# No fixed minimum width: in a two-column layout a column can be ~300 px, and a 460 px
	# floor would overflow it. The row below wraps naturally instead.
	var help := UIKit.wrapped(Loc.t("settings.save_data_help"), "SmallLabel")
	help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _compact:
		help.add_theme_font_size_override("font_size", 16)
	box.add_child(help)

	var row := UIKit.hbox(8)
	var export_button := UIKit.button(Loc.t("settings.export_save"), "GhostButton",
		func() -> void: App.export_save())
	export_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var import_button := UIKit.button(Loc.t("settings.import_save"), "GhostButton",
		func() -> void: App.import_save())
	import_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(export_button)
	row.add_child(import_button)
	box.add_child(row)

	_save_status_label = UIKit.label("", "TinyLabel")
	_save_status_label.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	box.add_child(_save_status_label)
	return box


## Shows the result of an export/import as a status line in the save section.
func _on_save_transfer(action: String, message: String) -> void:
	if _save_status_label != null:
		_save_status_label.text = message


func _section_box() -> VBoxContainer:
	var box := UIKit.vbox(10)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return box


# --- Rows ------------------------------------------------------------------------------------------

func _slider_row(parent: Control, icon_name: String, label_key: String, setting_key: String) -> void:
	var row := UIKit.hbox(10)
	row.add_child(Glyph.of(icon_name, 18 if not _compact else 22, Palette.TEXT_MUTED))
	var label := UIKit.label(Loc.t(label_key), "SmallLabel")
	label.custom_minimum_size.x = 150 if not _compact else 170
	if _compact:
		label.add_theme_font_size_override("font_size", 16)
	row.add_child(label)
	var slider := ValueSlider.new()
	slider.value = float(App.get_setting(setting_key))
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(func(value: float) -> void:
		App.set_setting(setting_key, value))
	row.add_child(slider)
	parent.add_child(row)


func _toggle_row(parent: Control, icon_name: String, label_key: String, setting_key: String) -> void:
	var row := UIKit.hbox(10)
	row.add_child(Glyph.of(icon_name, 18 if not _compact else 22, Palette.TEXT_MUTED))
	var label := UIKit.label(Loc.t(label_key), "SmallLabel")
	if _compact:
		label.add_theme_font_size_override("font_size", 16)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var toggle := ToggleSwitch.new()
	toggle.is_on = bool(App.get_setting(setting_key))
	toggle.toggled.connect(func(value: bool) -> void: App.set_setting(setting_key, value))
	row.add_child(toggle)
	parent.add_child(row)


func _shake_row(parent: Control) -> void:
	var row := UIKit.hbox(10)
	row.add_child(Glyph.of("star", 18 if not _compact else 22, Palette.TEXT_MUTED))
	var label := UIKit.label(Loc.t("settings.screen_shake"), "SmallLabel")
	label.custom_minimum_size.x = 150 if not _compact else 170
	if _compact:
		label.add_theme_font_size_override("font_size", 16)
	row.add_child(label)
	_shake_slider = ValueSlider.new()
	_shake_slider.value = float(App.get_setting("screen_shake"))
	_shake_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shake_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_shake_slider.value_changed.connect(func(value: float) -> void:
		App.set_setting("screen_shake", value))
	row.add_child(_shake_slider)
	_shake_value = UIKit.label("%d%%" % roundi(_shake_slider.value * 100.0), "TinyLabel")
	_shake_value.custom_minimum_size.x = 40
	row.add_child(_shake_value)
	parent.add_child(row)


func _choice_row(parent: Control, label_key: String, options: Array[String], selected: int,
		on_select: Callable) -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	var label := UIKit.label(Loc.t(label_key), "SmallLabel")
	if _compact:
		label.add_theme_font_size_override("font_size", 16)
	column.add_child(label)
	var entries: Array[Dictionary] = []
	for option in options:
		entries.append({"label": option})
	var row := UIKit.chip_row(entries, selected)
	if _compact:
		for child in row.get_children():
			if child is Button:
				(child as Button).custom_minimum_size.y = 48
				(child as Button).add_theme_font_size_override("font_size", 15)
	UIKit.wire_chips(row, on_select)
	column.add_child(row)
	parent.add_child(column)


func _button_row(parent: Control, label_key: String, variation: String, on_press: Callable) -> void:
	var button := UIKit.button(Loc.t(label_key), variation, on_press)
	button.custom_minimum_size = Vector2(0, 46 if not _compact else 58)
	if _compact:
		button.add_theme_font_size_override("font_size", 16)
	parent.add_child(button)


func _difficulty_options() -> Array[String]:
	return [Loc.t("difficulty.easy"), Loc.t("difficulty.normal"), Loc.t("difficulty.hard")]


func _language_options() -> Array[String]:
	return ["English", "Русский"]


func _confirm_reset() -> void:
	var overlay := Overlay.open(get_tree().current_scene, Loc.t("settings.reset_progress"),
		Loc.t("settings.reset_confirm"))
	overlay.add_button(Loc.t("common.cancel"), "GhostButton", func() -> void: overlay.close())
	overlay.add_button(Loc.t("common.reset"), "DangerButton", func() -> void:
		App.reset_progress()
		overlay.close())
	overlay.dismissible = true
	overlay.focus_default()
