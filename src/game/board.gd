class_name Board
extends Node2D
## Draws the playfield: terrain, road, scenery, build grid and placement feedback.
##
## One node draws the whole static layer, so the board costs a single canvas item no matter how
## big the map is. Dynamic things (towers, enemies, projectiles, effects) are separate nodes on
## top, which keeps redraw triggers narrow: hovering a tile never redraws an enemy.

const PROP_DIR := "res://assets/sprites/props/"
const FRAME := 12.0
const TILE_GAP := 1.0

var grid: BuildGrid
var level: Dictionary = {}
var ground_path: PathModel
var show_grid := true

var _props: Dictionary = {}          ## prop name -> Texture2D
var _hover_cell := Vector2i(-1, -1)
var _hover_valid := false
var _hover_range := -1.0
var _hover_origin := Vector2.ZERO
var _ability_preview: Dictionary = {}
var _preview_tower := ""             ## tower id being placed (ghost icon)
var _ghost_texture: Texture2D


func setup(p_grid: BuildGrid, p_level: Dictionary, p_path: PathModel) -> void:
	grid = p_grid
	level = p_level
	ground_path = p_path
	_preload_props()
	queue_redraw()


func _preload_props() -> void:
	for cell in grid.scenery_cells():
		var prop := grid.scenery_at(cell)
		if prop == "" or _props.has(prop):
			continue
		var path := PROP_DIR + prop + ".png"
		if ResourceLoader.exists(path):
			_props[prop] = load(path)


# --- Feed-back state ------------------------------------------------------------------------------

func set_hover(cell: Vector2i, valid: bool, range_px: float, origin: Vector2) -> void:
	if cell == _hover_cell and valid == _hover_valid and is_equal_approx(range_px, _hover_range):
		return
	_hover_cell = cell
	_hover_valid = valid
	_hover_range = range_px
	_hover_origin = origin
	queue_redraw()


func clear_hover() -> void:
	if _hover_cell == Vector2i(-1, -1) and _ability_preview.is_empty():
		return
	_hover_cell = Vector2i(-1, -1)
	_ability_preview = {}
	queue_redraw()


func set_preview_tower(tower_id: String) -> void:
	_preview_tower = tower_id
	var def := GameData.tower(tower_id)
	if def.is_empty():
		_ghost_texture = null
	else:
		var path := "res://assets/sprites/towers/%s.png" % String(def.get("sprite", ""))
		_ghost_texture = load(path) if ResourceLoader.exists(path) else null
	queue_redraw()


func set_ability_preview(center: Vector2, radius_px: float, color: Color) -> void:
	_ability_preview = {"center": center, "radius": radius_px, "color": color}
	queue_redraw()


func clear_ability_preview() -> void:
	_ability_preview = {}
	queue_redraw()


func set_grid_visible(value: bool) -> void:
	show_grid = value
	queue_redraw()


# --- Drawing -----------------------------------------------------------------------------------------

func _draw() -> void:
	_draw_frame()
	_draw_cells()
	_draw_road()
	_draw_scenery()
	_draw_endpoints()
	_draw_hover()
	_draw_ability_preview()


func _draw_frame() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Palette.BOARD_BG
	box.set_corner_radius_all(22)
	box.set_border_width_all(1)
	box.border_color = Palette.with_alpha(Palette.LINE_HI, 0.55)
	box.shadow_color = Palette.with_alpha(Color.BLACK, 0.45)
	box.shadow_size = 24
	box.shadow_offset = Vector2(0, 6)
	box.anti_aliasing = true
	draw_style_box(box, Rect2(Vector2(-FRAME, -FRAME), grid.board_size() + Vector2(FRAME, FRAME) * 2.0))


func _draw_cells() -> void:
	var cs := grid.cell_size
	var board := Rect2(Vector2.ZERO, grid.board_size())
	# Warm grout under every tile: each tile is inset by 1 px, so the gaps between tiles form
	# the grid as a low-contrast seam instead of dark drawn outlines. Turning the grid off
	# removes both the seam and its 1 px inset, and tiles read as one continuous lawn.
	if show_grid:
		draw_rect(board, Palette.TILE_GROUT)
	for y in range(grid.rows):
		for x in range(grid.cols):
			var cell := Vector2i(x, y)
			var full := Rect2(Vector2(x, y) * cs, Vector2(cs, cs))
			var rect := full.grow(-TILE_GAP) if show_grid else full
			var light_tile := (x + y) % 2 == 0
			match grid.kind_at(cell):
				BuildGrid.CellKind.BUILDABLE:
					draw_rect(rect, Palette.CELL_BUILDABLE if light_tile 						else Palette.CELL_BUILDABLE_ALT)
					if show_grid and light_tile:
						# A 1 px top highlight on half the tiles gives the lawn a little depth.
						draw_rect(Rect2(rect.position, Vector2(rect.size.x, 1.0)),
							Palette.with_alpha(Color.WHITE, 0.30))
				BuildGrid.CellKind.BLOCKED:
					draw_rect(rect, Palette.CELL_BLOCKED if light_tile else Palette.CELL_BLOCKED_TILE)
				BuildGrid.CellKind.PATH:
					draw_rect(rect, Palette.CELL_PATH)


