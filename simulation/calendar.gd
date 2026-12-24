class_name Calendar
extends RefCounted

const MONTH_NAMES := ["January", "February", "March", "April", "May", "June", "July",
	"August", "September", "October", "November", "December"]
const MONTH_DAYS := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]

var year := 1650
var month := 1
var day := 1


func next_day() -> bool:
	## Moves on one day. Returns true when a new month begins.
	day += 1
	if day <= days_in_month():
		return false
	day = 1
	month += 1
	if month > 12:
		month = 1
		year += 1
	return true


func days_in_month() -> int:
	var leap := month == 2 and year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)
	return 29 if leap else MONTH_DAYS[month - 1]


func months_until(target_month: int) -> int:
	return posmod(target_month - month, 12)


func text() -> String:
	return "%d %s %d" % [day, MONTH_NAMES[month - 1], year]
