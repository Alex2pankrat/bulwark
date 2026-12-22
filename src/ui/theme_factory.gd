class_name ThemeFactory
extends RefCounted
## Builds the single Theme used by every screen.
##
## One theme, defined in code, means the whole UI rescales and recolours from one place and
## reviewers can diff styling changes instead of inspecting `.tres` resources. Type variations
## (`PrimaryButton`, `CardPanel`, `TitleLabel`, …) keep call sites declarative:
## `UIKit.button("Play", "PrimaryButton")`.
##
## Visual system (milestone 1 refresh):
##   * Ink surfaces with three clear steps — BG < SURFACE < SURFACE_ALT < SURFACE_HI — each
##     separated by a 1 px LINE border instead of shadows alone, so cards read as objects.
##   * One interaction accent (teal): filled for the primary action / selection, tinted for
##     focus, never used for decoration on secondary controls.
##   * Radius scale: 10 (chips) · 12–14 (buttons, HUD cards) · 16–18 (cards) · 22 (modals).
##   * Typography: Inter variable weights 500–800, with an "Eyebrow/Caption" style (small,
##     700 weight, tracked, dim) used for HUD captions and section labels.

const FONT_PATH := "res://assets/fonts/Inter.ttf"

const SIZES := {
	"display": 40,
	"title": 26,
	"heading": 19,
	"body": 16,
	"small": 14,
	# 12 px on a 720p-height UI renders under 4 mm of x-height on most phones; 13 keeps
	# captions readable while staying visually secondary (WCAG contrast handled in Palette).
	"tiny": 13,
	"caption": 12,
}

static var _theme: Theme
static var _fonts: Dictionary = {}


## Drops cached Theme/Font resources. Called on shutdown (and by tests) so the process exits
## with an empty resource pool instead of reporting objects still alive at exit.
static func clear_cache() -> void:
	_theme = null
	_fonts.clear()


static func get_theme() -> Theme:
	if _theme == null:
		_theme = build()
	return _theme


# --- Fonts -----------------------------------------------------------------------------------

## Inter is a variable font; `FontVariation` picks the weight (and optional glyph tracking)
## without shipping five files.
static func font(weight: int = 400, tracking: int = 0) -> Font:
	var key := "%d:%d" % [weight, tracking]
	if _fonts.has(key):
		return _fonts[key]
	var base: FontFile = load(FONT_PATH)
	if base == null:
		return ThemeDB.fallback_font
	var variation := FontVariation.new()
	variation.base_font = base
	variation.variation_opentype = {"wght": float(weight)}
	variation.variation_embolden = 0.0
	# Positive tracking opens up short uppercase captions; negative tightens big headings.
	variation.spacing_glyph = tracking
	_fonts[key] = variation
	return variation


# --- Building --------------------------------------------------------------------------------

static func build() -> Theme:
	var theme := Theme.new()
	theme.default_font = font(400)
	theme.default_font_size = SIZES["body"]

	_style_labels(theme)
	_style_buttons(theme)
	_style_panels(theme)
	_style_misc(theme)
	return theme


static func _style_labels(theme: Theme) -> void:
	theme.set_color("font_color", "Label", Palette.TEXT)
	theme.set_font("font", "Label", font(400))
	theme.set_font_size("font_size", "Label", SIZES["body"])

	_label_variation(theme, "DisplayLabel", 800, SIZES["display"], Palette.TEXT, 1)
	_label_variation(theme, "TitleLabel", 700, SIZES["title"], Palette.TEXT, 0)
	_label_variation(theme, "HeadingLabel", 700, SIZES["heading"], Palette.TEXT, 0)
	_label_variation(theme, "BodyLabel", 500, 15, Palette.TEXT, 0)
	_label_variation(theme, "SmallLabel", 500, SIZES["small"], Palette.TEXT_MUTED, 0)
	_label_variation(theme, "TinyLabel", 500, SIZES["tiny"], Palette.TEXT_DIM, 0)
	# Short uppercase captions ("LIVES", "GOLD", "PVP") — tracked and dim so the value above
	# them carries the hierarchy.
	_label_variation(theme, "CaptionLabel", 700, SIZES["caption"], Palette.TEXT_DIM, 1)
	_label_variation(theme, "EyebrowLabel", 700, SIZES["caption"], Palette.ACCENT, 2)
	_label_variation(theme, "GoldLabel", 700, SIZES["body"], Palette.GOLD, 0)
	_label_variation(theme, "DangerLabel", 700, SIZES["body"], Palette.DANGER, 0)
	_label_variation(theme, "AccentLabel", 700, SIZES["body"], Palette.ACCENT, 0)
	_label_variation(theme, "NumberLabel", 700, SIZES["title"], Palette.TEXT, 0)


