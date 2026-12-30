class_name DataShapes
extends RefCounted
## What every entry in the data files must look like: which keys it needs, which it may have, and what each may hold.
## DataLoader asks here before it looks at anything else, so that a mistake is told in plain words and never half works.
##
## To give an entry a new key, add it to ENTRIES. A key that ends in ? may be left out.
## The single settings, such as those in rules.json, are listed in rule_shapes.json. After adding one, run
## tests/write_shapes.gd to list it there too.

## What a key can hold:
##   text, color, yes_no, list, object    texts are never empty, except "any_text"
##   number, number 0 1                   from 0 to 1. Leave out the last figure for no upper limit
##   whole 0 3                            the same without a fraction
##   one_of a|b                           one of these texts
##   texts, spot, range                   a list of texts, [x, y] on the map, [least, most]
##   amounts                              an object of numbers from 0 up, such as {"grain": 1}
const LONGEST_PLACE_NAME := 18
const LAW := {"name": "text", "description": "text"}
const ENTRIES := {
	"docks.json": {
		"companies": {"name": "text", "text": "text", "from": "one_of own|kin|refuge|stranger", "weight": "number 0", "people": "number 10", "price?": "number", "fare?": "number 0", "crop?": "yes_no", "lost": "number 0 1", "classes": "amounts",
			"militancy?": "number 0 10", "expects?": "number 0", "brides?": "number 0 1", "estates?": "object", "sickness?": "number 0 1", "here?": "yes_no", "needs?": "one_of after_war|woods", "strange?": "yes_no"},
		"years": {"name": "text", "says": "text", "weight": "number 0", "months": "list", "price?": "amounts", "people?": "amounts", "always?": "text", "lost?": "number 0", "arrivals?": "number 0", "war?": "yes_no"}},
	"goods.json": {"goods": {"name": "text", "type": "one_of Agricultural|Mineral|Manufactured|Artisan|Luxury", "base_price": "number 0.01",
		"bulk": "number 0", "spoilage": "number 0 1", "reserve": "number 0", "start_stock": "number 0"}},
	"jobs.json": {"jobs": {"name": "text", "class": "text", "makes": "text", "amount": "number 0", "uses": "amounts", "building": "text",
		"field?": "yes_no", "gang_work?": "number 0", "wears_out?": "number 0 1", "needs_way?": "text", "building_name?": "text", "shares?": "text",
		"opened_by?": "text", "grounds?": "texts", "institution?": "text", "closed_by?": "text", "extras?": "amounts", "without?": "number 0 1", "harbour?": "yes_no", "eats?": "number 0", "state_only?": "yes_no", "fixed?": "yes_no"}},
	"deposits.json": {"kinds": {"name": "text", "surface?": "number 1", "size": "number 1", "deep?": "number 1", "coins?": "number 0", "days?": "whole 1"},
		"jobs": {"usual": "text", "provinces": "object", "waits_for_pump?": "yes_no", "no_royalty?": "yes_no", "names?": "object"}},
	"methods.json": {"trades": {"machines?": "text", "output?": "amounts", "starts?": "text", "names?": "object", "power?": "one_of fuel"}},
	"classes.json": {"classes": {"name": "text", "color": "color", "awareness": "number 0", "rank": "whole -1", "can_serve": "yes_no", "can_become": "texts",
		"needs": "object", "comforts?": "amounts", "home_goods?": "amounts", "owned?": "yes_no", "births?": "number 0", "measured_by?": "text", "plain_life?": "number 0"}},
	"cultures.json": {
		"families": {"name": "text", "distance": "number 0 1", "about": "text", "within?": "text"},
		"cultures": {"name": "text", "name_start": "text", "name_end": "text", "family?": "text", "parents?": "texts", "color": "color", "genes": "text", "varies": "object",
			"prizes": "object", "inspired_by": "text", "origins": "text", "character": "text", "reasons": "text", "way?": "text", "favourite": "text"}},
	"intoxicants.json": {"peoples": {"beer?": "number 0 1", "wine?": "number 0 1", "spirits?": "number 0 1", "tobacco?": "number 0 1", "names?": "object"}},
	"faiths.json": {"faiths": {"name": "text", "group": "text", "color": "color", "converts": "number 0", "related": "amounts", "about": "text"}},
	"units.json": {"units": {"name": "text", "category": "one_of soldiers|supply|ships", "weapons_per_man": "number 0", "gunpowder_per_man": "number 0",
		"pay_per_man": "number 0", "description": "text", "carries?": "amounts", "harbour?": "whole 0 3", "muster_days?": "whole 0", "goods?": "amounts", "fights?": "number 0",
		"men?": "whole 1", "guns?": "number 0", "catches_daily?": "number 0 1", "tech?": "text", "near_home?": "yes_no", "fuel_per_man?": "number 0",
		"arms?": "one_of small_arms|guns|trade_arms", "uniform?": "yes_no", "society?": "text", "fights_on?": "amounts", "fights_at_home?": "number 0", "fights_alone?": "number 0 1", "landing_morale?": "number 0 1", "fights_landing?": "number 0", "rations_ashore?": "number 0", "open_ground?": "texts",
		"holds_land?": "yes_no", "stays?": "yes_no", "march?": "number 0.1", "fodder?": "number 0", "lives_off_land?": "yes_no", "keeps?": "amounts"}},
	"patterns.json": {"patterns": {"name": "text", "arms": "one_of small_arms|guns|trade_arms", "tech?": "text", "until?": "text", "first": "whole", "strength": "number 0", "horse?": "number 0",
		"needs": "amounts", "gunpowder?": "number 0", "march?": "number 0.1", "about": "text"}},
	"countries.json": {"countries": {"name": "text", "capital": "text", "map_name": "any_text", "color": "color", "treasury": "number 0", "tax": "number 0 1",
		"land_law": "text", "border_law": "text", "meeting_law": "text", "rank_law": "text", "press_law": "text", "trade_law": "text", "works_law": "text", "mining_law": "text", "drink_law": "text", "household_law": "text", "faith_law": "text", "peoples_law": "text", "marriage_law": "text", "caste_law": "text",
		"slavery_law": "text", "slave_trade_law": "text", "slave_owners_law": "text", "immigration_law": "text", "tariff": "text", "first_people": "any_text", "style": "one_of native|colonizer",
		"ruler": "text", "assembly?": "object", "privileges?": "object", "homeland?": "yes_no", "beliefs?": "object", "taxes?": "amounts", "customs?": "texts",
		"society?": "text", "learning?": "text", "factors?": "texts"}},
	"provinces.json": {"provinces": {"name": "text", "number": "whole 0 32510", "km2": "whole 1", "area": "text", "ground": "text", "owner": "any_text", "center": "spot", "description": "any_text",
		"worth": "one_of Poor|Fair|Good|Rich", "known_for": "texts", "fertility": "number 0 2", "neighbours": "texts", "slots": "amounts", "pops": "list",
		"harbour?": "whole 0 3", "granary?": "whole 0 3", "town_works?": "whole 0 2", "mint?": "yes_no", "defences?": "whole 0 3"}},
	"areas.json": {"areas": {"name": "text", "region": "text"}},
	"regions.json": {"regions": {"name": "text"}},
	"province_names.json": {"names": {}},   ## Its keys are peoples and families. See _check_place_names.
	"land.json": {"provinces": {"size": "number 1", "trees": "number 0 1", "wet": "number 0 1", "steep": "number 0 1", "rain": "number 0 2"}},
	"rivers.json": {"rivers": {"name": "text", "capacity": "whole 1", "provinces": "amounts", "links": "list"}},
	"lakes.json": {"lakes": {"name": "text", "km2": "whole 1", "salt": "yes_no", "center": "spot", "provinces": "texts"}},
	"sea_tiles.json": {"tiles": {"name": "text", "number": "whole 0 32510", "center": "spot", "neighbours": "object", "coasts": "object"}},
	"histories.json": {"nations": {"called": "text", "government": "text", "story": "text", "timeline": "list", "neighbours": "object"}},
	"news.json": {"kinds": {"name": "text", "title": "text", "setting": "one_of pause|show|list", "important": "yes_no", "color": "color"}},
	"alerts.json": {"kinds": {"name": "text", "icon": "text", "urgent": "yes_no", "when": "text"}},
	"sounds.json": {"sounds": {"name": "text", "file": "any_text"}},
	"rulers.json": {"rulers": {"diplomacy": "object", "name": "text", "description": "text", "saves": "number 0", "lowest_tax": "number 0 1", "highest_tax": "number 0 1",
		"land": "number 0", "works": "number 0", "granary": "one_of always|when_rich|never", "listens": "number 0 1", "reforms?": "number 0 1", "strangers": "one_of ignore|welcome|guard",
		"war?": "object", "claims?": "object", "neutral?": "yes_no", "client?": "texts", "spends?": "object"}},
	"former_nations.json": {"nations": {"name": "text", "map_name": "text", "areas": "texts", "people": "text", "ended": "whole", "style": "one_of native|colonizer", "color?": "color",
		"government": "text", "story": "text", "lasting?": "yes_no"}},
	"clients.json": {
		"origins": {"name": "text", "militancy": "number -10 10", "liberty": "number", "words": "text"},
		"types": {"name": "text", "words": "text", "title": "text", "effect": "text", "tribute": "number 0 1", "tariff?": "number 0", "ruler": "text", "where": "object", "laws?": "object",
			"assembly?": "yes_no", "always_follows?": "yes_no", "effects?": "object", "copies_laws?": "yes_no", "grows?": "yes_no", "consciousness?": "number", "garrison_people?": "number 1",
			"garrison_control?": "number 0 1", "ends_after?": "whole 1", "becomes?": "text", "estates": "object",
			"follows?": "one_of always|defence|never", "spares_its_faith?": "yes_no", "trade_dues?": "number 0 1", "trade_tribute?": "number 0 1", "fixed_tribute?": "number 0 1", "squeezes?": "object",
			"calms_its_faith?": "number", "shuts_out?": "number", "hospital?": "number 0 1", "learning?": "text", "seats?": "text", "assembly_name?": "text", "tariffs?": "text", "land?": "object",
			"grudges?": "object", "grudges_of_slaveholders?": "yes_no", "taking_back?": "object", "wakes_enslaved?": "number", "paid_by?": "text", "settlers_yearly?": "object", "bankrupt_months?": "whole 1",
			"debt_months?": "number 0", "own_people?": "yes_no", "grows_from?": "object", "final?": "yes_no", "liberty?": "number"}},
	"events.json": {"events": {"title": "text", "about": "object", "when": "object", "otherwise": "text", "text": "text", "answers": "object", "usual_wait_months?": "number 1",
		"again_after_years?": "number 0", "urgent?": "yes_no", "precedent?": "yes_no", "wordings?": "object", "at_once?": "list", "picture?": "text"}},
	"institutions.json": {
		"institutions": {"name": "text", "from": "whole", "feeds": "object", "feeds_text": "text", "effects": "object", "about": "text", "starts_in?": "texts", "needs?": "object",
			"born?": "text", "objects?": "text", "militancy?": "object", "consciousness?": "number", "changes?": "text", "waits_for?": "text", "coastal?": "yes_no", "pace?": "number 0", "elsewhere_from?": "number", "after?": "texts"},
		"places": {"name": "text", "holds": "texts", "beyond": "number 0", "ports": "one_of homelands|all", "edge?": "one_of west", "spot?": "spot", "fallback?": "yes_no"}},
	"research.json": {"techs": {"name": "text", "age": "whole 1 4", "year": "whole", "about": "text", "institution?": "text", "after?": "texts", "effects?": "object", "literacy?": "number", "consciousness?": "number",
		"need?": "object", "supplies?": "object", "opens?": "texts", "changes?": "text", "starts_in?": "texts", "masters?": "object", "waits_for?": "text", "cost?": "number 0.1", "society?": "text", "useful_with?": "one_of coast|fort|foot"}},
	"decisions.json": {"decisions": {"title": "text", "about": "object", "shown": "object", "needs": "object", "text": "any_text", "done": "any_text", "effects": "list",
		"ruler?": "object", "again_after_years?": "number 0", "news?": "text"}},
	"customs.json": {"customs": {"name": "text", "estate": "text", "effects": "object", "about": "text", "ended": "text"}},
	"estates.json": {
		"estates": {"name": "text", "color": "color", "about": "text", "bodies": "object", "policies": "object", "gifts": "object", "threats": "object",
			"projects": "list", "privileges": "object", "lends?": "yes_no", "embargo?": "number"},
		"temperaments": {"name": "text", "description": "text", "swing?": "number 0", "wakes?": "number 0", "opposes?": "number 0", "bargains?": "number 0", "saves?": "number 0", "paid?": "number 0"},
		"people": {"women": "texts", "men": "texts", "last": "texts"}},
	"households.json": {"reasons": {"text": "text", "classes?": "texts", "customs?": "texts", "faiths?": "texts", "regent?": "yes_no"}},
	"standing.json": {"standings": {"name": "text", "militancy": "number", "tax": "number 0", "barred": "texts", "voice": "number 0", "seats": "yes_no", "enters": "yes_no",
		"joins": "number 0", "about": "text", "leave_yearly?": "number 0 1", "seized?": "number 0"}},
	"revolts.json": {"kinds": {"name": "text", "cause": "text", "who": "text", "spark": "text"}},
	"mixing.json": {"origins": {"name": "text", "years": "number 0", "met": "text", "about": "text", "way?": "text", "customs?": "object", "always?": "texts", "consciousness?": "number 0 10"},
		"policies": {"name": "text", "verb": "text", "marries": "number 0", "joins": "number 0", "keeps_ways?": "yes_no", "coins_yearly": "number 0.001", "militancy": "number -10 10", "closed_militancy?": "number 0 10", "felt": "text", "about": "text"}},
	"settling.json": {"answers": {"settlers_die": "number", "natives_die": "number", "go_home": "number", "trust": "number", "price": "number", "quarrel": "number", "militancy": "number"}},
}
## Laws hold many settings of their own, so only what every law of a kind needs is checked.
const LAWS := {"marriage": ["mixing"], "peoples": ["primary"], "castes": [], "slavery": [], "slave_trade": [], "slave_owners": [], "immigration": [], "faith": ["conversion", "arrivals"], "rank": [], "press": [], "household": ["paid_work"], "trade": ["pushes_away", "advantage"], "works": [], "mining": ["royalty_to"], "drink": ["duty"],
	"meetings": ["years", "control"], "land": ["clearing", "improving", "wanted_spare"], "border": ["leaves", "trust", "quarrels"]}

