class_name Palette
extends RefCounted
## Central colour palette.
##
## The design language is "flat, minimal, high contrast": one cool ink family for surfaces
## (deep charcoal with a blue undertone), one warm accent for currency (gold), one cool accent
## for interaction (teal) and one coral for danger. Terrain colours are derived from the
## Kenney "Tower Defense (top-down)" CC0 pack so the board and the sprites share one palette.
##
## Contrast contract (WCAG 2.1 AA, 4.5:1 for normal text): TEXT, TEXT_MUTED, TEXT_DIM, ACCENT,
## GOLD and DANGER all clear 4.5:1 on every surface token below — including SURFACE_HI, which
## is what the dimmest captions sit on inside raised rows and chips. ON_ACCENT is the only text
## colour allowed on ACCENT / GOLD / DANGER fills (~7:1 or better).
##
## Colour is never the only carrier of meaning (accessibility): every state that uses colour
## here is also encoded by shape, icon, label or text.

# --- Surfaces -------------------------------------------------------------------------------
const BG := Color("0e1217")          ## App background, behind everything.
const BG_DEEP := Color("080b0f")     ## Deepest well: board mat, sprite wells.
const BOARD_BG := Color("0a0e12")    ## The mat around the board.
const SURFACE := Color("161c23")     ## Panels, cards.
const SURFACE_ALT := Color("1f2731") ## Raised rows, inputs, buttons at rest.
const SURFACE_HI := Color("2a3541")  ## Hover / pressed surfaces.
const LINE := Color("2b3743")        ## Hairlines, card borders, separators.
const LINE_HI := Color("3d4b5a")     ## Hover borders, emphasised strokes.

# --- Text -----------------------------------------------------------------------------------
const TEXT := Color("f1f5f8")
const TEXT_MUTED := Color("a3b3c0")  ## 7.0:1 on SURFACE_ALT, 5.8:1 on SURFACE_HI.
const TEXT_DIM := Color("8fa0ae")    ## 5.6:1 on SURFACE_ALT, 4.6:1 on SURFACE_HI (WCAG AA).
const ON_ACCENT := Color("06120f")   ## Text/glyphs placed on ACCENT, GOLD or DANGER fills.

# --- Accents --------------------------------------------------------------------------------
const ACCENT := Color("2dd4bf")      ## Interaction: highlights, selected, focus.
const ACCENT_DARK := Color("14a394") ## Pressed accent fills.
const GOLD := Color("f5b942")        ## Currency, stars, primary stat.
const DANGER := Color("ff6f61")      ## Damage, invalid placement, leaks, destructive actions.
const FROST := Color("6fc3e8")       ## Slow / frost element.
const ARC := Color("b18cff")         ## Chain lightning element.
const HEAL := Color("57d68d")        ## Support / healing.
const WARN := Color("ffd166")

# --- Terrain (derived from the Kenney TD pack values) ---------------------------------------
const CELL_BUILDABLE := Color("eadfc6")      ## Cream ground: build here.
const CELL_BUILDABLE_ALT := Color("e3d7bc")  ## Checker partner: gives the lawn depth.
const CELL_BUILDABLE_LINE := Color("d3c5a4")  ## Kept as the explicit grid-line token.
const TILE_GROUT := Color("c7b998")          ## Soft grout showing between tiles.
const CELL_PATH := Color("7b969c")           ## Slate road tile.
const CELL_PATH_LINE := Color("647e86")      ## Road edge / centre stroke.
const CELL_PATH_HI := Color("8fa9ad")        ## Lit centre band of the road.
const CELL_BLOCKED := Color("52b688")        ## Grass: occupied by scenery.
const CELL_BLOCKED_TILE := Color("4aab7f")   ## Alternate grass tile.
const PATH_CENTER := Color("eadfc6")         ## Dashed centre line (cream on slate).

# --- Utility --------------------------------------------------------------------------------

static func with_alpha(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, a)


## Darken or lighten a colour by `amount` (-1..1) without touching alpha.
static func shade(c: Color, amount: float) -> Color:
	if amount >= 0.0:
		return c.lightened(amount)
	return c.darkened(-amount)


## Element accent used by towers, projectiles, abilities and status effects.
static func element_color(element: String) -> Color:
	match element:
		"explosive": return GOLD
		"frost": return FROST
		"arc": return ARC
		"energy": return ACCENT
		"heal": return HEAL
		_: return TEXT_MUTED


## Relative luminance (WCAG 2.x) of an sRGB colour.
static func luminance(c: Color) -> float:
	var channels := [c.r, c.g, c.b]
	var total := 0.0
	var weights := [0.2126, 0.7152, 0.0722]
	for i in range(3):
		var v: float = channels[i]
		var lin := v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)
		total += lin * float(weights[i])
	return total


## WCAG contrast ratio between two colours (1..21).
static func contrast(a: Color, b: Color) -> float:
	var la := luminance(a)
	var lb := luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)
