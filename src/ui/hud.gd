class_name HUD
extends Control
## In-level interface: status cards, wave control, build bar, ability bar, tower inspector.
##
## The HUD never reads game state directly — the game screen pushes values in, the HUD emits
## intents out.
##
## ## Layout model
##
## Every persistent control lives in one of two *docks*, and the board never sits under them,
## so nothing covers tiles the player wants to tap:
##
##   * **Side dock** (default, viewport aspect >= UIKit.DOCK_SIDE_ASPECT): a column on the
##     right edge — stat cards, speed/pause/cancel, the build grid, abilities, tower inspector.
##     On 16:9 and wider screens height is the scarce dimension, and a column costs the board
##     far less area than a horizontal bar.
##   * **Bottom dock** (squarer viewports — 4:3 tablets, portrait-ish windows): stat cards and
##     controls above the build bar in a bottom strip. When width is scarce, taking a column
##     out of it hurts more than a short strip of the abundant nothing at the bottom edge.
##
## Transient cards (wave status during prep, toasts, the tutorial banner) float over the
## board: they are shown exactly when the board is idle, so they never hide gameplay. They are
## centred on the board area (not the whole window), so in side-dock mode they stay clear of
## the dock.
##
## The same widget instances are re-parented between the docks (state survives the switch);
## the dock decision is re-evaluated on resize, and GameScreen re-frames the board via
## `side_reserve()` / `bottom_reserve()` and the `dock_changed` signal.

signal build_selected(tower_id: String)
signal call_wave_pressed()
signal speed_pressed()
signal pause_pressed()
signal cancel_pressed()
signal ability_pressed(ability_id: String)
signal upgrade_pressed()
signal sell_pressed()
signal targeting_pressed()
signal module_menu_pressed()
signal panel_closed()
## Emitted after the dock switched between side column and bottom bar, so the game screen can
## re-frame the board into the new free area.
signal dock_changed()

## Free-space reservation per dock, in viewport pixels (base coordinates). The numbers include
## a few px of slack over the real content so font-metric differences between platforms can
## never make a dock overlap the board.
const EDGE := 8.0
const SIDE_DOCK_WIDTH := 208.0
const SIDE_DOCK_WIDTH_COMPACT := 208.0
## Bottom dock, regular: stat cards 60 + separation 8 + build row 84 = 152 (+4 slack).
const BOTTOM_DOCK_HEIGHT := 156.0
## Bottom dock, compact: top row is the tallest of cards (46) / abilities (80) / controls;
## plus separation 8 + build row 100 = 192 (+4 slack).
const BOTTOM_DOCK_HEIGHT_COMPACT := 196.0
## Bottom dock with the tower inspector open — top row (60 / 84) + separation 8 + the wide
## inspector at its tallest (172 / 200) + 4 px slack.
const BOTTOM_DOCK_INSPECTOR := 244.0
const BOTTOM_DOCK_INSPECTOR_COMPACT := 296.0
const CHIP_HEIGHT := 52.0
## Compact cards are single-line telemetry rows (tile · value · caption) at 46 px, which keeps
## the phone side column short enough to fit the tower inspector under them.
const CHIP_HEIGHT_COMPACT := 46.0
const CONTROL_HEIGHT := 44.0
const CONTROL_HEIGHT_COMPACT := 52.0
const FLOAT_GAP := 6.0

var _lives_label: Label
var _gold_label: Label
var _wave_label: Label
var _status_label: Label
var _status_hint: Label
var _call_button: Button
var _speed_button: Button
var _pause_button: Button
var _cancel_button: Button
var _chip_panels: Array[PanelContainer] = []
var _controls_row: HBoxContainer
var _top_row: HBoxContainer
var _bottom_slot: HBoxContainer
var _build_holder: Container
var _build_mode_active := false
var _ability_row: HBoxContainer
var _preview_row: HBoxContainer
var _tower_panel: TowerPanel
var _toast_wrapper: HBoxContainer
var _toast: PanelContainer
var _toast_label: Label
var _status_panel: PanelContainer
var _status_wrapper: VBoxContainer
var _toast_tween: Tween
var _build_buttons: Dictionary = {}
var _ability_buttons: Dictionary = {}
var _side_column: VBoxContainer
var _side_scroll: ScrollContainer
var _bottom_column: VBoxContainer
var _side_dock: MarginContainer
var _bottom_dock: MarginContainer
var _inspector_reserve := false
var _disposables: Array[Control] = []
var _selected_tower_id := ""
var _wave_total: int = 1
var _endless := false
## True while the hint line under the prep countdown is owned by something else (a boss
## warning from `set_preview`, or `set_hint`), so the 10 Hz countdown ticks do not erase it.
var _hint_locked := false
var _compact := false
var _side_mode := true
var _insets := Vector4.ZERO
var _last_gold := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compact = UIKit.is_compact()
	_build()
	_apply_dock()


