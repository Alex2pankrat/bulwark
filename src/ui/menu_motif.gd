class_name MenuMotif
extends Control
## Code-drawn key art for the title screen: a stylised, winding board slab with tower
## emplacements, range rings and a few contacts crawling along the lane. No bitmap assets —
## every shape is drawn from the palette, so it stays crisp at any resolution, and it freezes
## in place when `reduce_motion` is on.

## Lane waypoints in 0..1 board space (the same S-bend language as the first mission).
const LANE: Array[Vector2] = [
	Vector2(0.02, 0.24), Vector2(0.40, 0.24), Vector2(0.40, 0.74), Vector2(0.70, 0.74),
	Vector2(0.70, 0.22), Vector2(0.98, 0.22),
]

## Towers placed beside the lane: `at` in 0..1 board space, `range` in board heights.
const TOWERS := [
	{"at": Vector2(0.24, 0.10), "color": Palette.ACCENT, "range": 0.0},
	{"at": Vector2(0.56, 0.50), "color": Palette.GOLD, "range": 0.30},
	{"at": Vector2(0.85, 0.50), "color": Palette.FROST, "range": 0.0},
	{"at": Vector2(0.55, 0.88), "color": Palette.ARC, "range": 0.0},
]

## Contacts walking the lane: start offset along the lane (0..1) and speed (lane/s).
const CONTACTS := [
	{"start": 0.10, "speed": 0.022, "color": Palette.DANGER, "size": 1.0},
	{"start": 0.42, "speed": 0.018, "color": Palette.DANGER, "size": 0.85},
	{"start": 0.70, "speed": 0.026, "color": Palette.GOLD, "size": 1.15},
]

var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if bool(App.get_setting("reduce_motion")):
		return
	_time += delta
	queue_redraw()


func _draw() -> void:
	var side := minf(size.x, size.y)
	if side < 80.0:
		return
	var origin := (size - Vector2(side, side)) * 0.5
	var slab_rect := Rect2(origin + Vector2(side * 0.03, side * 0.03), Vector2(side * 0.94, side * 0.94))
	var inner := slab_rect.grow(-side * 0.06)

	# Board slab: raised ink card with hairline border and soft shadow.
	var slab := StyleBoxFlat.new()
	slab.bg_color = Palette.with_alpha(Palette.SURFACE, 0.86)
	slab.set_corner_radius_all(int(side * 0.06))
	slab.set_border_width_all(1)
	slab.border_color = Palette.with_alpha(Palette.LINE_HI, 0.85)
	slab.shadow_size = int(side * 0.055)
	slab.shadow_color = Color(0, 0, 0, 0.45)
	slab.shadow_offset = Vector2(0, side * 0.024)
	slab.anti_aliasing = true
	draw_style_box(slab, slab_rect)

	# Inner well: the "board" itself, with a faint 9x9 tile grid.
	var well := StyleBoxFlat.new()
	well.bg_color = Palette.with_alpha(Palette.BOARD_BG, 0.96)
	well.set_corner_radius_all(int(side * 0.034))
	well.set_border_width_all(1)
	well.border_color = Palette.with_alpha(Palette.LINE, 0.9)
	well.anti_aliasing = true
	draw_style_box(well, inner)

	var cell := inner.size.x / 9.0
	var grid_color := Palette.with_alpha(Palette.LINE, 0.42)
	for i in range(1, 9):
		var gx := inner.position.x + cell * float(i)
		var gy := inner.position.y + cell * float(i)
		draw_line(Vector2(gx, inner.position.y + 6.0), Vector2(gx, inner.end.y - 6.0), grid_color, 1.0)
		draw_line(Vector2(inner.position.x + 6.0, gy), Vector2(inner.end.x - 6.0, gy), grid_color, 1.0)

	# The lane: slate road, lit centre band and a dashed cream line.
	var pts := PackedVector2Array()
	for waypoint in LANE:
		pts.append(inner.position + waypoint * inner.size)
	var lane_w := side * 0.082
	draw_polyline(pts, Palette.with_alpha(Palette.CELL_PATH, 0.95), lane_w, true)
	draw_polyline(pts, Palette.with_alpha(Palette.CELL_PATH_HI, 0.95), lane_w * 0.46, true)
	_draw_lane_dashes(pts, side)

	# Range rings first (under the tower bodies).
	for tower in TOWERS:
		var reach := float(tower["range"])
		if reach <= 0.0:
			continue
		var at: Vector2 = tower["at"]
		var center := inner.position + at * inner.size
		var color: Color = tower["color"]
		var radius := reach * inner.size.y
		draw_circle(center, radius, Palette.with_alpha(color, 0.05))
		draw_arc(center, radius, 0.0, TAU, 72, Palette.with_alpha(color, 0.32), 1.5, true)

	# Tower emplacements: rounded tile + element core + level pips.
	for tower in TOWERS:
		var at: Vector2 = tower["at"]
		var color: Color = tower["color"]
		var center := inner.position + at * inner.size
		var tile_side := side * 0.092
		var tile := StyleBoxFlat.new()
		tile.bg_color = Palette.SURFACE_HI
		tile.set_corner_radius_all(int(tile_side * 0.28))
		tile.set_border_width_all(2)
		tile.border_color = color
		tile.anti_aliasing = true
		draw_style_box(tile, Rect2(center - Vector2(tile_side, tile_side) * 0.5,
			Vector2(tile_side, tile_side)))
		draw_circle(center, tile_side * 0.2, color)
		for pip in range(3):
			var px := center.x + (float(pip) - 1.0) * tile_side * 0.26
			draw_circle(Vector2(px, center.y + tile_side * 0.82), tile_side * 0.085,
				Palette.GOLD if pip < 2 else Palette.with_alpha(Palette.TEXT_DIM, 0.45))

	# Contacts on the lane.
	for contact in CONTACTS:
		var t := fposmod(float(contact["start"]) + _time * float(contact["speed"]), 1.0)
		var pos := _lane_at(pts, t)
		var radius := side * 0.024 * float(contact["size"])
		var color: Color = contact["color"]
		draw_circle(pos, radius + 3.0, Palette.with_alpha(Palette.BOARD_BG, 0.9))
		draw_circle(pos, radius, color)


func _draw_lane_dashes(pts: PackedVector2Array, side: float) -> void:
	var total := 0.0
	for i in range(pts.size() - 1):
		total += pts[i].distance_to(pts[i + 1])
	if total <= 0.0:
		return
	var color := Palette.with_alpha(Palette.PATH_CENTER, 0.55)
	var dash := side * 0.028
	var step := side * 0.058
	var d := side * 0.03
	while d + dash < total:
		draw_line(_lane_at(pts, d / total), _lane_at(pts, (d + dash) / total), color, 2.0, true)
		d += step


## Point at normalised distance `t` (0..1) along a polyline.
static func _lane_at(pts: PackedVector2Array, t: float) -> Vector2:
	var total := 0.0
	for i in range(pts.size() - 1):
		total += pts[i].distance_to(pts[i + 1])
	if total <= 0.0:
		return pts[0] if pts.size() > 0 else Vector2.ZERO
	var target := clampf(t, 0.0, 1.0) * total
	var walked := 0.0
	for i in range(pts.size() - 1):
		var segment := pts[i].distance_to(pts[i + 1])
		if walked + segment >= target:
			var local := (target - walked) / maxf(segment, 0.0001)
			return pts[i].lerp(pts[i + 1], local)
		walked += segment
	return pts[pts.size() - 1]
