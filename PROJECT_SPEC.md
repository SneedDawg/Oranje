# Project Hughes: rulebook for a second AI

Grand strategy game set from 1650, in the spirit of EU5, Victoria 2 and Colonization. Godot **4.8**, GDScript only, **Compatibility renderer** (no Forward+ features).
Claude is the lead engineer and puts everything into the game. You deliver pictures, data entries, or a review.

## 1. How to deliver
- Work from the `main` branch of the GitHub repository. No other copy counts.
- One pull request for each task, or a zip with the same folder paths. Touch only the files the task names.
- Return **only new or changed entries** of a data file, never a whole file rebuilt from memory.
- Never rename or remove an id, a file, a key, a signal or a function.
- Before delivering, run `godot --headless --path . --import`, then `godot --headless --path . -s res://tests/check_files.gd`. It must say "The files are in order." GitHub runs the same check on every pull request.
- If something you need is missing, ask. Do not invent a key, an effect or a condition. The game refuses to start on unknown ones.

## 2. Folders
| Path | What it is | You may |
|---|---|---|
| `data/*.json` | All definitions. `_help` lines explain each file | Add or change entries when asked |
| `ui/events/` | Event pictures | Add |
| `sounds/` | Interface sounds, listed in `data/sounds.json` | Add when asked, with a line in `sounds/CREDITS.md`. Do not replace `ui_click.wav` without a task |
| `ui/skin/ledger/`, `ui/skin/ledger/icons/` | Frames and icons | Add icons, replace frames at the same size |
| `simulation/`, `simulation/mechanics/` | Rules, one file each. Know nothing of the interface | Rewrite one file, only when asked |
| `ui/*.gd` | Map and panels, built in code | Not without a task |
| `map/`, `portraits/` | Pictures that hold **data** | **Never touch** |
| `docs/look/` | Pictures of the approved style | Look |
| `docs/place-names/`, `drafts/` | How the new lands got their names. Done: the names are in `data/provinces.json`, `areas.json` and `regions.json`, which count from now on | Look |

Off limits: `simulation/simulation.gd`, `save_game.gd`, `data_loader.gd`, `data_shapes.gd`, `rule_shapes.json`, `data/portraits.json`, `data/sea.json`, `data/sea_tiles.json`, `project.godot`, every `.import` and `.uid` file.

## 3. Data files
Plain JSON: no comments, no trailing commas, UTF-8, tabs or two spaces as the file already does. Ids are `lower_snake_case`, ASCII, and never change.
The exact keys, types and limits of every entry are in `simulation/data_shapes.gd`. `?` marks an optional key. Main ones:

- **provinces**: name, number, km2 (size in square kilometres, measured from the map by `tools/map/provinces.py`, never typed by hand), area (an id in areas.json), ground, owner (`""` = no state), center `[x 0-3000, y 0-2150]`, description, worth (Poor, Fair, Good, Rich), known_for (goods, `harbour`, `canal`), fertility 0-2, neighbours, slots `{job: places}`, pops `[{culture, class: count}]`, harbour? 0-3, defences? 0-3.
  - One pop is 100 people, so counts are whole numbers. Neighbours must name each other. Enslaved pops need gentry in the same province.
  - **Do not add, remove or renumber provinces.** Their numbers are painted into the map, and saves break. Text, fertility, slots and pops are fine to change.
- **province names**: `{province id: {people or family: name}}`. See "Province names" below.
- **countries**: name, capital, map_name, color, treasury, tax 0-1, one id from `laws.json` for each law, tariff, first_people, style (native, colonizer), ruler. Do not add or remove countries: saves break.
- **goods**: name, type (Agricultural, Mineral, Manufactured, Artisan, Luxury), base_price, bulk, spoilage 0-1, reserve, start_stock. A new good needs a job that makes it and a use.
- **classes**: needs `{food, everyday, luxury}` for each month, and optional comforts `{good: share}`: how people split what they spend beyond their needs. The shares add up to 1.
- **jobs**: name, class, makes, amount, uses `{good: amount}`, building, and optional field, gang_work, wears_out, needs_way, building_name, shares (the job whose building it uses), opened_by (a name some tech opens), closed_by (the job ends once the nation can open this), extras and without (small amounts it also takes, and the share of output lost without them), harbour (the harbour works limit its places), eats (kept for the table by those who fish for themselves), state_only (estates never pay for one). Better working methods of works are in `methods.json`, and `starts` there names the method a trade has from its first day.
- **deposits.json**: `kinds` (surface, size, deep, coins and days of deep shafts, in places of 100) and, for each mine in jobs.json, which kind lies in which province. **fishing.json**: how many can fish on a coast and at each harbour, and what makes farmers take it up.
- **intoxicants**: for each people, the shares of beer, wine, spirits and tobacco among its habits, adding up to 1, and names? for its own words. Every new people needs an entry.
- **cultures**: names, family, color, 16-character genes, varies, prizes, favourite (a good id: what they spend most on beyond their needs), inspired_by, origins, character, reasons, way?.
- **sounds**: `{action: {name, file}}`. The actions are fixed: click, map, open, close, confirm, march, refused, news. Only change `file`: a name in `sounds/` without its ending, or `""` for silence. See "Sounds" below.
- **news kinds**: name, title, setting (pause, show, list), important, color.

