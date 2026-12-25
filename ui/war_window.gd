class_name WarWindow
extends MapWindow
## The record of one war: its battles, what each nation lost and the places it hit hardest. It opens by itself at the
## peace, and can be opened during the war and from the encyclopedia. See WarRecordMechanic.

signal place_chosen(province: String)
signal battles_wanted(provinces: Dictionary)   ## Province id -> true, to mark on the map.

const KINDS := {"battle": "Battle", "assault": "Assault", "siege": "Siege", "ship": "At sea"}
const LOSSES := [["Killed in battle", "battle"], ["Hunger and sickness on campaign", "hardship"], ["Lost at sea", "sea"], ["Captured", "captured"]]
const CIVILIANS := [["Hunger", "hunger"], ["Killed by looters", "looters"], ["Killed near the fighting", "fighting"]]

var war := 0   ## The id of the war on show.
var _page := VBoxContainer.new()


func _init() -> void:
	super()
	custom_minimum_size = Vector2(790, 700)
	var scroll := Style.scroller(_page, "War")
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_child(scroll)


func open(id: int) -> void:
	war = id
	show()
	refresh()


func refresh() -> void:
	if not visible:
		return
	var record := WarRecordMechanic.find(state, war)
	if record.is_empty():
		hide()
		return
	_heading.text = record.name
	Style.clear(_page)
	_page.add_child(Style.wrapped(summary(state, record), Style.TEXT))
	if record.partial:
		_page.add_child(Style.wrapped("The first part of this war was fought before records were kept."))
	_show_fights(record)
	_show_losses(record)
	_show_places(record)
	_show_looting(record)


static func summary(state: GameState, record: Dictionary) -> String:
	var sides: Array[String] = []
	for side: String in ["attackers", "defenders"]:
		sides.append(Chronicle.join_words(record[side].map(func(id: String) -> String: return record.names[id])))
	var text := "%s attacked %s on %s for %s." % [sides[0], sides[1], record.start, record.aim]
	if record.end == "":
		return text + " The war is still going on."
	return text + " Peace came on %s after %s: %s." % [record.end, time_text(record.days), record.result]


static func time_text(days: int) -> String:
	if days < 60:
		return "1 day" if days == 1 else "%d days" % days
	var months := roundi(days / 30.44)
	if months < 24:
		return "%d months" % months
	return "%d years" % (months / 12) if months % 12 == 0 else "%d years and %d months" % [months / 12, months % 12]


# --- Battles ---

func _show_fights(record: Dictionary) -> void:
	_page.add_child(Style.heading("Battles and sieges"))
	if record.fights.is_empty():
		_page.add_child(Style.wrapped("Nobody has fought a battle." if record.end == "" else "Nobody fought a battle."))
		return
	var grid := _table(["Where", "Began", "Lasted"] + ["attackers", "defenders"].map(func(side: String) -> String: return _side_name(record, side)) + ["Won by"], 3)
	var places := {}
	for fight: Dictionary in record.fights:
		var where: String = fight.where if fight.kind == "battle" else "%s: %s" % [KINDS[fight.kind], fight.where]
		if fight.place != "":
			places[fight.place] = true
			grid.add_child(_place_button(where, fight.place))
		else:
			var label := Style.label(where)
			label.clip_text = true
			label.tooltip_text = "%s went down with %d aboard." % [fight.what, roundi(fight.lost.values()[0])]
			label.mouse_filter = MOUSE_FILTER_STOP
			grid.add_child(label)
		grid.add_child(Style.label(fight.start, Style.QUIET, 14))
		grid.add_child(Style.label("" if fight.kind == "ship" else time_text(fight.days), Style.QUIET, 14))
		for side: String in ["attackers", "defenders"]:
			grid.add_child(_losses_of(fight, record[side]))
		grid.add_child(Style.label(_side_name(record, fight.winner) if fight.winner != "" else "Nobody"))
	_page.add_child(grid)
	_page.add_child(Style.wrapped("Figures are men lost of men there."))
	if record.smaller.get("fights", 0) > 0:
		var lost := 0.0
		for country: String in record.smaller.lost:
			lost += record.smaller.lost[country]
		_page.add_child(Style.wrapped("%d smaller fights cost another %s men." % [record.smaller.fights, Style.number(lost)], Style.TEXT))
	if not places.is_empty():
		var button := Style.small(Style.button("Show all on the map", func() -> void: battles_wanted.emit(places)))
		button.size_flags_horizontal = SIZE_SHRINK_BEGIN
		_page.add_child(button)


func _side_name(record: Dictionary, side: String) -> String:
	var leader: String = record.attacker if side == "attackers" else record.defender
	return state.countries[leader].map_name + (" and allies" if record[side].size() > 1 else "")