## Conditions of events and decisions.
const CONDITIONS := {"for_years": "number 0", "people_over": "number 0", "share_of_country_over": "number 0 1", "has_primary": "yes_no", "is_primary": "yes_no",
	"mostly_enslaved": "yes_no", "standing_in": "texts", "can_be_named": "yes_no", "has_charter": "yes_no", "rules_of_people": "number 0 1", "won_of_people": "number 0 1", "proclaimed": "yes_no", "primary_settled": "yes_no", "leads_faith_over": "number 0 1",
	"angry_over": "number 0 10", "burned_timber": "yes_no", "aware_over": "number 0 10", "years_since_custom": "number 0", "stills_stopped": "yes_no", "grain_stills_over": "number 0", "hungry_area_over": "number 0 1"}
## Effects of events and decisions, by type.
const EFFECTS := {
	"militancy": {"whose": "one_of them|neighbours", "points": "number -10 10", "years?": "number 1", "why": "text"},
	"consciousness": {"whose": "one_of them", "monthly": "number -1 1", "why": "text"},
	"estates": {"estates": "texts", "points": "number -100 100", "why": "text"},
	"leave": {"share": "number 0 1", "to": "one_of stateless|abroad"},
	"burning": {"rule": "one_of stop|wild_only"},
	"upkeep": {"coins": "number 0", "label": "text"},
	"price": {"coins": "number 0", "least": "number 0"},
	"ships": {"times": "number 0", "years?": "number 1"},
	"serve": {},
	"primary": {"old?": "text", "by_force?": "yes_no"},
	"standing": {"steps": "whole -5 5", "by_force?": "yes_no"},
	"charter": {"rights_less?": "whole 0"},
	"end_charter": {},
	"faith": {},
	"quarrel": {"answer": "text"},
	"hunting": {"answer": "one_of reserve|teach"},
	"debt": {"answer": "one_of terms|pledge|refuse"},
	"town": {"close": "yes_no"},
	"water": {"first": "one_of fields|boats|mills"},
	"calm_enslaved": {},
	"stills": {},
	"proclaim": {},
	"unite": {"answer": "one_of yes|no", "standing?": "number -100 100"},
	"guide": {"side": "one_of old|new"},
	"end_custom": {"points": "number -100 100"},
}
const ANSWER := {"label": "text", "suits": "range", "done": "any_text", "effects": "list"}
const WORDING := {"title": "text", "text": "text", "picture?": "text"}
const ABOUT := {"them": "text", "people?": "yes_no", "quarrel?": "yes_no", "way?": "text", "custom?": "yes_no", "nation?": "yes_no"}
const TIMELINE := {"year": "whole", "text": "text"}
## Entries that stand in a list and have no id.
const LISTS := {
	"arrivals.json": {"waves": {"culture": "text", "from": "whole", "yearly": "number 0", "classes": "amounts", "to?": "texts", "never?": "texts", "sponsored?": "yes_no",
		"vowed?": "yes_no", "open_countries_only?": "yes_no", "until?": "whole", "clan?": "whole 1"}},
	"roads.json": {"roads": {"from": "text", "to": "text", "level": "whole 1 5"}},
}

