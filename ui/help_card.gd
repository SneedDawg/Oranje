class_name HelpCard
extends PanelContainer
## A short introduction for new players: who they are, what to try first, and the controls.
## Shown by itself at the player's first new game.

const FILE := "user://help.cfg"
const FIRST_STEPS := [
	["Look after your people", "Click a province. Its People page shows who lives there and how well. Unhappy people lose patience, and in the end they rise against you."],
	["Make room to grow", "On the Land page, clear land for new farmers. On the Buildings page, choose works that use what the area produces and that have workers free."],
	["Settle beyond the border", "Click land near you that has no state. Under Claims, send settlers and pay for their outfit. The people who live there will answer."],
]
const CONTROLS := [
	["Space", "Pause or play"],
	["1 to 5", "Speed"],
	["Mouse wheel", "Zoom"],
	["Drag with the right button", "Move the map"],
	["Drag with the left button", "Select soldiers and ships"],
	["Right-click a province", "Send the selected soldiers there"],
	["L", "Ledger, with graphs of your people"],
	["T", "Techs: what you know and what you can learn"],
	["P", "Hide or show the side panel"],
	["F5 and F9", "Quick save and quick load"],
	["F1", "Open or close this card"],
]


func _init() -> void:
	visible = false
	custom_minimum_size.x = 780
	add_theme_stylebox_override("panel", Style.card())
	var column := VBoxContainer.new()
	add_child(column)
	column.add_child(Style.label("How to play", Style.ACCENT, 24))
	column.add_child(Style.wrapped("The year is 1650. You guide the Commonwealth of Merrow, a young colony on the coast of a large continent. There is no set goal: feed it, settle new land, trade, keep the peace between its peoples, or go to war. The game starts paused.", Style.TEXT))
	column.add_child(Style.heading("Three things to try first"))
	for step: Array in FIRST_STEPS:
		column.add_child(Style.label(step[0], Style.ACCENT, 18))
		column.add_child(Style.wrapped(step[1], Style.TEXT))
	column.add_child(Style.heading("Controls"))
	var rows := GridContainer.new()
	rows.columns = 2
	Style.ledger(rows, false, 9)
	for control: Array in CONTROLS:
		rows.add_child(Style.label(control[0]))
		rows.add_child(Style.label(control[1], Style.QUIET))
	column.add_child(rows)
	column.add_child(Style.wrapped("Point at a button or a figure to read more about it. Taxes are in the Estates tab, and laws in the Laws tab."))
	column.add_child(Style.button("Close", hide))


func show_first_time() -> void:
	var file := ConfigFile.new()
	file.load(FILE)
	if file.get_value("help", "seen", false):
		return
	file.set_value("help", "seen", true)
	file.save(FILE)
	show()
