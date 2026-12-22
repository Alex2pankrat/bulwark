class_name BuildButton
extends Button
## One tower in the build bar: sprite, price, and an "unaffordable" state.
##
## Shows the real sprite (not an abstract icon) so players learn the tower silhouettes from the
## build bar — important when the same shapes appear on the board. The card styling is
## controlled here (not only by the theme) so selected / hover / unaffordable states stay
## coherent: selection is an accent tint + 2 px accent border, unaffordable is a muted neutral
## state (never red — red is reserved for refusals and leaks).

const CORNER_RADIUS := 14

var tower_id: String = ""
var cost: int = 0

var _sprite: TextureRect
var _cost_label: Label
var _coin: Glyph
var _check_badge: PanelContainer
var _compact := false
var _selected := false
var _affordable := true


## The HUD hosts the same six buttons either in a horizontal bottom row or in a 2-column grid
## inside the side dock. Sizes differ per host: the grid stretches to the dock width (larger,
## squarer targets), the row uses the slim card proportions. `set_affordable`/`set_selected`
## state survives the switch — only layout changes.
func set_layout_mode(grid: bool, compact: bool) -> void:
	_compact = compact
	if grid:
		custom_minimum_size = Vector2(92, 90) if not compact else Vector2(84, 90)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if _sprite != null:
			_sprite.custom_minimum_size = Vector2(0, 46 if not compact else 44)
	else:
		custom_minimum_size = Vector2(78, 84) if not compact else Vector2(94, 100)
		size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		if _sprite != null:
			_sprite.custom_minimum_size = Vector2(0, 44 if not compact else 56)


func setup(id: String, def: Dictionary) -> void:
	tower_id = id
	cost = int(def.get("cost", 0))
	var compact := UIKit.is_compact()
	focus_mode = Control.FOCUS_ALL
	theme_type_variation = "IconButton"
	_compact = compact
	set_layout_mode(false, compact)
	tooltip_text = "%s\n%s\n%s %d" % [
		Loc.t(String(def.get("name_key", ""))),
		Loc.t(String(def.get("desc_key", ""))),
		Loc.t("hud.gold"), cost,
	]

	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 2)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)

	_sprite = TextureRect.new()
	_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sprite_path := "res://assets/sprites/towers/%s.png" % String(def.get("sprite", ""))
	if ResourceLoader.exists(sprite_path):
		_sprite.texture = load(sprite_path)
	column.add_child(_sprite)
	# The sprite is built now, so re-apply the current layout mode to size it.
	set_layout_mode(false, _compact)

	var price_row := HBoxContainer.new()
	price_row.alignment = BoxContainer.ALIGNMENT_CENTER
	price_row.add_theme_constant_override("separation", 4)
	price_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coin = Glyph.of("coin", 12 if not compact else 14, Palette.GOLD)
	price_row.add_child(_coin)
	_cost_label = UIKit.label(str(cost), "SmallLabel")
	_cost_label.add_theme_font_size_override("font_size", 14 if not compact else 17)
	price_row.add_child(_cost_label)
	column.add_child(price_row)

	# Selection badge for high-contrast markers (colorblind mode): hidden unless the card is
	# selected while the setting is on. Pinned to the card's top-right corner.
	_check_badge = UIKit.badge("check", Palette.GOLD, 20)
	_check_badge.visible = false
	_check_badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_check_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_check_badge.grow_vertical = Control.GROW_DIRECTION_END
	_check_badge.offset_left = -5.0
	_check_badge.offset_right = -5.0
	_check_badge.offset_top = 5.0
	_check_badge.offset_bottom = 5.0
	add_child(_check_badge)
	_apply_style()


## Dims the tower art when the player cannot afford it; the card, its border and the price
## stay at full contrast so the cost is still readable (a blanket 0.42 alpha on the whole
## button pushed the price below the contrast floor and made the bar look switched off).
func set_affordable(affordable: bool) -> void:
	_affordable = affordable
	modulate = Color.WHITE
	if _sprite != null:
		_sprite.modulate = Color(1, 1, 1, 1) if affordable else Color(1, 1, 1, 0.38)
	_cost_label.add_theme_color_override("font_color",
		Palette.TEXT if affordable else Palette.TEXT_DIM)
	_coin.color = Palette.GOLD if affordable else Palette.TEXT_DIM


func set_selected(selected: bool) -> void:
	_selected = selected
	_apply_style()


## Re-evaluates the high-contrast marker badge (called by the HUD when the setting flips).
func refresh_markers() -> void:
	_apply_style()


## Selection = accent tinted fill + 2 px accent border (shape and colour, not colour alone).
## With high-contrast markers on it also shows the check badge (shape cue).
func _apply_style() -> void:
	var fill := Palette.with_alpha(Palette.ACCENT, 0.16) if _selected else Palette.SURFACE_ALT
	var fill_hover := Palette.with_alpha(Palette.ACCENT, 0.24) if _selected else Palette.SURFACE_HI
	var fill_pressed := Palette.with_alpha(Palette.ACCENT, 0.30) if _selected else Palette.SURFACE
	var border := 2 if _selected else 1
	var edge := Palette.ACCENT if _selected else Palette.LINE
	var edge_hover := Palette.ACCENT if _selected else Palette.LINE_HI
	add_theme_stylebox_override("normal", _button_box(fill, border, edge))
	add_theme_stylebox_override("hover", _button_box(fill_hover, border, edge_hover))
	add_theme_stylebox_override("pressed", _button_box(fill_pressed, border, edge_hover))
	add_theme_stylebox_override("disabled", _button_box(fill, border, edge))
	add_theme_stylebox_override("focus", _button_box(Color(0, 0, 0, 0), 2, Palette.ACCENT))
	if _check_badge != null:
		_check_badge.visible = Markers.selected_badge_visible(_selected,
			bool(App.get_setting("colorblind_mode")))


func _button_box(bg: Color, border: int, border_color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.set_corner_radius_all(CORNER_RADIUS)
	box.set_border_width_all(border)
	box.border_color = border_color
	box.anti_aliasing = true
	return box
