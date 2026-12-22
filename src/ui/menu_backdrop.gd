class_name MenuBackdrop
extends Control
## Layered ambient backdrop for menu screens: an ink gradient, a soft accent glow, a drifting
## dot grid and slow orbit rings. Deliberately restrained (alpha <= ~0.16) so menus stay calm
## and text keeps its contrast; `reduce_motion` freezes every movement.

const DOT_SPACING := 44.0
const DOT_RADIUS := 1.5
const DRIFT := 10.0

var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	if bool(App.get_setting("reduce_motion")):
		return
	_time += delta
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	# 1. Vertical ink gradient: slightly lifted at the top, sinking into the app background.
	draw_polygon(
		PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([Color("131c25"), Color("10161d"), Palette.BG, Palette.BG]))

	# 2. Soft accent glow behind the hero art, built from stacked rings (pure CanvasItem draw,
	#    no shader: the Compatibility renderer stays the single rendering path everywhere).
	var glow_center := Vector2(w * 0.73, h * 0.46)
	var base_radius := minf(w, h) * 0.66
	for i in range(9):
		var t := float(i) / 8.0
		draw_circle(glow_center, base_radius * (1.0 - t * 0.86),
			Palette.with_alpha(Palette.ACCENT, 0.006 + t * 0.006))

	# 3. Dot grid, drifting slowly.
	var offset := Vector2(sin(_time * 0.12) * DRIFT, cos(_time * 0.1) * DRIFT)
	var dot_color := Palette.with_alpha(Palette.TEXT_MUTED, 0.10)
	var y := fposmod(offset.y, DOT_SPACING)
	while y < h:
		var x := fposmod(offset.x, DOT_SPACING)
		while x < w:
			draw_circle(Vector2(x, y), DOT_RADIUS, dot_color)
			x += DOT_SPACING
		y += DOT_SPACING

	# 4. Slow orbit rings: two huge arcs around the art side and one small gold arc bottom-left.
	var rings := [
		[Vector2(w * 0.73, h * 0.46), base_radius, Palette.ACCENT, 0.20],
		[Vector2(w * 0.73, h * 0.46), base_radius * 0.70, Palette.ACCENT, 0.12],
		[Vector2(w * 0.04, h * 0.98), minf(w, h) * 0.36, Palette.GOLD, 0.12],
	]
	for i in range(rings.size()):
		var center: Vector2 = rings[i][0]
		var radius: float = float(rings[i][1]) + sin(_time * 0.3 + float(i) * 1.3) * 6.0
		var color: Color = rings[i][2]
		draw_arc(center, radius, 0.0, TAU, 96, Palette.with_alpha(color, float(rings[i][3])),
			1.5, true)
