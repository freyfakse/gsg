class_name DiplomacyPage
extends RefCounted
## The Diplomacy page: the people of every faction, what they want from the
## order, and, once one is picked, everything the order can do about them.
## The page is rebuilt on every change, so this object remembers what was open.

var game: GameScreen
var state: GameState
## Id of the person whose page is open, or 0 for everyone.
var selected: int = 0
var _scroll: Dictionary = {}  # person id, or 0 -> how far down


func _init(screen: GameScreen) -> void:
	game = screen
	state = screen.state


func open_person(id: int) -> void:
	selected = id
	_scroll[id] = 0
	if game.open_page == "Diplomacy":
		game._refresh()
	else:
		game._open("Diplomacy")


func build(body: VBoxContainer) -> void:
	var cast := state.order.cast
	var who := cast.person(selected)
	if who == null:
		selected = 0
	var top := HBoxContainer.new()
	body.add_child(top)
	if who:
		top.add_child(game._button("‹ Everyone", open_person.bind(0)))
	var note := UiKit.label("Audiences left this month: %d of %d" % [cast.audiences_left, Cast.AUDIENCES_PER_MONTH], "Dim")
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if who else HORIZONTAL_ALIGNMENT_LEFT
	note.mouse_filter = Control.MOUSE_FILTER_STOP
	note.tooltip_text = "Gifts, praise, taking sides and calling in debts each take an audience. Answering letters doesn't."
	top.add_child(note)
	var col := _scroller(body)
	if who:
		_person(col, who)
	else:
		_everyone(col)


func _scroller(body: VBoxContainer) -> VBoxContainer:
	var col := game._scroller(body)
	var scroll: ScrollContainer = col.get_parent().get_parent()
	var slot := selected
	var place: int = _scroll.get(slot, 0)
	# The column has no height until it is laid out.
	(func(): if is_instance_valid(scroll): scroll.scroll_vertical = place).call_deferred()
	scroll.get_v_scroll_bar().value_changed.connect(func(v): if scroll.is_visible_in_tree(): _scroll[slot] = int(v))
	return col


# --- Everyone ----------------------------------------------------------------

func _everyone(col: VBoxContainer) -> void:
	var cast := state.order.cast
	if not cast.requests.is_empty():
		col.add_child(UiKit.section("Letters and promises"))
	for r in cast.unanswered() + cast.requests.filter(func(x): return x["accepted"]):
		_request_plate(col, r, true)
	for faction in [Factions.ASSEMBLY] + Factions.ORDER:
		_faction(col, faction)


func _faction(col: VBoxContainer, faction: String) -> void:
	var cast := state.order.cast
	var opinion := cast.standing(faction)
	var colour := UiKit.opinion_colour(opinion)
	var assembly := faction == Factions.ASSEMBLY
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	col.add_child(head)
	var title := UiKit.label("Concord Assembly" if assembly else Factions.INFO[faction]["name"], "Heading")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(UiKit.tinted("%s · %d" % [Factions.attitude(opinion), roundi(opinion)], colour, "Value"))
	if assembly:
		head.tooltip_text = "Your employer. Its people move your Charter standing by %+.1f a month." % cast.standing_drift()
	else:
		head.tooltip_text = "%s\nWants: %s" % [Factions.INFO[faction]["about"], Factions.INFO[faction]["wants"]]
	col.add_child(UiKit.meter(opinion, 100.0, colour, 6))
	if cast.contests.has(faction):
		var contest: Dictionary = cast.contests[faction]
		var names: Array = contest["sides"].map(func(id): return cast.person(id).name if cast.person(id) else "")
		col.add_child(UiKit.tinted("%s contest the leadership. Decided in %d mo.%s" % [" and ".join(names), contest["left"],
			" You back %s." % cast.person(contest["backed"]).name if cast.person(contest["backed"]) else ""], UiKit.WARN, "", true))
	if faction == Factions.VASHARI and cast.has_truce():
		col.add_child(UiKit.tinted("%s truce for %d more months." % ["A" if cast.truce_known else "A secret", cast.truce_until - cast.month + 1], UiKit.GOOD))
	var row := HBoxContainer.new()
	col.add_child(row)
	for c in cast.of(faction):
		row.add_child(_card(c))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	col.add_child(gap)


