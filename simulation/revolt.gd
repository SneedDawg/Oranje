class_name Revolt
extends RefCounted
## An armed rising in one province. The pops that take part carry its id.

var id: int
var province: String
var side: String          ## enslaved, gentry or people.
var demand := {}          ## What it wants. "asks": freedom, bread, taxes, granary or law. See PoliticsMechanic.
var months := 0
var progress := 0.0       ## Below 0 it is losing and above 0 winning. It ends at the limit in rules.json.
var rebels := 0.0         ## Fighting strength last month.
var defenders := 0.0
