class_name TowerPanel
extends PanelContainer
## The selected-tower inspector: DPS, stats, upgrade, targeting priority, modules and sell.
##
## Lives in the HUD's reserved dock — it never floats over the board, so on a phone nothing
## covers the tiles the player is looking at. Two shapes from one code path:
##   * **Narrow** (side column, ~184 px of content): one-line name + close, a compact strip
##     with the sprite well, level pips and DPS, then stats → upgrade preview → tags → three
##     stacked full-width actions. Fits under the stat cards without scrolling on 720p; only
##     module offers (max-level towers) can make the side dock scroll.
##   * **Wide** (bottom dock): two columns — identity + stats on the left, actions + modules on
##     the right — so the inspector is never taller than the idle build strip.
## `set_narrow` rebuilds the content when the dock changes; refresh data is kept, so the
## switch is invisible apart from the shape.

signal upgrade_pressed()
signal sell_pressed()
signal targeting_pressed()
signal module_menu_pressed()
signal closed()

const NARROW_MAX_WIDTH := 260.0

var _sprite: TextureRect
var _name: Label
var _level_pips: HBoxContainer
var _pips: LevelPips
var _module_tag: Label
var _dps: Label
var _dps_caption: Label
var _stats: Label
var _tags: Label
var _next: Label
var _upgrade_button: Button
var _sell_button: Button
var _target_button: Button
var _module_button: Button
var _tower: Tower
var _compact := false
var _narrow := false
var _gold := 0


func _ready() -> void:
	theme_type_variation = "HudPanel"
	_compact = UIKit.is_compact()
	_build()


## Switches between the wide (bottom dock) and narrow (side column) shape.
func set_narrow(narrow: bool) -> void:
	if narrow == _narrow:
		return
	_narrow = narrow
	if is_node_ready():
		_rebuild()


func _build() -> void:
	if _narrow:
		_build_narrow()
	else:
		_build_wide()


func _build_narrow() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 4 if _compact else 5)
	add_child(root)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	root.add_child(top)
	_name = _make_name(18 if not _compact else 22)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_name)
	top.add_child(_make_close(44.0 if not _compact else 48.0))

	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 6)
	root.add_child(strip)
	strip.add_child(_make_well(28.0 if not _compact else 32.0))
	strip.add_child(_make_level_block(true))
	strip.add_child(_make_dps(23 if not _compact else 25))

	# 13 px body in the narrow column (both modes): Russian stat names are long
	# ("Скорострельность"), and 14–15 px pushed the inspector 25 px past the column budget.
	var body_size := 13
	_stats = _make_wrapping_label("SmallLabel", body_size, Palette.TEXT_MUTED)
	root.add_child(_stats)
	_next = _make_wrapping_label("TinyLabel", body_size - 1, Palette.TEXT_MUTED)
	root.add_child(_next)
	_tags = _make_wrapping_label("TinyLabel", body_size - 1, Palette.TEXT_MUTED)
	root.add_child(_tags)

	var action_height := 44.0 if not _compact else 46.0
	var action_font := 14 if not _compact else 15
	_upgrade_button = _make_action("PrimaryButton", action_height,
		func() -> void: upgrade_pressed.emit())
	root.add_child(_upgrade_button)
	_target_button = _make_action("", action_height, func() -> void: targeting_pressed.emit())
	root.add_child(_target_button)
	_sell_button = _make_action("GhostButton", action_height,
		func() -> void: sell_pressed.emit())
	root.add_child(_sell_button)
	for action in [_upgrade_button, _target_button, _sell_button]:
		(action as Button).add_theme_font_size_override("font_size", action_font)

	# "Choose a module…" opens the modal module chooser (GameScreen._open_module_menu).
	_module_button = _make_action("", action_height, func() -> void: module_menu_pressed.emit())
	root.add_child(_module_button)


