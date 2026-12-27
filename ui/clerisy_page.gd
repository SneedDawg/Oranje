class_name ClerisyPage
extends VBoxContainer
## The part of the Estates tab that only the clerisy has: who pays them, which way they lean, and what the state pays.


func show_country(state: GameState, country: Country) -> void:
	add_child(Style.heading("Posts and pay"))
	_show_posts(country)
	_show_funding(state, country)
	add_child(Style.heading("Clerical or secular"))
	_show_leaning(state, country)


func _show_posts(country: Country) -> void:
	var posts := ClerisyMechanic.posts(country)
	var income := ClerisyMechanic.income(country)
	var grid := GridContainer.new()
	grid.columns = 3
	Style.ledger(grid)
	for title: String in ["Paid by", "People in posts", "Coins a month"]:
		grid.add_child(Style.label(title))
	var held := 0.0
	for source: String in ClerisyMechanic.SOURCES:
		held += posts[source]
		grid.add_child(Style.label(ClerisyMechanic.source_name(source)))
		grid.add_child(Style.label(Style.number(posts[source])))
		grid.add_child(Style.label(Style.number(income[source])))
	var people := 0.0
	for province in country.provinces:
		people += province.people_in(ClerisyMechanic.CLASS)
	var idle := maxf(0.0, people - held)
	grid.add_child(Style.label("Without a post"))
	grid.add_child(Style.label(Style.number(idle), Style.BAD if idle >= 10.0 else Style.TEXT))
	grid.add_child(Style.label(""))
	add_child(grid)


func _show_funding(state: GameState, country: Country) -> void:
	add_child(Style.wrapped("The state pays for up to %s learned people in the capital, %s for each 1,000 people. The State tab sets this under Spending." % [
		Style.number(ClerisyMechanic.state_posts(state, country)), String.num(country.spends.learned, 1)], Style.TEXT))


func _show_leaning(state: GameState, country: Country) -> void:
	var rules: Dictionary = state.clerisy_rules
	var leaning := maxf(country.leaning, 0.0)
	var heading := ClerisyMechanic.heading_for(state, country)
	var side := ClerisyMechanic.side(state, country)
	var word: String = {"clerisy_clerical": "Clerical", "clerisy_secular": "Secular", "": "Balanced"}[side]
	add_child(Style.wrapped("%s: %d on a scale from 0, clerical, to 100, secular." % [word, roundi(leaning)], Style.TEXT))
	var way := ClerisyMechanic.pull(country)
	if way < -0.05:
		add_child(Style.wrapped("Where they serve everyone, militancy of the state's faithful %.1f and consciousness of everyone %.1f." % [way * rules.effects.comfort, way * rules.effects.quiets]))
	elif way > 0.05:
		add_child(Style.wrapped("Where they serve everyone, consciousness of everyone %+.1f." % (way * rules.effects.wakes)))
	var grid := GridContainer.new()
	grid.columns = 2
	Style.ledger(grid, false)
	grid.add_child(Style.label("Everyone starts at"))
	grid.add_child(Style.label("50"))
	var why := ClerisyMechanic.leaning_causes(state, country)
	for cause: String in why:
		grid.add_child(Style.label(cause))
		grid.add_child(Style.label("%+d" % roundi(why[cause])))
	grid.add_child(Style.label("Moving to", Style.QUIET))
	grid.add_child(Style.label(str(roundi(heading))))
	add_child(grid)