## A person's face, name and opinion. Click to open their page.
func _card(c: Character) -> Button:
	var b := game._button("", open_person.bind(c.id), false, _traits_text(c))
	b.custom_minimum_size = Vector2(0, 174)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 1)
	b.add_child(col)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
	var face := Portrait.create(c, 84)
	face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(face)
	var name := UiKit.label(c.name, "Value")
	name.add_theme_font_size_override("font_size", 15)
	name.clip_text = true
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(name)
	var post := UiKit.label(c.post.trim_prefix("Lord-Commander, "), "Caption", true)
	post.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	post.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	post.size_flags_vertical = Control.SIZE_EXPAND_FILL
	post.max_lines_visible = 2
	post.add_theme_font_size_override("font_size", 12)
	post.add_theme_constant_override("line_spacing", -2)
	col.add_child(post)
	var opinion := UiKit.tinted(str(roundi(c.opinion)) + (" · owes you" if c.debts > 0 else ""), UiKit.opinion_colour(c.opinion), "Value")
	opinion.add_theme_font_size_override("font_size", 14)
	opinion.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(opinion)
	return b


func _traits_text(c: Character) -> String:
	return "\n".join(c.traits.map(func(t): return "%s. %s" % [Cast.data()["traits"][t]["name"], Cast.data()["traits"][t]["note"]]))


# --- One person --------------------------------------------------------------

func _person(col: VBoxContainer, c: Character) -> void:
	var cast := state.order.cast
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	col.add_child(head)
	head.add_child(Portrait.create(c, 150))
	var about := VBoxContainer.new()
	about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(about)
	about.add_child(UiKit.label(c.name, "Title", true))
	about.add_child(UiKit.label(c.post, "Dim", true))
	about.add_child(UiKit.label("%s · %d years old" % [_faction_name(c.faction), c.age_years()], "Caption", true))
	var colour := UiKit.opinion_colour(c.opinion)
	about.add_child(UiKit.entry("Opinion of you", "%s · %d" % [Factions.attitude(c.opinion), roundi(c.opinion)], "", colour))
	about.add_child(UiKit.meter(c.opinion, 100.0, colour))
	var influence := UiKit.entry("Influence", "%d of 10%s" % [roundi(c.influence), ", counts double" if c.leader else ""])
	influence.tooltip_text = "How much this person's opinion counts in the faction's."
	about.add_child(influence)
	for t in c.traits:
		col.add_child(UiKit.label("%s: %s" % [Cast.data()["traits"][t]["name"], Cast.data()["traits"][t]["note"].left(1).to_lower() + Cast.data()["traits"][t]["note"].substr(1)], "", true))

	for r in cast.requests:
		if r["from"] == c.id:
			_request_plate(col, r, false)
	_actions(col, c)

	col.add_child(UiKit.section("Friends and rivals"))
	for tie in [["Friend", c.friends, UiKit.GOOD], ["Rival", c.rivals, UiKit.BAD]]:
		for id in tie[1]:
			var other := cast.person(id)
			if other == null:
				continue
			var row := HBoxContainer.new()
			var kind := UiKit.tinted(tie[0], tie[2])
			kind.custom_minimum_size = Vector2(52, 0)
			row.add_child(kind)
			var b := game._button("%s, %s" % [other.name, _faction_name(other.faction)], open_person.bind(id))
			b.theme_type_variation = "QuietButton"
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(b)
			col.add_child(row)

	col.add_child(UiKit.section("What they remember"))
	var memories := c.memories.filter(func(m): return absf(m["amount"]) >= 0.5)
	memories.reverse()
	if memories.is_empty():
		col.add_child(game._dim_label("Nothing about you yet."))
	for m in memories:
		var when: int = cast.month - m["month"]
		var row := UiKit.entry(m["text"], "%+d" % roundi(m["amount"]), "", UiKit.GOOD if m["amount"] > 0 else UiKit.BAD)
		row.tooltip_text = "This month" if when == 0 else "%d months ago" % when
		col.add_child(row)


func _faction_name(faction: String) -> String:
	return "Concord Assembly" if faction == Factions.ASSEMBLY else Factions.INFO[faction]["name"]