# --- Construction ---------------------------------------------------------------------------------

func _build() -> void:
	_side_dock = MarginContainer.new()
	_side_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_side_dock.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_side_dock)
	# The column scrolls only when its content is taller than the dock (a max-level tower with
	# two module offers in a short viewport); otherwise the inner spacer pushes the lower
	# controls to the bottom edge exactly as before.
	_side_scroll = ScrollContainer.new()
	_side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_side_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_side_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_side_dock.add_child(_side_scroll)
	_side_column = UIKit.vbox(6)
	_side_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_side_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side_scroll.add_child(_side_column)

	_bottom_dock = MarginContainer.new()
	_bottom_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_dock.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_bottom_dock)
	_bottom_column = UIKit.vbox(8)
	_bottom_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_dock.add_child(_bottom_column)
	_top_row = UIKit.hbox(8)
	_top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_column.add_child(_top_row)
	_bottom_column.add_child(UIKit.spacer(false, true))
	_bottom_slot = UIKit.hbox(12)
	_bottom_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_column.add_child(_bottom_slot)

	_build_widgets()
	_build_status_card()
	_build_toast()


## Creates every shared widget once. Placement happens in `_fill_side_dock` / `_fill_bottom_dock`,
## which move the same nodes between the docks so their state (labels, cooldowns, selection)
## survives a dock switch.
func _build_widgets() -> void:
	_lives_label = _chip("heart", Palette.DANGER, "hud.lives")
	_gold_label = _chip("coin", Palette.GOLD, "hud.gold")
	_wave_label = _chip("wave", Palette.ACCENT, "hud.wave")

	_controls_row = UIKit.hbox(8)
	_controls_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speed_button = UIKit.button("1×", "ChipButton", func() -> void: speed_pressed.emit())
	_speed_button.custom_minimum_size = Vector2(60 if not _compact else 72, _control_height())
	_speed_button.tooltip_text = Loc.t("hud.speed")
	_controls_row.add_child(_speed_button)
	# Visible only while a tower is armed for placement, so the player has an explicit way out
	# (a "cancel zone") without tapping the armed build button again.
	_cancel_button = UIKit.button(Loc.t("common.cancel"), "GhostButton",
		func() -> void: cancel_pressed.emit())
	_cancel_button.custom_minimum_size = Vector2(96 if not _compact else 116, _control_height())
	_cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cancel_button.visible = false
	_controls_row.add_child(_cancel_button)
	_pause_button = UIKit.icon_button("pause", Palette.TEXT, func() -> void: pause_pressed.emit(),
		_control_height())
	_pause_button.tooltip_text = Loc.t("hud.pause")
	_controls_row.add_child(_pause_button)

	_ability_row = UIKit.hbox(8)
	_ability_row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_build_holder = HBoxContainer.new()
	_build_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_holder.add_theme_constant_override("separation", 8)

	_tower_panel = TowerPanel.new()
	_tower_panel.visible = false
	_tower_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tower_panel.upgrade_pressed.connect(func() -> void: upgrade_pressed.emit())
	_tower_panel.sell_pressed.connect(func() -> void: sell_pressed.emit())
	_tower_panel.targeting_pressed.connect(func() -> void: targeting_pressed.emit())
	_tower_panel.module_menu_pressed.connect(func() -> void: module_menu_pressed.emit())
	_tower_panel.closed.connect(func() -> void: panel_closed.emit())


