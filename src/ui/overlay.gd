class_name Overlay
extends Control
## Modal dialog used for pause, end-of-level results and in-game settings.
##
## Runs with `PROCESS_MODE_ALWAYS` so it keeps working while the game tree is paused, which is
## what lets the pause menu exist without a second scene.
##
## Sizing rules (they exist because every one of them was once broken):
##   * The card scrolls when its content is taller than the viewport — a landscape phone is
##     ~360 base px tall and the results card (stars + 3 stat rows + 3 buttons) used to clip.
##   * Buttons are in a flow container, so three 180 px buttons wrap instead of overflowing
##     the card on narrow viewports.
##   * `add_custom` embeds arbitrary content (e.g. the settings panel opened from pause), so
##     the player can reach audio/accessibility options without losing the current run.

signal dismissed()

## CanvasLayer that every modal Overlay lives on. Modal dialogs must sit above ALL battle and
## debug layers, whatever their z_index inside the default canvas layer:
##   * layer 0: board / enemies / towers (z 0), projectile layer (z 10), Fx (z 20), HUD, toasts;
##   * CanvasLayer 30: PerfOverlay (debug FPS card).
## Canvas items are ordered by CanvasLayer first and z_index only within one layer, so a dialog
## parented under the game scene (z 0) was drawn *under* projectiles and hit effects. Giving
## each Overlay its own CanvasLayer above 30 makes the ordering structural instead of a z-index
## guess per parent (GameScreen, SettingsScreen, ModuleMenu — every caller of `Overlay.open`).
## Tooltips remain OS/engine popups and still float above dialogs, as tooltips should.
const LAYER := 100

## When true, Esc / the `pause` action dismisses the dialog (emits `dismissed` and closes it).
## Pause and confirm dialogs are dismissible; result cards are not, so a stray Back press
## cannot skip the victory/defeat summary.
var dismissible := false

var _card: PanelContainer
var _dim: ColorRect
var _layer: CanvasLayer
var _scroll: ScrollContainer
var _column: VBoxContainer
var _body: VBoxContainer
var _buttons: HFlowContainer
var _title: Label
var _subtitle: Label
var _stars: HBoxContainer
var _compact := false
var _closed := false


## Creates the overlay on its own top CanvasLayer (`LAYER`) under `parent`.
static func open(parent: Node, title: String, subtitle: String = "") -> Overlay:
	var overlay := Overlay.new()
	overlay.build(title, subtitle)
	var layer := CanvasLayer.new()
	layer.name = "OverlayLayer"
	layer.layer = LAYER
	# Works while the game tree is paused (results, pause menu, module chooser mid-wave).
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	parent.add_child(layer)
	overlay._layer = layer
	layer.add_child(overlay)
	return overlay


func build(title: String, subtitle: String) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = ThemeFactory.get_theme()
	_compact = UIKit.is_compact()

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.045, 0.80)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	_dim = dim

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_card = UIKit.panel("OverlayPanel")
	_card.custom_minimum_size = Vector2(440 if not _compact else 600, 0)
	center.add_child(_card)

	# Everything inside the card scrolls; the card itself never exceeds the viewport.
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_card.add_child(_scroll)

	_column = UIKit.card_body(_card, 14)
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Re-parent: card_body added the column to the card, but it must scroll inside _scroll.
	_card.remove_child(_column)
	_scroll.add_child(_column)
	_column.custom_minimum_size.x = 396 if not _compact else 540

	# Short accent rule above the title: the same signature as the title screen.
	var rule := ColorRect.new()
	rule.color = Palette.ACCENT
	rule.custom_minimum_size = Vector2(40, 4)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_child(rule)

	_title = UIKit.label(title, "TitleLabel")
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.add_theme_font_size_override("font_size", 31 if _compact else 27)
	_column.add_child(_title)
	_subtitle = UIKit.wrapped(subtitle, "SmallLabel", 360 if not _compact else 500)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _compact:
		_subtitle.add_theme_font_size_override("font_size", 16)
	_column.add_child(_subtitle)

	_stars = UIKit.hbox(6)
	_stars.alignment = BoxContainer.ALIGNMENT_CENTER
	_column.add_child(_stars)

	_body = UIKit.vbox(8)
	_column.add_child(_body)

	# Flow (not HBox): on narrow viewports the buttons wrap to a second line instead of
	# pushing past the card edge and getting clipped.
	_buttons = HFlowContainer.new()
	_buttons.alignment = FlowContainer.ALIGNMENT_CENTER
	_column.add_child(_buttons)

	# Animate in unless the player asked for less motion.
	if not bool(App.get_setting("reduce_motion")):
		_card.scale = Vector2(0.94, 0.94)
		_card.pivot_offset = Vector2(190 if not _compact else 260, 0)
		var tween := create_tween()
		tween.tween_property(_card, "scale", Vector2.ONE, 0.16).set_ease(Tween.EASE_OUT)
	modulate = Color(1, 1, 1, 0)
	create_tween().tween_property(self, "modulate", Color.WHITE, 0.14)
	resized.connect(_fit_to_viewport)
	_fit_to_viewport.call_deferred()


