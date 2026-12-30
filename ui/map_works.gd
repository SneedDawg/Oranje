class_name MapWorks
extends Control
## The little building sites on the map, one in each province where something is being built or land is cleared, with a bar
## for how much is done. The workmen swing their tools while days pass and stand still when the work does.
## This only shows the work. It changes nothing in the game. The pictures are map/works.png, made by works.js.

const FRAME := 1.0 / 7.0       ## Seconds between drawings.
const POSES := 4               ## Of a workman, for one swing of his tool.
const FIGURE_HEIGHT := 10.0    ## Of one man, in units of the drawings.
const SITES := {               ## Kind of site -> the tool of its workman, and where he stands, in units of the drawings.
	"build": {"tool": "hammer", "at": Vector2(-8.8, 2.6)},
	"clearing": {"tool": "axe", "at": Vector2(-2.2, 1.8)},
	"digging": {"tool": "pick", "at": Vector2(0.6, 2.0)}}
const DUG := ["road", "banks", "canal", "boats", "drain", "terrace"]   ## Public works, land works and water works that are mostly digging.
const FIELDS := ["grain", "wool", "fiber", "cotton", "sugar_cane", "tobacco", "dyes", "wine", "timber"]   ## Goods of jobs that need cleared land.
const SHORES := ["fish", "lamp_oil"]   ## Goods of jobs that need sheds on the shore. Other goods from the land are dug up.
const DONE := Color("f0bb3c")
const STOPPED := Color("a39a8c")

var state: GameState
var map: MapView
var running := false           ## Whether days are passing.

var _sites: Array[Dictionary] = []   ## See refresh.
var _clock := 0.0
var _since := 0.0
var _busy := false             ## Whether any workman in view was at work when last drawn.
var _pictures: Dictionary
var _dots: float
var _sheet: Texture2D = load("res://map/works.png")


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var atlas: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://map/works.json"))
	_pictures = atlas.pictures
	_dots = atlas.dots


func refresh() -> void:
	## Call when work may have begun or ended. Notes for each province with work: {province, works}, and for each of its works
	## {kind, stopped, project, left, whole}, where left is the name of the number in project that counts down from whole.
	var by_province := {}
	for country: Country in state.countries.values():
		for province in country.provinces:
			var works: Array[Dictionary] = []
			var project := province.public_work
			if not project.is_empty():
				works.append({"kind": _kind_of_public(project), "project": project, "left": "labour", "whole": project.labour_total,
					"stopped": project.months > 0 and project.get("crew", 0.0) <= 0.0})
			var held := RebellionMechanic.is_held(state, province.id)
			for building in province.construction:
				works.append({"kind": _kind_of_building(building), "project": building, "left": "days_left", "whole": _days_of(building, province), "stopped": held})
			if not works.is_empty():
				by_province[province] = works
		var water := country.water_work
		if not water.is_empty():   ## It reaches many provinces. The site stands in the middle one.
			var middle: Province = state.provinces[water.provinces[water.provinces.size() / 2]]
			by_province.get_or_add(middle, []).append({"kind": "digging" if water.kind in DUG else "build", "project": water, "left": "months",
				"whole": state.water_rules.years * 12.0, "stopped": water.get("waits", false)})
	_sites.clear()
	for province: Province in by_province:
		_sites.append({"province": province, "works": by_province[province]})
	_sites.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.province.center.y < b.province.center.y)
	queue_redraw()


func _process(delta: float) -> void:
	if not running or not _busy:
		return
	_since += delta
	if _since < FRAME:
		return
	_clock += minf(_since, 0.3)
	_since = 0.0
	queue_redraw()


static func _kind_of_public(project: Dictionary) -> String:
	if project.kind == "land":
		return "digging" if project.to in DUG else "clearing"
	return "digging" if project.kind in DUG else "build"


func _kind_of_building(building: Dictionary) -> String:
	if building.job == "clearing":
		return "clearing"
	if building.job in EstateBuildingMechanic.KINDS:
		return "build"
	var job: Dictionary = state.jobs[building.job]
	if job.makes in FIELDS:
		return "clearing"
	if job.building == "state":
		return "clearing"
	return "digging" if job.building in ["land", "mine"] and job.makes not in SHORES else "build"


