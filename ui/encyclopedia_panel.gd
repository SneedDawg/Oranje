class_name EncyclopediaPanel
extends VBoxContainer
## Describes every people, every class through its ClassPage, every faith through its FaithPage, every nation through its NationPage
## and every war through its WarsPage.
## The history since the start and the numbers come from the running game.

signal war_chosen(id: int)

var state: GameState
var selected := ""            ## The people being shown.
var part := "Peoples"        ## Peoples, Classes, Faiths, Nations or Wars.
var class_page := ClassPage.new()
var faith_page := FaithPage.new()
var nation_page := NationPage.new()
var wars_page := WarsPage.new()
var _peoples := VBoxContainer.new()
var _part_buttons := {}       ## Part -> its button.
var _homes := HomesTable.new()
var _homes_of := ""           ## The class whose homes are listed, or empty for everyone.
var _list := VBoxContainer.new()
var _title := Style.label("", Style.TEXT, 22)
var _summary := Style.wrapped("")
var _faces := HFlowContainer.new()
var _entry := VBoxContainer.new()


func _init() -> void:
	var parts := HBoxContainer.new()
	for title: String in ["Peoples", "Classes", "Faiths", "Nations", "Wars"]:
		var button := Style.button(title, _show_part.bind(title))
		_part_buttons[title] = button
		button.toggle_mode = true
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		parts.add_child(button)
	add_child(parts)
	add_child(_peoples)
	add_child(class_page)
	add_child(faith_page)
	add_child(nation_page)
	add_child(wars_page)
	for part: Control in [_list, HSeparator.new(), _title, _summary, _faces, _entry]:
		_peoples.add_child(part)
	nation_page.culture_chosen.connect(show_people)
	for page: Control in [nation_page, wars_page]:
		page.war_chosen.connect(func(id: int) -> void: war_chosen.emit(id))


func show_people(culture: String) -> void:
	selected = culture
	_show_part("Peoples")


func show_nation(country: String) -> void:
	nation_page.selected = country
	_show_part("Nations")


func _show_part(title: String) -> void:
	part = title
	refresh()


func refresh() -> void:
	for title: String in _part_buttons:
		_part_buttons[title].set_pressed_no_signal(title == part)
	_peoples.visible = part == "Peoples"
	class_page.visible = part == "Classes"
	faith_page.visible = part == "Faiths"
	nation_page.visible = part == "Nations"
	wars_page.visible = part == "Wars"
	if part != "Peoples":
		var page: Control = {"Classes": class_page, "Faiths": faith_page, "Nations": nation_page, "Wars": wars_page}[part]
		page.state = state
		page.refresh()
		return
	if selected == "":
		selected = state.cultures.keys()[0]
	_show_list()
	var culture: Dictionary = state.cultures[selected]
	_title.text = "The " + culture.name
	var pops := Chronicle.pops_of(state, selected)
	_summary.text = _summary_of(pops)
	_show_faces()
	if _homes.get_parent() != null:   ## Kept, because it remembers which places are open.
		_homes.get_parent().remove_child(_homes)
	Style.clear(_entry)
	_section("Family", _family_of(selected))
	_section("Origins", culture.get("origins", ""))
	if culture.has("origin"):
		var origin := OriginMechanic.entry(state, culture.origin)
		_section("How they formed", "%s. %s They became a people %d years after the first families." % [origin.name, origin.about, int(culture.years_to_form)])
	_section("Character", culture.get("character", ""))
	var favourite := MarketMechanic.favourite_of(state, selected)
	if favourite != "":
		_section("Favourite comfort", "%s. They spend about twice the usual share of their spare money on it." % state.goods[favourite].name)
	_section("Looks", _looks(culture, pops))
	_section("Beauty", BeautyMechanic.describe(state, selected))
	_section("Customs", _customs(culture) + "\n" + culture.get("reasons", ""))
	_section("Way of life", _way_of(culture))
	var marriage := BondsMechanic.custom_of(state, selected)
	_section("Marriage", "%s. %s Marriages with other peoples: %d%% of the usual rate." % [marriage.name, marriage.about, roundi(marriage.marries * 100.0)])
	_section("Faith", _faiths_of(pops))
	_show_homes(pops)
	_show_history(culture.get("history", []))


func _show_list() -> void:
	## Peoples are listed under their broadest family, with close kin side by side.
	Style.clear(_list)
	var groups := {}
	for culture: String in state.cultures:
		if AssimilationMechanic.is_mixed(state, culture):
			continue
		var families := Ancestry.families_of(state, culture)
		groups.get_or_add(families[-1] if not families.is_empty() else "", []).append(culture)
	for family: String in groups:
		var title: String = state.families[family].name if family != "" else "Peoples born of both"
		_list.add_child(Style.label(title, Style.QUIET, 13))
		var row := HFlowContainer.new()
		_list.add_child(row)
		for culture: String in groups[family]:
			row.add_child(_button_for(culture))


func _button_for(culture: String) -> Button:
	var button := Style.button(state.cultures[culture].name, func() -> void:
		selected = culture
		refresh())
	button.icon = Portraits.icon_of_culture(state, culture)
	button.toggle_mode = true
	button.button_pressed = culture == selected
	return button


func _faiths_of(pops: Array[Pop]) -> String:
	var people := FaithMechanic.followers(pops)
	return "" if people.is_empty() else ProvincePanel._shares_text(people, func(faith: String) -> String: return FaithMechanic.name_of(state, faith), 1.0 / maxf(DriftMechanic.people_in(pops), 1.0)) + "."