## What the interface can play a sound for. Each stands in sounds.json, and is named in the ui files where it plays.
const SOUND_ACTIONS := ["click", "map", "open", "close", "confirm", "march", "build_start", "battle", "refused", "news"]

const RULES := "res://simulation/rule_shapes.json"
## Files with single settings. The value names the parts to leave alone, because they are lists of entries.
const RULE_FILES := {
	"assembly.json": [], "claims.json": [], "clergy.json": ["leaning/faith"], "clients.json": ["origins", "types"], "diplomacy.json": ["pacts"], "encyclopedia.json": [],
	"estates.json": ["buildings/manor/names", "estates", "temperaments", "people"], "events.json": ["events"], "faiths.json": ["faiths", "followers", "states"], "homeland.json": ["buys", "sells"], "institutions.json": ["institutions", "places"],
	"debt.json": ["banks/starts", "regular"], "mint.json": ["strikes/places"], "docks.json": ["companies", "years"],
	"hospital.json": [], "spending.json": [], "intoxicants.json": ["peoples"], "households.json": ["reasons", "customs/by_people", "customs/by_faith", "customs/by_family", "anger"], "markets.json": [], "food.json": ["subsidies"], "fuel.json": ["homes/ground"], "fishing.json": [], "deposits.json": ["kinds", "jobs", "rules/cheaper"], "methods.json": ["trades", "owners/pays_for"], "land.json": ["starts", "provinces", "towns/spread"], "public_works.json": ["governor/goods"], "revolts.json": ["kinds"], "research.json": ["techs", "ages", "work", "literacy/faiths", "literacy/starts", "literacy/always"], "rules.json": ["tariffs", "living_scale/levels"],
	"settling.json": ["kinds", "ways", "answers"], "slave_trade.json": ["peoples"], "standing.json": ["standings", "rights", "duties"], "nations.json": [], "patterns.json": ["patterns"], "war.json": [], "water.json": [], "tribes.json": [], "ways.json": ["ways"], "mixing.json": ["origins", "suits", "peoples", "apart/customs", "policies"],
}
static var _rules := {}