func _actions(col: VBoxContainer, c: Character) -> void:
	var cast := state.order.cast
	col.add_child(UiKit.section("Hold an audience"))
	var gift := cast.gift_effect(c)
	_action(col, "Send a gift (%d credits)" % Cast.GIFT_COST, "%+d opinion" % roundi(gift), gift > 0.0,
		func(): cast.send_gift(state, c), cast.gift_problem(state), c)
	_action(col, "Praise in public (%d renown)" % Cast.PRAISE_COST, "%+d opinion, more influence" % roundi(Cast.PRAISE_PLEASES), true,
		func(): cast.praise(state, c), cast.praise_problem(state, c), c)
	if cast.contests.has(c.faction) and cast.contests[c.faction]["sides"].has(c.id):
		_action(col, "Back for the leadership (%d renown)" % Cast.BACK_COST, "makes an enemy of the other side", false,
			func(): cast.back(state, c), cast.back_problem(state, c), c)
	if c.debts > 0:
		col.add_child(UiKit.section("In your debt", "%d owed" % c.debts))
		col.add_child(UiKit.label(cast.boon_text(c) + ".", "", true))
		if c.faction == Factions.VASHARI:
			col.add_child(UiKit.tinted("The Charter forbids private pacts with aliens. If this gets out it will cost you dearly.", UiKit.WARN, "", true))
		_action(col, "Call in the debt", "", true, func(): cast.call_in_debt(state, c), cast.debt_problem(state, c), c)
	else:
		col.add_child(UiKit.label("Do what they ask of you, and they will owe you for it.", "Caption", true))


## A button, and what pressing it does. Warns of promises it would break.
func _action(col: VBoxContainer, text: String, effect: String, good: bool, action: Callable, problem: String, c: Character) -> void:
	var row := HBoxContainer.new()
	var b := game._button(text, action, problem != "", problem)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(b)
	if effect != "":
		var l := UiKit.tinted(effect, UiKit.GOOD if good else UiKit.BAD)
		l.custom_minimum_size = Vector2(196, 0)
		row.add_child(l)
	col.add_child(row)
	var cast := state.order.cast
	if problem != "":
		return
	for r in cast.requests:
		if r["accepted"] and r["kind"] == "shun" and r["target"] == c.id:
			b.text += " ⚠"
			b.tooltip_text = "Breaks your promise to %s." % cast.person(r["from"]).name


# --- Letters -----------------------------------------------------------------

func _request_plate(parent: Control, r: Dictionary, with_name: bool) -> void:
	var cast := state.order.cast
	var c := cast.person(r["from"])
	var plate := UiKit.plate()
	parent.add_child(plate[0])
	var col: VBoxContainer = plate[1]
	if with_name:
		var b := game._button("%s, %s" % [c.name, _faction_name(c.faction)], open_person.bind(c.id))
		b.theme_type_variation = "QuietButton"
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		col.add_child(b)
	if not r["accepted"]:
		col.add_child(UiKit.label("“%s”" % r["text"], "Dim", true))
	var line := HBoxContainer.new()
	col.add_child(line)
	line.add_child(UiKit.label(cast.request_summary(state, r) + ".", "", true))
	var left := cast.months_left(r)
	var due := UiKit.tinted("%d mo %s" % [left, "left" if r["accepted"] else "to answer"], UiKit.WARN if left <= 2 else UiKit.TEXT_DIM, "Caption")
	line.add_child(due)
	var row := HBoxContainer.new()
	if not r["accepted"]:
		row.add_child(game._button("Give your word", func(): cast.accept(state, r)))
		row.add_child(game._button("Refuse", func(): cast.refuse(state, r)))
	elif cast.goods(r) != "":
		var problem := cast.deliver_problem(state, r)
		row.add_child(game._button("Send it now", func(): cast.deliver(state, r), problem != "", problem))
	if row.get_child_count() > 0:
		col.add_child(row)


## A new letter, laid before the player at the start of the month.
func letter_prompt(r: Dictionary) -> Prompt:
	var cast := state.order.cast
	var c := cast.person(r["from"])
	r["shown"] = true
	var p := Prompt.new("A letter from %s" % c.name, "diplomacy")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.add_child(Portrait.create(c, 130))
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	col.add_child(UiKit.label("%s, %s" % [c.post, _faction_name(c.faction)] if not c.faction == Factions.SISTERS else c.post, "Caption", true))
	col.add_child(UiKit.label("“%s”" % r["text"], "", true))
	p.add_line(row)
	p.add_line(UiKit.section("What it comes down to"))
	p.add_line(UiKit.label("%s, within %d months." % [cast.request_summary(state, r), Cast.TIME_LIMIT[r["kind"]]] if not r["kind"] in ["shun", "leave"] \
		else "%s for %d months." % [cast.request_summary(state, r), Cast.TIME_LIMIT[r["kind"]]], "", true))
	p.add_line(UiKit.label("Keep your word and they owe you a debt. Break it and they will think far worse of you than if you refuse now.", "Dim", true))
	p.add_choice("Give your word", func(): cast.accept(state, r); game._prompt_battles(), true)
	p.add_choice("Refuse", func(): cast.refuse(state, r); game._prompt_battles())
	p.add_choice("Answer later", func(): game._refresh(); game._prompt_battles())
	return p