static func _label_variation(theme: Theme, name: String, weight: int, size: int, color: Color,
		tracking: int = 0) -> void:
	theme.set_type_variation(name, "Label")
	theme.set_font("font", name, font(weight, tracking))
	theme.set_font_size("font_size", name, size)
	theme.set_color("font_color", name, color)


static func _style_buttons(theme: Theme) -> void:
	# Secondary (default "Button"): filled raised surface with a hairline border.
	theme.set_font("font", "Button", font(600))
	theme.set_font_size("font_size", "Button", SIZES["body"])
	theme.set_color("font_color", "Button", Palette.TEXT)
	theme.set_color("font_hover_color", "Button", Palette.TEXT)
	theme.set_color("font_pressed_color", "Button", Palette.TEXT)
	theme.set_color("font_focus_color", "Button", Palette.TEXT)
	theme.set_color("font_disabled_color", "Button", Palette.TEXT_DIM)
	_apply_button_boxes(theme, "Button", Palette.SURFACE_ALT, Palette.LINE, Palette.SURFACE_HI,
		Palette.LINE_HI, Palette.SURFACE, 12, 16, 10)

	# Primary: the single most important action on a screen. Solid accent, ink text.
	theme.set_type_variation("PrimaryButton", "Button")
	theme.set_font("font", "PrimaryButton", font(700))
	theme.set_color("font_color", "PrimaryButton", Palette.ON_ACCENT)
	theme.set_color("font_hover_color", "PrimaryButton", Palette.ON_ACCENT)
	theme.set_color("font_pressed_color", "PrimaryButton", Palette.ON_ACCENT)
	theme.set_color("font_focus_color", "PrimaryButton", Palette.ON_ACCENT)
	theme.set_color("font_disabled_color", "PrimaryButton", Palette.TEXT_DIM)
	_apply_button_boxes(theme, "PrimaryButton", Palette.ACCENT, Palette.ACCENT,
		Palette.ACCENT.lightened(0.16), Palette.ACCENT.lightened(0.24), Palette.ACCENT_DARK,
		12, 16, 10, true)
	# A disabled primary reverts to a neutral surface so it never looks "almost available".
	theme.set_stylebox("disabled", "PrimaryButton",
		_box(Palette.with_alpha(Palette.SURFACE_ALT, 0.6), 12, 1, Palette.with_alpha(Palette.LINE, 0.6), 16, 10))

	# Danger: destructive confirmations (reset progress). Solid coral, ink text.
	theme.set_type_variation("DangerButton", "Button")
	theme.set_font("font", "DangerButton", font(700))
	theme.set_color("font_color", "DangerButton", Palette.ON_ACCENT)
	theme.set_color("font_hover_color", "DangerButton", Palette.ON_ACCENT)
	theme.set_color("font_pressed_color", "DangerButton", Palette.ON_ACCENT)
	theme.set_color("font_focus_color", "DangerButton", Palette.ON_ACCENT)
	theme.set_color("font_disabled_color", "DangerButton", Palette.TEXT_DIM)
	_apply_button_boxes(theme, "DangerButton", Palette.DANGER, Palette.DANGER,
		Palette.DANGER.lightened(0.14), Palette.DANGER.lightened(0.2), Palette.DANGER.darkened(0.22),
		12, 16, 10, true)

	# Ghost: low-emphasis actions (back, cancel, tertiary menu entries). Outlined, not filled.
	theme.set_type_variation("GhostButton", "Button")
	theme.set_font("font", "GhostButton", font(600))
	theme.set_color("font_color", "GhostButton", Palette.TEXT_MUTED)
	theme.set_color("font_hover_color", "GhostButton", Palette.TEXT)
	theme.set_color("font_pressed_color", "GhostButton", Palette.TEXT)
	theme.set_color("font_focus_color", "GhostButton", Palette.TEXT)
	theme.set_color("font_disabled_color", "GhostButton", Palette.TEXT_DIM)
	_apply_button_boxes(theme, "GhostButton", Color(0, 0, 0, 0), Palette.LINE,
		Palette.SURFACE_ALT, Palette.LINE_HI, Palette.SURFACE, 12, 16, 10)

	# Chip: compact segmented options (difficulty, language, targeting, module).
	theme.set_type_variation("ChipButton", "Button")
	theme.set_font("font", "ChipButton", font(600))
	theme.set_font_size("font_size", "ChipButton", SIZES["small"])
	theme.set_color("font_color", "ChipButton", Palette.TEXT_MUTED)
	theme.set_color("font_hover_color", "ChipButton", Palette.TEXT)
	theme.set_color("font_pressed_color", "ChipButton", Palette.TEXT)
	theme.set_color("font_focus_color", "ChipButton", Palette.TEXT)
	theme.set_color("font_disabled_color", "ChipButton", Palette.TEXT_DIM)
	_apply_button_boxes(theme, "ChipButton", Palette.SURFACE_ALT, Palette.LINE, Palette.SURFACE_HI,
		Palette.LINE_HI, Palette.SURFACE, 10, 12, 9)

	# Selected chip (mutually exclusive choices): solid accent with ink text.
	theme.set_type_variation("ChipSelected", "Button")
	theme.set_font("font", "ChipSelected", font(700))
	theme.set_font_size("font_size", "ChipSelected", SIZES["small"])
	theme.set_color("font_color", "ChipSelected", Palette.ON_ACCENT)
	theme.set_color("font_hover_color", "ChipSelected", Palette.ON_ACCENT)
	theme.set_color("font_pressed_color", "ChipSelected", Palette.ON_ACCENT)
	theme.set_color("font_focus_color", "ChipSelected", Palette.ON_ACCENT)
	theme.set_color("font_disabled_color", "ChipSelected", Palette.TEXT_DIM)
	_apply_button_boxes(theme, "ChipSelected", Palette.ACCENT, Palette.ACCENT,
		Palette.ACCENT.lightened(0.14), Palette.ACCENT.lightened(0.2), Palette.ACCENT_DARK,
		10, 12, 9, true)

	# Icon button: square-ish, icon only, same border language as secondary buttons.
	theme.set_type_variation("IconButton", "Button")
	_apply_button_boxes(theme, "IconButton", Palette.SURFACE_ALT, Palette.LINE, Palette.SURFACE_HI,
		Palette.LINE_HI, Palette.SURFACE, 12, 8, 8)
	theme.set_constant("h_separation", "IconButton", 0)


