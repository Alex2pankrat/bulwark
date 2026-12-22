class_name ResultCard
extends RefCounted
## Builds the end-of-run results modal (victory / defeat) and opens it on the Overlay layer.
##
## Presentation only: `GameScreen` decides the numbers and passes callbacks for the actions,
## so the level controller keeps the state machine and this keeps the labels, stat rows and
## buttons. Safe to call with any state — retry is always offered, Next only when `on_next`
## is a valid Callable, and the first button takes focus when the dialog opens.


## `info` keys: won (bool), level_name (String), stars (int), wave_text (String),
## lives_text (String), gold_earned (int), best_hint (bool).
## `on_next` is a Callable or null; `on_retry` / `on_menu` are Callables.
static func open(parent: Node, info: Dictionary, on_next: Variant, on_retry: Callable,
		on_menu: Callable) -> Overlay:
	var won := bool(info.get("won", false))
	var overlay := Overlay.open(parent, Loc.t("game.victory") if won else Loc.t("game.defeat"),
		String(info.get("level_name", "")))
	overlay.show_stars(int(info.get("stars", 0)))
	overlay.add_row("wave", Loc.t("game.wave_reached"), String(info.get("wave_text", "")),
		Palette.ACCENT)
	overlay.add_row("heart", Loc.t("game.lives_left"), String(info.get("lives_text", "")),
		Palette.DANGER)
	overlay.add_row("coin", Loc.t("game.gold_earned"), str(int(info.get("gold_earned", 0))),
		Palette.GOLD)
	if bool(info.get("best_hint", false)):
		overlay.add_row("star", Loc.t("result.stars_earned"), Loc.t("result.unlocked"),
			Palette.GOLD)
	if on_next is Callable and (on_next as Callable).is_valid():
		overlay.add_button(Loc.t("result.next"), "PrimaryButton", on_next)
	overlay.add_button(Loc.t("result.retry"), "" if won else "PrimaryButton", on_retry)
	overlay.add_button(Loc.t("result.menu"), "GhostButton", on_menu)
	overlay.focus_default()
	return overlay