func _build_wide() -> void:
	var root := HBoxContainer.new()
	root.add_theme_constant_override("separation", 16)
	add_child(root)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 5)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(left)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	left.add_child(header)
	header.add_child(_make_well(30.0 if not _compact else 36.0))
	var name_box := VBoxContainer.new()
	name_box.add_theme_constant_override("separation", 3)
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(name_box)
	_name = _make_name(19 if not _compact else 22)
	name_box.add_child(_name)
	name_box.add_child(_make_level_block(false))
	header.add_child(_make_dps(24 if not _compact else 28))
	header.add_child(_make_close(44.0 if not _compact else 48.0))

	var body_size := 13 if not _compact else 16
	_stats = _make_wrapping_label("SmallLabel", body_size, Palette.TEXT_MUTED)
	left.add_child(_stats)
	_next = _make_wrapping_label("TinyLabel", body_size - 1, Palette.TEXT_MUTED)
	left.add_child(_next)
	_tags = _make_wrapping_label("TinyLabel", body_size - 1, Palette.TEXT_MUTED)
	left.add_child(_tags)

	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	right.custom_minimum_size.x = 540.0 if not _compact else 560.0
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(right)
	var action_height := 44.0 if not _compact else 52.0
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	right.add_child(actions)
	_upgrade_button = _make_action("PrimaryButton", action_height,
		func() -> void: upgrade_pressed.emit())
	actions.add_child(_upgrade_button)
	_target_button = _make_action("", action_height, func() -> void: targeting_pressed.emit())
	actions.add_child(_target_button)
	_sell_button = _make_action("GhostButton", action_height,
		func() -> void: sell_pressed.emit())
	actions.add_child(_sell_button)
	for action in [_upgrade_button, _target_button, _sell_button]:
		(action as Button).add_theme_font_size_override("font_size", 14 if not _compact else 15)

	# "Choose a module…" opens the modal module chooser (GameScreen._open_module_menu).
	_module_button = _make_action("", action_height, func() -> void: module_menu_pressed.emit())
	right.add_child(_module_button)


func _make_well(sprite_side: float) -> PanelContainer:
	# Recessed well behind the sprite so the tower tile reads as an object, not a floating icon.
	var well := PanelContainer.new()
	well.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Palette.with_alpha(Palette.BG_DEEP, 0.7)
	box.set_corner_radius_all(10)
	box.set_border_width_all(1)
	box.border_color = Palette.with_alpha(Palette.LINE_HI, 0.6)
	box.anti_aliasing = true
	box.content_margin_left = 4
	box.content_margin_right = 4
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	well.add_theme_stylebox_override("panel", box)
	_sprite = TextureRect.new()
	_sprite.custom_minimum_size = Vector2(sprite_side, sprite_side)
	_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	well.add_child(_sprite)
	return well


## Single-line tower name: long Russian names (Рельсотрон) are ellipsized rather than wrapped
## into a second line that pushed the inspector past the bottom of a 720 px viewport.
func _make_name(font_size: int) -> Label:
	var name_label := UIKit.label("", "HeadingLabel")
	name_label.add_theme_font_size_override("font_size", font_size)
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return name_label


func _make_level_block(small_pips: bool) -> VBoxContainer:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 4)
	block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	block.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level_pips = HBoxContainer.new()
	_level_pips.add_theme_constant_override("separation", 6)
	block.add_child(_level_pips)
	_pips = LevelPips.new()
	# Shorter bars in the narrow side column so well + pips + DPS fit 184 px of content.
	_pips.bar_width = 13.0 if small_pips else 20.0
	_pips.bar_gap = 3.0 if small_pips else 4.0
	_level_pips.add_child(_pips)
	_module_tag = UIKit.label("", "CaptionLabel")
	_module_tag.add_theme_color_override("font_color", Palette.ACCENT)
	_module_tag.clip_text = true
	_module_tag.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	block.add_child(_module_tag)
	return block