## Shared button styleboxes. `on_fill` = the text sits on a saturated fill (accent/coral), so
## the focus ring is drawn in ink inside the button; otherwise it is the accent ring.
static func _apply_button_boxes(theme: Theme, type: String, bg: Color, border: Color,
		hover_bg: Color, hover_border: Color, pressed_bg: Color, radius: int = 12,
		pad_h: int = 16, pad_v: int = 10, on_fill: bool = false) -> void:
	# Ghost buttons pass a transparent fill: the same 1 px border + hover fill keeps them
	# legible as controls instead of floating text.
	theme.set_stylebox("normal", type, _box(bg, radius, 1, border, pad_h, pad_v))
	theme.set_stylebox("hover", type, _box(hover_bg, radius, 1, hover_border, pad_h, pad_v))
	theme.set_stylebox("pressed", type, _box(pressed_bg, radius, 1, pressed_bg, pad_h, pad_v))
	theme.set_stylebox("disabled", type,
		_box(Palette.with_alpha(Palette.SURFACE_ALT, 0.6), radius, 1,
			Palette.with_alpha(Palette.LINE, 0.6), pad_h, pad_v))
	var focus_color := Palette.ON_ACCENT if on_fill else Palette.ACCENT
	theme.set_stylebox("focus", type, _box(Color(0, 0, 0, 0), radius, 2, focus_color, pad_h, pad_v))
	theme.set_constant("outline_size", type, 0)


