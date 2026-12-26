class_name EstateBuildingsBox
extends VBoxContainer
## What estates have built for themselves in a province: the manor and the grain mill. Nobody gives orders here, so it only
## says what stands, what it does and what would bring the next one.

var state: GameState
var province_id := ""


func refresh() -> void:
	Style.clear(self)
	var province: Province = state.provinces[province_id]
	if province.owner == "":
		return
	var country: Country = state.countries[province.owner]
	add_child(Style.heading("Built by the estates"))
	_show_manor(country, province)
	_show_mill(country, province)


func _show_manor(country: Country, province: Province) -> void:
	var name := EstateBuildingMechanic.name_of(state, country, EstateBuildingMechanic.MANOR)
	if province.manor > 0:
		var about := EstateBuildingMechanic.about_level(state, province.manor)
		var points := EstateBuildingMechanic.control(state, country, province)
		var with_it := ControlMechanic.targets_of(state, country)   ## Both from today, because control_target is from the first of the month.
		var without := ControlMechanic.targets_of(state, country, "", province.id)
		var text := "%s. It belongs to the gentry.\nControl in %s %+d points. %d%% → %d%%." % [EstateBuildingMechanic.title_of(state, country, EstateBuildingMechanic.MANOR, province.manor),
			province.name, roundi(points * 100.0), roundi(without[province.id] * 100.0), roundi(with_it[province.id] * 100.0)]
		text += "\nSpeed at which the gentry improve their own land +%d%%." % roundi(about.improves * 100.0)
		if about.get("park", 0.0) > 0.0:
			text += "\nIts game park takes %d%% of the fields. Militancy of farmers here +%.1f." % [roundi(about.park * 100.0), EstateBuildingMechanic.rules(state, EstateBuildingMechanic.MANOR).park_militancy]
		add_child(Style.wrapped(text, Style.TEXT))
		if points < 0.0:
			add_child(Style.wrapped("The satisfaction of the gentry is %d. From %d on, this building raises control." % [
				floori(country.estates.gentry.satisfaction), int(EstateBuildingMechanic.rules(state, EstateBuildingMechanic.MANOR).loyal_from)], Style.BAD))
	_show_next(country, province, EstateBuildingMechanic.MANOR, "gentry", name)


func _show_mill(country: Country, province: Province) -> void:
	var numbers := EstateBuildingMechanic.rules(state, EstateBuildingMechanic.MILL)
	if province.mill != "":
		add_child(Style.wrapped("%s. It belongs to the %s.\nGrain from each farmer +%d%%. Toll %d%% of the price of the grain people eat. Last month: %s coins." % [numbers.name, EstateMechanic.name_of(state, province.mill),
			roundi(numbers.grain * 100.0), roundi(EstateBuildingMechanic.toll_rate(state, country, province.mill) * 100.0), Style.number(province.mill_toll)], Style.TEXT))
		return
	var builder := EstateBuildingMechanic.largest_owner(province)
	_show_next(country, province, EstateBuildingMechanic.MILL, builder, numbers.name)


func _show_next(country: Country, province: Province, kind: String, builder: String, name: String) -> void:
	for project in province.construction:
		if project.job == kind:
			add_child(Style.wrapped("Being built: %s, ready in %d days. The %s pay for it." % [EstateBuildingMechanic.title_of(state, country, kind, province.manor + 1), project.days_left, EstateMechanic.name_of(state, project.estate)], Style.ACCENT))
			return
	var problem := EstateBuildingMechanic.problem(state, country, province, kind, builder)
	if problem == "":
		var what := "level %d of the %s" % [province.manor + 1, name.to_lower()] if kind == EstateBuildingMechanic.MANOR and province.manor > 0 else EstateMechanic.with_article(name.to_lower())
		problem = "The %s may build %s here. Price for them: %s coins." % [EstateMechanic.name_of(state, builder), what, Style.number(EstateBuildingMechanic.price(state, country, province, kind))]
	add_child(Style.wrapped(problem))
