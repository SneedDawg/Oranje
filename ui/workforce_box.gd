class_name WorkforceBox
extends VBoxContainer
## Who in a province could take up new work: the unemployed, people on odd jobs, and farmers without a field.

const KINDS := {
	"unemployed": {"name": "Unemployed", "color": Color("b5402c"), "about": "They have no job, and there is no casual work left for them."},
	"odd_jobs": {"name": "On odd jobs", "color": Color("c98a1c"), "about": "They have no job and live on casual work."},
	"farmers": {"name": "Farmers without fields", "color": Color("4a7f30"), "about": "More farmers than the cleared land can keep busy. They take up other work when it pays clearly better than farming."},
}
const AT_WORK := Color("8c8375")

var _summary := Style.wrapped("", Style.TEXT)
var _bar := CultureBar.new()
var _rows := GridContainer.new()


func _init() -> void:
	add_child(Style.heading("Available workforce"))
	add_child(_summary)
	add_child(_bar)
	_rows.columns = 3
	Style.ledger(_rows, false, 2)
	add_child(_rows)


func show_province(state: GameState, province: Province) -> void:
	Style.clear(_rows)
	if province.owner == "":
		return
	var working := 0.0
	for pop in province.pops:
		if state.class_works(pop.pop_class) and not SlaveryMechanic.is_owned(state, pop):
			working += pop.size
	var hands := WorkMechanic.spare_hands(state, province)
	var shares: Array[Dictionary] = []
	var available := 0.0
	for kind: String in KINDS:
		var people := 0.0
		var who: Array[String] = []
		for pop_class: String in hands[kind]:
			people += hands[kind][pop_class]
			if hands[kind][pop_class] >= 0.5:
				who.append("%s %s" % [Style.number(hands[kind][pop_class]), state.classes[pop_class].name.to_lower()])
		available += people
		if people < 0.5:   ## Nobody of this kind, so no row.
			continue
		shares.append({"share": people / maxf(working, 1.0), "color": KINDS[kind].color})
		var title := Style.swatch(KINDS[kind].color, KINDS[kind].name)
		title.tooltip_text = KINDS[kind].about
		_rows.add_child(title)
		_rows.add_child(Style.label(Chronicle.join_words(who), Style.QUIET))
		_rows.add_child(Style.label(Style.number(people)))
	_rows.visible = _rows.get_child_count() > 0
	shares.append({"share": 1.0 - available / maxf(working, 1.0), "color": AT_WORK})
	_bar.show_shares(shares)
	_bar.tooltip_text = "All free farmers, labourers and craftsmen here. Grey: at work."
	_summary.text = "%s of %s working people are available. Works, mines and forests here have %s open places." % [
		Style.number(available), Style.number(working), Style.number(WorkMechanic.open_places(state, province))]