static func _style_panels(theme: Theme) -> void:
	theme.set_stylebox("panel", "PanelContainer", _box(Palette.SURFACE, 16, 1, Palette.LINE, 14, 12))

	# Cards on menu / select screens: one step above the background, hairline border, soft shadow.
	theme.set_type_variation("CardPanel", "PanelContainer")
	theme.set_stylebox("panel", "CardPanel",
		_box(Palette.SURFACE, 18, 1, Palette.LINE, 18, 16, 16))
	# Muted card for locked / disabled entries: same geometry, quieter fill and border.
	theme.set_type_variation("CardPanelMuted", "PanelContainer")
	theme.set_stylebox("panel", "CardPanelMuted",
		_box(Palette.with_alpha(Palette.SURFACE, 0.72), 18, 1, Palette.with_alpha(Palette.LINE, 0.7), 18, 16))
	# Highlighted card for the "next mission" call to action.
	theme.set_type_variation("CardPanelActive", "PanelContainer")
	theme.set_stylebox("panel", "CardPanelActive",
		_box(Palette.SURFACE, 18, 1, Palette.with_alpha(Palette.ACCENT, 0.55), 18, 16, 16))

	# HUD surfaces float over gameplay, so they get a border AND a soft shadow to separate the
	# board from the chrome without relying on heavy fills.
	theme.set_type_variation("HudPanel", "PanelContainer")
	theme.set_stylebox("panel", "HudPanel",
		_box(Palette.with_alpha(Palette.SURFACE, 0.94), 14, 1, Palette.LINE, 12, 9, 12))

	theme.set_type_variation("OverlayPanel", "PanelContainer")
	theme.set_stylebox("panel", "OverlayPanel",
		_box(Palette.SURFACE, 22, 1, Palette.LINE_HI, 24, 20, 28))

	theme.set_type_variation("InsetPanel", "PanelContainer")
	theme.set_stylebox("panel", "InsetPanel",
		_box(Palette.SURFACE_ALT, 12, 1, Palette.with_alpha(Palette.LINE, 0.75), 12, 9))

	# Settings groups: raised against both the app background (standalone screen) and the modal
	# surface (embedded in the pause overlay).
	theme.set_type_variation("SettingsCard", "PanelContainer")
	theme.set_stylebox("panel", "SettingsCard",
		_box(Palette.SURFACE_ALT, 16, 1, Palette.with_alpha(Palette.LINE_HI, 0.7), 16, 14))


static func _style_misc(theme: Theme) -> void:
	theme.set_stylebox("separator", "HSeparator",
		_box(Palette.with_alpha(Palette.LINE, 0.9), 0, 0, Color.TRANSPARENT, 0, 0))
	theme.set_constant("separation", "HSeparator", 8)
	theme.set_constant("separation", "VBoxContainer", 8)
	theme.set_constant("separation", "HBoxContainer", 8)
	theme.set_constant("separation", "GridContainer", 8)

	theme.set_stylebox("panel", "TooltipPanel",
		_box(Palette.SURFACE_HI, 10, 1, Palette.LINE_HI, 10, 8, 8))
	theme.set_font("font", "TooltipLabel", font(500))
	theme.set_font_size("font_size", "TooltipLabel", SIZES["small"])
	theme.set_color("font_color", "TooltipLabel", Palette.TEXT)

	# Slim, low-contrast scrollbars that match the surface system.
	for bar in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", bar, _box(Color(1, 1, 1, 0.03), 4, 0, Color.TRANSPARENT, 3, 3))
		theme.set_stylebox("grabber", bar, _box(Palette.SURFACE_HI, 4, 0, Color.TRANSPARENT, 4, 4))
		theme.set_stylebox("grabber_highlight", bar,
			_box(Palette.LINE_HI, 4, 0, Color.TRANSPARENT, 4, 4))
		theme.set_stylebox("grabber_pressed", bar,
			_box(Palette.ACCENT_DARK, 4, 0, Color.TRANSPARENT, 4, 4))


## StyleBoxFlat factory. `pad_h` / `pad_v` are content margins (horizontal / vertical).
static func _box(bg: Color, radius: int, border_width: int = 0,
		border_color: Color = Color.TRANSPARENT, pad_h: int = 12, pad_v: int = 8,
		shadow: int = 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.set_corner_radius_all(radius)
	box.set_border_width_all(border_width)
	box.border_color = border_color
	box.anti_aliasing = true
	if shadow > 0:
		box.shadow_size = shadow
		box.shadow_color = Color(0.0, 0.0, 0.0, 0.38)
		box.shadow_offset = Vector2(0, 5)
	if radius > 0 and border_width > 1:
		box.anti_aliasing_size = 1.0
	box.content_margin_left = pad_h
	box.content_margin_right = pad_h
	box.content_margin_top = pad_v
	box.content_margin_bottom = pad_v
	return box
