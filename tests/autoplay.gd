extends Node
## Deterministic balance gate: a scripted "competent player" plays every mission at a fixed
## simulation step and each difficulty has an explicit, auditable pass criterion.
##
## Determinism — no wall-clock time decides an outcome:
##   * `--fixed-fps 480` (tools/test.sh) makes every frame advance a constant 1/480 s and the
##     RNG is seeded once, so a run is a pure function of the content + this script.
##   * `Engine.time_scale = TIME_SCALE` fast-forwards the simulation (frame delta = 1/30 s at
##     480 fixed fps, inside the game's 0.1 s delta clamp): the same number of simulated
##     seconds costs 16x fewer frames than real-time play, with no change to the rules.
##   * Every level gets a simulation-time horizon (`CAMPAIGN_HORIZON` / `ENDLESS_HORIZON`
##     seconds of game time). Running past it is `TIMEOUT`, and `TIMEOUT` FAILS — it is never
##     treated as "not defeated, so fine".
##   * A wall-clock watchdog (`WATCHDOG_LEVEL` / `WATCHDOG_TOTAL`) is only a crash guard for a
##     hung machine. If it fires the run is aborted as an infrastructure error (`ABORTED`),
##     never reported as a game result.
##
## Pass criteria (one row per mission in the summary table):
##   * Easy and Normal — every campaign mission must be CLEARED (all 15 waves, lives > 0);
##     Endless must reach `ENDLESS_TARGET_WAVES` cleared waves alive.
##   * Hard — every mission must reach `HARD_TARGET_WAVES` cleared waves alive ("endgame");
##     being defeated earlier is a FAIL.
##   * DEFEAT, TIMEOUT and ABORTED fail at every difficulty.
##
## The scripted player: builds the 16-tower plan in `BUILD_ORDER` (saving up for the next
## tower, no cheaper substitutes), spends only surplus gold on upgrades (keeping enough for the
## next planned tower + 40), installs the first module of max-level towers, puts rails on
## "strongest", bombs the densest enemy cluster with Airstrike, Overclocks with 6+ enemies on
## screen, and calls the next wave early only when it has less than 60 gold (nothing to save).
##
## Run with:  godot --headless --fixed-fps 480 --path . res://tests/autoplay.tscn -- --difficulty=1
## Optional debug args: --time-scale=<n>, --horizon=<sim seconds>.

const FIXED_FPS := 480.0
## 480 / 16 = 30 simulation steps per second (1/30 s per frame): fine enough to behave like
## 60 fps play, coarse enough to keep the whole suite short, far below Balance.MAX_DELTA.
const TIME_SCALE := 16
const ACTION_STEP := 2.0            ## simulation seconds between scripted decisions
const SEED_VALUE := 0x5EED
const CAMPAIGN_HORIZON := 1000.0    ## sim seconds allowed for a 15-wave campaign mission
const ENDLESS_HORIZON := 700.0      ## sim seconds allowed to reach the Endless target
const ENDLESS_TARGET_WAVES := 10    ## Endless: waves that must be cleared alive
const HARD_TARGET_WAVES := 12       ## Hard: waves that must be cleared alive ("endgame")
## Wall-clock crash guards only (seconds): they abort as an infrastructure error and never
## produce a CLEARED / TARGET / DEFEAT / TIMEOUT game result.
const WATCHDOG_LEVEL := 300.0
const WATCHDOG_TOTAL := 1800.0

const MAX_TOWERS := 16

## The scripted player's 16-tower plan, in build order: a mixed board (pulse for cheap DPS,
## cannon/frost/arc for packs, rails for armour and bosses). It saves up for the next tower on
## this list instead of substituting a cheaper one, so the composition is actually reached.
const BUILD_ORDER: Array[String] = ["pulse", "pulse", "cannon", "pulse", "frost", "arc", "cannon",
	"rail", "arc", "pulse", "cannon", "rail", "arc", "cannon", "rail", "rail"]

var _failures: Array[String] = []
var _rows: Array[String] = []
var _difficulty := int(Balance.Difficulty.NORMAL)
var _time_scale := TIME_SCALE
var _horizon_override := -1.0
var _sim_clock := 0.0           ## simulation seconds elapsed in the current level
var _total_sim := 0.0
var _passed_count := 0
var _started_ms := 0