static func check_file(file: String, data: Dictionary) -> Array[String]:
	## Everything wrong with the shape of one data file.
	var problems: Array[String] = []
	for section: String in ENTRIES.get(file, {}):
		if not data.get(section) is Dictionary:
			problems.append("%s needs a section called \"%s\", written in { }." % [file, section])
			continue
		for id: String in data[section]:
			check(data[section][id], ENTRIES[file][section], file, id, problems, file == "province_names.json")
	if RULE_FILES.has(file):
		if _rules.is_empty():
			_rules = JSON.parse_string(FileAccess.get_file_as_string(RULES))
		_compare(data, _rules.get(file, {}), file, "", problems)
	match file:
		"laws.json":
			for kind: String in LAWS:
				if not data.get(kind) is Dictionary:
					problems.append("laws.json needs a section called \"%s\", written in { }." % kind)
					continue
				for law: String in data[kind]:
					var shape := LAW.duplicate()
					for number: String in LAWS[kind]:
						shape[number] = "one_of land|state" if number == "royalty_to" else "number"
					check(data[kind][law], shape, file, "%s, %s" % [kind, law], problems, true)
		"events.json":
			if data.get("events") is Dictionary:
				for id: String in data.events:
					if data.events[id] is Dictionary:
						_check_event(data.events[id], id, problems)
		"decisions.json":
			if data.get("decisions") is Dictionary:
				for id: String in data.decisions:
					if data.decisions[id] is Dictionary:
						_check_decision(data.decisions[id], id, problems)
		"histories.json":
			for id: String in data.get("nations", {}):
				if data.nations[id] is Dictionary and data.nations[id].get("timeline") is Array:
					for i in data.nations[id].timeline.size():
						check(data.nations[id].timeline[i], TIMELINE, file, "%s, line %d of the timeline" % [id, i + 1], problems)
		"sounds.json":
			if data.get("sounds") is Dictionary:
				for action: String in SOUND_ACTIONS:
					if not data.sounds.has(action):
						problems.append("sounds.json has no \"%s\"." % action)
				for action: String in data.sounds:
					if not action in SOUND_ACTIONS:
						problems.append("sounds.json has \"%s\", which the game does not know.%s" % [action, _nearest(action, SOUND_ACTIONS)])
		"provinces.json":
			_check_pops(data, problems)
		"province_names.json":
			_check_place_names(data, problems)
		"sea.json":
			for list: String in ["coasts", "to_west_edge", "distance"]:
				if not data.get(list) is Array or data[list].is_empty():
					problems.append("sea.json needs a list called \"%s\", written in [ ]." % list)
	for list: String in LISTS.get(file, {}):
		if not data.get(list) is Array:
			problems.append("%s needs a list called \"%s\", written in [ ]." % [file, list])
			continue
		for i in data[list].size():
			check(data[list][i], LISTS[file][list], file, "%s, number %d" % [list, i + 1], problems)
	return problems


