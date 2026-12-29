class_name TechsPage
extends VBoxContainer
## Research: what the player's nation learns now, where its points come from, what waits, and every tech by age.

signal order(action: Callable)

const SCHOLARS := ["teach", "both", "inquire"]

var state: GameState
var _open_age := 0        ## The age whose techs are listed. 0 follows the calendar.


func _init() -> void:
	add_theme_constant_override("separation", 6)


func refresh() -> void:
	Style.clear(self)
	var country: Country = state.countries[state.player]
	var parts := ResearchMechanic.points(state, country)
	var points := ResearchMechanic.total(parts)
	_show_now(country, points)
	_show_queue(country)
	_show_points(country, parts, points)
	_show_scholars(country)
	_show_universities(country)
	_show_techs(country)


# --- Now and next ---

func _show_now(country: Country, points: float) -> void:
	var tech := ResearchMechanic.next_tech(state, country)
	if tech == "":
		add_child(Style.heading("Nothing to research"))
		add_child(Style.wrapped("New techs open as you embrace institutions."))
	else:
		add_child(Style.heading("Now: %s" % ResearchMechanic.about(state, tech).name))
		add_child(bar(country.research.get(tech, 0.0)))
		var left := ResearchMechanic.left(state, country, tech)
		var text := "%s of %s points are left." % [Style.number(ceilf(left)), Style.number(ceilf(ResearchMechanic.cost(state, country, tech)))]
		if points > 0.0:
			text += " At %.1f points a month this takes %s." % [points, _time(left / points)]
		add_child(Style.wrapped(text, Style.TEXT))
		if country.queue.is_empty():
			add_child(Style.wrapped("You have chosen no tech, so the Clergy choose: first what your large works need for machines, then what takes the fewest points."))
	if not country.masters.is_empty():
		add_child(Style.wrapped("%s teach %s for another %s." % [_sentence(ResearchMechanic.masters_name(state, country.masters.tech)), String(ResearchMechanic.about(state, country.masters.tech).name).to_lower(), _time(country.masters.months)], Style.TEXT))


func _show_queue(country: Country) -> void:
	for i in country.queue.size():
		var tech := country.queue[i]
		var row := HBoxContainer.new()
		var name := Style.label("%d. %s" % [i + 1, ResearchMechanic.about(state, tech).name])
		name.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(name)
		if i > 0 and ResearchMechanic.problem(state, country, tech) == "":
			row.add_child(Style.small(Style.button("Put first", _ask(func() -> String: return Commands.queue_tech(state, state.player, tech, true)))))
		row.add_child(Style.small(Style.button("Take out", _ask(func() -> String: return Commands.unqueue_tech(state, state.player, tech)))))
		add_child(row)


# --- Points ---

func _show_points(country: Country, parts: Dictionary, points: float) -> void:
	add_child(Style.heading("Research: %.1f points a month" % points))
	if parts.posts.is_empty():
		add_child(Style.wrapped("Research comes from Clergy in posts, and you have none. Techs still pass on from neighbours and trade partners."))
	else:
		var grid := GridContainer.new()
		grid.columns = 3
		for title in ["Who", "People", "Points"]:
			grid.add_child(Style.label(title, Style.QUIET))
		for post: Dictionary in parts.posts:
			for text in [post.name, Style.number(roundf(post.people)), "%.2f" % post.points]:
				grid.add_child(Style.label(text))
		add_child(Style.ledger(grid))
	var lines := PackedStringArray(["%d%% of your people can read. Readers change research by %+d%%." % [roundi(country.literacy * 100.0), roundi((parts.readers - 1.0) * 100.0)]])
	if roundi((parts.leaning - 1.0) * 100.0) != 0:
		lines.append("A Clergy that leans %s changes it by %+d%%." % ["secular" if parts.leaning > 1.0 else "clerical", roundi((parts.leaning - 1.0) * 100.0)])
	if parts.print < 1.0:
		lines.append("You have not embraced print culture. This changes it by %+d%%." % roundi((parts.print - 1.0) * 100.0))
	add_child(Style.wrapped("\n".join(lines), Style.TEXT))