func _draw_road() -> void:
	if ground_path == null or ground_path.points.size() < 2:
		return
	var cs := grid.cell_size
	# Darker shoulder + lit centre band: the lane reads as one continuous road laid over the
	# tile seams, with the slate tiles still visible along its edges.
	draw_polyline(ground_path.points, Palette.with_alpha(Palette.CELL_PATH_LINE, 0.9), cs * 0.80, true)
	draw_polyline(ground_path.points, Palette.CELL_PATH_HI, cs * 0.38, true)
	# Dashed centre line: reads as a road, not a river.
	var dash_step := cs * 0.34
	var total := ground_path.total_length
	var cap := cs * 0.16
	var dash := maxf(2.0, cs * 0.048)
	var d := cap
	while d < total - cap:
		var a := ground_path.position_at(d)
		var b := ground_path.position_at(minf(d + dash_step * 0.52, total))
		draw_line(a, b, Palette.with_alpha(Palette.PATH_CENTER, 0.62), dash, true)
		d += dash_step


func _draw_scenery() -> void:
	var cs := grid.cell_size
	for cell in grid.scenery_cells():
		var prop := grid.scenery_at(cell)
		var center := grid.center_of(cell)
		var texture: Texture2D = _props.get(prop, null)
		if texture != null:
			# Soft contact shadow so trees and rocks sit on the grass instead of floating.
			draw_circle(center + Vector2(0, cs * 0.20), cs * 0.23, Palette.with_alpha(Palette.BG_DEEP, 0.20))
			var tex_size := texture.get_size() * (cs * 0.84 / 64.0)
			draw_texture_rect(texture, Rect2(center - tex_size * 0.5, tex_size), false)
		else:
			draw_circle(center, cs * 0.22, Palette.with_alpha(Palette.BG, 0.25))


func _draw_endpoints() -> void:
	if ground_path == null or ground_path.points.size() < 2:
		return
	var cs := grid.cell_size
	# Spawn gate: coral disc with an ink core and a short shadow tick in the travel direction.
	var start := ground_path.points[0]
	var start_dir := ground_path.direction_at(0.0)
	draw_line(start - start_dir * cs * 0.42, start - start_dir * cs * 0.2,
		Palette.with_alpha(Palette.DANGER, 0.55), cs * 0.07, true)
	draw_circle(start, cs * 0.19, Palette.BOARD_BG)
	draw_circle(start, cs * 0.16, Palette.DANGER)
	draw_circle(start, cs * 0.06, Palette.BOARD_BG)

	# Goal gate: accent ripple with a solid core — the one place on the board that is teal.
	var finish := ground_path.points[ground_path.points.size() - 1]
	draw_circle(finish, cs * 0.32, Palette.with_alpha(Palette.ACCENT, 0.16))
	draw_arc(finish, cs * 0.30, 0, TAU, 44, Palette.ACCENT, 3.0, true)
	draw_arc(finish, cs * 0.15, 0, TAU, 30, Palette.with_alpha(Palette.ACCENT, 0.85), 2.0, true)
	draw_circle(finish, cs * 0.055, Palette.ACCENT)


func _draw_hover() -> void:
	if _hover_cell.x < 0:
		return
	var cs := grid.cell_size
	var center := grid.center_of(_hover_cell)
	var color := Palette.ACCENT if _hover_valid else Palette.DANGER
	var box := StyleBoxFlat.new()
	box.bg_color = Palette.with_alpha(color, 0.16)
	box.set_corner_radius_all(10)
	box.set_border_width_all(2)
	box.border_color = Palette.with_alpha(color, 0.95)
	box.anti_aliasing = true
	draw_style_box(box, Rect2(grid.world_of(_hover_cell) + Vector2(3, 3), Vector2(cs - 6, cs - 6)))
	if _hover_valid and _hover_range > 0.0:
		draw_circle(_hover_origin, _hover_range, Palette.with_alpha(color, 0.06))
		draw_arc(_hover_origin, _hover_range, 0, TAU, 72, Palette.with_alpha(color, 0.45), 1.5, true)
		if _ghost_texture != null:
			var ghost_size := Vector2(cs * 0.82, cs * 0.82)
			draw_texture_rect(_ghost_texture, Rect2(center - ghost_size * 0.5, ghost_size), false,
				Palette.with_alpha(Color.WHITE, 0.8))
	# High-contrast markers: legal vs illegal cell also gets a check / cross badge, so the
	# placement state does not depend on teal vs coral.
	var cue := Markers.placement_cue(_hover_valid, bool(App.get_setting("colorblind_mode")))
	if cue != "":
		_draw_hover_cue(cue, _hover_cell)


func _draw_hover_cue(cue: String, cell: Vector2i) -> void:
	var cs := grid.cell_size
	var badge_center := grid.world_of(cell) + Vector2(cs - 15.0, 15.0)
	draw_circle(badge_center, 10.0, Palette.BG_DEEP)
	draw_arc(badge_center, 10.0, 0, TAU, 22, Palette.TEXT, 1.5, true)
	if cue == Markers.CUE_CHECK:
		draw_polyline(PackedVector2Array([
			badge_center + Vector2(-4.6, 0.4), badge_center + Vector2(-1.2, 3.8),
			badge_center + Vector2(4.8, -3.6)]), Palette.TEXT, 2.2, true)
	else:
		draw_line(badge_center + Vector2(-4.0, -4.0), badge_center + Vector2(4.0, 4.0),
			Palette.TEXT, 2.2, true)
		draw_line(badge_center + Vector2(4.0, -4.0), badge_center + Vector2(-4.0, 4.0),
			Palette.TEXT, 2.2, true)


func _draw_ability_preview() -> void:
	if _ability_preview.is_empty():
		return
	var center: Vector2 = _ability_preview["center"]
	var radius: float = _ability_preview["radius"]
	var color: Color = _ability_preview["color"]
	draw_circle(center, radius, Palette.with_alpha(color, 0.14))
	draw_arc(center, radius, 0, TAU, 64, Palette.with_alpha(color, 0.9), 2.0, true)
	draw_arc(center, radius * 0.5, 0, TAU, 48, Palette.with_alpha(color, 0.4), 1.5, true)