func _days_of(building: Dictionary, place: Province) -> float:
	if building.job == "clearing":
		return state.land_rules.works.estate_days
	if building.has("farm"):
		return building.farm
	if building.job in EstateBuildingMechanic.KINDS:
		return EstateBuildingMechanic.days(state, building.job)
	if building.has("shafts"):
		return MineMechanic.deposit(state, place, building.job).days
	if building.has("method"):
		return MethodMechanic.about(state, building.method).days
	return BuildingMechanic.days(state, building.job)


static func _part_done(work: Dictionary) -> float:
	return clampf(1.0 - work.project[work.left] / maxf(work.whole, 1.0), 0.0, 1.0)


# --- Drawing ---

func _draw() -> void:
	_busy = false
	if state == null or map._zoom < MapView.MARKS_FROM:
		return
	var named := map._zoom >= MapView.NAMES_FROM
	var high := 7.5 + 4.7 * map._zoom   ## Of a man, in screen pixels.
	var view := Rect2(Vector2.ZERO, size).grow(high * 2.5)
	for site in _sites:
		var province: Province = site.province
		if not named and province.owner != state.player:   ## From further away only the player's own.
			continue
		var foot := (map.name_spot(province) if named else map.middle_of(province)) + Vector2(0.0, 17.0 + 1.45 * high if named else 0.7 * high)
		if not view.has_point(foot):
			continue
		if named and province.defences >= FortMechanic.fort_level(state):   ## Beside the sign of the fort.
			foot.x += 14.0 + 1.3 * high
		_draw_site(site, foot, high)


func _draw_site(site: Dictionary, foot: Vector2, high: float) -> void:
	## Shows the work that is nearest to its end. What ended since the last month is left out.
	var best := {}
	for work: Dictionary in site.works:
		if work.project[work.left] > 0 and (best.is_empty() or _part_done(work) > _part_done(best)):
			best = work
	if best.is_empty():
		return
	var done := _part_done(best)
	var pose := 0
	if not best.stopped:
		_busy = true
		pose = floori(_clock / FRAME + site.province.number * 1.7) % POSES
	var about: Dictionary = SITES[best.kind]
	_draw_picture(best.kind + str(mini(floori(done * 3.0), 2)), foot, high)
	_draw_picture(about.tool + str(pose), foot + about.at * high / FIGURE_HEIGHT, high)
	var bar := Rect2((foot + Vector2(-0.95, 0.5) * high).round(), Vector2(roundf(1.9 * high), 6.0))
	draw_rect(bar, Color("8f2016") if best.stopped else MapView.INK)
	bar = bar.grow(-1.0)
	draw_rect(bar, Color(MapView.PAPER, 1.0))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * done, bar.size.y)), STOPPED if best.stopped else DONE)
	var active := 0
	for work: Dictionary in site.works:
		if work.project[work.left] > 0:
			active += 1
	if active > 1:
		var tag := "+%d" % (active - 1)
		var font := get_theme_default_font()
		var tw := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 6.0
		var pill := Rect2(Vector2(bar.end.x + 3.0, bar.position.y - 4.0).round(), Vector2(tw, 13.0))
		draw_rect(pill, Color(MapView.PAPER, 0.94))
		draw_rect(pill, MapView.INK, false, 1.0)
		draw_string(font, pill.position + Vector2(0.0, 10.0), tag, HORIZONTAL_ALIGNMENT_CENTER, tw, 10, MapView.INK)


func _draw_picture(name: String, foot: Vector2, high: float) -> void:
	var picture: Array = _pictures[name]
	var scale_to := high / (FIGURE_HEIGHT * _dots)
	draw_texture_rect_region(_sheet, Rect2(foot - Vector2(picture[4], picture[5]) * scale_to, Vector2(picture[2], picture[3]) * scale_to),
		Rect2(picture[0], picture[1], picture[2], picture[3]))
