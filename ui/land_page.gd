class_name LandPage
extends VBoxContainer
## The Land page of the Province tab: what the ground is like, who owns it, and the clearing the state can pay for.

signal order(action: Callable)

const GROUND := {
	"intensive": {"name": "Intensive fields", "color": "#a8791a"},
	"improved": {"name": "Improved fields", "color": "#c9a227"},
	"plain": {"name": "Fields", "color": "#e0cf8a"},
	"scrub": {"name": "Gone wild", "color": "#a9a46b"},
	"open": {"name": "Open ground", "color": "#b8c79a"},
	"trees": {"name": "Woods", "color": "#4f6b45"},
	"wet": {"name": "Marsh", "color": "#6f93a0"},
	"built": {"name": "Built-up", "color": "#9a5b4a"},
}

var state: GameState
var province_id := ""


func refresh() -> void:
	Style.clear(self)
	var province: Province = state.provinces[province_id]
	add_child(Style.wrapped(LandMechanic.in_words(state, province), Style.TEXT))
	_show_ground(province)
	if province.owner == "":
		add_child(Style.wrapped("No state rules here, so nobody owns this land on paper."))
		return
	_show_farming(province)
	add_child(Style.heading("Who owns the land"))
	_show_owners(province, state.countries[province.owner])
	if province.owner == state.player:
		_show_clearing(province, state.countries[province.owner])


func _show_ground(province: Province) -> void:
	var land := province.land
	var shares := {"intensive": land.intensive, "improved": land.improved - land.intensive, "plain": land.fields - land.improved, "scrub": land.scrub,
		"open": LandMechanic.open_ground(province), "trees": land.trees, "wet": land.wet, "built": land.built}
	var bar := CultureBar.new()
	bar.show_people(shares, GROUND)
	add_child(bar)
	var grid := _table(["Ground", "Share of the province"])
	for kind: String in GROUND:
		if shares[kind] >= 0.005 or kind == "built" and shares[kind] >= 0.0005:
			grid.add_child(EstatesPanel._named(GROUND[kind].name, Color(GROUND[kind].color)))
			grid.add_child(Style.label(("%.1f%%" if kind == "built" else "%.0f%%") % (shares[kind] * 100.0)))


func _show_farming(province: Province) -> void:
	var hands := LandMechanic.farm_hands(state, province)
	var land := province.land
	var text := "%s people work the fields, which have room for %s." % [Style.number(hands.working), Style.number(LandMechanic.room(state, province))]
	if hands.idle >= 1.0:
		text += " %s more farmers have no land." % Style.number(hands.idle)
	if land.gained >= 1.0:
		text += " In the last year people made room for %s more by clearing and improving." % Style.number(land.gained)
	if land.lost >= 1.0:
		text += " Fields for %s went wild for want of hands or money." % Style.number(land.lost)
	text += " The soil gives %d%% of the grain that fresh soil would." % roundi(WaysMechanic.soil(state, province) * 100.0)
	add_child(Style.wrapped(text, Style.TEXT))
	if land.unpaid >= 0.01:
		add_child(Style.wrapped("Owners cannot pay to keep up %d%% of the improved land. Left like this for %d years, it falls back to plain fields, then to scrub." % [
			roundi(land.unpaid * 100.0), int(state.land_rules.upkeep.gives_up_months / 12.0)], Style.BAD))


func _show_owners(province: Province, country: Country) -> void:
	var names: Dictionary = state.land_rules.names
	var colors := {}
	for owner: String in names:
		colors[owner] = {"color": state.land_rules.colors[owner]}
	var bar := CultureBar.new()
	bar.show_people(province.owners, colors)
	add_child(bar)
	var next := OwnersMechanic.new_land_goes_to(state, country, province)
	var grid := _table(["Owner", "Owns here", "Gets of new land", "In all %s" % country.map_name])
	for owner: String in names:
		var here: float = province.owners.get(owner, 0.0)
		if here < 0.005 and next.get(owner, 0.0) < 0.005 and country.land_shares.get(owner, 0.0) < 0.005:
			continue
		grid.add_child(EstatesPanel._named(names[owner], Color(state.land_rules.colors[owner])))
		for share: float in [here, next.get(owner, 0.0), country.land_shares.get(owner, 0.0)]:
			grid.add_child(Style.label("%d%%" % roundi(share * 100.0)))
	add_child(Style.wrapped("Shares are by what the land earns: %s coins a month here. Land law: %s. %s" % [
		Style.number(province.land.worth), state.laws.land[country.land_law].name, _changing_hands(country)]))


func _changing_hands(country: Country) -> String:
	if state.laws.land[country.land_law].has("held_by"):
		return "Villages hold it in common, and nobody can buy it."
	return "About %d%% of the land changes hands each year." % roundi(state.land_rules.owners.trades_yearly * 100.0)


