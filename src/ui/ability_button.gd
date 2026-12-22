class_name AbilityButton
extends Button
## Ability button: glyph on top, caption (or seconds remaining while charging) below, and a
## radial cooldown mask behind the content. The caption names the ability so touch players —
## who never see tooltips — can tell the two apart at a glance.

var ability_id: String = ""

var _mask: CooldownMask
var _label: Label
var _glyph: Glyph
var _name_text := ""
var _color: Color = Palette.ACCENT
var _cooldown := 0.0


func setup(def: Dictionary) -> void:
	ability_id = String(def.get("id", ""))
	_cooldown = maxf(0.1, float(def.get("cooldown", 30.0)))
	var compact := UIKit.is_compact()
	custom_minimum_size = Vector2(76, 68) if not compact else Vector2(92, 80)
	focus_mode = Control.FOCUS_ALL
	theme_type_variation = "IconButton"
	_color = Palette.element_color(String(def.get("color", "energy")))
	_name_text = Loc.t(String(def.get("name_key", "")))
	tooltip_text = "%s\n%s" % [_name_text, Loc.t(String(def.get("desc_key", "")))]

	# Mask first: it tints the button face, while glyph and caption stay readable on top.
	_mask = CooldownMask.new()
	_mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_mask)

	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 4
	column.offset_right = -4
	column.offset_top = 5
	column.offset_bottom = -5
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	column.add_child(center)
	_glyph = Glyph.of(String(def.get("icon", "bolt")), 24 if not compact else 30, _color)
	center.add_child(_glyph)
	_label = UIKit.label(_name_text, "CaptionLabel")
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.clip_text = true
	_label.add_theme_font_size_override("font_size", 12 if not compact else 13)
	column.add_child(_label)


## `fraction` 1 = just used, 0 = ready.
func update_cooldown(fraction: float, seconds_left: float) -> void:
	_mask.fraction = clampf(fraction, 0.0, 1.0)
	_mask.queue_redraw()
	if fraction <= 0.0:
		_label.text = _name_text
		_label.add_theme_color_override("font_color", Palette.TEXT_MUTED)
		_glyph.color = _color
	else:
		_label.text = "%ds" % int(ceil(seconds_left))
		_label.add_theme_color_override("font_color", Palette.TEXT)
		_glyph.color = Palette.with_alpha(_color, 0.45)


## Darkens the button face as a pie from 12 o'clock, clockwise, by the remaining charge.
class CooldownMask:
	extends Control
	var fraction: float = 0.0

	func _draw() -> void:
		if fraction <= 0.0:
			return
		var center := Vector2(size.x * 0.5, size.y * 0.42)
		var radius := minf(size.x, size.y) * 0.46
		var steps := 32
		var points := PackedVector2Array([center])
		var sweep := TAU * fraction
		for i in range(steps + 1):
			var angle := -PI * 0.5 + sweep * float(i) / float(steps)
			points.append(center + Vector2(cos(angle), sin(angle)) * radius)
		draw_colored_polygon(points, Color(0.03, 0.04, 0.05, 0.66))
