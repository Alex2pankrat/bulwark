class_name ToggleSwitch
extends Control
## A minimal switch (pill + sliding knob). Also usable with keyboard/gamepad focus.
##
## The visible pill is 58x34, but the control itself reserves a 44 px tall hit area: Apple HIG
## floors tappable controls at 44x44pt and Material Design at 48x48dp. The previous 52x30
## control was below both and, worse, the whole row-height was not tappable — only the pill.
## The pill is drawn centred inside the taller hit box, so the layout stays the same.

signal toggled(is_on: bool)

const WIDTH := 58.0
const PILL_HEIGHT := 34.0
const HIT_HEIGHT := 44.0
## Compact (phone / small window) rows use the 48 dp Material touch floor.
const HIT_HEIGHT_COMPACT := 48.0

@export var is_on: bool = false:
	set = set_on

var _anim: float = 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(WIDTH, HIT_HEIGHT_COMPACT if UIKit.is_compact() else HIT_HEIGHT)
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_anim = 1.0 if is_on else 0.0


func set_on(next: bool) -> void:
	if is_on == next:
		return
	is_on = next
	var target := 1.0 if is_on else 0.0
	if not is_inside_tree():
		_anim = target
		queue_redraw()
		return
	var tween := create_tween()
	tween.tween_method(_set_anim, _anim, target, 0.14).set_ease(Tween.EASE_OUT)
	toggled.emit(is_on)


func _set_anim(v: float) -> void:
	_anim = v
	queue_redraw()


func _draw() -> void:
	var radius := PILL_HEIGHT * 0.5
	var pill := Rect2(Vector2(0.0, (size.y - PILL_HEIGHT) * 0.5), Vector2(size.x, PILL_HEIGHT))
	# Off = a dark recessed track with a hairline; on = solid accent. The white knob is always
	# present, so the state never relies on colour alone.
	var track := Palette.with_alpha(Palette.BG_DEEP, 0.8).lerp(Palette.ACCENT, _anim)
	var edge := Palette.LINE_HI.lerp(Palette.ACCENT, _anim)
	_draw_pill(pill, radius, track, edge, 1)
	var knob_x := lerpf(radius, pill.size.x - radius, _anim)
	draw_circle(Vector2(knob_x, pill.position.y + radius), radius - 5.0, Palette.TEXT)
	if has_focus():
		_draw_pill(Rect2(pill.position - Vector2(3, 3), pill.size + Vector2(6, 6)), radius + 3.0,
			Palette.with_alpha(Palette.ACCENT, 0.0), Palette.ACCENT, 2)


func _draw_pill(rect: Rect2, radius: float, fill: Color, border: Color = Color.TRANSPARENT,
		border_width: int = 0) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(int(radius))
	box.anti_aliasing = true
	if border_width > 0 and border.a > 0.0:
		box.set_border_width_all(border_width)
		box.border_color = border
	draw_style_box(box, rect)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			grab_focus()
			set_on(not is_on)
			accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	if not has_focus():
		return
	if event.is_action_pressed("ui_accept"):
		set_on(not is_on)
		accept_event()