## Scaled frame delta accumulates here: simulation time, independent of how fast the machine is.
func _process(delta: float) -> void:
	_sim_clock += delta


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--difficulty="):
			_difficulty = int(arg.get_slice("=", 1))
		elif arg.begins_with("--time-scale="):
			_time_scale = maxi(1, int(arg.get_slice("=", 1)))
		elif arg.begins_with("--horizon="):
			_horizon_override = float(arg.get_slice("=", 1))
	_difficulty = clampi(_difficulty, 0, Balance.DIFFICULTY_ORDER.size() - 1)
	# A fixed RNG sequence makes enemy lane offsets, FX and any random rolls reproducible.
	seed(SEED_VALUE)
	var saved_profile := _snapshot_profile()
	_started_ms = Time.get_ticks_msec()

	print("\n=== Bulwark autoplay balance test (difficulty %d: %s) ===" % [
		_difficulty, _diff_label()])
	print("  step 1/%d s | time_scale %d | horizon %.0f s (campaign) / %.0f s (endless) | seed 0x%X" % [
		int(round(float(FIXED_FPS) / float(_time_scale))), _time_scale, _campaign_horizon(),
		ENDLESS_HORIZON, SEED_VALUE])
	print("  criteria: Easy/Normal = clear every campaign mission + Endless wave %d | Hard = clear %d waves alive per mission" % [
		ENDLESS_TARGET_WAVES, HARD_TARGET_WAVES])

	App.set_setting("tutorial_seen", true)
	App.set_setting("difficulty", _difficulty)
	for index in range(GameData.level_count()):
		await _play(index)
	Engine.time_scale = 1.0
	_restore_profile(saved_profile)
	_print_summary()

	if _failures.is_empty():
		print("\nAUTOPLAY PASSED")
		get_tree().quit(0)
	else:
		for failure in _failures:
			printerr("FAIL: %s" % failure)
		printerr("\nAUTOPLAY FAILED (%d)" % _failures.size())
		get_tree().quit(1)


func _diff_label() -> String:
	return Loc.t("difficulty.%s" % ["easy", "normal", "hard"][_difficulty])


func _campaign_horizon() -> float:
	return _horizon_override if _horizon_override > 0.0 else CAMPAIGN_HORIZON


# --- Profile isolation -------------------------------------------------------------------------

func _snapshot_profile() -> Dictionary:
	return {"settings": App.settings.to_dict(), "progress": App.progress.duplicate(true)}


## The harness drives the real `App.record_result()` path (victories / defeats are recorded),
## so the developer's profile is put back afterwards, exactly like the core tests do.
func _restore_profile(saved: Dictionary) -> void:
	if App._save_timer != null:
		App._save_timer.stop()
	App.settings = SettingsModel.new(saved["settings"])
	App.progress = (saved["progress"] as Dictionary).duplicate(true)
	var stored: Variant = App.progress.get("achievements", [])
	App.achievements().load_stored(stored if stored is Array else [])
	App._apply_all_settings()
	App._flush_save()


# --- Playing one mission -----------------------------------------------------------------------

