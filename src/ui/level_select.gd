extends Screen
## Mission select: eight campaign missions in a card grid, then Endless as its own wide card.
##
## Campaign cards flow into rows by the available width (four per row on a desktop window,
## fewer on a phone): at 1280x720 the two rows of four plus the Endless banner fit on one
## screen with no card half-cut by the scroll edge (the old 4+4+1 flow left the ninth card
## clipped at the bottom). The next mission to play is highlighted, locked missions stay
## legible but muted, and each card's action is pinned to its bottom edge.

const CARD_WIDTH := 292.0
const CARD_WIDTH_COMPACT := 348.0
const CARD_HEIGHT := 214.0
const CARD_HEIGHT_COMPACT := 262.0
const CARD_GAP := 14
const FRAME_MARGIN := 28
const FRAME_MARGIN_COMPACT := 16

var _next_index := -1


func _build() -> void:
	Audio.play_music("calm")
	var compact := UIKit.is_compact()
	var margin := FRAME_MARGIN_COMPACT if compact else FRAME_MARGIN
	content.add_theme_constant_override("margin_left", margin)
	content.add_theme_constant_override("margin_right", margin)
	content.add_theme_constant_override("margin_top", 12)
	content.add_theme_constant_override("margin_bottom", 12)
	_next_index = _find_next_mission()

	var column := UIKit.vbox(14)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_content(column)

	column.add_child(_build_header(compact))

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)

	var flow := UIKit.vbox(CARD_GAP)
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(flow)

	var grid := HFlowContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", CARD_GAP)
	grid.add_theme_constant_override("v_separation", CARD_GAP)
	flow.add_child(grid)

	var endless_index := -1
	for index in range(GameData.level_count()):
		if String(GameData.level(index).get("mode", "")) == "endless":
			endless_index = index
			continue
		grid.add_child(_build_card(index))
	if endless_index >= 0:
		flow.add_child(_build_endless_banner(endless_index))


## First unlocked campaign mission that is not cleared yet (the "continue here" card).
func _find_next_mission() -> int:
	for index in range(GameData.level_count()):
		if String(GameData.level(index).get("mode", "")) == "endless":
			continue
		var level_id := String(GameData.level(index).get("id", ""))
		if App.is_level_unlocked(index) \
				and not bool(App.level_progress(level_id).get("cleared", false)):
			return index
	return -1


func _build_header(compact: bool) -> Control:
	var row := UIKit.hbox(12)
	row.add_child(UIKit.icon_button("back", Palette.TEXT, func() -> void:
		Audio.play_sfx("ui_back", -6.0)
		App.goto_scene(App.MENU_SCENE), 48 if not compact else 52))
	row.add_child(UIKit.label(Loc.t("menu.levels"), "TitleLabel"))
	row.add_child(UIKit.spacer(true))
	row.add_child(UIKit.stat_pill("star", str(App.total_stars()), Palette.GOLD,
		17 if not compact else 20))
	return row


func _build_card(index: int) -> Control:
	var level := GameData.level(index)
	var level_id := String(level.get("id", ""))
	var progress := App.level_progress(level_id)
	var unlocked := App.is_level_unlocked(index)
	var cleared := bool(progress.get("cleared", false))
	var stars := int(progress.get("stars", 0))
	var compact := UIKit.is_compact()
	var card_width := CARD_WIDTH_COMPACT if compact else CARD_WIDTH
	var is_next := unlocked and not cleared and index == _next_index

	var variation := "CardPanelMuted"
	if is_next:
		variation = "CardPanelActive"
	elif unlocked:
		variation = "CardPanel"
	var card := UIKit.panel(variation)
	card.custom_minimum_size = Vector2(card_width, CARD_HEIGHT_COMPACT if compact else CARD_HEIGHT)
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var body := UIKit.card_body(card, 10)

	var title_row := UIKit.hbox(10)
	title_row.add_child(_number_badge(index, unlocked))
	var title := UIKit.label(Loc.t(String(level.get("name_key", ""))), "HeadingLabel")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not unlocked:
		title.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	if compact:
		title.add_theme_font_size_override("font_size", 22)
	title_row.add_child(title)
	body.add_child(title_row)

	var desc := UIKit.wrapped(Loc.t(String(level.get("desc_key", ""))), "SmallLabel",
		card_width - 40)
	desc.custom_minimum_size.y = 60 if compact else 42
	if not unlocked:
		desc.add_theme_color_override("font_color", Palette.TEXT_DIM)
	if compact:
		desc.add_theme_font_size_override("font_size", 16)
	body.add_child(desc)

	var meta_row := UIKit.hbox(6)
	for i in range(3):
		meta_row.add_child(Glyph.of("star", 20 if compact else 18,
			Palette.GOLD if i < stars else Palette.SURFACE_HI))
	meta_row.add_child(UIKit.spacer(true))
	var progress_label := UIKit.label(
		Loc.tf("level.progress", [int(progress.get("best_wave", 0))]), "TinyLabel")
	if compact:
		progress_label.add_theme_font_size_override("font_size", 14)
	meta_row.add_child(progress_label)
	body.add_child(meta_row)
	body.add_child(UIKit.spacer(false, true))

	if not unlocked:
		var locked := UIKit.button(Loc.t("common.locked"), "", Callable())
		locked.disabled = true
		locked.custom_minimum_size.y = 48 if compact else 44
		body.add_child(locked)
	else:
		var label := Loc.t("result.retry") if cleared else Loc.t("menu.play")
		var action := UIKit.button(label, "PrimaryButton" if is_next else "",
			func() -> void: App.start_level(index))
		action.custom_minimum_size.y = 52 if compact else 46
		if compact:
			action.add_theme_font_size_override("font_size", 17)
		body.add_child(action)
	return card