func _build_status_card() -> void:
	# Wave status: one centred card floating over the board's bottom edge, hidden while a
	# wave is running so the board gets the whole screen exactly when the player is looking
	# at it. It lives outside the docks because both docks must leave it visible.
	_status_wrapper = VBoxContainer.new()
	_status_wrapper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_wrapper.anchor_left = 0.0
	_status_wrapper.anchor_top = 1.0
	_status_wrapper.anchor_right = 1.0
	_status_wrapper.anchor_bottom = 1.0
	_status_wrapper.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_status_wrapper.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_status_wrapper.alignment = BoxContainer.ALIGNMENT_END
	add_child(_status_wrapper)

	_status_panel = UIKit.panel("HudPanel")
	_status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var status_box := UIKit.hbox(16)
	status_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_panel.add_child(status_box)
	var text_box := UIKit.vbox(1)
	text_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status_label = UIKit.label("", "HeadingLabel")
	_status_hint = UIKit.label("", "TinyLabel")
	if _compact:
		_status_label.add_theme_font_size_override("font_size", 24)
		_status_hint.add_theme_font_size_override("font_size", 14)
	text_box.add_child(_status_label)
	text_box.add_child(_status_hint)
	status_box.add_child(text_box)
	_preview_row = UIKit.hbox(10)
	_preview_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_preview_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_preview_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_box.add_child(_preview_row)
	_call_button = UIKit.button(Loc.t("game.call_now"), "PrimaryButton",
		func() -> void: call_wave_pressed.emit())
	_call_button.custom_minimum_size = Vector2(190 if not _compact else 250,
		46 if not _compact else 56)
	_call_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_box.add_child(_call_button)
	_status_wrapper.add_child(_status_panel)


func _build_toast() -> void:
	# A full-width band (kept clear of the side dock) that centres the content-sized toast pill.
	_toast_wrapper = HBoxContainer.new()
	_toast_wrapper.alignment = BoxContainer.ALIGNMENT_CENTER
	_toast_wrapper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_wrapper.anchor_left = 0.0
	_toast_wrapper.anchor_right = 1.0
	_toast_wrapper.anchor_top = 0.0
	_toast_wrapper.anchor_bottom = 0.0
	_toast_wrapper.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_wrapper.grow_vertical = Control.GROW_DIRECTION_END
	add_child(_toast_wrapper)
	_toast = UIKit.panel("HudPanel")
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	_toast.modulate = Color(1, 1, 1, 0)
	_toast_label = UIKit.label("", "SmallLabel")
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_color_override("font_color", Palette.TEXT)
	_toast.add_child(_toast_label)
	_toast_wrapper.add_child(_toast)