func _play(index: int) -> void:
	var level := GameData.level(index)
	var level_name := Loc.t(String(level.get("name_key", "")))
	var waves_total := WavePlan.wave_count(level)
	var endless := WavePlan.is_endless(level)
	var target_waves := waves_total
	if endless:
		target_waves = ENDLESS_TARGET_WAVES
	elif _difficulty >= Balance.Difficulty.HARD:
		target_waves = mini(HARD_TARGET_WAVES, waves_total)
	var horizon := (ENDLESS_HORIZON if endless else _campaign_horizon())
	if _horizon_override > 0.0:
		horizon = _horizon_override
	var target_text := ("clear all %d waves" % waves_total) if (not endless and target_waves >= waves_total) \
		else ("clear %d waves alive" % target_waves)
	print("\n--- mission %d: %s (%s) | target: %s ---" % [
		index + 1, level_name, ("endless" if endless else "campaign"), target_text])

	App.pending_level = index
	App.set_paused(false)
	Engine.time_scale = float(_time_scale)
	_sim_clock = 0.0
	var scene: PackedScene = load("res://scenes/game.tscn")
	var game := scene.instantiate() as GameScreen
	add_child(game)
	# Wait for the level to finish initialising: poll frames, not wall-clock time.
	var init_tries := 0
	while not game.is_initialised() and init_tries < 600:
		await get_tree().process_frame
		init_tries += 1
	if not game.is_initialised():
		_record(index, "ABORTED", {}, waves_total, target_waves, 0.0, 0, 0, endless, "")
		await _finish_level(game)
		return

	var candidates := _rank_cells(game)
	var built := 0
	var upgrades := 0
	var modules := 0
	var last_wave := -1
	var outcome := ""
	var level_started_ms := Time.get_ticks_msec()
	# The action timer runs on unscaled time: ACTION_STEP simulation seconds are
	# ACTION_STEP / time_scale unscaled seconds (60 frames at 480 fixed fps with 16x).
	var wait_seconds := ACTION_STEP / float(_time_scale)

	while true:
		var snap: Dictionary = game.snapshot()
		var wave := int(snap["wave"])
		var lives := int(snap["lives"])
		if wave != last_wave:
			last_wave = wave
			print("    wave %d: lives %d, gold %d, towers %d, sim %.0fs" % [
				wave, lives, int(snap["gold"]), int(snap["towers"]), _sim_clock])

		# --- outcome checks (simulation state first; wall-clock is only a crash guard) -------
		if lives <= 0:
			outcome = "DEFEAT"
			break
		if not endless and bool(snap["finished"]) and wave >= waves_total:
			outcome = "CLEARED"
			break
		if wave >= target_waves:
			outcome = "TARGET"
			break
		if _sim_clock >= horizon:
			outcome = "TIMEOUT"
			break
		if Time.get_ticks_msec() - level_started_ms > WATCHDOG_LEVEL * 1000.0 \
				or Time.get_ticks_msec() - _started_ms > WATCHDOG_TOTAL * 1000.0:
			outcome = "ABORTED"
			break

		# --- 1. Build in plan order, saving up for the next tower on BUILD_ORDER (no cheaper
		#        substitute: falling back to a pulse whenever a cannon was unaffordable left the
		#        script with sixteen pulse towers and never a frost/arc/rail).
		var gold_now := int(snap["gold"])
		var want := ""
		if built < MAX_TOWERS:
			want = BUILD_ORDER[mini(built, BUILD_ORDER.size() - 1)]
		if want != "" and not candidates.is_empty() \
				and gold_now >= int(GameData.tower(want).get("cost", 999)):
			var cell: Vector2i = candidates.pop_front()
			if game.place_tower(want, cell) == "":
				built += 1

		# --- 2. Spend surplus on upgrades: never dip into the gold reserved for the next
		#        planned tower plus a 40 gold buffer (once all 16 towers stand, everything is
		#        surplus, which is why the "tall beats wide" phase starts after the board is set).
		var reserve := 40
		if want != "":
			reserve += int(GameData.tower(want).get("cost", 0))
		for tower in game.towers_in_play():
			if tower.can_upgrade() and game.gold >= tower.upgrade_cost() + reserve:
				if game.upgrade_tower(tower) == "":
					upgrades += 1
				break

		# --- 3. Offer max-level modules once gold is comfortable. -----------------------------
		for tower in game.towers_in_play():
			if not tower.available_modules().is_empty() and game.gold > 220:
				var module_id := String(tower.available_modules().keys()[0])
				if game.install_module(tower, module_id) == "":
					modules += 1
				break

		# --- 3b. Rails are the single-target answer: put them on "strongest" (the design doc's
		#         advice for a Rail facing a Colossus) instead of the default "first". This is
		#         the only targeting change the script makes.
		for tower in game.towers_in_play():
			if tower.tower_id == "rail" and tower.targeting_mode != Targeting.Mode.STRONGEST:
				tower.targeting_mode = Targeting.Mode.STRONGEST

		# --- 4. Use abilities: bomb the densest cluster, overclock while a wave is running. ----
		if game.ability_ready("overclock") and int(snap["enemies"]) >= 6:
			game.cast_ability("overclock")
		if game.ability_ready("airstrike"):
			var target := _best_airstrike_point(game)
			if target != Vector2.INF:
				game.cast_ability("airstrike", target)

		# --- 5. Call the next wave early only when there is nothing useful left to buy;
		#        otherwise let the countdown run (a player banking for an upgrade does the same).
		if int(snap["gold"]) < 60:
			game._on_call_wave()

		await get_tree().create_timer(wait_seconds, true, false, true).timeout

	var final: Dictionary = game.snapshot()
	var sim_used := _sim_clock
	_record(index, outcome, final, waves_total, target_waves, sim_used, upgrades, modules, endless,
		_tower_mix(game))
	await _finish_level(game)


## Compact composition for the audit table, e.g. "pu5 ca3 fr1 ar2 ra2".
func _tower_mix(game: GameScreen) -> String:
	var counts := {}
	for tower in game.towers_in_play():
		counts[tower.tower_id] = int(counts.get(tower.tower_id, 0)) + 1
	var parts: Array[String] = []
	for id in GameData.tower_ids():
		if counts.has(id):
			parts.append("%s%d" % [String(id).substr(0, 2), int(counts[id])])
	return " ".join(parts)