static func check(entry: Variant, shape: Dictionary, file: String, id: String, problems: Array[String], more_allowed := false) -> bool:
	## Compares one entry with its shape. Returns whether it fits.
	if not entry is Dictionary:
		problems.append("%s: \"%s\" should be written in { }, but it is %s." % [file, id, _say(entry)])
		return false
	var before := problems.size()
	for key: String in shape:
		var name := key.trim_suffix("?")
		if not entry.has(name):
			if name == key:
				problems.append("%s: \"%s\" has no \"%s\"." % [file, id, name])
			continue
		var wrong := problem_with(entry[name], shape[key])
		if wrong != "":
			problems.append("%s: \"%s\" of \"%s\" %s, but it is %s." % [file, name, id, wrong, _say(entry[name])])
	if not more_allowed:
		for key: String in entry:
			if not shape.has(key) and not shape.has(key + "?") and not key.ends_with("_help"):
				problems.append("%s: \"%s\" has \"%s\", which the game does not know.%s" % [file, id, key, _nearest(key, shape.keys())])
	return problems.size() == before


static func problem_with(value: Variant, kind: String) -> String:
	## What a value should be, or "" if it is right.
	var parts := kind.split(" ")
	match parts[0]:
		"text":
			return "" if value is String and value.strip_edges() != "" else "should be a text in quotes that is not empty"
		"any_text":
			return "" if value is String else "should be a text in quotes"
		"color":
			return "" if value is String and Color.html_is_valid(value) else "should be a colour such as \"#3f7fe0\""
		"yes_no":
			return "" if value is bool else "should be true or false, without quotes"
		"list":
			return "" if value is Array else "should be a list in [ ]"
		"object":
			return "" if value is Dictionary else "should be written in { }"
		"one_of":
			var choices := parts[1].split("|")
			return "" if value is String and value in choices else "should be one of these: %s" % ", ".join(choices)
		"texts":
			return "" if value is Array and value.all(func(one: Variant) -> bool: return one is String) else "should be a list of texts, such as [\"grain\", \"fish\"]"
		"amounts":
			return "" if value is Dictionary and value.values().all(func(one: Variant) -> bool: return _is_number(one) and one >= 0) else "should be names with a number from 0 up for each, such as {\"grain\": 1}"
		"spot":
			return "" if _are_numbers(value, 2) and value[0] >= 0 and value[0] <= 3000 and value[1] >= 0 and value[1] <= 2150 \
				else "should be a spot on the map, [0 to 3000, 0 to 2150]"
		"range":
			return "" if _are_numbers(value, 2) and value[0] >= 0 and value[0] <= value[1] and value[1] <= 1 else "should be two numbers from 0 to 1, the smaller one first"
	var least := float(parts[1]) if parts.size() > 1 else -INF
	var most := float(parts[2]) if parts.size() > 2 else INF
	var whole := parts[0] == "whole"
	if _is_number(value) and value >= least and value <= most and (not whole or value == floorf(value)):
		return ""
	var words := "should be a whole number" if whole else "should be a number"
	if parts.size() > 2:
		words += " from %s to %s" % [parts[1], parts[2]]
	elif parts.size() > 1:
		words += " of at least %s" % parts[1]
	return words


