class_name Markers
extends RefCounted
## Rules for the "High-contrast markers" accessibility setting (`colorblind_mode`).
##
## When the setting is on, every state that the UI normally carries with colour or a subtle
## lightness difference also gets a shape or pattern cue: enemy classes and statuses, the
## health-bar fill, tower level pips, tower selection and the legal/illegal placement hover.
## This file is the single source of truth for *which* cues appear (pure data in → data out,
## no scene tree, no autoload), so the rules are unit-tested here and the renderers
## (`enemy.gd`, `tower.gd`, `board.gd`, `tower_panel.gd`, `build_button.gd`) only draw what
## these helpers return. Each renderer reads the setting through `App.get_setting()` and
## re-queues its redraw when `App.settings_changed` fires, so the toggle is live.

# --- Enemy cues (drawn as small white-on-ink badges under the unit) ---------------------------
const AIR := "air"                ## airborne: up triangle
const ARMOURED := "armoured"      ## armour > 0: diamond
const HEALER := "healer"          ## projects a heal aura: plus
const BOSS := "boss"              ## boss / splits on death: double chevron
const SLOWED := "slowed"          ## slow effect active: snowflake
const BURNING := "burning"        ## damage-over-time active: flame
const MARKED := "marked"          ## marked target (+damage taken): crosshair

# --- Board hover cues ---------------------------------------------------------------------
const CUE_CHECK := "check"
const CUE_CROSS := "cross"

# --- Style ids returned by the shape helpers ------------------------------------------------
const STYLE_CONTRAST := "contrast"
const STYLE_RAMP := "ramp"
const STYLE_DANGER := "danger"
const STYLE_SOLID := "solid"
const STYLE_DIM := "dim"
const STYLE_FILLED_BAR := "filled_bar"
const STYLE_HOLLOW_RING := "hollow_ring"
const STYLE_SELECTION_BRACKETS := "brackets"
const STYLE_SELECTION_RING := "ring"
const STYLE_SELECTED_BADGE := "badge"


## Ordered cue ids for one enemy: class cues first (what it is), then live status cues (what
## is happening to it). Empty when the setting is off, or for a plain enemy with no status,
## so callers can simply branch on `cues.is_empty()`.
static func enemy_markers(def: Dictionary, slowed: bool, burning: bool, marked: bool,
		enabled: bool = true) -> Array[String]:
	var cues: Array[String] = []
	if not enabled:
		return cues
	if bool(def.get("is_air", false)):
		cues.append(AIR)
	if float(def.get("armor", 0.0)) > 0.0:
		cues.append(ARMOURED)
	var heal: Variant = def.get("heal", {})
	if heal is Dictionary and float((heal as Dictionary).get("rate", 0.0)) > 0.0:
		cues.append(HEALER)
	var split: Variant = def.get("split", {})
	if String(def.get("_id", "")) == "boss" or (split is Dictionary and not (split as Dictionary).is_empty()):
		cues.append(BOSS)
	if slowed:
		cues.append(SLOWED)
	if burning:
		cues.append(BURNING)
	if marked:
		cues.append(MARKED)
	return cues


## Hover / tap feedback on the board: a tick for a legal cell, a cross for an illegal one.
static func placement_cue(valid: bool, enabled: bool = true) -> String:
	if not enabled:
		return ""
	return CUE_CHECK if valid else CUE_CROSS


## Enemy health bar. Off: the teal → amber → coral ramp. On: a single high-contrast fill
## (white on ink, with threshold notches) so remaining HP is read from length alone.
static func hp_bar_style(low_ratio: bool, enabled: bool) -> String:
	if enabled:
		return STYLE_CONTRAST
	return STYLE_DANGER if low_ratio else STYLE_RAMP


## Tower level pips. Off: gold dot vs dim dot. On: solid bar vs hollow ring.
static func pip_style(filled: bool, enabled: bool) -> String:
	if not enabled:
		return STYLE_SOLID if filled else STYLE_DIM
	return STYLE_FILLED_BAR if filled else STYLE_HOLLOW_RING


## Selected tower. Off: the accent ring + inner circle. On: corner brackets around the cell.
static func selection_style(enabled: bool) -> String:
	return STYLE_SELECTION_BRACKETS if enabled else STYLE_SELECTION_RING


## Selected card in the build bar. Off: accent tint + 2 px border. On: also a check badge.
static func selected_badge_visible(selected: bool, enabled: bool) -> bool:
	return selected and enabled