There is **no modifiers file**. Lasting changes come from event and decision effects, laws, charters and customs.
These ids are named in code and must keep their meaning: all classes, all news kinds, all units, `grain`, `weapons`, `gunpowder`, `timber`, `lamp_oil`, `fuel`, `coal`, `steel`, `bar_iron`, `steelworks`, `grain_farm`, `forest`.

### Province names
`data/province_names.json` holds what a province is called once a nation of another people owns it. You may add entries to it when asked.
```json
{"names": {
  "kongshavn": {"tamrin": "Kingshaven"},
  "example_id": {"tamrin": "English-like name", "armance": "French-like name", "new_world": "one name for a whole broad family"}
}}
```
- **Which name shows:** the owner's primary people (`first_people`), then its family, then each wider family (`within`), then the name in `provinces.json`. For Tamrin that is `tamrin`, `low_coast`, `northsea`, `old_world`. A people born in the game from one parent uses its parent's names. Land without a state always shows the name in `provinces.json`. The names of areas never change.
- **Keys** are ids of peoples or families in `data/cultures.json`. Nothing else, and no country ids.
- **Write few entries.** Leave a province out if nobody would call it something else. Start with land next to another people's nation.
- The 466 provinces in `docs/place-names/places-to-name.csv` now have their final names and may get other names too.
- **Prefer a people to a family.** `low_coast` also holds Haverin, who are Dutch-like, so English-like names belong under `tamrin`. Use a family only if all its peoples would say the name.
- **A family name also reaches the people who gave the place its usual name.** `old_world` on Kongshavn would rename it for Ostren too, from the first day. Give that people its own line with the usual name, or do not use the family.
- **Names:** 1 to 18 characters, plain ASCII letters, spaces, hyphens and apostrophes. Adapt the usual name by sound (Otanotic, Ottanock) or by meaning (Hoogdijk, Highdyke). No name that another province has, there or in `provinces.json`.

### Events
Events name **conditions, never a country**. Never write an event for one nation only. `decisions.json` shares the conditions and effects.
```json
"example_id": {
  "title": "Smoke over {place}",
  "picture": "example_id",
  "about": {"people": true, "them": "{who}"},
  "when": {"has_primary": true, "is_primary": false, "angry_over": 4, "for_years": 2},
  "usual_wait_months": 24, "again_after_years": 20, "otherwise": "refuse",
  "text": "Two or three plain sentences.",
  "answers": {
    "grant": {"label": "Grant it", "suits": [0.5, 1.0], "done": "News afterwards.", "effects": [{"type": "standing", "steps": 1}]},
    "refuse": {"label": "Refuse", "suits": [0.0, 0.5], "done": "News afterwards.", "effects": [{"type": "militancy", "whose": "them", "points": 1.0, "years": 5, "why": "You refused them"}]}
  }
}
```
- `about` needs exactly one of `people: true`, `quarrel: true` or `way: "<id>"`, and always `them`.
- `suits` is the range of a computer ruler's `listens` (0-1) that picks the answer. The ranges together cover 0 to 1. `otherwise` names the default answer.
- Two or three answers, each with an effect and a real cost. `urgent` events are set off by code only. `picture` may be left out.
- **Conditions:** for_years, people_over, share_of_country_over (0-1), has_primary, is_primary, mostly_enslaved, standing_in [ids], can_be_named, has_charter, primary_settled, leads_faith_over (0-1), angry_over (0-10), aware_over (0-10), burned_timber, years_since_custom.
- **Effects:** militancy (whose them|neighbours, points, years?, why), consciousness (whose them, monthly, why), estates (estates [ids], points, why), leave (share, to stateless|abroad), burning (rule stop|wild_only), upkeep (coins, label), price (coins for each person, least), ships (times, years?), serve, primary (old?, by_force?), standing (steps, by_force?), charter (rights_less?), end_charter, faith, quarrel (answer), calm_enslaved, end_custom (points), water (first fields|boats|mills; only for `river_low`).
- **Words in texts:** {who} {place} {people} {share} {primary} {country} always work. {custom} and {faith} are for decisions; {before} {after} {damage} {river} are filled by code. No others.

### Sounds
`.wav` (44.1 kHz, 16-bit, mono) or `.ogg`, file names in `lower_snake_case`. Under 0.5 seconds, `news`, `build_start` (sawing and hammering) and `battle` (muskets) up to 2 seconds. No silence at the start. About -20 LUFS like the music, measured on the sound repeated without gaps, and peaks no higher than -1 dBFS.
Open licences only (CC0, CC BY, CC BY-SA) or made by you. Matte wood, paper, wax and pen, not electronic beeps. The game varies the pitch by 4% by itself.

