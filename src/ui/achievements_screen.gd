extends Screen
## Achievements gallery: a progress header plus one card per achievement.
##
## Unlocked cards carry their icon tile in the gold tint plus a check; locked ones are muted
## with a lock glyph. The count comes straight from the `Achievements` engine, so the screen
## never duplicates unlock state — it only renders it.

const CARD_WIDTH := 292.0
const CARD_WIDTH_COMPACT := 348.0
const CARD_HEIGHT := 132.0
const CARD_HEIGHT_COMPACT := 150.0


func _build() -> void:
	Audio.play_music("calm")
	var compact := UIKit.is_compact()
	var margin := 16 if compact else 28
	content.add_theme_constant_override("margin_left", margin)
	content.add_theme_constant_override("margin_right", margin)
	content.add_theme_constant_override("margin_top", 12)
	content.add_theme_constant_override("margin_bottom", 12)

	var column := UIKit.vbox(16)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_content(column)

	column.add_child(_build_header(compact))

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)

	# Flow layout: wraps to as many columns as the width allows (a GridContainer without an
	# explicit column count defaulted to a single 300 px column down the left edge).
	var grid := HFlowContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(grid)

	var engine := App.achievements()
	for id in engine.DEFINITIONS.keys():
		grid.add_child(_build_card(engine.describe(id), compact))


func _build_header(compact: bool) -> Control:
	var row := UIKit.hbox(12)
	row.add_child(UIKit.icon_button("back", Palette.TEXT, func() -> void:
		Audio.play_sfx("ui_back", -6.0)
		App.goto_scene(App.MENU_SCENE), 48 if not compact else 52))
	row.add_child(UIKit.label(Loc.t("ach.title"), "TitleLabel"))
	row.add_child(UIKit.spacer(true))
	var engine := App.achievements()
	row.add_child(UIKit.stat_pill("check",
		Loc.tf("ach.progress", [engine.unlocked_count(), engine.total_count()]),
		Palette.GOLD, 17 if not compact else 20))
	return row


func _build_card(info: Dictionary, compact: bool) -> Control:
	var unlocked: bool = bool(info.get("unlocked", false))
	var card := UIKit.panel("CardPanel" if unlocked else "CardPanelMuted")
	var width := CARD_WIDTH_COMPACT if compact else CARD_WIDTH
	card.custom_minimum_size = Vector2(width, CARD_HEIGHT_COMPACT if compact else CARD_HEIGHT)
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var body := UIKit.card_body(card, 10)

	var top := UIKit.hbox(10)
	var icon_color := Palette.GOLD if unlocked else Palette.TEXT_DIM
	top.add_child(UIKit.badge(String(info.get("icon", "star")), icon_color, 36 if compact else 32))
	var title := UIKit.label(String(info.get("title", "")), "HeadingLabel")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not unlocked:
		title.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	if compact:
		title.add_theme_font_size_override("font_size", 20)
	top.add_child(title)
	var badge_glyph := "check" if unlocked else "lock"
	var badge_color := Palette.ACCENT if unlocked else Palette.TEXT_DIM
	var status_icon := Glyph.of(badge_glyph, 20 if compact else 18, badge_color)
	status_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(status_icon)
	body.add_child(top)

	var desc := UIKit.wrapped(String(info.get("desc", "")), "SmallLabel", width - 44)
	if not unlocked:
		desc.add_theme_color_override("font_color", Palette.TEXT_DIM)
	if compact:
		desc.add_theme_font_size_override("font_size", 16)
	body.add_child(desc)
	return card