## Caps the card at the viewport height (the scroll area absorbs the rest). Without this cap
## a tall card in a short landscape viewport is simply cut off, with no way to reach the
## buttons at the bottom.
func _fit_to_viewport() -> void:
	if _column == null:
		return
	var max_height := maxf(180.0, get_viewport_rect().size.y - 24.0)
	var content_height := _column.get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = clampf(content_height, 0.0, max_height)


func set_subtitle(text: String) -> void:
	_subtitle.text = text


## Adds arbitrary content (e.g. an embedded SettingsPanel) inside the scrolling card.
##
## The card also widens: the default dialog width (420/580) would squeeze an embedded
## settings panel below its two-column threshold, which is exactly how the in-game settings
## ended up as one tall vertical strip again. The wide cap keeps margins on any viewport.
func add_custom(control: Control) -> void:
	_body.add_child(control)
	# The embedded content re-lays itself out later (e.g. the settings panel switches its
	# column count); keep the scroll height in sync with it.
	control.resized.connect(_fit_to_viewport)
	var wide := minf(920.0, get_viewport_rect().size.x - 24.0)
	if wide > _card.custom_minimum_size.x:
		_card.custom_minimum_size.x = wide
	_column.custom_minimum_size.x = maxf(0.0, wide - 40.0)
	_fit_to_viewport.call_deferred()


## Adds an interactive row to the dialog body (e.g. a module choice) without widening the
## card the way `add_custom` does for embedded panels.
func add_option(control: Control) -> void:
	_body.add_child(control)
	control.resized.connect(_fit_to_viewport)
	_fit_to_viewport.call_deferred()


func add_button(text: String, variation: String, callback: Callable) -> Button:
	var button := UIKit.button(text, variation, func() -> void:
		Audio.play_sfx("ui_click", -4.0)
		callback.call())
	button.custom_minimum_size = Vector2(148 if not _compact else 184,
		48 if not _compact else 58)
	if _compact:
		button.add_theme_font_size_override("font_size", 17)
	_buttons.add_child(button)
	_fit_to_viewport.call_deferred()
	return button


func add_row(icon_name: String, label_text: String, value_text: String,
		color: Color = Palette.TEXT) -> void:
	# Each stat is an inset row: icon badge + muted label on the left, bold value on the right.
	var row_panel := UIKit.panel("InsetPanel")
	var row := UIKit.hbox(10)
	row_panel.add_child(row)
	row.add_child(UIKit.badge(icon_name, color, 26 if not _compact else 30))
	var label := UIKit.label(label_text, "SmallLabel")
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if _compact:
		label.add_theme_font_size_override("font_size", 16)
	row.add_child(label)
	var value := UIKit.label(value_text, "HeadingLabel")
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if _compact:
		value.add_theme_font_size_override("font_size", 21)
	row.add_child(value)
	_body.add_child(row_panel)
	_fit_to_viewport.call_deferred()


## Three outline slots; `count` of them filled based on the run result.
func show_stars(count: int, maximum: int = 3) -> void:
	for child in _stars.get_children():
		child.queue_free()
	for i in range(maximum):
		var filled := i < count
		_stars.add_child(Glyph.of("star", 32 if not _compact else 42,
			Palette.GOLD if filled else Palette.SURFACE_HI))


func focus_default() -> void:
	UIKit.focus_first(_buttons)


## Esc / gamepad B dismisses a dismissible dialog. Runs while the tree is paused
## (`PROCESS_MODE_ALWAYS`) and accepts the event so the screen underneath does not also act.
func _unhandled_input(event: InputEvent) -> void:
	if not dismissible or _closed:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		accept_event()
		Audio.play_sfx("ui_back", -6.0)
		close()


## Emits `dismissed` at most once and frees the dialog together with its dedicated
## CanvasLayer (an empty layer would otherwise linger under the parent until it is freed).
func close() -> void:
	if _closed:
		return
	_closed = true
	dismissed.emit()
	if _layer != null and is_instance_valid(_layer):
		_layer.queue_free()
	elif is_instance_valid(self):
		queue_free()