func _show_scholars(country: Country) -> void:
	var paid := HealthMechanic.scholars(state, country)
	var nurses := HealthMechanic.nurses(state, country) + StateWorksMechanic.staff(state, country)
	add_child(Style.heading("The learned people you pay"))
	var row := HBoxContainer.new()
	var group := ButtonGroup.new()
	for work: String in SCHOLARS:
		var button := Style.button(state.research_rules.work[work].name, _ask(func() -> String: return Commands.set_scholars(state, state.player, work)))
		button.toggle_mode = true
		button.button_group = group
		button.set_pressed_no_signal(country.scholars == work)
		row.add_child(button)
	add_child(row)
	var support := LiteracyMechanic.support(state, country)
	var taught := 0.0
	for part: String in support:
		taught += support[part]
	add_child(Style.wrapped("You pay %s people%s. Those who teach raise literacy, and those who research make research points. Your Clergy support reading for %d%% of ordinary people. Literacy moves %d%% of the way each year." % [
		Style.number(roundf(paid)), " besides the %s who work in your hospitals, schools, courthouses and missions" % Style.number(roundf(nurses)) if nurses >= 0.5 else "", roundi(minf(taught, 1.0) * 100.0), roundi(state.research_rules.literacy.drift_yearly * ResearchMechanic.literacy_pace(state, country) * 100.0)]))
	add_child(Style.wrapped("The State tab sets how many you pay, under Spending."))


func _show_universities(country: Country) -> void:
	var worth: Dictionary = state.research_rules.points
	add_child(Style.heading("Universities"))
	add_child(Style.wrapped("A university gives %d people in posts a place to work and raises what each 100 of them make from %.1f to %.1f points. The state's scholars take the first places." % [int(worth.seats), worth.state,
		worth.laboratory if country.embraced.has(worth.laboratories) else worth.university]))
	for province in country.provinces:
		if TradeWorksMechanic.level(province, "university") > 0:
			add_child(Style.wrapped("%s has a university." % province.name, Style.TEXT))
		elif province.public_work.get("kind", "") == "university":
			add_child(Style.wrapped("A university is being built in %s." % province.name, Style.TEXT))
	var place: Province = null
	for province in country.provinces:
		if province.public_work.is_empty() and TradeWorksMechanic.problem(state, country, province, "university") == "" and (place == null or province.population() > place.population()):
			place = province
	if place == null:
		var capital: Province = state.provinces.get(country.capital)
		if capital != null and capital.owner == country.id:
			add_child(Style.wrapped(TradeWorksMechanic.problem(state, country, capital, "university") if capital.public_work.is_empty() else "%s is busy with another project." % capital.name))
		return
	var project := PublicWorksMechanic.plan(state, place, "university")
	add_child(Style.button("Build one in %s for about %s coins" % [place.name, Style.number(ceilf(PublicWorksMechanic.price(state, place, project)))],
		_ask(func() -> String: return Commands.build_trade_work(state, state.player, place.id, "university"))))


# --- Every tech ---

func _show_techs(country: Country) -> void:
	var ages: Array = state.research_rules.ages
	var shown := _open_age if _open_age > 0 else ResearchMechanic.age_now(state)
	add_child(Style.heading("Techs"))
	var row := HFlowContainer.new()
	var group := ButtonGroup.new()
	for i in ages.size():
		var button := Style.small(Style.button(ages[i].name, func() -> void:
			_open_age = i + 1
			refresh.call_deferred()))
		button.toggle_mode = true
		button.button_group = group
		button.set_pressed_no_signal(shown == i + 1)
		row.add_child(button)
	add_child(row)
	for tech: String in state.research_rules.techs:
		if int(ResearchMechanic.about(state, tech).age) == shown and (country.techs.has(tech) or ResearchMechanic.is_for(state, country, tech)):
			_show_tech(country, tech)