static func check_words(text: Variant, file: String, id: String, problems: Array[String]) -> void:
	## Finds words in { } that the game cannot fill in.
	if not text is String:
		return
	for part: String in text.split("{").slice(1):
		var word := part.get_slice("}", 0)
		if not part.contains("}") or not word in EffectMechanic.WORDS:
			problems.append("%s: a text of \"%s\" has {%s}, which the game cannot fill in. It knows {%s}." % [file, id, word.left(20), "}, {".join(EffectMechanic.WORDS)])


static func shape_of(value: Variant, skip: Array, path := "") -> Variant:
	## What rule_shapes.json says about a value: the kind of every setting in it.
	if value is Dictionary:
		var shape := {}
		for key: String in value:
			var here := key if path == "" else path + "/" + key
			if not key.ends_with("_help") and not here in skip:
				shape[key] = shape_of(value[key], skip, here)
		return shape
	if value is Array:
		return "list"
	if value is bool:
		return "yes_no"
	return "any_text" if value is String else "number"


# --- The parts ---

static func _compare(value: Variant, shape: Variant, file: String, path: String, problems: Array[String]) -> void:
	if shape is String:
		var wrong := problem_with(value, shape)
		if wrong != "":
			problems.append("%s: the setting \"%s\" %s, but it is %s." % [file, path, wrong, _say(value)])
		return
	if not value is Dictionary:
		problems.append("%s: \"%s\" should be written in { }, but it is %s." % [file, path, _say(value)])
		return
	for key: String in shape:
		var here := key if path == "" else path + "/" + key
		if value.has(key):
			_compare(value[key], shape[key], file, here, problems)
		else:
			var others: Array = value.keys().filter(func(other: String) -> bool: return not shape.has(other) and not other.ends_with("_help"))
			problems.append("%s: the setting \"%s\" is missing.%s" % [file, here, _nearest(key, others, "Is it \"%s\", misspelled?")])