func _losses_of(fight: Dictionary, countries: Array) -> Label:
	var men := 0.0
	var lost := 0.0
	var captured := 0.0
	var lines: Array[String] = []
	for country: String in countries:
		if fight.men.has(country):
			men += fight.men[country]
			lost += fight.lost.get(country, 0.0)
			captured += fight.captured.get(country, 0.0)
			lines.append("%s: %s of %s men%s" % [state.countries[country].map_name, Style.number(fight.lost.get(country, 0.0)), Style.number(fight.men[country]),
				", and %s captured" % Style.number(fight.captured[country]) if fight.captured.has(country) else ""])
	if men <= 0.0:
		return Style.label("")
	var label := Style.label("%s of %s" % [Style.number(lost + captured), Style.number(men)])
	label.tooltip_text = "\n".join(lines)
	label.mouse_filter = MOUSE_FILTER_STOP
	return label


# --- Losses ---

func _show_losses(record: Dictionary) -> void:
	_page.add_child(Style.heading("Losses"))
	var countries: Array = record.attackers + record.defenders
	var grid := _table([""] + countries.map(func(id: String) -> String: return state.countries[id].map_name), 1)
	_group(grid, "Soldiers", countries.size())
	for row: Array in LOSSES:
		_row(grid, record, countries, row[0], [row[1]])
	_row(grid, record, countries, "All soldiers", WarRecordMechanic.LOST_AS_SOLDIERS)
	_group(grid, "Civilians", countries.size())
	for row: Array in CIVILIANS:
		_row(grid, record, countries, row[0], [row[1]])
	_row(grid, record, countries, "All civilians killed", WarRecordMechanic.LOST_AS_CIVILIANS)
	_row(grid, record, countries, "Taken away as slaves", ["slaves"])
	grid.add_child(Style.label("Share of its people lost"))
	for country: String in countries:
		var losses: Dictionary = record.losses[country]
		var all := WarRecordMechanic.sum(losses, WarRecordMechanic.LOST_AS_SOLDIERS + WarRecordMechanic.LOST_AS_CIVILIANS + ["slaves"])
		grid.add_child(Style.label("%.1f%%" % (100.0 * all / maxf(losses.people, 1.0))))
	_page.add_child(grid)


func _group(grid: GridContainer, title: String, columns: int) -> void:
	grid.add_child(Style.label(title, Style.ACCENT))
	for i in columns:
		grid.add_child(Style.label(""))


func _row(grid: GridContainer, record: Dictionary, countries: Array, title: String, causes: Array) -> void:
	grid.add_child(Style.label(title))
	for country: String in countries:
		grid.add_child(Style.label(Style.number(WarRecordMechanic.sum(record.losses[country], causes))))


# --- Places and looting ---

func _show_places(record: Dictionary) -> void:
	var ids := WarRecordMechanic.places_by_harm(record).slice(0, WarRecordMechanic.PLACES_KEPT).filter(func(id: String) -> bool:
		return record.places[id].dead + record.places[id].slaves + record.places[id].coins >= 1.0)
	if ids.is_empty():
		return
	_page.add_child(Style.heading("Places hit hardest"))
	var grid := _table(["Place", "People", "Civilians killed", "Taken as slaves", "Coins looted"], 1)
	for id: String in ids:
		var place: Dictionary = record.places[id]
		var now: float = place.after if record.end != "" else state.provinces[id].population()
		grid.add_child(_place_button(place.name, id))
		grid.add_child(Style.label("%s → %s" % [Style.number(place.people), Style.number(now)]))
		for figure: float in [place.dead, place.slaves, place.coins]:
			grid.add_child(Style.label(Style.number(figure)))
	_page.add_child(grid)
	_page.add_child(Style.wrapped("People from the day the war reached the place to %s. Births, deaths and moves unrelated to the war also count here." % ("the peace" if record.end != "" else "today")))


func _show_looting(record: Dictionary) -> void:
	if record.looting.is_empty():
		return
	_page.add_child(Style.heading("Looting"))
	for country: String in record.looting:
		var loot: Dictionary = record.looting[country]
		var text := "%s took %s coins and killed %s people" % [record.names[country], Style.number(loot.coins), Style.number(loot.dead)]
		if loot.slaves >= 1.0:
			text += ", and carried off %s as slaves" % Style.number(loot.slaves)
		var worst: Array = loot.infamy.keys().filter(func(id: String) -> bool: return loot.infamy[id] >= 0.5)
		worst.sort_custom(func(a: String, b: String) -> bool: return loot.infamy[a] > loot.infamy[b])
		var names := worst.map(func(id: String) -> String: return "%s -%d" % [state.countries[id].map_name, roundi(minf(loot.infamy[id], state.war_rules.looting.infamy_most))])
		_page.add_child(Style.wrapped(text + ". Standing lost through Infamy: %s." % ("none" if names.is_empty() else ", ".join(names)), Style.TEXT))


# --- Parts ---

func _table(titles: Array, figures_from: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = titles.size()
	Style.ledger(grid, true, figures_from)
	for title: String in titles:
		grid.add_child(Style.label(title))
	return grid


func _place_button(text: String, province: String) -> Button:
	var button := Style.small(Style.button(text, func() -> void: place_chosen.emit(province)))
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.tooltip_text = "Show on the map"
	return button