func _summary_of(pops: Array[Pop]) -> String:
	var people := DriftMechanic.people_in(pops)
	if people <= 0.0:
		return "No longer found anywhere."
	return "%s people, %d%% of everyone." % [Style.number(people), roundi(100.0 * people / state.total_population())]


func _show_faces() -> void:
	## One portrait for each class.
	Style.clear(_faces)
	for pop_class: String in state.classes:
		var column := VBoxContainer.new()
		var picture := Style.portrait(Portraits.SIZE)
		picture.texture = Portraits.of_culture(state, selected, pop_class)
		var toggle := PortraitToggle.add_to(picture, func() -> void:
			Portraits.swap_culture(selected, pop_class)
			_show_faces.call_deferred())
		toggle.shows_woman = Portraits.culture_shows_woman(selected, pop_class)
		column.add_child(picture)
		column.add_child(Style.label(state.classes[pop_class].name, Style.QUIET, 13))
		_faces.add_child(column)


func _section(title: String, text: String) -> void:
	if text.strip_edges() == "":
		return
	_entry.add_child(Style.heading(title))
	_entry.add_child(Style.wrapped(text.strip_edges(), Style.TEXT))


func _family_of(culture: String) -> String:
	var families := Ancestry.families_of(state, culture)
	if families.is_empty():
		return "Descended from peoples with no family in common."
	var names: Array[String] = []
	for family in families:
		names.append(state.families[family].name)
	var text := " › ".join(names) + "\n" + str(state.families[families[0]].get("about", ""))
	var kin: Array[String] = []
	for other: String in state.cultures:
		if other != culture and families[0] in Ancestry.families_of(state, other) and not AssimilationMechanic.is_mixed(state, other):
			kin.append(state.cultures[other].name)
	if not kin.is_empty() and state.families[families[0]].distance < 1.0:
		text += "\nClosest kin: %s." % Chronicle.join_words(kin)
	return text


func _looks(culture: Dictionary, pops: Array[Pop]) -> String:
	if pops.is_empty():
		return ""
	var usual := {}
	for slot in state.gene_slots.size():
		if state.gene_slots[slot].part == "body":
			var common := DriftMechanic.most_common_trait(pops, slot)
			usual[state.gene_slots[slot].name] = Genes.word(state, state.gene_slots[slot].name, common.letter)
	var text := "The most common look is %s skin and %s hair, with %s, %s and %s." % [usual.skin, usual.hair, usual.face, usual.eyes, usual.nose]
	var famous: Dictionary = culture.get("famous", {})
	var by_place := {}   ## Place -> words. An empty place is the whole people.
	for key: String in famous:
		var slot := Genes.slot_index(state, key.get_slice("/", 0))
		var place := key.get_slice("/", 1)
		if place == "" or famous.get(key.get_slice("/", 0) + "/", "") != famous[key]:
			by_place.get_or_add(place, []).append(DriftMechanic.trait_words(state, slot, famous[key]))
	var places := by_place.keys()
	places.sort()   ## The whole people comes first.
	for place: String in places:
		var who := "They" if place == "" else "Those in %s" % state.provinces[place].name
		text += " %s are famous for their %s." % [who, Chronicle.join_words(by_place[place])]
	text += "\n" + BodyMechanic.describe_people(state, pops)
	return text


func _customs(culture: Dictionary) -> String:
	var words := {}
	for i in state.gene_slots.size():
		if state.gene_slots[i].part == "custom":
			words[state.gene_slots[i].name] = Genes.word(state, state.gene_slots[i].name, culture.genes[i])
	var usual: String = words.haircut
	if not words.ornament.begins_with("no "):
		usual += " and " + words.ornament
	return "They wear %s %s with %s. Most have %s." % [words.dye, words.garment, words.trim, usual] \
		+ "\nTable: %s.\nMusic: %s.\nHomes: %s." % [words.table, words.music, words.homes]


func _way_of(culture: Dictionary) -> String:
	var lines: Array[String] = []
	for way: String in [culture.get("way", "")] + culture.get("learned_ways", []):
		if way != "":
			lines.append("%s%s. %s" % ["" if way == culture.get("way", "") else "Some live by: ", state.ways.ways[way].name, state.ways.ways[way].description])
	return "\n".join(lines)


func _show_homes(pops: Array[Pop]) -> void:
	_entry.add_child(Style.heading("Where they live"))
	var here := {}
	for pop in pops:
		here[pop.pop_class] = true
	if not here.has(_homes_of):
		_homes_of = ""
	var row := HFlowContainer.new()
	for pop_class: String in [""] + state.classes.keys():
		if pop_class != "" and not here.has(pop_class):
			continue
		var button := Style.small(Style.button("Everyone" if pop_class == "" else state.classes[pop_class].name, func() -> void:
			_homes_of = pop_class
			refresh()))
		button.toggle_mode = true
		button.button_pressed = pop_class == _homes_of
		row.add_child(button)
	_entry.add_child(row)
	_entry.add_child(_homes)
	if _homes_of == "":
		_homes.show_homes(state, pops, "Of all " + state.cultures[selected].name, "pop_class")
	else:
		_homes.show_homes(state, pops.filter(func(pop: Pop) -> bool: return pop.pop_class == _homes_of), "Of all these")


func _show_history(history: Array) -> void:
	_entry.add_child(Style.heading("History since %d" % int(state.rules.start.year)))
	if history.is_empty():
		_entry.add_child(Style.wrapped("Nothing has been recorded yet. Events appear here as you play."))
	for i in range(history.size() - 1, -1, -1):
		_entry.add_child(Style.wrapped("%s: %s" % [history[i].date, history[i].text], Style.TEXT))