func _finish_level(game: GameScreen) -> void:
	# A finished run pauses the tree and resets time_scale in `_show_result`; undo both before
	# the next mission (the harness node itself is pausable, so unpausing first matters).
	App.set_paused(false)
	Engine.time_scale = 1.0
	game.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func _record(index: int, outcome: String, snap: Dictionary, waves_total: int, target_waves: int,
		sim_used: float, upgrades: int, modules: int, endless: bool, mix: String) -> void:
	var wave := int(snap.get("wave", 0))
	var lives := int(snap.get("lives", 0))
	var lives_max := int(snap.get("lives_max", 0))
	var towers := int(snap.get("towers", 0))
	var passed := outcome == "CLEARED" or outcome == "TARGET"
	var wave_text := ("%d cleared" % wave) if endless else ("%d/%d" % [wave, waves_total])
	_rows.append("%-4d %-9s %-8s %-13s %7s %7s %7d %8d %7d  %-22s %s" % [
		index + 1, _diff_label(), outcome, wave_text, "%d/%d" % [lives, lives_max],
		("%.0f" % sim_used) + "s", towers, upgrades, modules, mix, ("PASS" if passed else "FAIL")])
	_total_sim += sim_used
	if passed:
		_passed_count += 1
		return
	match outcome:
		"DEFEAT":
			_failures.append("mission %d (%s) DEFEATED at wave %d/%d on %s" % [
				index + 1, Loc.t(String(GameData.level(index).get("name_key", ""))), wave,
				waves_total, _diff_label()])
		"TIMEOUT":
			_failures.append("mission %d (%s) TIMED OUT after %.0f sim s at wave %d/%d (target wave %d) on %s" % [
				index + 1, Loc.t(String(GameData.level(index).get("name_key", ""))), sim_used,
				wave, waves_total, target_waves, _diff_label()])
		_:
			_failures.append("mission %d (%s) ABORTED (%s) on %s — harness/watchdog error, not a game result" % [
				index + 1, Loc.t(String(GameData.level(index).get("name_key", ""))), outcome,
				_diff_label()])


func _print_summary() -> void:
	var total := GameData.level_count()
	print("\n=== autoplay summary — difficulty %s: %d/%d missions passed, %.0f sim s simulated in %.1f s wall ===" % [
		_diff_label(), _passed_count, total, _total_sim, float(Time.get_ticks_msec() - _started_ms) / 1000.0])
	print("  %-4s %-9s %-8s %-13s %7s %7s %7s %8s %7s  %-22s %s" % [
		"miss", "diff", "result", "waves", "lives", "sim", "towers", "upgrades", "modules", "towers by kind", "grade"])
	for row in _rows:
		print("  " + row)


# --- Scripted player helpers -------------------------------------------------------------------

## Greedy: find the point on the route with the most enemies around it, if it is worth bombing.
## Returns a board-local position, which is the space `GameScreen.cast_ability` expects.
func _best_airstrike_point(game: GameScreen) -> Vector2:
	var best := Vector2.INF
	var best_count := 2
	for enemy in game.get_enemies():
		if not is_instance_valid(enemy) or not enemy.alive:
			continue
		var count := 0
		for other in game.get_enemies():
			if is_instance_valid(other) and other.alive \
				and enemy.global_position.distance_to(other.global_position) <= 2.0 * 64.0:
				count += 1
		if count > best_count:
			best_count = count
			best = game._board_root.to_local(enemy.global_position)
	return best


## Ranks buildable cells by how much of the route they cover, ignoring cells next to towers.
func _rank_cells(game: GameScreen) -> Array[Vector2i]:
	var path := game.ground_path
	var samples := 48
	var scored: Array[Dictionary] = []
	for y in range(game.grid.rows):
		for x in range(game.grid.cols):
			var cell := Vector2i(x, y)
			if game.grid.kind_at(cell) != BuildGrid.CellKind.BUILDABLE:
				continue
			var center := game.grid.center_of(cell)
			var covered := 0
			for i in range(samples + 1):
				var point := path.position_at(path.total_length * float(i) / float(samples))
				if center.distance_to(point) <= 2.4 * game.grid.cell_size:
					covered += 1
			if covered == 0:
				continue
			scored.append({"cell": cell, "score": covered, "pos": center})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["score"]) > float(b["score"]))
	var out: Array[Vector2i] = []
	for entry in scored:
		out.append(entry["cell"])
	return out
