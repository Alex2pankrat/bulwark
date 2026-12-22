extends Screen
## Credits and asset licensing. Everything shipped with the game is listed with its licence.

const ENTRIES := [
	{"label": "credits.code", "value": "Bulwark contributors — MIT"},
	{"label": "credits.art", "value": "Kenney.nl — Tower Defense (Top-Down), Particle Pack — CC0"},
	{"label": "credits.audio", "value": "Kenney.nl — Interface, Impact, UI, Digital & Music Jingles — CC0"},
	{"label": "credits.music", "value": "Procedurally generated for Bulwark (tools/make_music.py) — CC0"},
	{"label": "credits.font", "value": "Inter by The Inter Project Authors — SIL OFL 1.1"},
	{"label": "credits.engine", "value": "Godot Engine 4.7 — MIT"},
]


func _build() -> void:
	Audio.play_music("calm")
	var compact := UIKit.is_compact()
	var margin := 16 if compact else 28
	content.add_theme_constant_override("margin_left", margin)
	content.add_theme_constant_override("margin_right", margin)
	content.add_theme_constant_override("margin_top", 12)
	content.add_theme_constant_override("margin_bottom", 12)

	var column := UIKit.vbox(14)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_content(column)

	var header := UIKit.hbox(12)
	header.add_child(UIKit.icon_button("back", Palette.TEXT, func() -> void:
		Audio.play_sfx("ui_back", -6.0)
		App.pop_scene(), 48 if not compact else 52))
	header.add_child(UIKit.label(Loc.t("credits.title"), "TitleLabel"))
	column.add_child(header)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)

	var body := UIKit.vbox(12)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)

	for entry in ENTRIES:
		var card := UIKit.panel("InsetPanel")
		var inner := UIKit.card_body(card, 2)
		var label := UIKit.label(Loc.t(String(entry["label"])), "TinyLabel")
		if compact:
			label.add_theme_font_size_override("font_size", 14)
		inner.add_child(label)
		var value := UIKit.wrapped(String(entry["value"]), "SmallLabel", 720)
		if compact:
			value.add_theme_font_size_override("font_size", 16)
		inner.add_child(value)
		body.add_child(card)

	var made := UIKit.label(Loc.t("credits.made_with"), "TinyLabel")
	if compact:
		made.add_theme_font_size_override("font_size", 14)
	body.add_child(made)


func on_back() -> void:
	App.pop_scene()