func _show_clearing(province: Province, country: Country) -> void:
	add_child(Style.heading("Clear new land"))
	var work := province.public_work
	if work.get("kind", "") == "land":
		add_child(Style.wrapped("%s: %d%% done, with %d people at work. It makes room for %s more farmers." % [work.title,
			roundi(100.0 * (1.0 - work.labour / work.labour_total)), roundi(work.get("crew", 0.0)), Style.number(work.places)], Style.ACCENT))
		_button("Stop this work", func() -> String: return Commands.stop_public_work(state, state.player, province_id)).tooltip_text = "What was already spent is lost."
		return
	var plan := LandMechanic.plan(state, province) if LandMechanic.may_pay(state, country) else {}
	var problem := LandMechanic.problem_with_clearing(state, country, province)
	if plan.is_empty():
		add_child(Style.wrapped(problem))
		_show_costly(province, country)
		return
	var room := LandMechanic.room(state, province)
	var after := LandMechanic.after_work(state, province, plan)
	var grid := _table(["Effect", "Change", "Now", "After"])
	_compare(grid, "Room for farmers", room, room + plan.places, 1, "%s")
	if province.land.trees - after.trees >= 0.005:
		_compare(grid, "Woods", province.land.trees * 100.0, after.trees * 100.0, 0, "%s%%")
	if province.slots.get("forest", 0) > 0 and province.land.trees - after.trees >= 0.005:
		var timber := WorkMechanic.places(state, province, "forest")
		_compare(grid, "Room for timber workers", timber, timber * after.trees / maxf(province.land.trees, 0.001), 1, "%s")
	_compare(grid, "Treasury", country.treasury, country.treasury - plan.coins, 1, "%s")
	var crews := LandMechanic.crews(state, country)
	add_child(Style.wrapped("It takes about %d years and %d people of this province. %d of your %d crews are at work on land." % [
		int(plan.months / 12.0), roundi(plan.labour / plan.months), crews[0], crews[1]]))
	var begin := _button("%s (%s coins)" % [plan.title, Style.number(plan.coins)], func() -> String: return Commands.clear_land(state, state.player, province_id))
	Style.seal(begin)
	if problem != "":
		add_child(Style.wrapped(problem, Style.BAD))
	begin.disabled = problem != "" or country.treasury < plan.coins
	_show_costly(province, country)


func _show_costly(province: Province, country: Country) -> void:
	## Draining, terracing and intensive fields, each with its own price.
	if not LandMechanic.may_pay(state, country):
		return
	var first := true
	for kind: String in LandMechanic.COSTLY:
		var plan := LandMechanic.plan(state, province, kind)
		if plan.is_empty():
			continue
		if first:
			add_child(Style.heading("Costly land works"))
			var hands := LandMechanic.farm_hands(state, province)
			add_child(Style.wrapped("Each further third of the province costs %d%% more. The new land needs upkeep. %s people farm here now, and land that nobody works falls back." % [
				roundi((state.land_rules.costly.dearer - 1.0) * 100.0), Style.number(hands.working + hands.idle)]))
			first = false
		var room := LandMechanic.room(state, province)
		var grid := _table(["Effect", "Change", "Now", "After"])
		_compare(grid, "Room for farmers", room, room + plan.places, 1, "%s")
		if kind == "drain":
			_compare(grid, "Marsh", province.land.wet * 100.0, (province.land.wet - plan.share) * 100.0, 0, "%s%%")
		elif kind == "intensive":
			_compare(grid, "Intensive fields", province.land.intensive * 100.0, (province.land.intensive + plan.share) * 100.0, 0, "%s%%")
		_compare(grid, "Treasury", country.treasury, country.treasury - plan.coins, 1, "%s")
		var problem := LandMechanic.problem_with_clearing(state, country, province, kind)
		var begin := _button("%s (%s coins)" % [plan.title, Style.number(plan.coins)], func() -> String: return Commands.clear_land(state, state.player, province_id, kind))
		if problem != "":
			add_child(Style.wrapped(problem, Style.BAD))
		begin.disabled = problem != "" or country.treasury < plan.coins


func _button(text: String, action: Callable) -> Button:
	## Deferred, because the order rebuilds this page.
	var node := Style.button(text, func() -> void: order.emit.call_deferred(action))
	node.size_flags_horizontal = SIZE_SHRINK_BEGIN
	add_child(node)
	return node


func _table(titles: Array[String]) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = titles.size()
	Style.ledger(grid)
	for title in titles:
		grid.add_child(Style.label(title))
	add_child(grid)
	return grid


static func _compare(grid: GridContainer, title: String, now: float, after: float, good_sign: int, form: String) -> void:
	var change := after - now
	var color := Style.TEXT if good_sign == 0 or absf(change) < 0.5 else (Style.GOOD if change > 0.0 else Style.BAD)
	grid.add_child(Style.label(title))
	grid.add_child(Style.label(("+" if change > 0.0 else "-") + form % Style.number(absf(change)), color))
	grid.add_child(Style.label(form % Style.number(now)))
	grid.add_child(Style.label(form % Style.number(after)))