static func _check_event(event: Dictionary, id: String, problems: Array[String]) -> void:
	var file := "events.json"
	for key: String in ["title", "text"]:
		check_words(event.get(key), file, id, problems)
	if check(event.get("about", {}), ABOUT, file, id + ", about", problems):
		check_words(event.about.them, file, id, problems)
		if ["people", "quarrel", "way"].filter(func(what: String) -> bool: return event.about.has(what)).size() != 1:
			problems.append("events.json: \"about\" of \"%s\" needs exactly one of these: people, quarrel, way." % id)
	if not event.get("urgent", false) and not event.has("usual_wait_months"):
		problems.append("events.json: \"%s\" has no \"usual_wait_months\". Only urgent events, which the code sets off, can do without." % id)
	_check_conditions(event.get("when"), file, id, problems)
	if event.has("at_once"):
		_check_effects(event.at_once, file, id + ", at_once", problems)
	if event.get("wordings", {}) is Dictionary:
		for culture: String in event.get("wordings", {}):
			var where := "%s, wording for %s" % [id, culture]
			if check(event.wordings[culture], WORDING, file, where, problems):
				check_words(event.wordings[culture].title, file, where, problems)
				check_words(event.wordings[culture].text, file, where, problems)
	if not event.get("answers") is Dictionary:
		return
	for choice: String in event.answers:
		var where := "%s, answer %s" % [id, choice]
		if check(event.answers[choice], ANSWER, file, where, problems):
			check_words(event.answers[choice].label, file, where, problems)
			check_words(event.answers[choice].done, file, where, problems)
			_check_effects(event.answers[choice].effects, file, where, problems)


