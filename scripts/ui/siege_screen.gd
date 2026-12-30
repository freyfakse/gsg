class_name SiegeScreen
extends BattleScreen
## A battle for a besieged world: first the deployment dialogue, then the
## battle itself, then its toll. The player places the Order's squads; the Levy
## garrison deploys on its own, and answers to the player once the battle begins.

signal closed

var state: GameState
var siege: Siege

var _deploy_box: VBoxContainer
var _squad_list: VBoxContainer
var _deploy_count: Label
var _begin_button: Button
var _withdraw_button: Button
var _return_button: Button
## Squad being placed, deployed or not.
var _picked: BattleUnit
var _resolved := false


## Call before adding the screen to the tree.
func setup(game_state: GameState, new_siege: Siege) -> void:
	state = game_state
	siege = new_siege


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	super()
	_set_battle(siege.battle)
	var ground := PlanetLook.ground_colours(siege.world)
	_view.set_ground_colours(ground[0], ground[1])
	siege.deploy_all()
	_log.append_text("[i]Your cohorts have reached %s. Deploy them before the battle begins.[/i]\n" % siege.world.name)


# --- Layout ------------------------------------------------------------------

func _build_left() -> Control:
	var panel := _panel(330)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)

	var title := Label.new()
	title.text = "Siege of %s" % siege.world.name
	title.theme_type_variation = "Title"
	box.add_child(title)
	var about := Label.new()
	about.text = siege.world.threat_label()
	about.theme_type_variation = "Dim"
	about.add_theme_color_override("font_color", SectorMap.THREAT_COLOURS[siege.world.threat_kind])
	box.add_child(about)

	_deploy_box = VBoxContainer.new()
	_deploy_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_deploy_box.add_theme_constant_override("separation", 6)
	box.add_child(_deploy_box)
	_deploy_count = _heading("")
	_deploy_box.add_child(_deploy_count)
	var row := HBoxContainer.new()
	_deploy_box.add_child(row)
	for b in [_button("Deploy all", siege.deploy_all), _button("Hold all back", siege.hold_back_all)]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_deploy_box.add_child(scroll)
	_squad_list = VBoxContainer.new()
	_squad_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_squad_list)
	var levy := Label.new()
	levy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	levy.theme_type_variation = "Dim"
	levy.text = "The Levy garrison is already deployed. You command it too once the battle begins." if _levy_present() \
		else "There is no Levy garrison here."
	_deploy_box.add_child(levy)
	_begin_button = _button("Begin battle", _begin)
	_begin_button.theme_type_variation = "PrimaryButton"
	_deploy_box.add_child(_begin_button)
	var decline := _button("Not now", _decline)
	decline.tooltip_text = "Fight later from the world's card. The siege goes on."
	_deploy_box.add_child(decline)

	box.add_child(_build_play_box())
	_enemy_ai.visible = false  # always on in the campaign
	_withdraw_button = _button("Withdraw", _resolve)
	_withdraw_button.tooltip_text = "Give up the field. The siege goes on, weakened by the enemy's losses."
	_play_box.add_child(_withdraw_button)
	_return_button = _button("Return to the campaign", func(): closed.emit())
	_return_button.theme_type_variation = "PrimaryButton"
	_return_button.visible = false
	box.add_child(_return_button)
	return panel


func _levy_present() -> bool:
	for u in siege.battle.units:
		if u.side == "levy":
			return true
	return false


# --- Deployment --------------------------------------------------------------

func _pick(u: BattleUnit) -> void:
	_picked = u
	_refresh()


## Left-click picks a squad; right-click places the picked one, or holds back
## the squad clicked on.
func _setup_click(c: Vector2i, button: int) -> void:
	var u := battle.unit_at(c)
	if button == MOUSE_BUTTON_LEFT:
		_pick(u if u and siege.can_command(u) else null)
		if u and u.side == "levy":
			_hint.text = "The Levy have deployed on their own. You command them once the battle begins."
	elif u and siege.can_command(u):
		siege.hold_back(u)
	elif u == null and _picked:
		siege.deploy(_picked, c)