## DPS readout: big number + tracked caption on one baseline ("22 DPS"). The caption is what
## tells the player the big figure is damage per second; the number never appears bare.
func _make_dps(value_size: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dps = UIKit.label("", "NumberLabel")
	_dps.add_theme_font_size_override("font_size", value_size)
	row.add_child(_dps)
	_dps_caption = UIKit.label("", "CaptionLabel")
	_dps_caption.size_flags_vertical = Control.SIZE_SHRINK_END
	if _compact:
		_dps_caption.add_theme_font_size_override("font_size", 11)
	row.add_child(_dps_caption)
	return row


func _make_close(side: float) -> Button:
	var close := UIKit.icon_button("close", Palette.TEXT_MUTED, func() -> void: closed.emit(), side)
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.tooltip_text = Loc.t("common.close")
	return close


func _make_action(variation: String, height: float, callback: Callable) -> Button:
	var button := UIKit.button("", variation, callback)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = height
	# Long localized labels ("Приоритет: Первый") truncate with an ellipsis rather than widening
	# the whole dock past its reservation.
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return button


func _make_wrapping_label(variation: String, font_size: int, color: Color) -> Label:
	var label := UIKit.label("", variation)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.free()
	_build()
	if _tower != null and is_instance_valid(_tower):
		refresh(_tower, _gold)


func refresh(tower: Tower, gold: int) -> void:
	_tower = tower
	_gold = gold
	var stats := tower.stats
	var def := tower.def
	_sprite.texture = load("res://assets/sprites/towers/%s.png" % String(def.get("sprite", "")))
	_name.text = Loc.t(String(def.get("name_key", "")))

	_pips.level = tower.level
	_pips.queue_redraw()
	_module_tag.visible = tower.module != ""
	if tower.module != "":
		var module_def: Dictionary = TowerStats.modules(def).get(tower.module, {})
		_module_tag.text = "· %s" % Loc.t(String(module_def.get("name_key", "")))

	# DPS is a bare number with an explicit caption so the big figure always says what it
	# measures (the old panel printed "22 DPS" as one oversized label squeezed by the close
	# button). Support towers show their aura bonus instead of a meaningless 0 DPS.
	if tower.is_aura():
		_dps.text = "+%d%%" % roundi(float(stats.get("aura_rate", 0.0)) * 100.0)
		_dps_caption.text = Loc.t("tower.stat.aura").to_upper()
		_dps.add_theme_color_override("font_color", Palette.HEAL)
		_stats.text = "%s %d" % [Loc.t("tower.stat.range"),
			roundi(float(stats.get("aura_range", 0.0)))]
	else:
		_dps.text = "%d" % roundi(TowerStats.dps(stats))
		_dps_caption.text = Loc.t("tower.dps").to_upper()
		_dps.add_theme_color_override("font_color", Palette.ACCENT)
		_stats.text = "%s %d · %s %.1f/s · %s %.1f" % [
			Loc.t("tower.stat.damage"), roundi(float(stats.get("damage", 0.0))),
			Loc.t("tower.stat.rate"), float(stats.get("fire_rate", 0.0)),
			Loc.t("tower.stat.range"), float(stats.get("range", 0.0)),
		]
	_stats.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	if tower.is_aura():
		_stats.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	_tags.text = _describe_tags(stats)
	_next.text = _describe_next(tower)
	_next.visible = _next.text != ""

	# Upgrade / max level
	if tower.can_upgrade():
		var cost := tower.upgrade_cost()
		_upgrade_button.text = "%s  ·  %d" % [Loc.t("tower.upgrade"), cost]
		_upgrade_button.disabled = gold < cost
	else:
		_upgrade_button.text = Loc.t("tower.max_level")
		_upgrade_button.disabled = true

	_target_button.text = "%s: %s" % [Loc.t("tower.targeting"), Loc.t(Targeting.mode_key(tower.targeting_mode))]
	_sell_button.text = "%s  +%d" % [Loc.t("tower.sell"), tower.sell_value()]

	# Modules: offered once, at max level. The inspector shows one "Choose a module…" action
	# that opens the modal chooser (GameScreen._open_module_menu): the options carry long
	# descriptions and are a permanent, mutually exclusive decision, so they get a deliberate
	# dialog instead of inline buttons that overflowed the side column. At max level in the
	# narrow column the dead "Max level" button is hidden — the filled pips already say 3/3 —
	# so the inspector (with the module action) still fits under the stat cards on a 720 px
	# viewport in both languages.
	var options := tower.available_modules()
	_module_button.visible = not options.is_empty()
	if _module_button.visible:
		_module_button.text = "%s…" % Loc.t("tower.choose_module")
	if _narrow:
		_upgrade_button.visible = tower.can_upgrade()


## "→ Damage +5 · Rate +0.2" — the player should never have to guess what an upgrade buys.
func _describe_next(tower: Tower) -> String:
	if not tower.can_upgrade():
		return ""
	var current := tower.stats
	var next_stats := TowerStats.resolve(tower.def, tower.level + 1, tower.module)
	var deltas: Array[String] = []
	var dmg_delta := float(next_stats["damage"]) - float(current["damage"])
	var rate_delta := float(next_stats["fire_rate"]) - float(current["fire_rate"])
	var range_delta := float(next_stats["range"]) - float(current["range"])
	if absf(dmg_delta) > 0.01:
		deltas.append("%s %+d" % [Loc.t("tower.stat.damage"), roundi(dmg_delta)])
	if absf(rate_delta) > 0.01:
		deltas.append("%s %+.1f" % [Loc.t("tower.stat.rate"), rate_delta])
	if absf(range_delta) > 0.01:
		deltas.append("%s %+.1f" % [Loc.t("tower.stat.range"), range_delta])
	if deltas.is_empty():
		return ""
	return "→ " + " · ".join(deltas)


func _describe_tags(stats: Dictionary) -> String:
	var parts: Array[String] = []
	if bool(stats.get("targets_air", true)) and bool(stats.get("targets_ground", true)):
		parts.append(Loc.t("tower.targets.both"))
	elif bool(stats.get("targets_air", false)):
		parts.append(Loc.t("tower.targets.air"))
	else:
		parts.append(Loc.t("tower.targets.ground"))
	if float(stats.get("splash", 0.0)) > 0.0:
		parts.append("%s %.1f" % [Loc.t("tower.stat.splash"), float(stats["splash"])])
	if float(stats.get("chain", 0.0)) >= 1.0:
		parts.append("%s %d" % [Loc.t("tower.stat.chain"), int(stats["chain"])])
	if float(stats.get("pierce", 0.0)) > 0.0:
		parts.append("%s %d" % [Loc.t("tower.stat.pierce"), roundi(float(stats["pierce"]))])
	if float(stats.get("slow_factor", 0.0)) > 0.0:
		parts.append("%s %d%%" % [Loc.t("tower.stat.slow"), roundi(float(stats["slow_factor"]) * 100.0)])
	return " · ".join(parts)


func current_tower() -> Tower:
	return _tower


## Re-evaluates the high-contrast marker cues in the inspector (level pip shapes).
func refresh_markers() -> void:
	if _pips != null:
		_pips.queue_redraw()


## Three short bars under the tower name: filled = current level. Replaces the row of star
## glyphs, which read as "rating" rather than "level".
class LevelPips:
	extends Control
	const BAR_WIDTH := 20.0
	const BAR_HEIGHT := 5.0
	const BAR_GAP := 4.0

	var level := 1
	var maximum := TowerStats.MAX_LEVEL
	var bar_width := BAR_WIDTH
	var bar_gap := BAR_GAP

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(bar_width * maximum + bar_gap * (maximum - 1),
			BAR_HEIGHT + 4.0)

	func _draw() -> void:
		var cb := bool(App.get_setting("colorblind_mode"))
		var y := (size.y - BAR_HEIGHT) * 0.5
		for i in range(maximum):
			var style := Markers.pip_style(i < level, cb)
			var x := float(i) * (bar_width + bar_gap)
			var box := StyleBoxFlat.new()
			box.anti_aliasing = true
			match style:
				Markers.STYLE_FILLED_BAR:
					# Filled level = solid bar (taller and squared-off).
					box.bg_color = Palette.GOLD
					box.set_corner_radius_all(2)
					draw_style_box(box, Rect2(x, y - 1.0, bar_width, BAR_HEIGHT + 2.0))
				Markers.STYLE_HOLLOW_RING:
					# Empty level = hollow ring, readable without relying on gold vs dim.
					box.bg_color = Color(0, 0, 0, 0)
					box.set_border_width_all(2)
					box.border_color = Palette.with_alpha(Palette.TEXT, 0.8)
					box.set_corner_radius_all(int(BAR_HEIGHT * 0.5) + 1)
					draw_style_box(box, Rect2(x, y - 1.0, bar_width, BAR_HEIGHT + 2.0))
				_:
					box.bg_color = Palette.GOLD if i < level else Palette.SURFACE_HI
					box.set_corner_radius_all(int(BAR_HEIGHT * 0.5))
					draw_style_box(box, Rect2(x, y, bar_width, BAR_HEIGHT))
