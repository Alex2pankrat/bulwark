class_name ModuleMenu
extends RefCounted
## Modal "Choose a module" dialog for a max-level tower that has no module yet.
##
## The two modules are a permanent, mutually exclusive choice with long descriptions, so the
## options get a deliberate modal (name · cost + full description, focus on the first
## affordable option, Cancel / Esc / backdrop tap dismisses) instead of inline buttons that
## overflowed the side column. Pure presentation: the module ids and prices come from
## `Tower.available_modules()`; installing is the caller's job through `on_chosen`.


## Builds and shows the dialog under `parent` (on the Overlay CanvasLayer) and returns the
## Overlay, or null when the tower has no module on offer.
##   on_chosen(module_id: String) — an option was picked (the dialog is already closing).
##   on_closed()                  — the dialog went away for any reason (Cancel, Esc, pick).
static func open(parent: Node, tower: Tower, gold: int, on_chosen: Callable,
		on_closed: Callable) -> Overlay:
	var options := tower.available_modules()
	if options.is_empty():
		return null
	var overlay := Overlay.open(parent, Loc.t("tower.choose_module"),
		Loc.t(String(tower.def.get("name_key", ""))))
	var compact := UIKit.is_compact()
	var first_choice: Button = null
	for module_id in options.keys():
		var module_def: Dictionary = options[module_id]
		var cost := int(module_def.get("cost", 0))
		var choice := UIKit.button("%s  ·  %d\n%s" % [
			Loc.t(String(module_def.get("name_key", ""))), cost,
			Loc.t(String(module_def.get("desc_key", ""))),
		], "", Callable())
		choice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		choice.alignment = HORIZONTAL_ALIGNMENT_LEFT
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.custom_minimum_size.y = 80.0 if compact else 68.0
		choice.disabled = gold < cost
		var id := String(module_id)
		choice.pressed.connect(func() -> void:
			overlay.close()
			on_chosen.call(id))
		overlay.add_option(choice)
		if first_choice == null and not choice.disabled:
			first_choice = choice
	overlay.add_button(Loc.t("common.cancel"), "GhostButton", func() -> void: overlay.close())
	overlay.dismissible = true
	overlay.dismissed.connect(func() -> void: on_closed.call())
	overlay.focus_default()
	if first_choice != null:
		first_choice.grab_focus.call_deferred()
	return overlay