## Endless mode: a single wide banner under the campaign grid — icon tile, number + name,
## description, best wave and one action. Deliberately not a ninth grid cell.
func _build_endless_banner(index: int) -> Control:
	var level := GameData.level(index)
	var level_id := String(level.get("id", ""))
	var progress := App.level_progress(level_id)
	var unlocked := App.is_level_unlocked(index)
	var compact := UIKit.is_compact()
	var card := UIKit.panel("CardPanel" if unlocked else "CardPanelMuted")
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var row := UIKit.hbox(14 if not compact else 16)
	card.add_child(row)
	row.add_child(UIKit.badge("wave", Palette.ACCENT if unlocked else Palette.TEXT_DIM,
		42 if not compact else 48))
	var text_box := UIKit.vbox(3)
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text_box)
	var title_row := UIKit.hbox(10)
	title_row.add_child(_number_badge(index, unlocked))
	var title := UIKit.label(Loc.t(String(level.get("name_key", ""))), "HeadingLabel")
	title.add_theme_font_size_override("font_size", 24 if compact else 21)
	if not unlocked:
		title.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	title_row.add_child(title)
	text_box.add_child(title_row)
	var desc := UIKit.wrapped(Loc.t(String(level.get("desc_key", ""))), "SmallLabel", 320)
	if not unlocked:
		desc.add_theme_color_override("font_color", Palette.TEXT_DIM)
	if compact:
		desc.add_theme_font_size_override("font_size", 16)
	text_box.add_child(desc)

	var side := UIKit.vbox(8)
	side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(side)
	var progress_label := UIKit.label(
		Loc.tf("level.progress", [int(progress.get("best_wave", 0))]), "TinyLabel")
	progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if compact:
		progress_label.add_theme_font_size_override("font_size", 14)
	side.add_child(progress_label)
	var button_width := 180.0 if not compact else 220.0
	if not unlocked:
		var locked := UIKit.button(Loc.t("common.locked"), "", Callable())
		locked.disabled = true
		locked.custom_minimum_size = Vector2(button_width, 48 if compact else 44)
		side.add_child(locked)
	else:
		var action := UIKit.button(Loc.t("menu.play"), "PrimaryButton",
			func() -> void: App.start_level(index))
		action.custom_minimum_size = Vector2(button_width, 52 if compact else 46)
		if compact:
			action.add_theme_font_size_override("font_size", 17)
		side.add_child(action)
	return card


## Number tile: "01".."09" in an accented chip when unlocked, neutral when locked.
func _number_badge(index: int, unlocked: bool) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(32, 32)
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Palette.with_alpha(Palette.ACCENT, 0.14) if unlocked else Palette.SURFACE_ALT
	box.set_corner_radius_all(9)
	box.set_border_width_all(1)
	box.border_color = Palette.with_alpha(Palette.ACCENT, 0.40) if unlocked else Palette.LINE
	box.anti_aliasing = true
	panel.add_theme_stylebox_override("panel", box)
	var number := UIKit.label("%02d" % (index + 1), "NumberLabel")
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	number.add_theme_font_size_override("font_size", 14)
	number.add_theme_color_override("font_color", Palette.ACCENT if unlocked else Palette.TEXT_DIM)
	panel.add_child(number)
	return panel