## Stat card: icon tile + value over an uppercase caption, `MOUSE_FILTER_IGNORE` so taps fall
## through to the board. Icon and colour are never the only cue — the caption names the stat.
func _chip(glyph: String, color: Color, caption_key: String) -> Label:
	var panel := UIKit.panel("HudPanel")
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size.y = _chip_height()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := UIKit.hbox(10 if not _compact else 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	box.add_child(UIKit.badge(glyph, color, 26 if not _compact else 24))
	var value := UIKit.label("0", "NumberLabel")
	var caption := UIKit.label(Loc.t(caption_key).to_upper(), "CaptionLabel")
	if _compact:
		# Compact (phone) cards are single-line telemetry rows: tile, value, caption. They are
		# only 46 px tall (vs 62 stacked), so the side column still fits the tower inspector on
		# a 720 px-tall viewport, and the caption still names the stat.
		value.add_theme_font_size_override("font_size", 21)
		value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.add_child(value)
		box.add_child(UIKit.spacer(true))
		caption.add_theme_font_size_override("font_size", 12)
		caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.add_child(caption)
	else:
		value.add_theme_font_size_override("font_size", 19)
		var text_box := UIKit.vbox(0)
		text_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_box.add_child(value)
		text_box.add_child(caption)
		box.add_child(text_box)
	_chip_panels.append(panel)
	# Placement (top row vs stacked column) happens in the dock fill below.
	return value


## Height of the stat cards; larger on compact screens so they stay finger-friendly.
func _chip_height() -> float:
	return CHIP_HEIGHT_COMPACT if _compact else CHIP_HEIGHT


## Height of the speed / cancel / pause controls.
func _control_height() -> float:
	return CONTROL_HEIGHT_COMPACT if _compact else CONTROL_HEIGHT


# --- Dock selection -------------------------------------------------------------------------------

## Width the game screen must keep free on the right when the side dock is active.
func side_reserve() -> float:
	if not _side_mode:
		return 0.0
	return (SIDE_DOCK_WIDTH_COMPACT if _compact else SIDE_DOCK_WIDTH) + EDGE


## Height the bottom dock reserves while the tower inspector is open: top row + gap +
## the wide inspector at its tallest (two columns, actions + "Choose a module…"). Constants,
## not a live measurement of the panel: measuring a wrapping container mid-sort returned a
## transiently huge height once and the dock swallowed the whole screen (board hidden).
## Idle it is the regular constant reservation.
func _bottom_dock_height() -> float:
	if not _side_mode and _inspector_reserve:
		return BOTTOM_DOCK_INSPECTOR_COMPACT if _compact else BOTTOM_DOCK_INSPECTOR
	return BOTTOM_DOCK_HEIGHT_COMPACT if _compact else BOTTOM_DOCK_HEIGHT


## Height the game screen must keep free at the bottom when the bottom dock is active.
func bottom_reserve() -> float:
	if _side_mode:
		return 0.0
	return _bottom_dock_height() + EDGE


func _notification(what: int) -> void:
	# `_side_dock != null`: the anchors preset inside _ready() itself fires NOTIFICATION_RESIZED
	# before _build() has created the docks — observed as "null value" script errors on boot in
	# CI; the container sort re-fires resize after _build, so skipping here loses nothing.
	if what == NOTIFICATION_RESIZED and is_node_ready() and _side_dock != null:
		var side := UIKit.docks_to_side()
		_insets = UIKit.safe_insets(self)
		if side != _side_mode:
			_apply_dock()
		else:
			_apply_margins()
			_relayout_floats()


## Chooses the dock for the current viewport, moves the shared widgets into it and applies
## the safe-area insets. Cheap enough to call on every resize; only an actual mode change
## re-parents widgets.
func _apply_dock() -> void:
	var side := UIKit.docks_to_side()
	var changed := side != _side_mode
	_side_mode = side
	_insets = UIKit.safe_insets(self)
	_side_dock.visible = side
	_bottom_dock.visible = not side
	if side:
		_fill_side_dock()
	else:
		_fill_bottom_dock()
	_apply_margins()
	_relayout_floats()
	if changed:
		dock_changed.emit()


func _apply_margins() -> void:
	if _side_dock == null or _bottom_dock == null:
		return
	var width := SIDE_DOCK_WIDTH_COMPACT if _compact else SIDE_DOCK_WIDTH
	var height := _bottom_dock_height()
	# Both docks must hug the edge their reserve is taken from: GameScreen frames the board
	# into `size - side_reserve()/bottom_reserve()` measured from the right/bottom edge.
	# Side dock: a fixed-width column on the RIGHT edge.
	var side_left := size.x - _insets.z - EDGE - width
	_side_dock.add_theme_constant_override("margin_left", int(maxf(side_left, 0.0)))
	_side_dock.add_theme_constant_override("margin_right", int(_insets.z + EDGE))
	_side_dock.add_theme_constant_override("margin_top", int(_insets.y + EDGE))
	_side_dock.add_theme_constant_override("margin_bottom", int(_insets.w + EDGE))
	# The column is at least as tall as the free dock area so its spacer behaves like a
	# bottom-anchored layout; taller content simply scrolls inside the dock.
	if _side_column != null:
		var inner_height := size.y - _insets.y - _insets.w - EDGE * 2.0
		_side_column.custom_minimum_size.y = maxf(inner_height, 0.0)
	# Bottom dock: a fixed-height strip on the BOTTOM edge.
	var bottom_top := size.y - _insets.w - EDGE - height
	_bottom_dock.add_theme_constant_override("margin_left", int(_insets.x + EDGE))
	_bottom_dock.add_theme_constant_override("margin_right", int(_insets.z + EDGE))
	_bottom_dock.add_theme_constant_override("margin_top", int(maxf(bottom_top, 0.0)))
	_bottom_dock.add_theme_constant_override("margin_bottom", int(_insets.w + EDGE))


## Moves `node` under `parent` (at `index` if given) without freeing it, preserving state.
func _move(node: Node, parent: Node, index: int = -1) -> void:
	var previous := node.get_parent()
	if previous != null:
		previous.remove_child(node)
	parent.add_child(node)
	if index >= 0:
		parent.move_child(node, index)


## Frees the per-dock scaffolding (spacers, holders) of the previous fill. Shared widgets are
## always moved out first, so freeing these never destroys live buttons or panels.
func _free_disposables() -> void:
	for node in _disposables:
		if is_instance_valid(node):
			node.queue_free()
	_disposables.clear()


func _set_ability_expand(expand: bool) -> void:
	for id in _ability_buttons.keys():
		var button: AbilityButton = _ability_buttons[id]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL if expand else Control.SIZE_SHRINK_BEGIN


func _fill_side_dock() -> void:
	_free_disposables()
	for chip in _chip_panels:
		_move(chip, _side_column)
	var spacer := UIKit.spacer(false, true)
	_disposables.append(spacer)
	_move(spacer, _side_column, _chip_panels.size())
	_move(_controls_row, _side_column)
	# The cancel row is full-width here: the column is too narrow for speed+cancel+pause.
	_move(_cancel_button, _side_column)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disposables.append(grid)
	var old_holder := _build_holder
	_build_holder = grid
	for id in _build_buttons.keys():
		var button: BuildButton = _build_buttons[id]
		_move(button, grid)
		button.set_layout_mode(true, _compact)
	if old_holder != null and old_holder != grid:
		old_holder.queue_free()
	_move(grid, _side_column)
	_set_ability_expand(true)
	_move(_ability_row, _side_column)
	_move(_tower_panel, _side_column)
	_refresh_tower_panel_layout(true)


func _fill_bottom_dock() -> void:
	_free_disposables()
	for chip in _chip_panels:
		_move(chip, _top_row)
	var spacer := UIKit.spacer(true)
	_disposables.append(spacer)
	_move(spacer, _top_row, _chip_panels.size())
	_move(_controls_row, _top_row)
	# The row is wide enough here for the cancel button between speed and pause (the side
	# dock gave it a dedicated row instead).
	_move(_speed_button, _controls_row, 0)
	_move(_cancel_button, _controls_row, 1)
	_move(_pause_button, _controls_row, 2)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	_disposables.append(row)
	var old_holder := _build_holder
	_build_holder = row
	for id in _build_buttons.keys():
		var button: BuildButton = _build_buttons[id]
		_move(button, row)
		button.set_layout_mode(false, _compact)
	if old_holder != null and old_holder != row:
		old_holder.queue_free()
	_move(_build_holder, _bottom_slot, 0)
	_move(_tower_panel, _bottom_slot, 1)
	if not _compact:
		var slot_spacer := UIKit.spacer(true)
		_disposables.append(slot_spacer)
		_move(slot_spacer, _bottom_slot, 2)
		_set_ability_expand(false)
		_move(_ability_row, _bottom_slot, 3)
	else:
		# On a phone the ability bar moves up beside the other always-visible controls: the
		# bottom strip stays short so the board above it is as free as possible.
		_set_ability_expand(false)
		_move(_ability_row, _top_row)
	_refresh_tower_panel_layout(false)


func _refresh_tower_panel_layout(narrow: bool) -> void:
	_tower_panel.set_narrow(narrow)
	if _tower_panel.visible and _tower_panel.current_tower() != null:
		_tower_panel.refresh(_tower_panel.current_tower(), _last_gold)
	_update_slots()


## Exactly one of build bar / tower inspector is visible; both are live in the active dock.
func _update_slots() -> void:
	var panel_open := _tower_panel.visible
	_build_holder.visible = not panel_open
	_tower_panel.visible = panel_open
	if panel_open != _inspector_reserve:
		_inspector_reserve = panel_open
		_on_inspector_toggled()


## In the bottom dock the inspector is taller than the idle strip, so opening/closing it
## changes the dock's height: re-apply margins and tell the game screen to re-frame the board.
## In the side dock the column layout absorbs it (scrolling if it must), so nothing moves.
func _on_inspector_toggled() -> void:
	if _side_mode or _side_dock == null:
		return
	_apply_margins()
	_relayout_floats()
	dock_changed.emit()


# --- Floats -----------------------------------------------------------------------------------------

## Positions the transient cards relative to the active dock, the board area and the safe
## area: the wave status card sits just above the bottom edge of the board, the toast just
## below the top edge; both are centred on the board column, not under the side dock.
func _relayout_floats() -> void:
	if _status_wrapper == null:
		return
	var side := side_reserve()
	var left := 12.0 + _insets.x
	var right := -(12.0 + _insets.z + side)
	_status_wrapper.offset_left = left
	_status_wrapper.offset_right = right
	_status_wrapper.offset_bottom = -(bottom_reserve() + FLOAT_GAP + _insets.w)
	_status_wrapper.offset_top = _status_wrapper.offset_bottom
	_toast_wrapper.offset_left = left
	_toast_wrapper.offset_right = right
	_toast_wrapper.offset_top = EDGE + FLOAT_GAP + _insets.y
	_toast_wrapper.offset_bottom = _toast_wrapper.offset_top


# --- Populating --------------------------------------------------------------------------------------

## Builds one button per tower from the content database.
func setup_towers(tower_ids: Array[String], gold: int) -> void:
	for id in _build_buttons.keys():
		(_build_buttons[id] as BuildButton).queue_free()
	_build_buttons.clear()
	for tower_id in tower_ids:
		var def := GameData.tower(tower_id)
		if def.is_empty():
			continue
		var button := BuildButton.new()
		button.setup(tower_id, def)
		button.pressed.connect(func() -> void: build_selected.emit(tower_id))
		_build_holder.add_child(button)
		_build_buttons[tower_id] = button
		button.set_layout_mode(_side_mode, _compact)
	refresh_affordability(gold)


func setup_abilities(abilities: Abilities) -> void:
	for child in _ability_row.get_children():
		child.queue_free()
	_ability_buttons.clear()
	for def in Abilities.DEFS:
		var button := AbilityButton.new()
		button.setup(def)
		var id := String(def["id"])
		button.pressed.connect(func() -> void: ability_pressed.emit(id))
		_ability_row.add_child(button)
		_ability_buttons[id] = button
	_set_ability_expand(_side_mode)
	update_abilities(abilities)


func set_wave_total(total: int) -> void:
	# total <= 0 means endless: the label shows the wave number without a "/N" total.
	_endless = total <= 0
	_wave_total = maxi(1, total)


func set_lives(current: int, maximum: int) -> void:
	_lives_label.text = "%d" % current
	_lives_label.add_theme_color_override("font_color",
		Palette.DANGER if current <= maxi(3, int(maximum * 0.2)) else Palette.TEXT)


func set_gold(value: int) -> void:
	_last_gold = value
	_gold_label.text = str(value)
	refresh_affordability(value)


func set_wave(index: int) -> void:
	_wave_label.text = "%d" % index if _endless else "%d/%d" % [mini(index, _wave_total), _wave_total]


func set_speed(multiplier: int) -> void:
	_speed_button.text = "%d×" % multiplier


func set_prep(seconds_left: float, wave_number: int) -> void:
	_status_panel.visible = true
	_call_button.visible = true
	_call_button.text = "%s %d" % [Loc.t("game.call_now"), wave_number]
	_hint_locked = false
	update_prep(seconds_left)
	set_wave(wave_number - 1)


## Countdown-tick refresh (called ~10x/s while the prep timer runs): updates the countdown
## and the live early-call bonus, but never touches a hint that a boss warning owns.
func update_prep(seconds_left: float) -> void:
	var left := maxf(0.0, seconds_left)
	_status_label.text = "%s %d" % [Loc.t("game.calling_in"), int(ceil(left))]
	if not _hint_locked:
		_status_hint.text = "+%d %s · %s" % [
			Balance.early_call_bonus(left), Loc.t("hud.gold"), Loc.t("game.wave_bonus")]
		_status_hint.add_theme_color_override("font_color", Palette.GOLD)


func set_wave_running(wave_number: int) -> void:
	_status_panel.visible = false
	_call_button.visible = false
	set_wave(wave_number)


func set_preview(entries: Array[Dictionary]) -> void:
	for child in _preview_row.get_children():
		_preview_row.remove_child(child)
		child.queue_free()
	var boss := false
	for entry in entries:
		var enemy_id := String(entry.get("enemy", ""))
		var def := GameData.enemy(enemy_id)
		if def.is_empty():
			continue
		if enemy_id == "boss":
			boss = true
		var item := UIKit.hbox(3)
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var rect := TextureRect.new()
		rect.texture = load("res://assets/sprites/enemies/%s.png" % String(def.get("sprite", "")))
		rect.custom_minimum_size = Vector2(22, 22)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if bool(def.get("is_air", false)):
			rect.modulate = Palette.FROST
		item.add_child(rect)
		var count := UIKit.label("×%d" % int(entry.get("count", 0)), "TinyLabel")
		item.add_child(count)
		_preview_row.add_child(item)
	if boss:
		_hint_locked = true
		_status_hint.text = Loc.t("game.boss_incoming")
		_status_hint.add_theme_color_override("font_color", Palette.DANGER)
	else:
		_hint_locked = false
		_status_hint.add_theme_color_override("font_color", Palette.GOLD)


func refresh_affordability(gold: int) -> void:
	for tower_id in _build_buttons.keys():
		var button: BuildButton = _build_buttons[tower_id]
		button.set_affordable(gold >= button.cost)


func set_selected_tower(tower_id: String) -> void:
	_selected_tower_id = tower_id
	for id in _build_buttons.keys():
		(_build_buttons[id] as BuildButton).set_selected(String(id) == tower_id)


## While a tower is armed for placement the cancel control appears; the build bar itself stays
## visible because it lives in a reserved dock and never covers board tiles.
func set_build_mode_active(active: bool) -> void:
	_build_mode_active = active
	_cancel_button.visible = active


## True while the armed-build cancel control is shown (used by the smoke test).
func is_build_mode_active() -> bool:
	return _build_mode_active and _cancel_button.visible


func show_tower_panel(tower: Tower, gold: int) -> void:
	_build_mode_active = false
	_cancel_button.visible = false
	# This flag is the single source of truth for "inspector open" (`_update_slots` reads it
	# back): without setting it here the panel was refreshed but never shown, so selecting a
	# tower only drew its range ring and the upgrade/sell/targeting controls were unreachable.
	_tower_panel.visible = true
	_tower_panel.refresh(tower, gold)
	_update_slots()
	set_selected_tower("")


func hide_tower_panel() -> void:
	_tower_panel.visible = false
	_update_slots()


func update_tower_panel(tower: Tower, gold: int) -> void:
	_last_gold = gold
	if _tower_panel.visible:
		_tower_panel.refresh(tower, gold)


func update_abilities(abilities: Abilities) -> void:
	for id in _ability_buttons.keys():
		var button: AbilityButton = _ability_buttons[id]
		button.update_cooldown(abilities.cooldown_fraction(String(id)),
			abilities.cooldown_left(String(id)))


## Re-evaluates the high-contrast marker cues (colorblind mode) on every HUD widget that
## carries one: build-card check badges and inspector level pips. Called by GameScreen when
## `colorblind_mode` changes, so the toggle is live.
func refresh_markers() -> void:
	for id in _build_buttons.keys():
		(_build_buttons[id] as BuildButton).refresh_markers()
	if _tower_panel != null:
		_tower_panel.refresh_markers()


func is_tower_panel_open() -> bool:
	return _tower_panel.visible


func tower_panel_visible() -> bool:
	return _tower_panel.visible


# --- Feedback ------------------------------------------------------------------------------------------

func toast(message: String, color: Color = Palette.TEXT) -> void:
	_toast_label.text = message
	_toast_label.add_theme_color_override("font_color", color)
	_toast.visible = true
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast.modulate = Color(1, 1, 1, 0)
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast, "modulate", Color.WHITE, 0.12)
	_toast_tween.tween_interval(1.4)
	_toast_tween.tween_property(_toast, "modulate", Color(1, 1, 1, 0), 0.25)
	_toast_tween.tween_callback(func() -> void: _toast.visible = false)


## Hides the toast immediately (used when the results modal takes over the screen).
func dismiss_toast() -> void:
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast.visible = false


func set_hint(text: String) -> void:
	_hint_locked = text != ""
	if text == "":
		_status_hint.text = ""
		return
	_status_hint.text = text
	_status_hint.add_theme_color_override("font_color", Palette.TEXT_MUTED)