static func _check_decision(decision: Dictionary, id: String, problems: Array[String]) -> void:
	var file := "decisions.json"
	for key: String in ["title", "text", "done"]:
		check_words(decision.get(key), file, id, problems)
	if check(decision.get("about", {}), ABOUT, file, id + ", about", problems):
		check_words(decision.about.them, file, id, problems)
	_check_conditions(decision.get("shown"), file, id, problems)
	_check_conditions(decision.get("needs"), file, id, problems)
	_check_effects(decision.get("effects"), file, id, problems)
	if decision.get("ruler") is Dictionary:
		var by_chance: bool = decision.ruler.has("chance")
		check(decision.ruler, {"chance": "number 0 1", "spare": "number 0"} if by_chance else {"listens": "number 0 1", "angry_over": "number 0 10"}, file, id + ", ruler", problems)


static func _check_conditions(conditions: Variant, file: String, id: String, problems: Array[String]) -> void:
	if not conditions is Dictionary:
		return   ## Already told.
	for what: String in conditions:
		if not CONDITIONS.has(what):
			problems.append("%s: \"%s\" has an unknown condition \"%s\".%s" % [file, id, what, _nearest(what, CONDITIONS.keys())])
			continue
		var wrong := problem_with(conditions[what], CONDITIONS[what])
		if wrong != "":
			problems.append("%s: the condition \"%s\" of \"%s\" %s, but it is %s." % [file, what, id, wrong, _say(conditions[what])])


static func _check_effects(effects: Variant, file: String, id: String, problems: Array[String]) -> void:
	if not effects is Array:
		return
	for i in effects.size():
		var effect: Variant = effects[i]
		var where := "%s, effect %d" % [id, i + 1]
		if not effect is Dictionary or not effect.get("type") is String:
			problems.append("%s: \"%s\" needs a \"type\"." % [file, where])
		elif not EFFECTS.has(effect.type):
			problems.append("%s: \"%s\" has an unknown type \"%s\".%s" % [file, where, effect.type, _nearest(effect.type, EFFECTS.keys())])
		else:
			var shape: Dictionary = EFFECTS[effect.type].duplicate()
			shape.type = "text"
			check(effect, shape, file, "%s (%s)" % [where, effect.type], problems)


static func _check_place_names(data: Dictionary, problems: Array[String]) -> void:
	if not data.get("names") is Dictionary:
		return
	for id: String in data.names:
		if not data.names[id] is Dictionary:
			continue
		for people: String in data.names[id]:
			var name: Variant = data.names[id][people]
			var wrong := problem_with(name, "text")
			if wrong == "" and name.length() > LONGEST_PLACE_NAME:
				wrong = "should have at most %d characters" % LONGEST_PLACE_NAME
			if wrong != "":
				problems.append("province_names.json: the %s name of \"%s\" %s, but it is %s." % [people, id, wrong, _say(name)])


static func _check_pops(data: Dictionary, problems: Array[String]) -> void:
	if not data.get("provinces") is Dictionary:
		return
	for id: String in data.provinces:
		if not data.provinces[id] is Dictionary or not data.provinces[id].get("pops") is Array:
			continue
		for group: Variant in data.provinces[id].pops:
			if not group is Dictionary or not group.get("culture") is String:
				problems.append("provinces.json: a group of pops in \"%s\" has no \"culture\"." % id)
				continue
			for key: String in group:
				if key != "culture" and problem_with(group[key], "whole 0") != "":
					problems.append("provinces.json: the %s of the %s in \"%s\" should be a whole number of pops, but it is %s." % [key, group.culture, id, _say(group[key])])


# --- Words ---

static func _is_number(value: Variant) -> bool:
	return value is float or value is int


static func _are_numbers(value: Variant, count: int) -> bool:
	return value is Array and value.size() == count and value.all(_is_number)


static func _say(value: Variant) -> String:
	if value == null:
		return "null"
	if value is Dictionary:
		return "written in { }" if not value.is_empty() else "{ }"
	var words := JSON.stringify(value)
	return words if words.length() <= 60 else words.left(57) + "..."


static func _nearest(word: String, known: Array, question := "Did you mean \"%s\"?") -> String:
	var best := ""
	var closest := 0.55
	for other: String in known:
		var name := other.trim_suffix("?")
		if name.similarity(word) > closest:
			closest = name.similarity(word)
			best = name
	return " " + question % best if best != "" else ""