### Writing
Plain, direct English. Say the effect, then before and after. No moods, teasers or "x, not y". The player is the guiding spirit of the state, not a king. Peoples are invented: never use real nations or tribes. Choices should be rare and matter.

## 4. Pictures
PNG, 8-bit RGBA, sRGB, no text, no watermark. File names are `lower_snake_case`.

| What | File | Size | Notes |
|---|---|---|---|
| Event picture | `ui/events/<picture>.png` | **900 x 600** | Opaque, no frame (the game draws one), shown at 300 x 200 units, so keep it readable when small |
| Tab icon | `ui/skin/ledger/icons/<tab>_light.png` and `<tab>_ink.png` | **144 x 144** | See-through ground. `light` is ivory for dark wood, `ink` is dark for paper. Always both |
| Other icon | `ui/skin/ledger/icons/<name>_light.png` or `_ink.png` | **144 x 144** | Nothing shows it until Claude wires it in |
| Frame | `ui/skin/ledger/<name>.png` | **same as now** | Sizes are listed in `tests/picture_sizes.json` |

**Frames are nine-patches at 3 pixels to the unit.** The corner never stretches; the edges and middle **repeat**, so they must join without a seam. Corners in pixels:
`window`, `card` 66. `box`, `table`, `field`, `tip`, `heading`, `button*`, `well` 36. `picture` 27. `rim`, `track`, `grabber*` 12. `bar_*` 18 at top and bottom only. `band`, `wood`, `row_*` 0, the whole picture repeats.

### Style (see `docs/look/`)
- A well-used government ledger of the 17th to 19th century. Tarnished carved gold, wine damask, dark wood, pale stained paper. Matte and worn: no shine, no glow, few shadows, nothing too smooth.
- Event pictures are small **oil paintings** with visible brushwork. Clothes, ships and tools of about 1650, not later. Neutral colour balance, full colour, no yellow or sepia wash. No visible pixels.
- Icons are **official stamps**: serious symbols, hand-cut and slightly uneven lines, patchy ink, a thin wash of colour. One symbol, one meaning.
- Colours: ivory `#ece8df`, ink `#1f150c`, wine `#6d1a3c`, gold `#d9ab4a`, good `#2f5722`, bad `#8f2016`, dark wood `#2a1b10`.

## 5. Code, only for a named rewrite
- **No autoloads.** One scene, `ui/main.tscn`, holds one node with `ui/main.gd`. All else is built in code. Do not add scenes, autoloads or plugins.
- `GameState` holds the world and no rules. A mechanic is a `class_name XMechanic extends RefCounted` with **static functions** that take `state: GameState`. Keep every public function's name, arguments and return type.
- The monthly order is the list in `simulation.gd`. It matters. Never call one mechanic's `run` from another.
- Orders go through `Commands`: each returns `""` when it worked, or the reason in plain words. Computer rulers use the same orders.
- Panels never change the world. They emit `order(action: Callable)`, and `main.gd` calls it and refreshes. Other signals: `province_clicked(String)`, `unit_clicked(int)`, `province_chosen(String)`, `culture_chosen(String)`, `country_chosen(String)`, `event_answered(String)`. All are connected in `main.gd`.
- Chance comes only from `state.rng`. World state never lives in static variables, panels or closures: it would not be saved.
- A `Market` belongs to a place, not to a country. Ask `state.market_at(province)`, or `state.home_market(country)` for what the government buys. `MarketMechanic.needs_at` and `cost_at` give prices with carrying. A province changes market only through `MarketAreaMechanic.join`.
- Merchants earn by nation: `TradeMechanic.each_earns(market, country)`. Trade buildings, market centers and advantage are in `TradeWorksMechanic`, and trade with unowned land in `BarterMechanic`.
- Grain lies in `Province.store`, and only what is for sale lies in the market. Take it with `FoodMechanic.take`, which also pays whoever grew it, and add it with `FoodMechanic.put`. For all the grain of a market ask `MarketMechanic.grain_held`.
- News: `state.log_event(country, text, kind, province, culture)`, with a kind from `news.json`.
- `simulation/` never mentions `ui/`. Numbers belong in `data/`, not in code. Typed GDScript, tabs, `##` comments in plain words.
- Never rebuild a `Tree` inside its own `item_selected` handler. Use `call_deferred`. This crashed on Windows.
- There are 1,031 provinces, later about 5,000, and thousands of pops: no loops over all pops inside loops over all pops.

## 6. Reviews
Give the file and line, what goes wrong in play, how to make it happen, and the smallest fix. Say what you ran and what you only read. Do not send style changes.
