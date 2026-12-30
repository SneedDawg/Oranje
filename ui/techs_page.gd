class_name TechsPage
extends VBoxContainer
## Research: what the player's nation learns now, what waits, and where its points come from. TechsWindow has every tech.

signal order(action: Callable)
signal window_wanted

const SCHOLARS := ["teach", "both", "inquire"]

var state: GameState


func _init() -> void:
	add_theme_constant_override("separation", 6)


func refresh() -> void:
	Style.clear(self)
	var country: Country = state.countries[state.player]
	var parts := ResearchMechanic.points(state, country)
	var points := ResearchMechanic.total(parts)
	_show_now(country, points)
	_show_queue(country)
	var all := Style.button("All techs, %d known" % country.techs.size(), func() -> void: window_wanted.emit())
	all.tooltip_text = "The tree of techs, and what waits (key T)"
	add_child(all)
	_show_points(country, parts, points)
	_show_scholars(country)
	_show_universities(country)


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
			text += " At %.1f points a month this takes %s." % [points, time(ResearchMechanic.months_left(state, country, tech, points))]
		add_child(Style.wrapped(text, Style.TEXT))
		if country.queue.is_empty():
			add_child(Style.wrapped("You have chosen no tech, so the Clergy choose: first what your large works need for machines, then what takes the fewest points."))
	if not country.masters.is_empty():
		add_child(Style.wrapped("%s teach %s for another %s." % [sentence(ResearchMechanic.masters_name(state, country.masters.tech)), String(ResearchMechanic.about(state, country.masters.tech).name).to_lower(), time(country.masters.months)], Style.TEXT))


func _show_queue(country: Country) -> void:
	for i in country.queue.size():
		var tech := country.queue[i]
		var row := HBoxContainer.new()
		var name := Style.label("%d. %s" % [i + 1, ResearchMechanic.about(state, tech).name])
		name.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(name)
		if i > 0:
			row.add_child(Style.small(Style.button("Put first", _ask(func() -> String: return Commands.queue_path(state, state.player, tech, true)))))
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


# --- Small parts ---

func _ask(command: Callable) -> Callable:
	return func() -> void: order.emit.call_deferred(command)


static func sentence(words: String) -> String:
	return words.left(1).to_upper() + words.substr(1)


static func time(months: float) -> String:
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
