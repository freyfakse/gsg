class_name OrbitScreen
extends SpaceScreen
## A battle for the orbit of a threatened world, played out ship by ship, with
## its toll at the end. The ships are where the campaign put them, so there is
## nothing to set up: it begins at once.

signal closed

var state: GameState
var orbit: OrbitBattle

var _return_button: Button
var _resolved := false


## Call before adding the screen to the tree.
func setup(game_state: GameState, new_orbit: OrbitBattle) -> void:
	state = game_state
	orbit = new_orbit


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	super()
	_set_battle(orbit.battle)
	if not battle.batteries.is_empty():
		_log.append_text("[i]The Levy's guns on %s fire at the end of each of your turns.[/i]\n" % orbit.world.name)
	for squadron in orbit.squadrons:
		_log.append_text("[i]The %s fights beside you, under your command.[/i]\n" % squadron.name)
	battle.start()


# --- Layout ------------------------------------------------------------------

func _make_view() -> SpaceView:
	var view := super()
	view.world = orbit.world
	return view


func _build_left() -> Control:
	var panel := _panel(330)
	var box := VBoxContainer.new()
	panel.add_child(box)
	box.add_child(UiKit.label("Over %s" % orbit.world.name, "Title", true))
	box.add_child(UiKit.tinted(orbit.world.threat_label(), SectorMap.THREAT_COLOURS[orbit.world.threat_kind]))
	box.add_child(_build_play_box())
	_enemy_ai.visible = false  # always on in the campaign
	_play_box.add_child(UiKit.label("To retreat, take a ship to the marked edge on the left. From there it can leave the battle if it hasn't fired.", "Dim", true))
	_return_button = _button("Return to the campaign", func(): closed.emit(), "PrimaryButton")
	_return_button.visible = false
	box.add_child(_return_button)
	return panel


## Adds the way out to what the selected ship can do.
func _show_boarding() -> void:
	super()
	var s := _view.selected
	if s and battle.can_leave(s) and not _ai_controls(s.team):
		var b := _button("Leave the battle", _leave.bind(s))
		b.tooltip_text = "The ship is safe, but can't come back. If the enemy keeps the orbit, it falls back to another world."
		_board_box.add_child(b)


func _leave(s: SpaceShip) -> void:
	if battle.leave(s):
		_select(null)


func _notes_on(s: SpaceShip) -> String:
	if s.team == Battle.TEAM_ENEMY and s.can_be_boarded() and s.can_be_taken():
		return "Bounty if captured: %d credits\n" % battle.data.bounty(s.type_id)
	return ""


# --- Aftermath ---------------------------------------------------------------

func _refresh() -> void:
	_refresh_play()
	if _shown_winner() != "" and not _resolved and _boarding == null:
		_resolve()


## Carries the result back to the campaign, once.
func _resolve() -> void:
	_resolved = true
	_stop_ai()
	_view.clear_selection()
	var r := state.resolve_orbit(orbit)
	_play_box.visible = false
	_return_button.visible = true
	var lines := result_lines(orbit.world, r)
	_hint.text = lines[0]
	_log.append_text("\n[b]%s[/b]\n%s\n" % ["Victory" if r["victory"] else "Driven off", "\n".join(lines)])


## What a battle in orbit brought and cost, the outcome first.
static func result_lines(world: World, r: Dictionary) -> Array[String]:
	var out: Array[String] = ["The orbit of %s is clear. Your cohorts can land." % world.name if r["victory"] \
		else "The enemy still holds the orbit of %s%s." % [world.name, ": %s" % world.fleet_text()]]
	if r["refuge"] != "":
		out.append("Your ships fall back to %s." % r["refuge"])
	for ship_name in r["lost"]:
		out.append("The %s is lost." % ship_name)
	if not r["navy_lost"].is_empty():
		out.append("The Navy loses the %s." % " and the ".join(r["navy_lost"]))
	if r["perished"] + r["landed"] > 0:
		out.append("%d warriors died aboard. %d reached the world below." % [r["perished"], r["landed"]])
	if r["dead"] + r["wounded"] > 0:
		out.append("Boarders: %d dead, %d wounded, %d Vael cultures recovered." % [r["dead"], r["wounded"], r["recovered"]])
	if r["prizes"] > 0:
		out.append("%s handed over to the Navy for a bounty of %d credits." % ["1 captured ship is" if r["prizes"] == 1 else "%d captured ships are" % r["prizes"], r["bounty"]])
	return out
