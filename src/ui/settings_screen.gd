extends Screen
## Full-screen settings, wrapping the shared `SettingsPanel`.
##
## The panel is centred and grows up to a readable maximum width, so it is never a thin
## 420 px column stretched down a desktop window, and never squeezed on a phone. The panel
## itself switches between one and two columns from its own size (two columns whenever the
## viewport is landscape-shaped — that is what keeps the screen from turning into a tall
## vertical strip on phones).

## Maximum panel width before it stops growing (centred on wider screens). On compact screens
## the panel is allowed to use more of the viewport so it never feels cramped on a phone.
const PANEL_MAX_WIDTH := 1000.0
const PANEL_MAX_WIDTH_COMPACT := 1200.0

var _panel: SettingsPanel
var _viewport: Control
var _scroll: ScrollContainer
var _lang_connected := false
var _resized_connected := false


func _build() -> void:
	var compact := UIKit.is_compact()
	var column := UIKit.vbox(14)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_content(column)

	var header := UIKit.hbox(12)
	header.add_child(UIKit.icon_button("back", Palette.TEXT, func() -> void:
		Audio.play_sfx("ui_back", -6.0)
		on_back(), 48 if not compact else 52))
	header.add_child(UIKit.label(Loc.t("settings.title"), "TitleLabel"))
	header.add_child(UIKit.spacer(true))
	var saved := UIKit.label(Loc.t("settings.saved"), "SmallLabel")
	saved.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	header.add_child(saved)
	column.add_child(header)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	_scroll = scroll
	# The scroll is sized by its parent column one container-sort earlier than its own children,
	# so `resized` here is the deterministic "the real width exists now" signal for the panel
	# layout below (a fresh node per rebuild, so the connection cannot stack).
	scroll.resized.connect(_layout_panel)

	# Plain Control (not a Container) so we place the panel with explicit offsets below — that
	# keeps it centred regardless of container size-flag behaviour. Its height drives the scrollbar.
	# EXPAND_FILL is what makes the scroll hand the child its real WIDTH: a ScrollContainer gives
	# a plain child only its minimum size (0 here), so the panel it hosts stayed at 246 px forever;
	# with the flag the child tracks the scroll width and `resized` drives the layout below.
	_viewport = Control.new()
	_viewport.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_viewport)

	_panel = SettingsPanel.new()
	# Anchors collapsed to (0,0) so offsets fully define position and size.
	_panel.anchor_left = 0.0
	_panel.anchor_top = 0.0
	_panel.anchor_right = 0.0
	_panel.anchor_bottom = 0.0
	_viewport.add_child(_panel)
	# The panel is a fresh node on every (re)build, so connecting here cannot stack; it keeps the
	# scroll content height in sync when the panel switches between one and two columns.
	_panel.layout_changed.connect(_layout_panel)
	# The scroll hands `_viewport` its real width during the container sort, which lands AFTER
	# both the direct and the deferred `_layout_panel` calls below — and a screen already at its
	# final window size never fires `resized` again, so without this hook the panel stayed at its
	# 246 px minimum width hugging the left edge (the shipped v1.2.0 "vertical strip"). A Control
	# resized from 0 to its real width is deterministic, unlike ordering assumptions. Each
	# rebuild creates a fresh `_viewport`, so connecting here cannot stack.
	_viewport.resized.connect(_layout_panel)

	# Both connections must be made exactly once: `_rebuild` re-enters `_build`, and reconnecting
	# there would stack callbacks on the same signal.
	if not _resized_connected:
		resized.connect(_layout_panel)
		_resized_connected = true
	if not _lang_connected:
		Loc.language_changed.connect(func(_language: String) -> void: _rebuild())
		_lang_connected = true

	_layout_panel()
	# After a rebuild (language change) the viewport may not have been laid out yet, so the
	# deferred call positions the panel once the tree settles.
	_layout_panel.call_deferred()


## Centres the panel horizontally and caps its width. Vertical size is the panel's content
## height, so the scrollbar appears when the panel is taller than the screen.
func _layout_panel() -> void:
	if _panel == null or _viewport == null:
		return
	# Width source: the scroll host once the container sort has stretched it (EXPAND_FILL);
	# otherwise the scroll itself, which its parent column sizes one sort earlier. The fallback
	# keeps the very first layout deterministic instead of depending on sort ordering. The
	# subtraction reserves room for the vertical scrollbar (horizontal scrolling is disabled,
	# so a couple of spare pixels are invisible; missing room would clip the right column).
	var track := _viewport.size.x
	if track <= 0.0 and _scroll != null:
		track = _scroll.size.x - 16.0
	if track <= 0.0:
		return
	var max_width := PANEL_MAX_WIDTH_COMPACT if UIKit.is_compact() else PANEL_MAX_WIDTH
	var width := mini(max_width, maxf(420.0, track - 32.0))
	# get_combined_minimum_size(), NOT `min_size`: Control has no such property, and reading it
	# threw on every call, so this method never reached the offset writes and the panel stayed
	# at its untouched 246 px minimum (the reported vertical strip).
	var height := maxf(_panel.get_combined_minimum_size().y, 200.0)
	var x := maxf(8.0, (track - width) * 0.5)
	_panel.offset_left = x
	_panel.offset_top = 4.0
	_panel.offset_right = x + width
	_panel.offset_bottom = 4.0 + height
	_viewport.custom_minimum_size.y = height + 8.0


func _rebuild() -> void:
	for child in content.get_children():
		child.queue_free()
	_lang_connected = false
	_build()
	# A language switch rebuilds the whole screen from the top; keep the player at the start
	# instead of dropping them mid-scroll on a section that may no longer exist there.
	if _scroll != null:
		_scroll.scroll_vertical = 0


func on_back() -> void:
	App.pop_scene()