func _show_tech(country: Country, tech: String) -> void:
	var entry := ResearchMechanic.about(state, tech)
	var known := country.techs.has(tech)
	add_child(Style.heading("%s: known" % entry.name if known else "%s, %d" % [entry.name, int(entry.year)]))
	add_child(Style.wrapped(entry.about, Style.TEXT if known or not entry.has("waits_for") else Style.QUIET))
	var effects := ResearchMechanic.effect_text(state, country, tech)
	if effects != "":
		add_child(Style.wrapped(effects, Style.TEXT))
	if known:
		return
	if entry.has("waits_for"):
		add_child(Style.wrapped(ResearchMechanic.problem(state, country, tech)))
		return
	var share: float = country.research.get(tech, 0.0)
	if share > 0.0:
		add_child(bar(share))
	var cost := "Costs %s points." % Style.number(ceilf(ResearchMechanic.cost(state, country, tech)))
	var parts := ResearchMechanic.cost_parts(state, country, tech)
	for part: String in parts:
		cost += "\n%s: %+d%%." % [part, roundi((parts[part] - 1.0) * 100.0)]
	var lesson := ResearchMechanic.yearly_lesson(state, country, tech)
	var problem := ResearchMechanic.problem(state, country, tech)
	if lesson > 0.0 and problem == "":
		cost += "\nYou pick up %d%% of it a year from %s." % [roundi(lesson * 100.0), ", ".join(ResearchMechanic.teachers(state, country, tech))]
	add_child(Style.wrapped(cost))
	if country.queue.has(tech):
		add_child(Style.wrapped("It is number %d in your queue." % (country.queue.find(tech) + 1), Style.TEXT))
	var waits := ResearchMechanic.problem(state, country, tech, country.queue)
	var foreign := ResearchMechanic.is_foreign_to(state, country, tech)
	if waits != "":
		add_child(Style.wrapped(waits))
		if not foreign:
			return
	var row := HFlowContainer.new()
	if waits == "" and not country.queue.has(tech):
		row.add_child(Style.button("Research", _ask(func() -> String: return Commands.queue_tech(state, state.player, tech))))
	var no_masters := ResearchMechanic.problem_with_masters(state, country, tech)
	if ResearchMechanic.problem_with_masters(state, country, tech, false) == "":
		var hire := Style.button("Hire %s for %s coins" % [ResearchMechanic.masters_name(state, tech), Style.number(ResearchMechanic.masters_price(state, tech))], _ask(func() -> String: return Commands.hire_masters(state, state.player, tech)))
		hire.disabled = no_masters != ""
		hire.tooltip_text = no_masters if no_masters != "" else "They teach you %d%% of it over %d years." % [roundi(state.research_rules.masters.share * 100.0), int(state.research_rules.masters.years)]
		if no_masters == "" and foreign and ResearchMechanic.about(state, tech).masters.has("institution_yearly"):
			hire.tooltip_text += "\n%s grows by %d points a year in your largest coastal area." % [InstitutionMechanic.about(state, ResearchMechanic.about(state, tech).institution).name, roundi(ResearchMechanic.about(state, tech).masters.institution_yearly * 100.0)]
		row.add_child(hire)
	elif foreign:
		add_child(Style.wrapped("%s: %s" % [_sentence(ResearchMechanic.masters_name(state, tech)), no_masters]))
	add_child(row)


# --- Small parts ---

func _ask(command: Callable) -> Callable:
	return func() -> void: order.emit.call_deferred(command)


static func _sentence(words: String) -> String:
	return words.left(1).to_upper() + words.substr(1)


static func _time(months: float) -> String:
	var whole := maxi(1, ceili(months))
	if whole < 24:
		return "1 month" if whole == 1 else "%d months" % whole
	return "%d years" % roundi(whole / 12.0)


static func bar(share: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = 100.0
	bar.value = share * 100.0
	bar.show_percentage = false
	bar.custom_minimum_size.y = 12
	var filled := StyleBoxFlat.new()
	filled.bg_color = Style.ACCENT
	bar.add_theme_stylebox_override("fill", filled)
	return bar