func _begin() -> void:
	if battle.started or siege.deployed().is_empty():
		return
	_picked = null
	_view.clear_selection()
	battle.start()
	_maybe_run_ai()


func _decline() -> void:
	state.dismiss_siege(siege.world.id)
	closed.emit()


func _refresh() -> void:
	var deploying := not battle.started
	_deploy_box.visible = deploying
	_play_box.visible = not deploying and not _resolved
	if deploying:
		_refresh_deployment()
	else:
		_refresh_play()
		if _shown_winner() != "":
			_resolve()
	_view.queue_redraw()


func _refresh_deployment() -> void:
	_view.selected = _picked
	_view.move_cells = siege.deploy_cells(_picked) if _picked else {}
	_view.drop_cells = siege.pod_cells(_picked) if _picked else {}
	var out := siege.deployed().size()
	_deploy_count.text = "Your squads: %d of %d deployed" % [out, siege.squads.size()]
	for ship in siege.pod_ships:
		_deploy_count.text += "\n%s drop pods: %d of %d used" % [ship.name, siege.pods_used(ship), ship.drop_pods()]
	_begin_button.disabled = out == 0
	_hint.text = "Left-click a squad, then right-click a blue cell to place it. Right-click a squad on the map to hold it back."
	if not siege.pod_ships.is_empty():
		_hint.text += " Squads aboard a ship with drop pods can also land on any amber cell."
	for child in _squad_list.get_children():
		_squad_list.remove_child(child)
		child.queue_free()
	for u in siege.craft:
		_squad_list.add_child(_squad_button(u, u.name))
	var cohort: Cohort = null
	for u in siege.squads:
		if siege.cohort_of[u.id] != cohort:
			cohort = siege.cohort_of[u.id]
			_squad_list.add_child(_heading(cohort.display_name()))
		_squad_list.add_child(_squad_button(u, "%s · %d" % [u.name, u.models()]))


func _squad_button(u: BattleUnit, text: String) -> Button:
	var b := _button(text + _squad_status(u), _pick.bind(u))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.icon = Sprites.unit(u.type_id, 24, siege.battle.data.colour_of_side(u.side))
	b.toggle_mode = true
	b.button_pressed = u == _picked
	if not siege.is_deployed(u):
		b.modulate = Color(1, 1, 1, 0.6)
	return b


func _squad_status(u: BattleUnit) -> String:
	if not siege.is_deployed(u):
		return " · in reserve"
	return " · drop pod" if siege.squads.has(u) and siege.in_pod(u) else ""


# --- Aftermath ---------------------------------------------------------------

## Carries the result back to the campaign, once: when a side is wiped out, or
## when the player withdraws.
func _resolve() -> void:
	if _resolved:
		return
	_resolved = true
	_stop_ai()
	_view.clear_selection()
	var r := state.resolve_siege(siege)
	_play_box.visible = false
	_return_button.visible = true
	var lines := result_lines(siege.world, r)
	_hint.text = lines[0]
	_log.append_text("\n[b]%s[/b]\n%s\n" % ["Victory" if r["victory"] else "Driven back", "\n".join(lines)])


## What a siege brought and cost, the outcome first.
static func result_lines(world: World, r: Dictionary) -> Array[String]:
	return ["The siege of %s is lifted." % world.name if r["victory"] \
			else "%s remains under siege: %s." % [world.name, world.threat_label()],
		"%d warriors dead, %d wounded, %d Vael cultures recovered." % [r["dead"], r["wounded"], r["recovered"]]]


func _play_click(c: Vector2i, button: int) -> void:
	if not _resolved:
		super(c, button)


func _end_turn() -> void:
	if not _resolved:
		super()
