# Mather Colony prototype

A strategy game set in the 1650s. You rule the Commonwealth of Merrow: 26 provinces, nine cultures and 22,700 people. Twenty-one other nations share the map and run themselves. Another 143,000 people live in 540 provinces that have no state.

## What is in this folder

| Folder | What is in it |
| --- | --- |
| `data` | The files to edit to change the game: peoples, goods, laws, provinces and every rate |
| `simulation` | The rules of the game |
| `ui` | The map and panels |
| `map`, `portraits` | Pictures the game draws with |
| `music` | The tracks and their credits |
| `sounds` | Sound effects for the interface and actions |
| `tests` | The automatic tests |
| `docs/look` | Pictures of the approved style, for whoever draws new ones |

Another AI that makes pictures or data for this game follows `PROJECT_SPEC.md`. This repository is the only current copy of the game.

Godot makes a hidden `.godot` folder when you first open the project. It is not kept on GitHub.

## Play

1. Open Godot 4.8. In the Project Manager choose **Import**, pick `project.godot` in this folder, then **Import & Edit**.
2. Press **F5**, or the play triangle at the top right.

| Control | What it does |
| --- | --- |
| Space | Pause or play |
| 1 to 5 | Speed |
| Space, while a notice has the game paused | Nothing. Use the buttons on the notice |
| Left-click a province | Show it on the right |
| Mouse wheel | Zoom |
| Drag with the right or middle mouse button, or arrow keys | Move the map |
| Drag with the left mouse button | Select all your soldiers and ships in the box |
| Hold Alt while clicking or dragging | Select only ships |
| Hold Shift while clicking or dragging | Add to the selection. Shift-click a selected unit to leave it out |
| G | Merge the selected units into a stack |
| Left-click soldiers or ships on the map, then right-click a province | Send everyone selected there, by road or by ship. Click the same army again for its next unit or stack |

- **Clear land** on the Land page of a province. The table shows the price and the room it makes for farmers. Fields are not built any more.
- **Build** works with the +100 buttons on the People or Buildings page of a province. The price is in brackets.
- **Build roads and seat governors** on the Roads page of a province. Hover over a button to see what it needs.
- **Claim land without a state** by clicking it. Under **Claims** in the Province tab, choose a treaty or seizure, and settlers or soldiers. It shows how the people there would answer, and why. A ring on the map marks every claim and closes as it nears its end. Soldiers you raise and march there yourself.
- **Raise a unit** by choosing a pop at the bottom of the Province tab and pressing Company, Supply Company or Porters. It needs 30 days to muster.
- **Rally points:** press **Make this a rally point** in any of your provinces. New units go to the nearest one when they are ready. **Gather everyone** in the Armies tab calls in the rest.
- **Trade** tab: tariffs, embargoes, export bans, what your homeland pays, and who you trade with.
- **Laws** have their own tab. Choose a setting to read what it does and who is for or against it, then bring it to the assembly. The **Assembly** page shows the next meeting, its issues and how the vote would go. Risings show up there too.
- **Militancy and consciousness** are the last two columns of the pop list. Choose a pop to see what makes it angry. Both also have a map mode, as has **Faith**, and a red flag marks a province in revolt.
- **Who came and left:** the Nations tab shows who came and left last year.
- **The state granary and the food subsidy** are in the State tab, and taxes are in the Estates tab. Click a culture born during the game in the State tab to rename it.
- **Notices:** risings, the end of slavery and new peoples stop the game and show a card over the map. Petitions show a card without stopping it. A new nation, however it forms, opens a window with its capital, land, people and overlord. Tick **Log only** in the corner of a notice to send that kind of news to the news list from then on. **Message settings**, above the news list, changes this for each kind of news, and **Important news only** hides the routine lines. Click a line of news to go to the place or people it is about.
- **Music:** the note at the top right opens the player, with volume, track list and credits. It remembers the volume and the last track.
- **Map modes** are under the map. The row shows the pinned ones and the one in use. The + button opens the full list by category, where a star pins or unpins a map. Pins are kept for all games. Point at a map's name to see what its colours mean. **Available workforce** shows how many free people in each province could take up new work. Stars are capitals and squares are governors. Colonizers are painted solid, native states are striped, and land without a state is bare.
- **Nations** tab: any country's people, laws, treasury and recent news. Clicking a province chooses its country.
- Hover over a job's name to see what it makes and uses.

- **Details of a pop:** double-click it in the list of pops, or choose it and press **Details**. The window shows its portrait, how it lives, how it has grown, and the births and deaths to expect in the next 12 months. Escape closes it.
- **Available workforce**, at the top of the Buildings page of a province, shows the unemployed, people on odd jobs and farmers without fields.
- **Ledger** (key **L**, or the button at the top): graphs of population, classes, peoples, births and deaths, migration, living standard, food, workforce, unrest, soldiers and height, for any country or province. Point at a graph to see the figures of that date in the table. Choose a scale of 1 year, 5 years, 10 years or the whole game. The first three go month by month. The whole game goes year by year once it is longer than ten years. **Provinces** lists all provinces of a country side by side.

- **Encyclopedia:** the last tab describes every people, class and nation. Under **Where they live**, **+** divides a place by class, and the buttons above show one class only. **Classes**, at the top, shows where a class lives whatever its people. **Nations** tells how each came to be before 1650. Their histories fill in as you play. **About this people**, beside a chosen pop, opens its entry.

### Start screen and help

- The game opens on a start screen: continue the newest save, start a new game, load, read how to play, see the credits and licences, or quit. **Start screen** and **Quit** in the **Save and load** window save your game first.
- **Side panel**: **Hide**, below its tabs, or **P** folds it to a narrow strip of icons, and **Show**, **P** or any icon opens it again. While it is folded, clicks on the map leave it folded. **Move left** and **Move right** put it on the other side of the map. The game remembers both.
- **Help**, at the top right, or **F1** opens the card on how to play. It also opens by itself in a player's first new game.

### Making the Windows demo

1. Run `godot --headless --path . -s res://tests/stamp_version.gd`, so that the demo knows its version.
2. In Godot, choose **Project**, **Export**, **Windows demo**, **Export Project**, and turn off **Export With Debug**. The first time, Godot asks to download its export templates. Or run `godot --headless --path . --export-release "Windows demo" MatherColony.exe`.

The preset is in `export_presets.cfg`. It marks the game as a demo, which turns off the F12 panel, and leaves out tests, tools, drafts and docs. Everything goes into one `.exe`. Give all testers the same build, because a newer one may refuse their saves.

### Save and load

- **Save and load**, at the top right, lists your saves. Type a name to save, or press **Load** beside one. **F5** saves quickly and **F9** goes back to that quick save.
- The game saves itself after every five minutes of play and when you close its window. It keeps the last three, called Autosave 1 (newest) to 3. Stopping the game from inside Godot does not save.
- Saves from before land and owners were built cannot be used. After that, you can change the data files and go on with an old save: new prices, rates, laws and texts count at once. A save cannot be used if a province, country, people, class, job, good or unit it needs is gone. Starting pops, treasuries and laws only matter for a new game.
- Saves are in `%APPDATA%\Godot\app_userdata\Mather Colony\saves`. **Open the folder** takes you there.
- The game was renamed on 2026-12-27, which gave it a new folder. Saves and settings from before are in the folder with the old name, beside this one. To use them, copy them over.
- For programmers: `simulation/save_game.gd` saves every variable of the classes that hold the world by itself. Only a new class of object has to be added there.

### Dev tools

- **F12** (not in the demo) opens and closes a panel of shortcuts for trying things out. The list at its top chooses the nation they act on. The province is the one you click on the map.
- **Nation:** coins, debts, militancy, consciousness, literacy, control, finish all building, play as another nation, and **Copy a report**, which puts the nation's figures on the clipboard as text.
- **Learning:** learn or forget any tech, learn a whole age or everything up to this year, and embrace any institution.
- **Goods:** fill or empty the market of the chosen province, or reset its prices.
- **Province:** give it, or its whole area, to any nation, change how many live there, add works, and finish what is being built.
- **Trouble:** disease, empty barns, a dry year, any kind of revolt, and events.
- **War:** raise units for nothing, restore an army, start or end wars, and change what one nation thinks of another.
- **Time:** run ahead up to 25 years at full speed.
- The list of saves marks games in which a shortcut was used. Running ahead or copying a report does not count.
- For programmers: what the buttons do is in `simulation/dev_tools.gd`, and the panel is `ui/dev_panel.gd`.

## Test

Open `tests/run_tests.tscn` in Godot and press **F6**. Every line should say PASS.

From a command line, with Godot 4.8 as `godot`, in this folder:

```
godot --headless --path . --import
godot --headless --path . -s res://tests/run_headless.gd
```

The first line is only needed once after downloading.

To check only the data files and pictures, in a few seconds:

```
godot --headless --path . -s res://tests/check_files.gd
```

GitHub runs this check on every pull request.

To run a game by itself and save its figures as CSV files, marked with the version of the game:

```
godot --headless --path . -s res://tests/trial.gd -- --years=5 --name=usual
```

One file has a row for each nation each year, the other a row for each good in each market. A trial script of its own does the same with `TestLog` (`simulation/test_log.gd`). In the game, F12 has a **Save** button on its Nation page that writes the same files.

## Version

The version, such as 0.80, stands in the **Save and load** window, in saves and in every CSV file. The second number is how many updates main has had, so it rises by itself with each merge. For a copy without git, run `tests/stamp_version.gd` first and copy `version.json` along.

## Change the game

Everything is in the `data` folder, much like Victoria 2's `common` folder. Any text editor works. Save, then press F5 again. If there is a mistake, such as a missing or misspelled key, the game does not start and says what is wrong, in which file and where.

What every entry must hold is listed in `simulation/data_shapes.gd`. After adding a single setting, such as a new number in `rules.json`, or changing the size of a picture, run `tests/write_shapes.gd` so that the check knows about it.

| File | What is in it |
| --- | --- |
| `music.json` | Tracks and their credits. To add one, put an .ogg file in the `music` folder and add its entry here |
| `sounds.json` | Which file in the `sounds` folder plays for each action of the interface. Empty means silent |
| `goods.json` | The 34 goods and their base prices |
| `jobs.json` | Production: what each job makes and uses. Wool, fiber crops and cotton can all be woven in the same cloth works |
| `methods.json` | Working methods of the works: by hand, manufactory, machines. What they need, cost and change |
| `classes.json` | The seven classes, their colours in graphs, what they buy and what they make at home |
| `cultures.json` | Names, colours, gene codes, prized traits and encyclopedia text |
| `ways.json` | Habits of living that peoples bring, teach and forget |
| `faiths.json` | The faiths, who follows them, which are related, the faith of each state, and how fast people convert |
| `revolts.json` | The nine kinds of revolt, how likely they are, and what sparks and ends them |
| `events.json` | Events: when each can come, its text, and what every answer changes |
| `decisions.json` | Decisions: when each is listed, what it needs, and what it changes |
| `customs.json` | Old customs: what each one holds back and which estate defends it |
| `standing.json` | How the state treats peoples, what charters can hold, and what each costs |
| `encyclopedia.json` | The sentences used to describe peoples born during a game |
| `laws.json` | Every law, which ones the Laws tab shows, and what each group thinks of them |
| `castes.json` | Names of the castes between distant peoples |
| `portraits.json` | What each character of a gene code means, and the colours used to paint portraits |
| `provinces.json` | Owner, area, neighbours, job places, starting pops, and what the map shows |
| `province_names.json` | What a province is called when a nation of another people owns it. The other names are in `provinces.json` |
| `areas.json`, `regions.json` | Areas are a few provinces that belong together. Regions are groups of areas, named on the map from far away |
| `countries.json` | Countries, their starting laws, promises between them at the start, and which one you play |
| `roads.json` | The roads at the start of a game |
| `public_works.json` | Road levels, governors, travel speeds, and how control fades |
| `estates.json` | The estates: taxes, power, privileges, what they pay for, and their manors and grain mills |
| `land.json` | Fields, woods, clearing, upkeep, soil and who owns the land, with each province's measured size, trees, marsh, slopes and rain |
| `rivers.json` | Each river system: its water capacity, the provinces on it and the share of their land beside it |
| `lakes.json` | The larger lakes: name, size, and the provinces they lie in. Only the map uses it |
| `water.json` | Great water projects, who pays for them, dry years, and how computer rulers choose |
| `assembly.json` | Who has seats, how opinions and votes are counted, and what dissolving costs |
| `claims.json` | How nations claim land without a state: costs, time, and what makes people welcome or refuse them |
| `histories.json` | What the encyclopedia tells about each nation before the game starts |
| `households.json` | What paid work changes, which household each people thinks normal, and when women lead estates |
| `clerisy.json` | Who pays the Clerisy, how many learned people the state can pay, and what makes them clerical or secular |
| `spending.json` | The spending sliders: how far they go, what they change, and how computer rulers use them |
| `mint.json` | What a mint takes and coins, when new coins cause inflation, and where gold can still be found |
| `debt.json` | What states can borrow, the interest, who lends, and what missed payments bring |
| `hospital.json` | The light and hospital of Saint Orlane: dues, gifts, wages and physicians |
| `rulers.json` | How each computer-run country behaves |
| `markets.json` | Where market centers stand, what carrying and dues cost, and when provinces change markets; ports, roads, town works, quarantine stations and hospitals under `works` |
| `food.json` | How much food provinces store, what hunger and full stores do to births, and the food subsidies |
| `fuel.json` | What homes burn, what woods and bogs give, what cold does, and where coal lies |
| `homeland.json` | What the Old World buys and sells, its prices, and how fast it grows |
| `arrivals.json` | Who comes by ship from the Old World, where and when |
| `docks.json` | Companies that wait in the homeland for a passage: prices, sizes, deaths at sea, texts, and the homeland's good and bad years |
| `slave_trade.json` | The price, credit and deaths in the trade in captives, and which peoples are sold |
| `units.json` | Kinds of army unit, what they cost and what they carry |
| `patterns.json` | Weapon patterns and their techs, how fast units swap weapons, uniforms, recruits and the militia |
| `diplomacy.json` | Standing, trust, agreements, gifts and threats, and how computer nations choose |
| `clients.json` | Types of client state, their price, and when computer nations make them |
| `nations.json` | When regions break away and when peoples without a state join together |
| `former_nations.json` | Nations of the past that can be restored as clients |
| `war.json` | Battles, frigates, occupation, war score and peace |
| `sea_tiles.json` | The tiles of the sea: names, neighbours and coasts. Names can be changed freely |
| `sea.json` | Distances between coasts. Measured from the map, not meant for editing by hand |
| `news.json` | Kinds of news, their colours, and which ones stop the game |
| `rules.json` | Every rate: births, disease, migration, taxes, armies and so on |

If you leave out a comma or misspell a name, the game says which file to look at instead of starting. Setting `seed` in `rules.json` to another number gives different harvests and outbreaks.

### The map

- `map/provinces.png` says where each province is, like `provinces.bmp` in Victoria 2. The province's `number` in `provinces.json` is the red amount of its colour plus 256 times the green amount, so red 44 with green 1 is number 300. Blue can be anything. White is sea. Numbers can go up to 32510. To move a border, paint with a hard pencil in a neighbour's exact colour. Do not use a soft brush.
- `map/ground.jpg` is the engraved ground under the colours, drawn with height. `map/raised.png` and `map/height.png` say which province shows where on that picture and how high the ground is. `map/seas_fine.png` is `seas.png` with smooth edges.
- `map/objects.png` and `map/shadows.png` hold every house, field, tree, mine and ship, `map/objects.json` says where each is on the sheet, and `map/places.json` where each may stand. `ui/map_objects.gd` picks from the state of a province: houses follow its people, fields its cleared land, trees its woods, ships its harbour.
- `map/works.png` and `map/works.json` hold the building sites that `ui/map_works.gd` shows under the name of a province while something is built or land is cleared there. The bar is the work nearest to its end; it turns grey when the work stands still. From middle zoom only the player's own sites show, from close by everyone's.
- The land itself is made by the scripts in `tools/map`: coasts, rivers, borders, sea tiles, distances and all the pictures above except `objects.png`, `shadows.png`, `troops.png` and `works.png`. `tools/map/README.md` says how to run them. They bring `center` and `neighbours` in `provinces.json` up to date, but leave names, owners, jobs and pops alone. `map/goods` is from an older map and no longer shown.
- To give a province to another nation, change its `owner`. Leave it empty for land without a state.
- `player` in `countries.json` can name any nation, though only Merrow has been balanced for play.

### Debt and lending

The numbers are in `debt.json` and the code is in `simulation/mechanics/debt.gd`. The Debt part of the State tab has the controls.

- **One debt:** a nation pays interest every month, and the debt stays until it pays back. Up to 6 months of income cost 6% a year. Nations with public credit pay 2 points less, and can owe up to 12 months at 7% and 18 months at 10%.
- **Lenders**, in the order they are asked: the nation's own gentry and merchants while content, Saint Orlane, and the Bank of Verhaven. They refuse a state that has paid its officials less than 90% over the last year. The bank and Saint Orlane lend to a native nation only once it has embraced print culture and joint-stock companies (`western` in `debt.json`).
- **Bank of Verhaven:** starts with 30,000 coins and lends at most a third of what it owns to one nation. Half its interest goes to the Company and half stays in the bank. If it loses half of all it owns within five years it closes for five years. The player of Verhaven chooses whether it lends to all, to friends or to nobody.
- **Saint Orlane** lends sailors' savings, 10,000 coins, at 6%, and never to a nation fighting a war it joined on the attacker's side. The interest pays for the light and the wards.
- **Missed payments** are added to the debt. Six in a year bring a choice: new terms, handing over tariffs and market dues, or refusing to pay. Refusing ends all loans for ten years, costs trust, angers the estates that lent, and gives Verhaven a just cause for war.
- **Public credit** is an institution. It begins in Verhaven and reaches an area only after joint-stock companies.
- **Computer nations** borrow for war, hunger, or to build when their income is well above their costs, and pay back what they do not need.

### The Hospital of Saint Orlane

One island nation keeps a lighthouse and a hospital for everyone. The numbers are in `hospital.json`, and the rule is `simulation/mechanics/hospital.gd`.

- Merchants pay it 2% of each cargo between nations whose ships pass near its island. The Old World sends it gifts and recruits, and sends fewer if it owns people or joins an embargo.
- The money pays its staff. When it is well funded, its physicians reach about half of all outbreaks on any coast, and those end sooner and kill fewer people.
- If the staff go unpaid for months, the light goes out. Freight on those voyages then costs half as much again until it is lit. You can give it money in the **Nations** tab, and rich nations sometimes do the same.

### Computer-run nations

- Each country names a `ruler` from `rulers.json`. It sets how much the ruler saves, how high it taxes, what it likes to build, when it stores grain, and whether it tightens its laws when its first people are outnumbered.
- How often rulers decide is under `rulers` in `rules.json`.
- They use the same orders as you. They raise tariffs when taxes are not enough, and some close their borders when their first people are outnumbered. They claim land without a state, and raise soldiers only for that. With two years of costs saved they cut taxes as far as 5%. They do not use embargoes or fight each other yet.

### Neglect and good rule

- **Odd jobs:** pops without proper pay live on casual work. A province has enough of it for `odd_jobs_for_share` of its people. When more need it, everyone's pay falls, and some go hungry. New fields and works are the cure. The numbers are under `work` in `rules.json`.
- **What officials cost:** each province pays for the share of its officials that its control plus 10% allows, so a state that loses its grip also pays less. Tribal nations pay half. Computer rulers with an empty treasury raise taxes up to 3 points above their usual limit. State granaries leave three months of officials' pay in the treasury when they buy.
- **Officials:** when the treasury cannot pay for administration, officials lose heart over six months. They then keep part of the taxes, and control falls everywhere. Pay them again and both recover. The numbers are under `government` in `rules.json`, with `when_officials_unpaid` in `public_works.json`.
- **Spending sliders** (State tab) set the number of officials, the pay of soldiers and sailors, and the learned people the state pays. Spending moves 5 points a month toward the slider (learned people 1 for each 1,000 people in two months), and cost and effect move together. The assembly has no say. The numbers are in `spending.json`, the rules in `simulation/mechanics/spending.gd`.
  - *Officials*, 50% to 150%: 25% fewer lower the state's hold on every province by 15%, and 25% more raise it by 8%. Those who are left are paid in full, so taxes stay honest and lenders still lend.
  - *Soldiers and sailors*, 60% to 140%: fighting strength changes half as much as pay, and units get no replacements on less than 80%. In a war pay climbs back to 100% by itself, unless you switch that off.
  - *Computer rulers* look at theirs once a year, before taxes. With less than a month of costs saved they cut soldiers' pay, then learned people, then officials, until the books balance. Rich ones pay more learned people, and more officials where their control is weak. What each kind usually spends is under `spends` in `rulers.json`.
- **Living standards** decide how many children are born (`births_change_with_living_standard`). Half of that follows how life compares with what people expect (`births_follow_expectations`), and falling short can cost 0.3 points a year at most, so wealthy nations still grow fastest. They also decide how many ships come from the Old World (`appeal_power` and `appeal_range`). Hunger keeps newcomers away.
- **Grain** is bulky, so shipping it is expensive (`bulk` in `goods.json`). Imports ease a bad harvest but no longer cancel it.
- Computer-run nations also build where people wait for work.

### Roads, control and governors

All the numbers are in `public_works.json`.

- **Travel:** every trip is counted in days, from the distance on the map, the `ground` of each province and the road between them. A country's own coasts are also joined by sea. An army takes `days_per_march` in `rules.json` for a step that a traveller makes in `ordinary_step_days`. Supply lines and trade overland get easier in the same way.
- **Control** runs from 0% to 100% and fades with the days from the capital or from a governor, whichever is better. Only that share of the tax arrives, and people keep the rest. Below `to_raise_soldiers`, no units can be raised. It moves slowly, and new land starts at nothing. `capital` in `countries.json` sets the capital.
- **Roads** run from one province to a neighbouring one, and a province can have roads to several neighbours. Each road has five levels of its own. The fourth is the railway, which needs its tech and burns fuel every month. The fifth, the steel railway, comes with one order for the whole nation: see Steel. You can build between your own provinces, or out into land without a state. For a longer route, build it province by province. Each level needs goods from your market, coins, and months of labour by the labourers and farmers of the province you build from. A longer or rougher way takes more labour. The roads at the start of a game are in `data/roads.json`. The jobless go first. Everyone else gives up to `most_of_a_pop` of their month and makes less of their usual goods. Without goods, work stops. Enslaved people are not called up.
- **Upkeep** is paid every month for each road, by the country it was built from. After `neglect_months` unpaid, a road loses a level.
- **Governors** hold a distant province almost as well as a capital, and their control spreads from there. They are limited in three ways: the price, `gentry_for_each` gentry in the country for every governor, and `days_apart` from any other seat. One real gentry pop leaves its estates to govern and lives on a salary. If it dies out, another takes over. An unpaid governor has no hold.
- Computer-run countries build roads and seats, one at a time for each 15,000 people (`public_work_for_people`), when the extra tax repays its price within the years set under `rulers` in `rules.json`. A very rich ruler also seats a governor simply to hold a distant province.

### Land without a state

People there feed themselves and have no market, taxes or jobs. `stateless` in `rules.json` says how many the land can feed. Their peoples still mix, drift and fall sick like any other.

### Claims

All the numbers are in `claims.json`.

- **Where:** a province without a state that borders your land, or a coast your ships can reach. You must be able to hold at least 25% control there. A nation works on one claim at a time.
- **Settlers** cost 2,000 coins, then 150 a month for about four years. One free farmer or labourer goes for every two inhabitants, and they do not come back unless the claim fails.
- **Soldiers** take about a year with one man for every three inhabitants. They cost their usual pay and supplies.
- **Welcome** runs from 0 to 100, and the Province tab lists every reason. When the claim is complete, 60 or more means the people join willingly, and 30 or more means they join under protest. Below that they refuse. Settlers are then driven out, but soldiers take the land by force: some people die and some flee.
- **Treaty:** the people pay no tax for ten years, and newcomers may not use half of the fields and mines. Their share shows as "Native peoples, by treaty" among the landowners. **Breaking** it opens all the land, angers them, and makes stateless peoples nearby less welcoming for 20 years.
- **Buying the land:** the people sell all of it for 1 jewelry for every five inhabitants. You can give it out and tax it at once, and they hold no grievance. The claim cannot end before the price is paid.
- **Gifts** are jewelry as well: 1 for every 20 inhabitants gives 10 more welcome, twice at most. **Amends** (1 for every ten) halve the welcome lost to squatters or a broken treaty, once in each province. Where gold is known, everything costs twice as much (`jewelry` in `claims.json`). The state buys the jewelry at its home market while the claim runs. The rule is `simulation/mechanics/claim_gifts.gd`.
- **Lost land:** people whose land was seized, taken by force or opened by a broken treaty hold a grievance that fades over 30 years.
- **Rivals:** several nations can claim the same province. Whoever finishes first gets it.
- What each computer-run nation likes is under `claims` in `rulers.json`.

### Markets

- A market belongs to a place. Thirteen provinces have a **market center** when the game starts (`centers` in `markets.json`), and every other province uses the center that is easiest to reach, even across a border. Prices, stocks and workshop supplies are shared by everyone in that market. The rule is `simulation/mechanics/market_areas.gd`.
- **Market access** is the share of the price of grain that is left after carrying it to the center. Each day on the way costs `carrying_a_day`, times the `bulk` of the good, and more when the good is expensive. Cargoes between two centers cost `between_centers_a_day` instead. Makers earn that much less for what they send, and people pay that much more for what they buy. Grain that is eaten where it grew is not carried.
- Better roads and harbours shorten the way. Over sea it depends on the presence of the nation that owns the center: without any, ships take three times as long.
- Each province looks for an easier market once a year and changes if the way is at least 10 days shorter. The trade law can hold it in its own nation's markets, see "Trade laws, buildings and new centers".
- Whoever holds the province of a center owns it, and collects its dues and tariffs. A nation without a center collects none.
- An **embargo** shuts provinces out of the other nation's markets from the next month. They go to the best market still open to them. If none gives more than 30% access, the largest town among them opens a local market, which closes once a better one has been open to it for a year. War alone does not stop trade.
- **Comforts:** once people have everything on the list of their class, they spend `comforts_share` of what is left on comforts, and savings above `savings_months` as well. Each comfort gets a fixed share of that money (`comforts` in `classes.json`), so half the price sells twice as much. People hold back from goods above their base price, and buy none as a comfort at `comforts_stop_at` times that price. The habit grows over the first `comforts_grow_months` of a game. Soldiers and enslaved people buy none. Each people has a **favourite** comfort (`favourite` in `cultures.json`), which counts `favourite_counts` times its usual share. A class that does not usually buy it gives it `favourite_new`. A blended people takes it from one parent. The numbers are under `market` in `rules.json`.
- **Living standard:** up to 1.0 it is income divided by the cost of the list. Above 1.0 it counts how many comforts the rest can buy, so cheap sugar raises it and expensive sugar lowers it.
- **What the player sees** is the same figure on a scale from 1 to 99, for every class alike. A life that just covers a farmer's list is 9, and twice as much adds 10. Someone with money for bread alone stands at about 3. The names, from Destitute to Opulent, and the numbers are under `living_scale` in `rules.json`, and the rule is `simulation/mechanics/living_scale.gd`. The scale changes nothing in the simulation: numbers in the data files, such as `wage_living`, still count the list of a class as 1.0.
- **Lowest prices:** no good falls below `lowest_price` times its base price. Once the owner of a market center has embraced the factory system, manufactured, artisan and luxury goods there can fall to `lowest_price_made`, except fuel. Before that, craftsmen would earn too little to live on.
- The army buys in the market where it stands, and the government in the market of the capital.
- The **Markets** map mode shows the areas, paler where access is poor. The **Market** tab has a page for every market.

### Orders, pay and work

- **Made to order:** works, craftsmen, growers and mines make what sold last month plus enough to refill the shelves, less what farm families made at home. Grain, fish and fuel (`never` under `orders` in `rules.json`), silver and gold are not. Where a good is cheaper than in other markets, or the homeland pays more, its makers stock up for ships. The rule is `simulation/mechanics/orders.gd`.
- **Paid for sales:** makers earn only on the share of their goods that found a buyer, averaged over some months. The merchants of the market keep `share_of_sales`. People keep their money when a good has run out.
- **Usual price:** the price of a made good drifts around what it costs to make, from its materials and a fair wage. Raw goods drift around `base_price`. Living standards still compare with the prices of 1650.
- **Offices buy goods:** 18% of the cost of administration buys furniture, tools and fuel at the market of the capital (`office_goods`). The rest is pay.
- **Courts:** a computer ruler with more than two years of costs saved spends part of the rest each month on fine clothes, silverware, jewelry and furniture. Courts hold back as prices rise and buy nothing at twice the usual price. The numbers are under `court`, the rule is `simulation/mechanics/court.gd`.
- **Demand follows price:** at half the usual price people want about 40% more of a good on their list, and at twice the price about 30% less. Bread and salt stay the same (`follows_price` and the settings beside it under `market` in `rules.json`). Living standards still compare income with the whole list.
- **Cloth is scarce by hand:** wool, fiber and cotton growers, cloth works and tailors make less than people would like, so clothes stay expensive until machines come. The numbers are in `jobs.json`.
- **Openings:** trades take newcomers only when they have work, and works without orders let people go. The numbers are under `openings`, the rule is `simulation/mechanics/openings.gd`.
- **Every coin goes to somebody:** what is paid for carrying goes to farmers, labourers and merchants of the province. The cost of building goes to craftsmen and labourers of the nation over about nine months. The cost of administration goes to the classes that hold the offices, by the rank law. The numbers are under `paid_work`, the rule is `simulation/mechanics/paid_work.gd`. Roads and other public works are not in it, because their crews are called up.
- **Farm animals:** barns keep what people need until the harvest and five months more. Farms feed part of the rest to their animals, which raises the living standard of farmers. The numbers are under `animals` in `food.json`.
- **What the player sees:** the Market tab shows how busy the makers of each good are, and pointing at a price shows what the good costs to make. The Buildings page shows the same for each works.

### Food

- **Stores:** every province keeps its own grain, and its people eat from that first. At harvest a province keeps enough to eat until the next one and two months more. What is left over goes to provinces of the same area that grew too little, and then to the market center.
- **Towns** that grow too little fill their store up to two months from the center. When people run short, they buy from their area first and then from the center.
- **Hunger** comes when the store is empty and too little can be brought or paid for. Nothing can be brought into a province that is besieged or occupied, or whose goods come through a blockaded coast. Merchants carry grain to a hungry market before anything else.
- **Expensive grain** empties barns: farmers sell their reserve as the price rises, down to nothing at twice the usual price.
- **Fish** takes the place of up to a quarter of people's grain, where it is cheaper and there is enough.
- **Bad years** often strike a whole area or region at once (`shared` under `harvest` in `rules.json`).
- **Growth:** each 1% of food that is missing costs 2% of the births and adds 0.24 points to yearly deaths. A store that never held less than four months in the past year adds 0.3 points to births, and one that ran empty takes 0.3 away. The price of food acts through living standards. A province with less than a month in store draws half as many newcomers.
- **State granaries** (Buildings page of the Province tab): one serves every province of an area that its nation holds. Three levels hold food for 2, 4 and 6 months. Every capital starts with one, half full.
- **Filling:** a granary buys only while grain costs its usual price or less, only what the market can spare, and at most a twelfth of its room each month. It fills by itself, so there is nothing to order.
- **Opening:** it sells to people and soldiers of the area whom barns and markets cannot feed, and before the market does once grain costs 150% of usual. The switch in the State tab decides whether those who cannot pay eat for nothing.
- **State farms** (Buildings page): the state clears open land and hires labourers, at 1,400 coins for each 100 places. Each worker grows 25% less than a farmer. The treasury pays wages for a living standard of 0.9 every month, whatever grain is worth. The harvest fills the state granary of the area first, and only the rest is sold. A farm often loses money. Close it and its land becomes ordinary fields. Computer rulers build them for labourers without work where an area grows less than 80% of its bread or grain is expensive. Rules: `simulation/mechanics/state_farms.gd`. Numbers: `state_farms` in `food.json`, `state_farm` in `jobs.json`.
- **War:** a granary in a besieged or occupied province feeds only that province. It adds 2 months of food to a fort beside it for each level. An enemy who takes the province gets the grain.
- **Food subsidy** (State tab): Relief pays half the price for labourers and craftsmen where grain costs more than 150% of usual. Cheap bread pays a quarter for them, always. Bread for all pays half for every free person. Those who lose a subsidy, or are not paid it, are angry for up to three years.
- The **Food** map mode shows months in store, with the granary of the area: red is empty, yellow is two months and green is half a year or more. The game warns you when an area that cannot feed itself runs out.
- The numbers are in `food.json`, and granaries are in `public_works.json`.

### State buildings for an area

The Buildings page of a province builds them and lists every other building of the state there. One of each kind serves all provinces of the area that its nation holds. The numbers are in `markets.json` under `works`, and the rules in `simulation/mechanics/state_works.gd`.

- **School** (needs print culture): teaches up to 40% of the people of the area to read, in the course of decades.
- **Courthouse:** adds 15 points of control in the area, up to 70%.
- **Mission:** people in the area take up the state's faith twice as fast. People of other faiths there grow angrier.
- **Barracks:** units raised in the area are ready in 20 days instead of 30, and units that stand there get twice the recruits.
- **Staff:** a school, courthouse or mission each employs 25 of the learned people whom the state pays. They no longer teach or do research. Hospitals are staffed first, and with too few people all of them do that much less.
- **Computer rulers** build the first granary of an area as soon as they keep three months of costs. The rest waits until they have saved what they like to: courthouses where control is weak, missions where the law wants converts, barracks near the capital if they are warlike, and schools.

### Fuel and heating

- **Need:** everyone burns fuel at home. It rises with every degree north, and in hills and mountains. January takes 80% more than an average month and July 80% less.
- **Who buys:** farmers and enslaved people gather theirs, up to what the woods of the province grow back. Everyone else buys it right after food. The market keeps a store for winter, so the price does not jump with the season.
- **Cold:** in a place like Port Merrow, people without any fuel have 5 points more yearly deaths. Farther north it rises to 10. Cold also brings more disease. The numbers are under `cold`.
- **Making it:** fuel works turn timber or coal into fuel, and peat bogs give it directly. Workers go where the pay is best, so the trade moves from timber to coal by itself as wood gets expensive. Salt pans, sugar works, breweries and distilleries burn fuel too. Iron works burn timber until coke smelting is known.
- **Woods and bogs:** timber cut or gathered beyond what grows back turns woods into scrub. Cutting peat drains the marsh, and the places shrink once less than 10% of it is left.
- **Coal** lies in the provinces listed under `coal_mine` in `deposits.json`, large in the Skatic Uplands, smaller elsewhere. See "Mines, metals and fisheries".
- **Techs:** closed stoves lower the need by 20%, coke smelting makes bar iron with coal, the railway is the fourth level of road, and steamships are faster.
- The numbers are in `fuel.json`, and the rules in `simulation/mechanics/heating.gd`.

### Works and production methods
There is one building for each product. Rules: `simulation/mechanics/methods.gd`. Numbers: `data/methods.json`. In the game: the Buildings page of a province.

- **Materials from the same area:** works buy what their own area produces (all provinces of that area in the same market) at the price the producers get there, with no carrying. Anything the area cannot supply comes from the market center and is carried. Producers earn the same either way. This pays most for heavy materials such as ore, timber and sugar cane, far from the center. A town can work up what the countryside around it digs and grows. The Buildings page shows the share from the area and what it adds to pay. Rules: `simulation/mechanics/nearby.gd`.
- **Distilleries** make spirits from sugar cane (rum), grain or wine (brandy).
- **Materials:** a cloth works weaves wool, fiber crops or cotton, side by side. Workers drift to what pays best. You can fix one building to one material. The choice stays until you lift it or lose the province, and nobody makes up lost pay.
- **Working methods:** each trade in a province works by hand, as a manufactory (from 300 places) or with machines (from 500). A better method raises both the goods made and the material used by each worker, and needs tools. If tools or fuel run short, the gain and the owners' share shrink with them.
- **Machines** need the factory system, the tech for that trade, and Great mills in the province. A trade that works by hand can go straight to them. Each level takes 60 bar iron, which is paid for at the start and arrives as the market has it. In cloth works they multiply output by 3.5, or 4.2 with cotton. Rotary engine lets them burn fuel anywhere. Electric power halves that fuel.
- **Levels:** one level is 100 places. Each level above the first makes every worker there produce and use 2% more, up to 20%. You can order one or five levels at once.
- **Owners:** whoever pays for levels or methods owns a stake, as large as their part of all the coins paid. Owners together receive 20% (by hand), 30% (manufactory) or 40% (machines) of the earnings. Stakes belong to the state, to an estate, or to merchants of another nation. After a conquest the state's stake goes to the new state. At the start craftsmen own works up to level 2 and merchants the larger ones. Rules: `simulation/mechanics/works_owners.gd`.
- **Works law** (Laws tab): only the state may build, or also your own people, or also merchants of other nations. Foreign merchants need joint-stock companies and a market they share with the province. Their profit goes to their own nation. During a war between the two it goes to your treasury.
- **Buying, selling, seizing:** a stake costs ten years of its usual profit. A new works is worth what was paid for it until it shows what it earns. Your merchants buy from their purse, and buy a part if it holds too little. Seizing is free, but the owners' estate loses up to 15 satisfaction, and nobody but the state builds works for ten years. Another nation thinks 30 less of you and gains a just cause for war.
- **Works in the Ledger** lists every works of a nation with level, owners, workers and profit, and the profit that leaves for other nations. It can show one kind of building and sort by profit, workers, open places, level or province. Click a row to open that building.
- **The Buildings page** has one row for each building. Click its name to see its method, owners and orders below the table. What a better method changes is shown as Change, Now and After.
- **Who pays:** you, on the Buildings page, or merchants from their own purse. Merchants need joint-stock companies for a manufactory. Tick "Lock Production Method" to stop them. An estate can begin a better method with a tenth of its price (`paid_at_once` in `methods.json`). Everything its members give it then goes to the builders until the rest is paid, and it starts nothing else before that.
- **Caution:** rulers and estates expect the lower of today's price and the average of about two years, and a lower one still when the market already gets more than it wants, counting what is being built and half of the empty places in works. A new building must promise 20% more than people earn now. They look again before they pay. The numbers are under `prudence` and `rulers` in `rules.json`.
- **Decline:** a trade with fewer than half its workers for three years falls back one method. After that it falls back once a year: method by method, then level by level, down to level 1.
- **Arsenal, tool works, clothing works:** arsenals make weapons and only the state builds them. Tool works are open from the start, worked by hand or as a manufactory, and can use machines once you know the rotary engine. Clothing works come with the sewing machine.
- **Cannon foundry:** the state or merchants build it, and it turns bar iron and fuel into cannon.

To give another building better methods, list it under `trades` in `methods.json`. With `starts`, its first places already have a method and never lose it.

### Steel
The rules beyond ordinary goods and works are in `simulation/mechanics/steel.gd`.

- **Crucible steel** (1740) opens a small furnace worked by hand, with low output and high fuel use. The Old World sells a little steel at a high price from the start (`before` in `homeland.json`).
- **Steelworks** come with Bulk steel (1860) and turn bar iron and coal into steel. They have machines from the first day, so a level costs 5,800 coins and needs the factory system and Great mills or fuel power. The open hearth (1865) is a second material: less iron, more coal.
- **Uses:** tool works and arsenals can use steel and then make more with each worker. Steel railways, rifled guns and steel battleships need it. It can also be bought: the Old World sells far more of it from 1860 (`from` in `homeland.json`), and any market that makes it.
- **Before the first steelworks**, tool works and arsenals that would earn more with steel already ask for it, and so do orders for rails, guns and ships. This raises the price until someone builds.
- **Steel railways:** the State tab has one switch, Relay railways with steel. It shows the whole price and when it would be done. The state then relays a tenth of its railways at a time, but at least two, busiest first, and lays new ones in steel from the start. Numbers: the last level under `roads`, and `rails`, in `public_works.json`.
- **Computer nations** build one level of steelworks a year while their market makes less steel than they want and has iron and coal to spare. They relay railways if more tax and less upkeep return the price in 15 years. Nations with the steam pump and fewer than 8 places in coal fields look for coal when they claim land.

### Beer, wine and spirits
People need intoxicants and do not mind much which: beer, wine, spirits or tobacco. Rules: `simulation/mechanics/intoxicants.gd`. Numbers and habits: `data/intoxicants.json`.

- **The need** is the entry `intoxicants` in `classes.json`, counted in coins at usual prices. 70% of the money follows the habits of the people, and 30% goes to whatever is cheap next to its usual price. Merchants, gentry and clerisy prefer wine. The window of a pop shows its habits and its own words for them.
- **Beer** is brewed from grain in breweries, and by farm families at home. It is heavy and loses 12% a month, so it stays near its market.
- **Wine** comes from vineyards, a crop like any other. It suits dry, mild grassland, hills and mountains in two belts: level with Port Merrow, and on the southern cape. New vineyards are bought like any new crop.
- **Spirits** are light and keep well. The homeland buys them and sells wine, and peoples without a state take them for furs.
- **The Drink law:** licensed houses bring the treasury a duty of 15% of the price, as far as its control reaches. Temperance stops breweries and distilleries, and people get only 30% of the drink they are used to. Most of the rest goes to tobacco.
- **Stop the stills** is a decision in the State tab. It appears when people in one of your areas lack more than 8% of their food while grain is distilled. Grain distilling ends until the next harvest.
- **A new people** needs an entry in `intoxicants.json`. Its shares add up to 1.

### The mint, gold and jewelry

The numbers are in `mint.json`, and the rule is `simulation/mechanics/mint.gd`.

- A nation can build one **mint**, in its capital (Buildings page). If the capital falls, the mint is lost, and the conqueror does not get it.
- The state takes a **fifth** of the silver and gold its mines dig, in place of the royalty. Miners there keep 70%, the owners of the mine get 10%.
- Gold is always coined, 140 coins each. For silver the player chooses: **coin it** (9 coins each) or **sell it raw** at the price of the market.
- **Inflation:** silver coined in a month may reach 2% of what the people earn. Each point above that raises the costs of the state by 3%, shown as one line of the budget.
- **Gold** is known in six provinces without a state, and hidden in six more. Once a nation holds one of those, its people find the gold sooner or later (`strikes`). Nobody can build more places in a gold mine.
- **Goldsmiths** make jewelry from gold or silver and need no building. Gentry and merchants buy it, it is the favourite comfort of the Denkari and Illacan, and native people take it as gifts and as the price of land. Native nations take 20 as a gift, which raises standing by 15.
- Computer nations build a mint once they dig 20 silver a month or any gold, and use their silver whichever way brings more.


### Mines, metals and fisheries

Code: `simulation/mechanics/mines.gd`, `fishing.gd`. Numbers: `data/deposits.json`, `data/fishing.json`.

- **Mines** (and whaling stations, salt pans, saltpetre pits) belong to whoever paid for them, like works. Owners get 10% of what is dug. A **royalty** of 10% goes to the owners of the land, or to the state where the Mining law says so. Whaling and land under Traditional uses pay none.
- Each deposit has a **size**. Nothing stops a mine from growing past it, but every 100 places cost more: 1,400 x (1 + 2/3 x places / size) squared. Steam pumps, blasting powder and dynamite make places cheaper. Mines never run dry.
- Below the surface a nation needs **Shaft mining**. A few deposits can also take **deep shafts**: one large payment that raises the size, to 15,000 people in Arillayoc. Deep iron, coal, copper and minor metals also wait for the steam pump.
- **Copper** goes into bronze, stills, cannon, hulls and wire. **Minor metals** are tin, lead, zinc and quicksilver: gunsmiths, foundries, silver mines, canneries, steelworks and later all machines use a little. A shortage of either only slows these trades (`extras` and `without` in `jobs.json`).
- **Tools and arms:** nations without Ironworking make stone tools (0.8 a month), Vesh makes bronze ones (1.4) and bronze arms with 70% of the strength of pike and matchlock. Iron gives 2.0. Anyone can buy iron tools and muskets.
- **Subsistence fishing** is work for farmers on a coast. They eat most of the catch, pay no rent, and take it up when it pays better than their land, when the fields are full, when they are hungry, or because their people live by the sea. Where fish is expensive they sell more of it.
- A **fishery** is a works at a harbour. Its owners get a share, and the harbour works limit its places. The catch is sold fresh, smoked (fuel), salted (salt), both, or canned, whichever pays best. Fishing ships (300 places) and steam trawlers (500 places) are its better methods.
### Trade

- Merchants carry goods between market centers wherever the price there, less freight, dues and tariff, beats the price here. The most profitable cargoes go first.
- Inside one market there are no dues or tariffs, only the cost of carrying. Between two centers of one nation 1% is lost. Between centers of two nations each owner takes 3% dues, and the nation the goods enter adds its tariff. An overlord and its subject take no dues from each other.
- Merchants limit it: each can carry `trade_value_per_person` coins of goods a month (`merchants` in `rules.json`). Their profit is their income.
- They only sell what the market can spare. Grain needed before the next harvest stays.
- Freight depends on the days between the two centers and on each good's `bulk` in `goods.json`. The rates are in `markets.json`.
- Merrow, Karsholm, Verhaven and New Armance can also trade with a homeland (`homeland` in `countries.json`). It pays less the more you send. At most a quarter of merchants' capacity goes there.
- Officials are paid by the cost of living, so cheap imports also make the state cheaper to run.

### Trade laws, buildings and new centers

All numbers here are in `markets.json`, except the trade law, which is in `laws.json`. The rules are `trade_works.gd` and `barter.gd`.

- **Trade law**: under protected trade a foreign market counts as up to 5 days further away for your provinces, under mercantilism 15. Over water this works only as well as your presence at sea where the ships land. Mercantilism costs 10% of what merchants carry and 25% trade advantage. Free trade adds 15% advantage. When the law makes a market of your own the easier one, the province comes home at its next yearly look.
- **Trade advantage** decides who carries a cargo that merchants of several nations want. Owning the center, presence at sea, the trade law, an exchange and trading posts at the center all add to it. Merchants therefore earn different amounts in one market, by nation.
- A **market hall** (3 levels) lets the merchants of a province carry 25, 50 or 75% more. A **warehouse** (3 levels, only at a center) keeps 1, 2 or 3 more months of goods and lowers spoilage. An **exchange** (one for each nation, needs joint-stock companies, 800 merchants and a large harbour) adds 25% advantage everywhere. Merchants build halls and warehouses by themselves.
- **Founding a market center** costs 20,000 coins, timber, tools and bar iron. The town needs 100 merchants and must be 10 days from your other centers, and 3,000 of your people must join. The Trade page of the Province tab shows who would join and how their access changes. The nations that lose provinces think 20 less of you. A founded center closes after ten years with fewer than 50 merchants.
- **Barter**: people on land without a state bring a few furs, some dyes or a little silver to the easiest center within 20 days, and take cloth, tools and weapons. This raises their living standard a little. It ends once a state claims the land.
- A **trading post** in your own province gathers four times as much from the lands within 20 days. Its income goes to the merchants of the province, or to the treasury until merchants live there. A post at another nation's market center is a treaty (Nations tab) and gives your merchants 5% advantage there. An embargo ends it.
- **State contracts** (Market tab, at most two): merchants bring the good you name to the market of your capital first, and the treasury pays what they lose on it.
- Computer rulers choose trade laws, save for a center when many of their people have poor access or depend on a foreign market, and build trading posts and exchanges.

### Disease and towns

The rates are under `disease` in `rules.json`, town works, quarantine stations and hospitals under `works` in `markets.json`, and the rule is `simulation/mechanics/health.gd`.

- **Foul towns:** townspeople are everyone but farmers and enslaved people. Each 1,000 above the first 1,000 add 0.08 points to yearly deaths, at most 0.2. This slows the growth of a neglected town.
- **Outbreaks** last three months, kill 4 to 10% of the people there, and leave a province safe for two years. They begin more often in towns, pass on faster to and from towns, and cross the sea between harbours with docks whose nations may trade.
- **Town works** (Health page of the Province tab, from 1,000 townspeople): wells and drains take away 40% of both dangers, an aqueduct and paved streets 80%. The aqueduct also draws 25% more newcomers. Tolum and Veshkar begin with wells.
- **Quarantine station** (a harbour with a wharf): 60% fewer outbreaks come in by sea, and freight through the harbour costs 10% more.
- **Hospital** (from 1,000 townspeople): 25% fewer people die in outbreaks in its province and in its nation's provinces within 10 days of travel, so roads widen its reach. Two hospitals do not add up. Germ theory raises this to 50%. Its staff are 50 of the learned people the state pays, who then neither teach nor inquire. With fewer, it saves fewer. Peoples without a Clerisy cannot build one.
- **A sick town** asks its nation whether to close it. Closed, it passes on 75% less sickness. Until the sickness ends, its merchants carry nothing, no cargo passes through its market or harbour, and its people gain 1 militancy.
- Upkeep that goes unpaid for two years costs a level. Computer rulers build town works in their largest towns first, and hospitals once they pay at least 75 learned people who are free.

### Pops: merging and moving in portions

The numbers are under `pops` in `rules.json`.

- **Merging:** each month, pops of the same people, faith, class and job in one province become one pop of any size. Kept apart are soldiers, rebels, governors, settlers on a claim, enslaved people of different owners, gentry who own people from gentry who do not, arrivals in their first year, veterans in their first ten years, and pops whose militancy differs by more than 3.
- **Portions:** people move, change work or class, assimilate and convert a part at a time (`simulation/portions.gd`). At least 20 act together. At least 50 change jobs together, unless a pop is too small for that.
- **Looks:** a pop remembers which share of its people has each look (`simulation/looks.gd`). The gene code and portrait show the most common one, and change when another leads by 5 percentage points. People who move away take a random sample of the looks at home. The window with the details of a pop lists the shares.

### Migration

- Part of a pop moves to the next province or by sea to another coast, if their class would live better there. Crossing a border or the sea makes a move less likely. The rates are under `migration` in `rules.json`.
- The immigration law decides who may come. **Kindred** lets in peoples up to 20% different from the first people, and any people already living there.
- People move this way for wages. They move for land by the rule below.

### The docks

A nation with a homeland can pay for settlers. The numbers and texts are in `docks.json`, the code is in `simulation/mechanics/docks.gd`, and the controls are at the top of the Trade tab.

- Three companies wait at a time and leave after two to three years. You pay for one, choose its province, and it lands 8 months later. Only one fleet is at sea at a time.
- Every call raises the price of the next by 25 points, fading over 5 years. A good living standard for working people lowers prices.
- The homeland has years of hunger, persecution, plenty, war and full gaols, which change prices, sizes and deaths at sea.
- Rare companies come at most once in 20 years each. Some need something first: woods, a crop the homeland buys, or a recent war there.
- Texts name no people, faith, crop or place. Write `{people}`, `{faith}`, `{crop}` or `{place}` and the game fills it in. `from` says which peoples can come: the nation's `own`, its `kin`, a people of another faith (`refuge`) or a `stranger`.
- Settlers who come unasked grow by 1% a year. Computer nations call a company when they can pay for it.

### Settling

Free people leave for new land by themselves. The numbers are in `settling.json` and the rule is `simulation/mechanics/settling.gd`.

- **One rule for everyone:** each month a few look at the provinces next door and at the one you pay to settle. They compare living standard, empty land, soil, roads and harbours, kin, and how much of the land belongs to those who farm it. They go if the new place is better by more than the journey costs.
- **Families** of farmers and labourers go when land or work is short. Fields are cleared for most of them as they arrive, and the land law decides who owns those fields. Under **Whoever clears it owns it** they go more often.
- **Towns:** where land is granted to whole towns, up to 300 people leave together and found a new town.
- **Younger sons** of the gentry start estates inside the nation, with savings and workers: landless people first, otherwise people they own. They do so more often under **Large grants**.
- **Merchants** open a trading post where people live and nobody trades yet, also among settlers beyond the border.
- **Squatting** (Wendlowers) makes people two and a half times as eager, and they like empty land even in good times.
- The **Settlers** map shows where people came for land in the last year, and the nation that settlers beyond the border left.

### The border law

One law for every people, in the Laws tab. You can change it at any time without a vote. Its settings are under `border` in `laws.json`.

- **Protected:** half as many people again settle beyond the border, and land they live on is easier to claim. Native peoples come to trust you less. A neighbour beside whose land 200 of them live has a just cause for war.
- **Tolerated:** nothing changes at first. After ten years, 200 or more settlers in a province write laws of their own and stop counting as yours.
- **Forbidden:** soldiers turn settlers back, 25 men for each border province to stop nearly all. Native peoples come to trust you more. Farmers, labourers and squatters resent it.
- **Trust** is added to the welcome of every claim and moves over about five years, so a quick change of law does not win a claim.
- **Quarrels:** settlers and native peoples fall out faster the more settlers there are and the fuller the land. At 100 they fight. You are asked what to do at most once in ten years, and otherwise the border law decides. Computer nations always follow their border law.

### The sea

- The sea is divided into 44 tiles. Click one to see its coasts, its ships and who has **presence** there. The **Sea presence** map colours each tile by its leading nation.
- **Presence** runs from 0 to 100%. It comes from harbour works on nearby coasts, a little from their people and merchants, and halves every 220 map units. Every nation has its own, so several can be strong in the same water. Only enemies at war cut each other's. The Seas tab lists nations with at least 5%, and always yours.
- **Proximity:** control crosses the sea as it does the land. At full presence officials cross 25% faster than an ordinary ship. With none they take three times as long.
- **Factor's post** (Roads page of a province across the sea, rules in `public_works.json`): 400 coins hand an area to a trading agent. Control is 45% whatever the distance and he pays his own officials, but he keeps half the tax, no soldiers can be raised there and militancy rises. The page compares direct rule, a factor and a client state.
- **Harbour works** have three levels: Wharf, Docks and Naval yard. Build them in the Province tab of a coast. Better harbours also load more units a month.
- **Steam frigates** (1845, strength 1.4) take the place of frigates for computer nations that know them, and **torpedo boats** (1880, strength 3, crew of 40) keep to home waters.
- **Steam warships:** steam frigates and torpedo boats need Docks, and ironclads (1860, strength 12, built from bar iron) and steel battleships (1876, strength 24, built from steel) need a Naval yard. They burn fuel at sea, `fuel_per_man` in `units.json`, and go into port when they get less than half of it. Computer nations replace their heavy ships one at a time in peace, when they are rich.
- The rates are under `seas` in `rules.json`, the levels under `harbours` in `public_works.json`, and the names of the tiles in `sea_tiles.json`.

### War

All the numbers are in `war.json`. Open the **Nations** tab to declare war, follow a war and make peace.

- **Aims:** one province within your reach, or a payment. A cause is just if your kin live there, if you lost it before, or if you want payment from a nation that embargoes you. Without one your people are angry for as long as the war lasts, and you lose 15 standing with every nation within your reach and 5 with all others. That fades over 20 years (`unjust_near` and `unjust_far` in `diplomacy.json`).
- **Battles:** hostile units in the same province fight every day. Men, their weapons, supply, morale, ground and luck decide it. A side whose morale breaks falls back, and lays down its arms if it is surrounded. Click the crossed swords on the map, or the soldiers fighting there, for a window with men, losses, strength and morale of both sides.
- **Pursuit:** if the winner has more Horse than the side that falls back, 10% of the men who flee die (`pursuit`).
- **A beaten army** counts in the war score: 15 points if all the enemy's soldiers were in the battle, and less for a part of them (`army_beaten`). Battles and losses together count for at most 40.
- **On the road:** armies that meet stop and fight.
- **Occupation:** soldiers alone in an enemy province take it over in about 30 days, and longer where there are defences. The owner loses all control there. Striped land is occupied.
- **Defences** are built in steps on the Roads page of the Province tab. A stockade adds 7 days to the time an enemy needs to occupy the province, and blockhouses bring that to 14. A fort with soldiers inside stops occupation altogether until it falls. The steps, costs and rules are under `defences` in `public_works.json`.
- **Forts:** send up to three units of Foot inside with **Man the fort** in the Armies tab. An enemy with twice as many men outside surrounds the fort, and its food then lasts six months. **Storm the fort**, on the province's page, attacks at once, but the garrison fights at three times its strength. Each Battery outside takes 0.5 off that, down to 1.5. Stormers whose morale breaks go back to their camp. When a fort falls its garrison is lost, and the enemy can begin to occupy the province. A field army that drives the besiegers off saves it, and the stores fill up again in three months. An empty fort only slows an enemy like blockhouses. Armies can march past a fort. Against rebels in its own province the garrison comes out to fight.
- **Allies** in one battle share the enemy's blows, so three small armies fight as well as one large one.
- **Warships** are built like units, in a province with harbour works, and take timber, cloth and iron. Any nation can build **war boats** at a Wharf. They have about a third of a frigate's strength and stay in their home waters and those next to them. **Frigates** need Docks and the Frigates tech. **Ships of the line** need a Naval yard, the Line of battle tech and a crew of 300. They have three times a frigate's strength but catch fewer troopships. All of this is in `units.json`.
- **Orders at sea:** right-click a sea tile to send a warship there. On **patrol** it raises your presence, fights enemy ships, catches troopships and blockades. Right-click one of your harbours, or press **Go into port**, to bring it in.
- **In port** a ship cannot be attacked and is repaired, but it gives no presence and does not break a blockade. The harbour must be good enough to build that ship, must be yours or a war ally's, and must not be occupied. A ship that leaves meets whoever waits outside. A badly damaged ship goes into port by itself if there is one in its water, or else makes for home.
- **Mothballed** ships keep a tenth of their crew and cost a tenth of the pay, food and gunpowder. The rest of the crew go back to work in the port. Returning one to service takes a quarter of its building time, a tenth of its materials and a full crew from the port. An enemy who occupies the port burns the mothballed ships there. The numbers are under `mothball` in `war.json`.
- **Better harbours** repair ships 1, 1.5 or 2.5 times as fast (Wharf, Docks, Naval yard) and build them 1, 1.25 or 1.5 times as fast (`repairs` and `shipbuilding` under `harbours` in `public_works.json`).
- **Computer nations** stay in port when stronger enemies wait outside. In peace they mothball their ships with less than 4 months of costs saved, and man them again above 9 months or when war comes (`mothballs_below` and `mans_ships_above` in `war.json`).
- **Blockade:** an enemy patrol that you have no ships against. It cuts trade by up to 80%, slows your control across that water and stops supplies by sea.
- **Peace:** the war score runs from -100 to 100 and is a budget. Every demand has a cost, such as a province, a payment, a treaty or passage. The demands together may not pass your score. At 60, once you have held the aim for three months, you can impose them. Below that the other side may agree. A province's price follows its people, land and buildings next to the average province, and a capital costs more. The lowest price is 33, so one war takes three provinces at most. Hold the pointer over a price to see its parts. Prices are under `demands` in `war.json`. When the map gets more provinces, lower `base`, `value` and `least` there.
- **Truce:** five years, and one more for every 10 points of demands. Breaking it costs 40 trust and doubles your people's anger. Computer nations never break one.
- **Allies:** a war has a leader and helpers on each side. Only the leaders make peace, though a helper can leave alone.
- **Landings:** in a war, ships bound for any coast that is not yours take 45 days to gather and cost 2.5 times the fare. Units wade ashore on enemy land with at most 60% morale. Units bound for the same coast from the same harbour sail together. New orders before they sail lose the fare. The numbers are under `landing` in `war.json`.
- **Computer nations** leave everyone alone for the first three years. Their appetite is `war` in `rulers.json`. Before attacking they weigh the land against distance, money, enemy strength, enemy ships and the control they could keep (`weighing` in `war.json`). A war without a just cause, or against a nation they share no border with, needs much better reasons, and more so the longer the journey (`no_cause`, `no_border` and `far_month_away`). They never attack for a province they could hold at less than 30%. A rival, bad standing, a closed market, broken promises, and a weak nation that nobody protects all make war more likely. The first, third and fourth can also bring a war for a payment instead of land. For a landing they gather at least four companies in one harbour, stay in port while enemy frigates patrol the way without their own there, and wait two years between attempts (`expedition`).
- **Civilians** die in three ways. One dies for every ten soldiers killed in a battle around their homes, at most 0.1% of the province in a day (`civilians` in `war.json`). They go hungry where a siege, an occupation or a blockade shuts food out, or where an army eats from their stores: on enemy land soldiers take whatever their supply line and supply units do not bring, so a larger army empties a province sooner. Looters kill 3%.
- **Looting:** in the Nations tab you give one order for the whole war, and can change it at any time. **Spare the people** is the order at the start. With **Loot**, one soldier for every ten people strips a place in a month: half its people's coins go to your treasury, 3% of them die and their militancy rises by 3. **Loot and take captives** also carries off 3% as slaves, if your laws allow slavery. They go to your gentry, who pay for them, or to the state, as your ownership law says. Your own people and their kin are never taken. A fort with soldiers inside protects its province. A stripped place recovers over ten years. The numbers are under `looting` in `war.json`.
- **Infamy** is the standing lost by looting: 5 with nations within reach and 2 with others for each place stripped, or 10 and 4 with captives, at most 45. It fades over 20 years. A nation feels all of it only if it cares about the victims: by how close they are to its own people in ancestry and faith, times its standing with their nation. So settlers hardly mind what is done to unrelated peoples, and those peoples hardly mind what is done to settlers. Nations that forbid slavery always mind captives in full. Nations with Equal standing for all peoples, or that have embraced Citizenship, mind any looting in full.
- **Computer nations loot** if their ruler has `loots` in `rulers.json` (New Armance and Vesh), or if they have less than half a month of costs saved.
- **Records:** every war between nations is recorded, with battles, sieges, losses and the places hit hardest. Yours opens at the peace, and during the war with **Record of this war** in the Nations tab. All of them are under **Wars** in the Encyclopedia. A finished record keeps the 12 costliest battles and 5 places. See `war_records.gd`.
- **Saint Orlane:** if it is attacked, the light goes out for everyone and its physicians never visit the attacker again.

### Diplomacy

All the numbers are in `diplomacy.json`. Open the **Nations** tab and choose a nation. The **Diplomacy** map shows who stands where.

- **Standing** is how one nation feels about you, from -100 to 100. Shared peoples, agreements, trade and gifts raise it. Slavery, embargoes and conquest lower it.
- **Trust** is how far everyone believes your word, from 0 to 100. Broken agreements and abandoned allies lower it, and it returns slowly.
- **Safety:** Non-aggression Pact, alliance, guarantee and passage for armies. An ally who is attacked calls you, and refusing costs trust. The states of the Lesser Empire begin with a sworn defence between them (`promises` in `countries.json`). It works like an alliance in defence only, cannot be offered during play, and never leads to a union.
- **Protectorate:** you defend it and decide its wars and alliances. It pays 5% of its taxes. You must be twice as strong.
- **Tributary:** it pays 10% of its taxes and runs itself. You must be 1.5 times as strong. Either kind comes from an offer or a peace, and tribute also from a threat.
- **Liberty Desire** runs from 0 to 100 for each subject. Consciousness, militancy, tribute, bad standing and its own strength raise it. At 50 it pays half its tribute and stays out of your wars. At 75 a tributary stops paying and a protectorate demands its freedom. Refusing means war. The numbers are under `liberty`, and the code is in `subjects.gd`.
- **Client states** are subjects too. See below.
- **Trade:** commercial treaty, sole buyer, joint embargo, customs union and subsidy.
- **Single actions:** gift, threat, buying a province, giving up a claim and mediating in a war.
- **Answers** add up reasons, and the panel shows each with its points before you ask.
- **Computer nations** take at most one step a year. They seek an ally when a stronger neighbour frightens them. Each may also see one nation of similar strength as its rival, which lowers standing between them by 25 (`rivals`). They do not send threats or gifts, buy land or mediate.

### Client states

A client is a nation you make out of your own provinces. Open the **Nations** tab on your own nation, press **Create a client** and click provinces on the map. Everything is in `clients.json` and the code is in `simulation/mechanics/clients.gd`.

- **Origin:** a **restored nation** once ruled the land and its people are still the majority in its capital. A **new nation** belongs to a people that never had one. Any other land makes an **administrative unit**. Restored and new nations calm their people and want their freedom more.
- **Former nations** are in `former_nations.json`: name, areas, people, the year it ended and a text for the encyclopedia. A new entry needs no code. Nations that fall during play can be restored as well.
- **Types:** each sets its tribute, its government, the wars it joins and the land it needs. A new type that uses the same keys needs no code. What sets them apart is in `simulation/mechanics/client_types.gd`.

| Type | Pays | Needs |
|---|---|---|
| Vassal | 15% of its taxes | Gentry |
| March | Nothing | A border |
| Colony | 20% of its taxes | A sea crossing, or 15 days from your capital |
| Military administration | 40% of its taxes | Nothing |
| Company | 25% of its trade profits | A coast, merchants, and joint-stock companies embraced |
| Religious order | Nothing | Clerisy of your state's faith |
| Free city | A fixed sum | One province of 1,000 people in the top tenth by merchant income |
| Treaty nation | 5% of its taxes | A majority who are no kin of yours |
| Proprietary grant | 10% of its taxes | Room for twice its people, and money in the purse of the gentry |
| Freedmen's settlement | 15% of its taxes | 100 people who escaped or won their freedom. The land may be without a state |
| Dominion | 5% of its taxes | A colony of 50 years with an assembly |

- **In a peace:** a former nation or a people whose land your side holds can be demanded as your client. It costs 60% of the war score for taking the land. The numbers are under `client` in `war.json`.
- **Price:** 500 coins for each 1,000 people. The client also gets a share of your treasury, stores and laws, and the soldiers who stand there. Where there is an assembly, it votes on the plan first.
- **Later:** a client can change type after 10 years. Its land can be taken back in peace after 30 years while its Liberty Desire is below 25. Earlier means war. Each client after the third adds 5 Liberty Desire to all of them.
- **Computer nations** make one from land they have held at less than 20% control for five years. The types each prefers are `client` in `rulers.json`. They let a grown colony become a dominion once its Liberty Desire reaches 40.
- A subject cannot have clients of its own yet.

### Nations that form on their own

The numbers are in `nations.json` and the code is in `simulation/mechanics/nations.gd`.

- **Breaking away:** rebels who want to leave and hold out long enough take their land out of the state: 12 months for a region, five years for one province. War and heavy losses shorten both (see Scale under Militancy and consciousness). They join a nation of their own people that is within reach and not allied or bound to the state they leave. Otherwise they found their own, if at least 3,000 people live in the land that backs them. Fewer live without a state.
- **Who comes along:** the provinces they hold, and those next to them where half the people back the revolt. Soldiers standing in a province keep it. The Laws tab names the nation they would found.
- **Forgotten land:** people who have lived 20 years under less than 25% control want to govern themselves, whatever their people. Their revolts over hunger, land or rights then ask to leave.
- **The split:** the new nation gets a share of the treasury and granary by its people, copies the laws and has a truce of five years. The old state keeps a claim to the land.
- **Your side:** if a quarter of your people or more leave, a card asks whether you stay or guide the new nation. The computer runs the other one.
- **Unions:** two nations of the same people or of close kin can become one after ten years as allies, if both governments agree. The one with more people keeps its name, laws and capital. Propose it in the Nations tab. An ally may also ask you.
- **One people, one nation:** a nation that rules 75% of its people, a quarter of them gained in play, can proclaim itself their nation in the State tab. It takes their name and calms them, and others who rule some of them like it less.
- **Collapse:** a state falls apart when its officials have gone mostly unpaid for 24 months, it controls less than 30% of its people and its capital is lost. You are warned after 12 months. Up to five parts found nations, and you pick a side.
- **Confederations:** when a nation has seized land from a people, others of that people without a state may join together within ten years. They need 3,000 people in connected land, and at most six areas join. The chance is 15% a year.

### Armies

- **Moving:** a march takes 20 days a province. Units can enter your land, stateless land and the land of an enemy. They go by ship when that is at least 15 days quicker.
- **Stacks:** select units in the same place and press **Merge into a stack** in the Armies tab. A stack is selected and ordered as one, and **Split the stack** makes it single units again. Soldiers and ships have separate stacks. Harbours still load each unit of a stack on its own, so a stack can arrive in parts after a crossing.
- **Ships:** 100 coins a unit and 4 more for each day of sailing. Gathering the ships takes 10 days, and 0.15% of the men die each day at sea. Docks load 5 units a month and an open beach 1. A unit at sea moves from tile to tile. Give it a new order to turn it around. A ship carries food for 2 months.
- **Food:** marching units eat up to half as much again, and the state pays for the extra. Supplies from home arrive in full within two provinces of your land. Each province further loses a fifth. Ships also land supplies on open coasts, more where you have presence.
- **Supply units** carry grain, gunpowder and weapons, and share them with your units in the same province. They fill up where supplies from home can reach them.
- **Foraging** takes food from the store of the province a unit is in, and its people go hungry once that is empty. On land without a state they go short at once. The land runs out, and recovers over about a year.
- **Small arms** wear out by 1% a month and are replaced from the market or from stores.
- **Horses** come from pastures on grassland and steppe, **cannon** from foundries, and the Old World sells both. A unit loses 2% of its horses a month, and up to 4% more on the road.
- **Uniforms** are made of cloth and dyes once a nation has embraced Standing armies. The state then buys them for its Foot, Horse and Batteries. They last two years and prevent 25% of deaths from sickness and weather.
- **Recruits:** a unit that is paid in full and stands in its own land takes up to 10 people a month from the province it was raised in, until it has 100 men again.
- Kinds of unit are in `units.json`, and the rest is under `armies` in `rules.json`.

### Kinds of soldiers and their weapons

The numbers are in `units.json` and `patterns.json`, and the rules in `equipment.gd` and `militia.gd`.

| Unit | Strength of each man | Needs |
| --- | --- | --- |
| Foot | 1.0 | 50 small arms |
| Horse | 1.5 on grassland, steppe and desert, 0.75 elsewhere | 50 small arms, 100 horses |
| Battery | 2.0 with Foot beside it, 0.5 alone | 6 cannon, 40 horses, 10 small arms |
| Militia | 0.75 in its own province | nothing |
| Warriors | 0.8, or 1.1 in forest, jungle and marsh | nothing, and 30 small arms for trade muskets, which add 25% |

- **Warriors** take the place of Foot for nations that live by custom (Ikarra and Nahuri). They march 25% faster and live off the land abroad.
- **Militia:** one button in the Armies tab calls out 8% of the free farmers and artisans of every province. They get no pay, stay in their province and do no other work until the same button sends them home. If they are beaten they go home by themselves.
- Only Foot, Militia and Warriors can occupy a province, surround a fort or stand inside one.
- **Patterns:** a military tech opens a new weapon. Each unit then swaps its weapons over six months, if the small arms or cannon arrive, nearest the capital first, and its strength grows with the share of men who have the new one. New units start with the newest pattern. A switch in the Armies tab stops the swaps and only replaces worn weapons. For Foot: flintlock 1.15, bayonet 1.32, percussion musket 1.42, rifle musket 1.55, breech-loader 1.85, repeating rifle 2.25. For Batteries: siege gun 2, field gun 2.5 at ordinary marching speed, shell gun 3, rifled gun 3.5, which also takes 150 steel for each battery.
- Bayonets and later weapons make enemy Horse weaker on open ground: 1.25, 1.0 and 0.75 in place of 1.5.
- **Other military techs** change one rule each through `effects` in `research.json`, as soon as they are learned: the walls of forts and what guns do to them, supplies far from home, marching speed, morale, deaths in battle and at sea, pursuit, landings, and the strength of Horse and Foot. `BattleMechanic.known` asks for them. Field trenches help Foot that has stood in a province for `trench_days` (30). Village gunsmiths are only for nations that raise Warriors.
- **Typical troops:** the button in the Armies tab, or a click on a soldier's face in the battle window, shows a typical man of each kind, how his unit is equipped and the year each weapon arrived. You can compare two nations.
- **Computer nations** want one Horse and one Battery for every six units of Foot in a war. They call out the militia while a stronger enemy stands on their land, and give out new patterns while they have two months of costs saved.

### Culture rules

- **Assimilation** is in `rules.json` under `assimilation`. A pop drifts toward the culture around it, but mostly notices its own class. Merchants and artisans also look up to the gentry.
- **Blending** is under `blending`. Two cultures with at least 10% each slowly form mixed families, which become a new culture once they number 500 people, reach 10% of the province and have been there 25 years. Its name joins parts of both parents' names, or comes from the province or the land there, and it always differs from every other people by at least three letters. The words are under `names` in `encyclopedia.json`.
- **Ancestry and castes:** every pop records its ancestry in eighths. `distance` in `cultures.json` says how different two peoples are. Close peoples blend directly. Distant ones hardly assimilate, so mixed families are the bridge: half and half first, then three quarters, and at seven eighths they join that people.
- **Caste laws** are in `laws.json` under `castes`, with the class each rank can rise to and how much rank slows marriage. Under the Caste system, mixed families of distant peoples fall into three castes, named in `castes.json`. A caste that meets the same tests as any new culture becomes a people and survives repeal. `first_people` in `countries.json` is the people at the top. The rates are under `castes` in `rules.json`. A caste can also exist from the start: in `provinces.json`, write its people as `castaran+nahuri:first`, `:middle` or `:second`, as Espera does.
- **Contact between classes** is under `contact`. `between_ranks` uses the `rank` numbers in `classes.json`. The same section holds the effects of farm work, crafts and garrisons.

- **Drift and famous traits** are under `drift`. Each year some of the people in a pop, counted by the hundred, may copy one body trait from their own people, so small, cut-off groups slowly grow alike. A people becomes famous for a trait once 80% share it for 10 years and most outsiders do not. Ordinary looks, listed as `never_famous` in `portraits.json`, never count. A community of 500 or more with no kin in the next province, and almost no newcomers for 60 years, becomes a people of its own.

- **Traits that are only described:** six characters of the gene code never show on the portrait: height, build, a small mark, table, music and homes. They have `"drawn": false` in `portraits.json`. The Province tab lists them for the chosen pop, and the Encyclopedia gives averages. Food and comfort in childhood add or take a few centimetres of height (`body` in `rules.json`). None of it changes how a pop performs.
- **Beauty:** each people admires up to three traits, under `prizes` in `cultures.json`. Tastes change every few decades: hunger brings in full builds, the rich set fashions, and people ranked low by law may come to prize what sets them apart. Admired traits spread faster within a people. The rates are under `beauty` in `rules.json`.

- **Culture families** are in `cultures.json` under `families`. Each people names its smallest family, and each family can sit `within` a bigger one. A mixed people that exists when the game starts names its two `parents` instead, as the Quinturi of Quinta Marca do, and then follows the same rules as one born during play. The smallest family two peoples share sets how different they are. `varies` lists the looks found among a people, so not everyone is identical.

### Ways of life

A way is a habit, not a trait in the blood. Every people starts with the one named under `way` in `cultures.json`, and only some classes live by it. Neighbours in the same province can learn it if their class has no use for the way they have, and a people can forget it where few still live by it. Some ways need a coast or a kind of ground (`coast_only`, `grounds`), and those who live elsewhere slowly lose them. Enslaved people keep their way but cannot live by it until they are free. A people born during a game starts without one. Every number is in `ways.json`, and the rules are in `simulation/mechanics/ways.gd`. The province panel shows who lives by what.

Four ways have rules of their own:

- **Squatting** (Wendlowers) makes people two and a half times as eager, and they like empty land even in good times.
- The **Settlers** map shows where people came for land in the last year, and the nation that settlers beyond the border left.

### The border law

One law for every people, in the Laws tab. You can change it at any time without a vote. Its settings are under `border` in `laws.json`.

- **Protected:** half as many people again settle beyond the border, and land they live on is easier to claim. Native peoples come to trust you less. A neighbour beside whose land 200 of them live has a just cause for war.
- **Tolerated:** nothing changes at first. After ten years, 200 or more settlers in a province write laws of their own and stop counting as yours.
- **Forbidden:** soldiers turn settlers back, 25 men for each border province to stop nearly all. Native peoples come to trust you more. Farmers, labourers and squatters resent it.
- **Trust** is added to the welcome of every claim and moves over about five years, so a quick change of law does not win a claim.
- **Quarrels:** settlers and native peoples fall out faster the more settlers there are and the fuller the land. At 100 they fight. You are asked what to do at most once in ten years, and otherwise the border law decides. Computer nations always follow their border law.

### The sea

- The sea is divided into 44 tiles. Click one to see its coasts, its ships and who has **presence** there. The **Sea presence** map colours each tile by its leading nation.
- **Presence** runs from 0 to 100%. It comes from harbour works on nearby coasts, a little from their people and merchants, and halves every 220 map units. Every nation has its own, so several can be strong in the same water. Only enemies at war cut each other's. The Seas tab lists nations with at least 5%, and always yours.
- **Proximity:** control crosses the sea as it does the land. At full presence officials cross 25% faster than an ordinary ship. With none they take three times as long.
- **Factor's post** (Roads page of a province across the sea, rules in `public_works.json`): 400 coins hand an area to a trading agent. Control is 45% whatever the distance and he pays his own officials, but he keeps half the tax, no soldiers can be raised there and militancy rises. The page compares direct rule, a factor and a client state.
- **Harbour works** have three levels: Wharf, Docks and Naval yard. Build them in the Province tab of a coast. Better harbours also load more units a month.
- **Steam frigates** (1845, strength 1.4) take the place of frigates for computer nations that know them, and **torpedo boats** (1880, strength 3, crew of 40) keep to home waters.
- **Steam warships:** steam frigates and torpedo boats need Docks, and ironclads (1860, strength 12, built from bar iron) and steel battleships (1876, strength 24, built from steel) need a Naval yard. They burn fuel at sea, `fuel_per_man` in `units.json`, and go into port when they get less than half of it. Computer nations replace their heavy ships one at a time in peace, when they are rich.
- The rates are under `seas` in `rules.json`, the levels under `harbours` in `public_works.json`, and the names of the tiles in `sea_tiles.json`.

### War

All the numbers are in `war.json`. Open the **Nations** tab to declare war, follow a war and make peace.

- **Aims:** one province within your reach, or a payment. A cause is just if your kin live there, if you lost it before, or if you want payment from a nation that embargoes you. Without one your people are angry for as long as the war lasts, and you lose 15 standing with every nation within your reach and 5 with all others. That fades over 20 years (`unjust_near` and `unjust_far` in `diplomacy.json`).
- **Battles:** hostile units in the same province fight every day. Men, their weapons, supply, morale, ground and luck decide it. A side whose morale breaks falls back, and lays down its arms if it is surrounded. Click the crossed swords on the map, or the soldiers fighting there, for a window with men, losses, strength and morale of both sides.
- **Pursuit:** if the winner has more Horse than the side that falls back, 10% of the men who flee die (`pursuit`).
- **A beaten army** counts in the war score: 15 points if all the enemy's soldiers were in the battle, and less for a part of them (`army_beaten`). Battles and losses together count for at most 40.
- **On the road:** armies that meet stop and fight.
- **Occupation:** soldiers alone in an enemy province take it over in about 30 days, and longer where there are defences. The owner loses all control there. Striped land is occupied.
- **Defences** are built in steps on the Roads page of the Province tab. A stockade adds 7 days to the time an enemy needs to occupy the province, and blockhouses bring that to 14. A fort with soldiers inside stops occupation altogether until it falls. The steps, costs and rules are under `defences` in `public_works.json`.
- **Forts:** send up to three units of Foot inside with **Man the fort** in the Armies tab. An enemy with twice as many men outside surrounds the fort, and its food then lasts six months. **Storm the fort**, on the province's page, attacks at once, but the garrison fights at three times its strength. Each Battery outside takes 0.5 off that, down to 1.5. Stormers whose morale breaks go back to their camp. When a fort falls its garrison is lost, and the enemy can begin to occupy the province. A field army that drives the besiegers off saves it, and the stores fill up again in three months. An empty fort only slows an enemy like blockhouses. Armies can march past a fort. Against rebels in its own province the garrison comes out to fight.
- **Allies** in one battle share the enemy's blows, so three small armies fight as well as one large one.
- **Warships** are built like units, in a province with harbour works, and take timber, cloth and iron. Any nation can build **war boats** at a Wharf. They have about a third of a frigate's strength and stay in their home waters and those next to them. **Frigates** need Docks and the Frigates tech. **Ships of the line** need a Naval yard, the Line of battle tech and a crew of 300. They have three times a frigate's strength but catch fewer troopships. All of this is in `units.json`.
- **Orders at sea:** right-click a sea tile to send a warship there. On **patrol** it raises your presence, fights enemy ships, catches troopships and blockades. Right-click one of your harbours, or press **Go into port**, to bring it in.
- **In port** a ship cannot be attacked and is repaired, but it gives no presence and does not break a blockade. The harbour must be good enough to build that ship, must be yours or a war ally's, and must not be occupied. A ship that leaves meets whoever waits outside. A badly damaged ship goes into port by itself if there is one in its water, or else makes for home.
- **Mothballed** ships keep a tenth of their crew and cost a tenth of the pay, food and gunpowder. The rest of the crew go back to work in the port. Returning one to service takes a quarter of its building time, a tenth of its materials and a full crew from the port. An enemy who occupies the port burns the mothballed ships there. The numbers are under `mothball` in `war.json`.
- **Better harbours** repair ships 1, 1.5 or 2.5 times as fast (Wharf, Docks, Naval yard) and build them 1, 1.25 or 1.5 times as fast (`repairs` and `shipbuilding` under `harbours` in `public_works.json`).
- **Computer nations** stay in port when stronger enemies wait outside. In peace they mothball their ships with less than 4 months of costs saved, and man them again above 9 months or when war comes (`mothballs_below` and `mans_ships_above` in `war.json`).
- **Blockade:** an enemy patrol that you have no ships against. It cuts trade by up to 80%, slows your control across that water and stops supplies by sea.
- **Peace:** the war score runs from -100 to 100 and is a budget. Every demand has a cost, such as a province, a payment, a treaty or passage. The demands together may not pass your score. At 60, once you have held the aim for three months, you can impose them. Below that the other side may agree. A province's price follows its people, land and buildings next to the average province, and a capital costs more. The lowest price is 33, so one war takes three provinces at most. Hold the pointer over a price to see its parts. Prices are under `demands` in `war.json`. When the map gets more provinces, lower `base`, `value` and `least` there.
- **Truce:** five years, and one more for every 10 points of demands. Breaking it costs 40 trust and doubles your people's anger. Computer nations never break one.
- **Allies:** a war has a leader and helpers on each side. Only the leaders make peace, though a helper can leave alone.
- **Landings:** in a war, ships bound for any coast that is not yours take 45 days to gather and cost 2.5 times the fare. Units wade ashore on enemy land with at most 60% morale. Units bound for the same coast from the same harbour sail together. New orders before they sail lose the fare. The numbers are under `landing` in `war.json`.
- **Computer nations** leave everyone alone for the first three years. Their appetite is `war` in `rulers.json`. Before attacking they weigh the land against distance, money, enemy strength, enemy ships and the control they could keep (`weighing` in `war.json`). A war without a just cause, or against a nation they share no border with, needs much better reasons, and more so the longer the journey (`no_cause`, `no_border` and `far_month_away`). They never attack for a province they could hold at less than 30%. A rival, bad standing, a closed market, broken promises, and a weak nation that nobody protects all make war more likely. The first, third and fourth can also bring a war for a payment instead of land. For a landing they gather at least four companies in one harbour, stay in port while enemy frigates patrol the way without their own there, and wait two years between attempts (`expedition`).
- **Civilians** die in three ways. One dies for every ten soldiers killed in a battle around their homes, at most 0.1% of the province in a day (`civilians` in `war.json`). They go hungry where a siege, an occupation or a blockade shuts food out, or where an army eats from their stores: on enemy land soldiers take whatever their supply line and supply units do not bring, so a larger army empties a province sooner. Looters kill 3%.
- **Looting:** in the Nations tab you give one order for the whole war, and can change it at any time. **Spare the people** is the order at the start. With **Loot**, one soldier for every ten people strips a place in a month: half its people's coins go to your treasury, 3% of them die and their militancy rises by 3. **Loot and take captives** also carries off 3% as slaves, if your laws allow slavery. They go to your gentry, who pay for them, or to the state, as your ownership law says. Your own people and their kin are never taken. A fort with soldiers inside protects its province. A stripped place recovers over ten years. The numbers are under `looting` in `war.json`.
- **Infamy** is the standing lost by looting: 5 with nations within reach and 2 with others for each place stripped, or 10 and 4 with captives, at most 45. It fades over 20 years. A nation feels all of it only if it cares about the victims: by how close they are to its own people in ancestry and faith, times its standing with their nation. So settlers hardly mind what is done to unrelated peoples, and those peoples hardly mind what is done to settlers. Nations that forbid slavery always mind captives in full. Nations with Equal standing for all peoples, or that have embraced Citizenship, mind any looting in full.
- **Computer nations loot** if their ruler has `loots` in `rulers.json` (New Armance and Vesh), or if they have less than half a month of costs saved.
- **Records:** every war between nations is recorded, with battles, sieges, losses and the places hit hardest. Yours opens at the peace, and during the war with **Record of this war** in the Nations tab. All of them are under **Wars** in the Encyclopedia. A finished record keeps the 12 costliest battles and 5 places. See `war_records.gd`.
- **Saint Orlane:** if it is attacked, the light goes out for everyone and its physicians never visit the attacker again.

### Diplomacy

All the numbers are in `diplomacy.json`. Open the **Nations** tab and choose a nation. The **Diplomacy** map shows who stands where.

- **Standing** is how one nation feels about you, from -100 to 100. Shared peoples, agreements, trade and gifts raise it. Slavery, embargoes and conquest lower it.
- **Trust** is how far everyone believes your word, from 0 to 100. Broken agreements and abandoned allies lower it, and it returns slowly.
- **Safety:** Non-aggression Pact, alliance, guarantee and passage for armies. An ally who is attacked calls you, and refusing costs trust. The states of the Lesser Empire begin with a sworn defence between them (`promises` in `countries.json`). It works like an alliance in defence only, cannot be offered during play, and never leads to a union.
- **Protectorate:** you defend it and decide its wars and alliances. It pays 5% of its taxes. You must be twice as strong.
- **Tributary:** it pays 10% of its taxes and runs itself. You must be 1.5 times as strong. Either kind comes from an offer or a peace, and tribute also from a threat.
- **Liberty Desire** runs from 0 to 100 for each subject. Consciousness, militancy, tribute, bad standing and its own strength raise it. At 50 it pays half its tribute and stays out of your wars. At 75 a tributary stops paying and a protectorate demands its freedom. Refusing means war. The numbers are under `liberty`, and the code is in `subjects.gd`.
- **Client states** are subjects too. See below.
- **Trade:** commercial treaty, sole buyer, joint embargo, customs union and subsidy.
- **Single actions:** gift, threat, buying a province, giving up a claim and mediating in a war.
- **Answers** add up reasons, and the panel shows each with its points before you ask.
- **Computer nations** take at most one step a year. They seek an ally when a stronger neighbour frightens them. Each may also see one nation of similar strength as its rival, which lowers standing between them by 25 (`rivals`). They do not send threats or gifts, buy land or mediate.

### Client states

A client is a nation you make out of your own provinces. Open the **Nations** tab on your own nation, press **Create a client** and click provinces on the map. Everything is in `clients.json` and the code is in `simulation/mechanics/clients.gd`.

- **Origin:** a **restored nation** once ruled the land and its people are still the majority in its capital. A **new nation** belongs to a people that never had one. Any other land makes an **administrative unit**. Restored and new nations calm their people and want their freedom more.
- **Former nations** are in `former_nations.json`: name, areas, people, the year it ended and a text for the encyclopedia. A new entry needs no code. Nations that fall during play can be restored as well.
- **Types:** each sets its tribute, its government, the wars it joins and the land it needs. A new type that uses the same keys needs no code. What sets them apart is in `simulation/mechanics/client_types.gd`.

| Type | Pays | Needs |
|---|---|---|
| Vassal | 15% of its taxes | Gentry |
| March | Nothing | A border |
| Colony | 20% of its taxes | A sea crossing, or 15 days from your capital |
| Military administration | 40% of its taxes | Nothing |
| Company | 25% of its trade profits | A coast, merchants, and joint-stock companies embraced |
| Religious order | Nothing | Clerisy of your state's faith |
| Free city | A fixed sum | One province of 1,000 people in the top tenth by merchant income |
| Treaty nation | 5% of its taxes | A majority who are no kin of yours |
| Proprietary grant | 10% of its taxes | Room for twice its people, and money in the purse of the gentry |
| Freedmen's settlement | 15% of its taxes | 100 people who escaped or won their freedom. The land may be without a state |
| Dominion | 5% of its taxes | A colony of 50 years with an assembly |

- **In a peace:** a former nation or a people whose land your side holds can be demanded as your client. It costs 60% of the war score for taking the land. The numbers are under `client` in `war.json`.
- **Price:** 500 coins for each 1,000 people. The client also gets a share of your treasury, stores and laws, and the soldiers who stand there. Where there is an assembly, it votes on the plan first.
- **Later:** a client can change type after 10 years. Its land can be taken back in peace after 30 years while its Liberty Desire is below 25. Earlier means war. Each client after the third adds 5 Liberty Desire to all of them.
- **Computer nations** make one from land they have held at less than 20% control for five years. The types each prefers are `client` in `rulers.json`. They let a grown colony become a dominion once its Liberty Desire reaches 40.
- A subject cannot have clients of its own yet.

### Nations that form on their own

The numbers are in `nations.json` and the code is in `simulation/mechanics/nations.gd`.

- **Breaking away:** rebels who want to leave and hold out long enough take their land out of the state: 12 months for a region, five years for one province. War and heavy losses shorten both (see Scale under Militancy and consciousness). They join a nation of their own people that is within reach and not allied or bound to the state they leave. Otherwise they found their own, if at least 3,000 people live in the land that backs them. Fewer live without a state.
- **Who comes along:** the provinces they hold, and those next to them where half the people back the revolt. Soldiers standing in a province keep it. The Laws tab names the nation they would found.
- **Forgotten land:** people who have lived 20 years under less than 25% control want to govern themselves, whatever their people. Their revolts over hunger, land or rights then ask to leave.
- **The split:** the new nation gets a share of the treasury and granary by its people, copies the laws and has a truce of five years. The old state keeps a claim to the land.
- **Your side:** if a quarter of your people or more leave, a card asks whether you stay or guide the new nation. The computer runs the other one.
- **Unions:** two nations of the same people or of close kin can become one after ten years as allies, if both governments agree. The one with more people keeps its name, laws and capital. Propose it in the Nations tab. An ally may also ask you.
- **One people, one nation:** a nation that rules 75% of its people, a quarter of them gained in play, can proclaim itself their nation in the State tab. It takes their name and calms them, and others who rule some of them like it less.
- **Collapse:** a state falls apart when its officials have gone mostly unpaid for 24 months, it controls less than 30% of its people and its capital is lost. You are warned after 12 months. Up to five parts found nations, and you pick a side.
- **Confederations:** when a nation has seized land from a people, others of that people without a state may join together within ten years. They need 3,000 people in connected land, and at most six areas join. The chance is 15% a year.

### Armies

- **Moving:** a march takes 20 days a province. Units can enter your land, stateless land and the land of an enemy. They go by ship when that is at least 15 days quicker.
- **Stacks:** select units in the same place and press **Merge into a stack** in the Armies tab. A stack is selected and ordered as one, and **Split the stack** makes it single units again. Soldiers and ships have separate stacks. Harbours still load each unit of a stack on its own, so a stack can arrive in parts after a crossing.
- **Ships:** 100 coins a unit and 4 more for each day of sailing. Gathering the ships takes 10 days, and 0.15% of the men die each day at sea. Docks load 5 units a month and an open beach 1. A unit at sea moves from tile to tile. Give it a new order to turn it around. A ship carries food for 2 months.
- **Food:** marching units eat up to half as much again, and the state pays for the extra. Supplies from home arrive in full within two provinces of your land. Each province further loses a fifth. Ships also land supplies on open coasts, more where you have presence.
- **Supply units** carry grain, gunpowder and weapons, and share them with your units in the same province. They fill up where supplies from home can reach them.
- **Foraging** takes food from the store of the province a unit is in, and its people go hungry once that is empty. On land without a state they go short at once. The land runs out, and recovers over about a year.
- **Small arms** wear out by 1% a month and are replaced from the market or from stores.
- **Horses** come from pastures on grassland and steppe, **cannon** from foundries, and the Old World sells both. A unit loses 2% of its horses a month, and up to 4% more on the road.
- **Uniforms** are made of cloth and indigo once a nation has embraced Standing armies. The state then buys them for its Foot, Horse and Batteries. They last two years and prevent 25% of deaths from sickness and weather.
- **Recruits:** a unit that is paid in full and stands in its own land takes up to 10 people a month from the province it was raised in, until it has 100 men again.
- Kinds of unit are in `units.json`, and the rest is under `armies` in `rules.json`.

### Kinds of soldiers and their weapons

The numbers are in `units.json` and `patterns.json`, and the rules in `equipment.gd` and `militia.gd`.

| Unit | Strength of each man | Needs |
| --- | --- | --- |
| Foot | 1.0 | 50 small arms |
| Horse | 1.5 on grassland, steppe and desert, 0.75 elsewhere | 50 small arms, 100 horses |
| Battery | 2.0 with Foot beside it, 0.5 alone | 6 cannon, 40 horses, 10 small arms |
| Militia | 0.75 in its own province | nothing |
| Warriors | 0.8, or 1.1 in forest, jungle and marsh | nothing, and 30 small arms for trade muskets, which add 25% |

- **Warriors** take the place of Foot for nations that live by custom (Ikarra and Nahuri). They march 25% faster and live off the land abroad.
- **Militia:** one button in the Armies tab calls out 8% of the free farmers and artisans of every province. They get no pay, stay in their province and do no other work until the same button sends them home. If they are beaten they go home by themselves.
- Only Foot, Militia and Warriors can occupy a province, surround a fort or stand inside one.
- **Patterns:** a military tech opens a new weapon. Each unit then swaps its weapons over six months, if the small arms or cannon arrive, nearest the capital first, and its strength grows with the share of men who have the new one. New units start with the newest pattern. A switch in the Armies tab stops the swaps and only replaces worn weapons. For Foot: flintlock 1.15, bayonet 1.32, percussion musket 1.42, rifle musket 1.55, breech-loader 1.85, repeating rifle 2.25. For Batteries: siege gun 2, field gun 2.5 at ordinary marching speed, shell gun 3, rifled gun 3.5, which also takes 150 steel for each battery.
- Bayonets and later weapons make enemy Horse weaker on open ground: 1.25, 1.0 and 0.75 in place of 1.5.
- **Other military techs** change one rule each through `effects` in `research.json`, as soon as they are learned: the walls of forts and what guns do to them, supplies far from home, marching speed, morale, deaths in battle and at sea, pursuit, landings, and the strength of Horse and Foot. `BattleMechanic.known` asks for them. Field trenches help Foot that has stood in a province for `trench_days` (30). Village gunsmiths are only for nations that raise Warriors.
- **Typical troops:** the button in the Armies tab, or a click on a soldier's face in the battle window, shows a typical man of each kind, how his unit is equipped and the year each weapon arrived. You can compare two nations.
- **Computer nations** want one Horse and one Battery for every six units of Foot in a war. They call out the militia while a stronger enemy stands on their land, and give out new patterns while they have two months of costs saved.

### Culture rules

- **Assimilation** is in `rules.json` under `assimilation`. A pop drifts toward the culture around it, but mostly notices its own class. Merchants and artisans also look up to the gentry.
- **Blending** is under `blending`. Two cultures with at least 10% each slowly form mixed families, which become a new culture once they number 500 people, reach 10% of the province and have been there 25 years. Its name joins parts of both parents' names, or comes from the province or the land there, and it always differs from every other people by at least three letters. The words are under `names` in `encyclopedia.json`.
- **Ancestry and castes:** every pop records its ancestry in eighths. `distance` in `cultures.json` says how different two peoples are. Close peoples blend directly. Distant ones hardly assimilate, so mixed families are the bridge: half and half first, then three quarters, and at seven eighths they join that people.
- **Caste laws** are in `laws.json` under `castes`, with the class each rank can rise to and how much rank slows marriage. Under the Caste system, mixed families of distant peoples fall into three castes, named in `castes.json`. A caste that meets the same tests as any new culture becomes a people and survives repeal. `first_people` in `countries.json` is the people at the top. The rates are under `castes` in `rules.json`. A caste can also exist from the start: in `provinces.json`, write its people as `castaran+nahuri:first`, `:middle` or `:second`, as Espera does.
- **Contact between classes** is under `contact`. `between_ranks` uses the `rank` numbers in `classes.json`. The same section holds the effects of farm work, crafts and garrisons.

- **Drift and famous traits** are under `drift`. Each year some of the people in a pop, counted by the hundred, may copy one body trait from their own people, so small, cut-off groups slowly grow alike. A people becomes famous for a trait once 80% share it for 10 years and most outsiders do not. Ordinary looks, listed as `never_famous` in `portraits.json`, never count. A community of 500 or more with no kin in the next province, and almost no newcomers for 60 years, becomes a people of its own.

- **Traits that are only described:** six characters of the gene code never show on the portrait: height, build, a small mark, table, music and homes. They have `"drawn": false` in `portraits.json`. The Province tab lists them for the chosen pop, and the Encyclopedia gives averages. Food and comfort in childhood add or take a few centimetres of height (`body` in `rules.json`). None of it changes how a pop performs.
- **Beauty:** each people admires up to three traits, under `prizes` in `cultures.json`. Tastes change every few decades: hunger brings in full builds, the rich set fashions, and people ranked low by law may come to prize what sets them apart. Admired traits spread faster within a people. The rates are under `beauty` in `rules.json`.

- **Culture families** are in `cultures.json` under `families`. Each people names its smallest family, and each family can sit `within` a bigger one. A mixed people that exists when the game starts names its two `parents` instead, as the Quinturi of Quinta Marca do, and then follows the same rules as one born during play. The smallest family two peoples share sets how different they are. `varies` lists the looks found among a people, so not everyone is identical.

### Ways of life

A way is a habit, not a trait in the blood. A people starts with the one named under `way` in `cultures.json`. Neighbours in the same province can learn it, and a people can forget it where few still live by it. Every number is in `ways.json`, and the rules are in `simulation/mechanics/ways.gd`. The province panel shows who lives by what.

- **Squatting** (Wendlowers): they settle empty land more eagerly than anyone else. See Settling. The more of them live in a province without a state, the more welcome your nation is if you claim it. The peoples who were there first dislike that nobody asked, which lowers the welcome a little and angers them when the claim succeeds.
- **Common purse** (Halmric): farmers, labourers and artisans pool their money each month, and farm 10% better. The village owns its land as one, so none of it is sold. They never rise above artisans and refuse to bear arms, though they will go as porters.
- **Ash farming** (Metsalen, Otanoskan): each April they may burn woods for fields. The land law decides who owns the new fields. The grain is rich for three years, poor after seven, and the woods return after 25.
- **Shore whaling** (Arrazti, Hvalder): a coast where they live can have a whaling station, which makes lamp oil. Each of them keeps two people at work there. Only people on a coast can learn it or live by it, and those who move inland slowly forget it. The hospital of Saint Orlane buys the oil for its light.

The others only use numbers, so a new one needs no code:

| Way | Peoples | What it does |
| --- | --- | --- |
| Drained fields | Haverin, Kassenka, Manaveshi, Tolumen, Seorin | 10% more grain on low ground |
| Terrace farming | Illacan | 15% more grain in hills and mountains |
| Forest gardens | Kuhiran, Ombarel | 10% more grain in forest and jungle |
| Lent land | Ikarran, Miswinok | Their farmland is never sold |
| Following the rain | Dekkemu, Kurrawe | They settle new land twice as often |
| Horse herds | Keshona, Nahuri, Yuldar, Castaran, Quinturi | 15% more horses, 10% more wool |
| Upland grazing | Dunmar, Brannoch | 10% more wool, and they settle new land 30% more often |
| Sworn crews | Ostren, Cawryn, Ummari | Mines give 10% more |
| Weirs and nets | Wennatok, Pelao, Taruay, Aukelin | 10% more fish on a coast |
| Salt boiling | Veshari, Tirrume | 10% more salt on a coast |
| Ship's shares | Orlokin | They pool their earnings, on a coast |
| House looms | Tamrin, Iyelu, Quillome | 10% more cloth and clothes |
| Fine work | Armancel, Kedmar, Denkari | 10% more fine clothes, silverware and jewelry |
| Vine keeping | Revane, Zegwen, Sembolin | 10% more wine |
| Master smiths | Mavundi, Reuthen | 10% more tools, weapons and bar iron by hand and in ironworks |
| Far trading | Sahvari, Samberu, Lidoran, Orowen | Merchants open trade in new places three times as often |
| Woodcraft | Tushevan, Wethuan | 10% more timber and furniture |
| Shared hall | Ullemat, Hessok | They pool their earnings, and their farmland is never sold |
| Gift feasts | Engatu | They pool their earnings and never rise above artisans |
- **Ash farming** (Metsalen): each April they may burn woods for fields. The land law decides who owns the new fields. The grain is rich for three years, poor after seven, and the woods return after 25.
- **Shore whaling** (Arrazti): a coast where they live can have a whaling station, which makes lamp oil. Each of them keeps two people at work there. On your other coasts the province panel shows the station with a greyed button, and its tooltip says how many whalers are missing. Only people on a coast can learn it or live by it, and those who move inland slowly forget it. The hospital of Saint Orlane buys the oil for its light.

### Events and decisions

**Events** happen to a nation when their conditions hold. The game pauses and a card shows every answer with its effects. You can decide later in the **State** tab, where your earlier answers are also kept. After 12 months without an answer the default is taken. Two choices are at least two years apart, except after a revolt that takes the state. **Decisions** are listed in the State tab with what they need, and never pause the game. Both share the same conditions (`simulation/mechanics/conditions.gd`) and effects (`effects.gd`). Neither names a country, so any nation can meet them.

- **A majority asks to lead:** a people that has been over half of the population for five years asks for the state. Refused, its consciousness rises by 0.01 every month for as long as the refusal stands, and its rebels want the state itself.
- **A people asks for a charter:** any Tolerated or Accepted people of at least 500, with 5% of the country or half of a province.
- **Smoke:** when ash farmers burn a wood that timber workers used.
- **A quarrel over the border:** when your settlers and native peoples are about to fight on land without a state. Send arms, call the settlers home, or stay out of it.
- **Decisions:** make a majority the primary people, offer a charter, break one.

Computer-run nations answer by how far they listen (`listens` in `rulers.json`), and look at the decisions once a year.

To add an event, copy one in `events.json`. The help lines at the top name every condition and effect. An event can have a picture: save a PNG of 900 by 600 pixels in `ui/events` and give its name as `picture`. Without one, the card shows a face of the people.

### Old customs

Some countries keep customs from before the modern age. Each is one rule that one estate likes, and most are handicaps. `customs.json` describes them, and `customs` in `countries.json` says who has which, so any country can be given any of them.

- **Closed quays** (Vesh): institutions pass on 90% slower, and foreign shipwrights teach Naval Thought 90% slower.
- **Lords' levies** (Vesh): soldiers fight 25% weaker.
- **Common fields** (Vesh): people clear land 20% slower.
- **Separate cities** (Sembol, Samber and the Nine Harbours): control fades over half the distance.
- **Hereditary trades** (Sahvar): people change class 50% slower.

The decision to end a custom is in the State tab. It costs 0.4 coins for each free person and angers the estate that likes it. Ten years must pass before the next one. Computer rulers end theirs too, sooner if they are rich and listen to their people. `reforms` in `rulers.json` replaces `listens` here, and Vesh has a very low one. The rules are in `simulation/mechanics/customs.gd`.

### The standing of peoples

- **Standing:** every people is Outlawed, Disfavoured, Tolerated, Accepted or Primary. It sets militancy, tax, seats, which classes they may enter and whether more of them may come. The law of peoples decides by kinship to the primary people, and **Laws, Peoples** can name exceptions. An assembly votes on both.
- **Primary people:** changes when a majority is given the state by an event or a decision, or takes it in a revolt.
- **Charters** are an exchange. A people serves the state with one duty, and the state protects them and their ways. While it lasts they keep their faith, customs and trade, and the faith law does not touch them. They also hold one to three rights in one area, in every province of it that the state holds. The more rights, the more they owe (`service_by_rights`). Neighbours resent it.
- **Duties:** soldiers who raise their own companies when war comes, sailors, a border guard, a fixed payment, or settlers who go wherever you send them.
- **A new home:** a charter can name an area where they do not live yet. Some of them are invited there at once, and they have ten years to settle it.
- **Breaking a charter** costs far more than refusing it. Lowering their standing below Tolerated breaks it too. Losing all of that area to another nation ends it and angers them.
- **Sending a people to a province** (Laws, Peoples): invite them with a grant of 4 coins each, and those who expect a better life go. An Outlawed or Disfavoured people can be moved by force. That is quicker and cheaper, but 5% die, and the whole people remembers it for 15 years. You can send three peoples at once.
- **Fish:** people fish for themselves on every coast, and fisheries stand where there is a harbour. A few coasts are rich in fish.

The rules are in `standing.gd`, `charters.gd` and `resettling.gd`, the numbers in `standing.json` and under `peoples` in `laws.json`.

### Slavery

- **Ownership:** every enslaved pop belongs to one gentry pop in the same province. It never moves by itself, and goes wherever its owner goes. If the owner dies out, other gentry inherit. Gentry who own people cannot change class.
- **Work:** `gang_work` in `jobs.json` says how much forced gangs produce in each job next to free workers. Jobs without it take no enslaved workers. `wears_out` is the extra deaths that work causes.
- **Money:** the owner takes everything the work earns, and pays for food, clothes and overseers (`overseers_per_person` in `rules.json`). A ruined owner cannot feed everyone. Only the owner is taxed.
- **Free farmers** also make a few goods at home: `home_goods` in `classes.json`.
- **Law:** the four settings are Property, Regulated, Children born free and Forbidden, under `slavery` in `laws.json`. Under the middle two, people save (`own_earnings`) and buy themselves free from their owner for `price_of_freedom` coins each, dangerous work kills fewer, and gangs produce a little less. Forbidding slavery frees everyone at once, as farmers. Going back enslaves nobody.
- To place enslaved people at the start, add `"enslaved"` to a group in `provinces.json`. The province needs gentry.
- **Flight:** above 6 militancy, small groups escape to land without a state, or to a country that forbids slavery, up to two provinces away. They are free there.
- **Buying:** where the law allows slavery, gentry buy captives from overseas, 50 at a time, if they have open land suited to gang work and the work would repay the price within six years. Ships call only at colonies with a homeland. The price starts near 30 coins a person. It doubles when the world buys twice as many in a year, and falls when it buys fewer.
- **The crossing:** between 7% and 21% of those taken aboard die. The news, the Laws tab and the Nations tab all report it.
- **Debt:** a buyer pays a third at once and owes the rest over five years. After a year of missed payments the lenders sell the people it holds to other owners. With nobody left to sell, the debt is lost and the owner is ruined.
- **Sales between owners:** people left without work are sold to another owner in the country who has work for them. They move with the sale.
- **Import law:** Open, Taxed or Banned, under `slave_trade` in `laws.json`. Everything else about buying is in `slave_trade.json`.
- **Ownership:** `slave_owners` in `laws.json` says who may hold people: Gentry, Gentry and the state, or The state. When only the state may, it takes everyone the gentry hold. Paying costs `compensation_per_person` coins each and leaves the gentry less angry. After taking people unpaid, the state cannot sell them back for `no_resale_years`.
- **People held by the state** build public works in their own province and next door before hired crews do, and take no wages. The price shown for a work does not count them. Otherwise they do the forced work that pays best. The treasury takes what they earn and pays for their keep. They produce 10% less than people held by gentry, and their consciousness settles 1 point higher. If the treasury is empty, they go hungry.
- **The state buys people** until it holds the number set on the Laws tab, first those whom gentry have no work for, then captives from overseas. Under a banned slave trade it buys none from overseas.
- **Computer rulers** without an assembly make the state the only owner when the gentry hold over 60% of power and the treasury can easily pay them. The code is in `state_slavery.gd`.
- Gentry who own people do not move to countries or provinces that would free them.
- **Forbidding it in one province:** the button is on the People page of a province. No enslaved people can be brought in or bought there. Owners who already hold people there have to sell them to gentry in your other provinces, and the gentry lose satisfaction. Each ban takes 1 point from the satisfaction of the country's gentry on poor land and up to 4 where cash crops pay well, at most 10 for all bans. The militancy of the gentry who live there rises by 0.2 to 0.8 in the same way. Gentry next door feel 40% of that. No vote is needed. Computer nations do this in provinces with few people, weak control, no soldiers and no stockade or fort. The numbers start with `ban_` under `slavery` in `rules.json`, and `slavery_` under `rulers`.

### Laws

- **How a law changes:** the assembly votes on it. Where there is none, the ruler decides alone and each estate's satisfaction moves with its opinion.
- **Reaction:** supporters calm down and opponents grow angrier, by `swing`. When forbidding slavery you may pay the owners, which softens them and costs the treasury. The people who were enslaved get nothing.
- **Who wants what:** `views` in `laws.json` scores each setting for each group from -1 to 1. A group's influence is its numbers times its wealth and consciousness.
- **To add a law,** give it a section and a line under `menu` in `laws.json`. The Laws tab shows it by itself. What the law does still needs code.

### Rivers and great water projects

The Water page of the Province tab plans them, and the Water map mode shows them. The settings are in `data/water.json`, and the rules in `simulation/mechanics/water.gd`.

- **Capacity:** each river has one whole number, the same for all provinces on it. Projects use it up for as long as they stand, whichever nation built them.
- **Projects:** water the banks (1), a long canal to dry land in the next area (2), open the river to boats (1), great mills (1). Each takes ten years. A nation builds one at a time. Computer rulers count what machines would earn there.
- **Who pays:** the state pays in full. Gentry, a company or forced labour lower the price for the state. Gentry take a share of the better land, a company takes tolls for 40 years, and forced labour costs harvests and raises militancy.
- **Upkeep** is 2% of the price a year. After two years unpaid, the project falls apart and its water is free again.
- **Dry years** strike a region for twelve months and cut its harvest where rain is low. Watered land loses half as much. If half a river's provinces are dry, its capacity falls by a third, but never below 1.
- **A low river:** when the projects no longer fit, their owner is asked once who gets the water: fields, boats or mills. The event is `river_low` in `events.json`, and its answers use the effect `{"type": "water", ...}`.
- `python3 tools/map/rivers.py . WORK` makes `rivers.json` again after the map's rivers change.
- **Small rivers and lakes** are part of the map picture and have no water for projects yet. `tools/map/waters.py` makes them, along with `data/lakes.json`. A name in `lakes.json` can be changed by hand, but running the script writes the file again.

### Land and owners

The Land page of the Province tab shows both. The numbers are in `data/land.json`, and the rules in `simulation/mechanics/land.gd` and `owners.gd`.

- **Fields:** all crops in a province share the same fields. Improved fields take 60% more farmers.
- **Clearing:** farmers and people without work clear land by themselves when they are short of it. Woods and steep land are slow, and open grass is quick. When little is left to clear, they improve what they have.
- **Back to the land:** each month 10% of labourers without work, or on odd jobs, become farmers if fields stand open and farming feeds them at least as well. Farmers without land come first. Where 100 or more of a class lack work, others only join it if they would live better as one of those. The number is `back_to_land_monthly` under `class_change` in `data/rules.json`.
- **Paid clearing:** you pay the full price at once. Local people then clear up to a third of the farmland over about five years. A nation can have two works under way, and one more for each governor.
- **Costly works:** the state can also drain marsh, terrace steep land once the flat land is nearly all cleared, and make improved fields intensive (after Four-course farming), which take more farmers again. Each further third of a province costs 50% more. They use the same crews, cost half as much again in upkeep, and are lost if that goes unpaid or nobody works them.
- **Farms and plantations** (Buildings page): you pay for 100 more places of one crop. They use arable land that nobody works yet, so other crops keep their fields. If all arable land is in use, you cannot build more until draining, terracing or lost fields free some. The state does not own them: the land law decides who does. Farmers still choose what they grow, and paid fields go wild like others if nobody works them. An estate can pay too, and then owns the land.
- **New crops:** a crop can be brought to any province whose ground, warmth and rain suit it, however far from others that grow it. That costs 5,000 coins more and takes two years. Rulers and estates do it when the crop is expensive. The climates are under `farms` in `data/land.json`, and the rules in `simulation/mechanics/farms.gd`.
- **Towns:** 1,000 people outside farming cover 10 km², and 20 km² once their nation has the railway, up to 8% of a province. Seven tenths of that was farmland. This is more than real towns covered, because it also stands for roads, quarries and yards. Near a town of 2,000 or more, farmers who are short of land make some fields intensive by themselves.
- **Upkeep:** owners pay for improved land from what is left after taxes and food. Unpaid, it falls back to plain fields in ten years. Fields that nobody works go wild, and then turn to woods.
- **Soil:** resting and manure keep it good. Farming everything without improving wears it out.
- **Owners** hold shares of a province's land, counted by what it earns. Free workers pay 40% of what they earn on other people's land as rent. About 2% changes hands each year, and goes to those with money to spare.
- **Too much land in few hands** angers farmers and labourers. `starts` says what each nation puts up with. People without land or work are angrier still, twice as much once they are more than 30% for a year.
- **Land law** decides who gets new land and how fast it is cleared. It is one of the laws in `laws.json`. Every setting except No land law and Traditional uses is also a privilege of one estate.
- **Traditional uses:** the land law of tribal societies. Villages hold all land in common, clear 40% slower, improve 60% slower and rest their fields, so the soil settles 5 points higher. Neither the state nor an estate can pay for clearing. Land that others already own returns to the villages by about 2% a year.
- **Who is tribal** is set by `"society": "tribal"` in `countries.json`. `societies` in `laws.json` says which laws such a society keeps. No vote, order, petition or rising can change them. A later modernization reform only has to change `Country.society`; after that the land law can be changed like any other.

### Estates

The Estates tab shows them. Everything is in `data/estates.json`, with an explanation above each part.

- **Who belongs:** every free person, by class: gentry, merchants, Clerisy, craftsmen, farmers and labourers.
- **Taxes:** each estate has its own rate, from 0% to 30%. Starting rates are in `countries.json`: `tax` for all, and `"taxes": {"gentry": 0.05}` for an exception. Computer rulers move within `lowest_tax` and `highest_tax` in `rulers.json`.
- **Power** adds up to 100% together with the state. An estate counts its numbers times wealth and awareness, and 20% more for each privilege. The state counts control, paid officials and soldiers.
- **Satisfaction** starts at 50. Causes are taxes, living standards next to what its people expect, fair shares, privileges, and laws and memories. The numbers are under `rules`.
- **Help and harm:** above 55 an estate helps you and below 40 it harms you, more so if it is powerful (`gifts` and `threats`).
- **Ultimatums:** a strong estate below 28 may send one. Refuse, or let it lapse, and it does its worst for two years.
- **Land:** what an estate owns counts for its power. Each estate is content or not with its share next to what it is used to, and dislikes another estate that owns too much.
- **Privileges:** each one does something for the country, something for the estate, and annoys its rivals. Nations begin with some, under `privileges` in `countries.json`. Gratitude fades over 20 years and the added power stays. An estate with more than 50% of all power refuses to give one back.
- **Purse:** people pay 3% of their income into a common purse. The estate builds from it without asking you, spends it on fights over laws, and pays it for bargains and lends to the state.

#### Manors and grain mills

Estates choose, pay for and keep these, and there is no button for them. The Buildings page shows them under Built by the estates, and the Ledger lists them under Works. The numbers are under `buildings` in `data/estates.json`, and the rules in `simulation/mechanics/estate_buildings.gd`.

- **Manor house:** the gentry build one where they live and own 40% of the land, and raise it up to level 3. It adds 3, 6 or 9 points of control in the province. While the satisfaction of the gentry is below 40 it takes away as many. It also makes the gentry improve their own land 25%, 50% or 100% faster.
- **New homes:** where the gentry own half the land but do not live, 50 of them move in from the province where most of them live once the manor is finished.
- **Park:** level 3 takes 3% of the fields, and farmers there gain 0.5 militancy.
- **Revolt:** when rebels who are mostly farmers or enslaved take the province, the manor loses a level.
- **Grain mill:** built by whichever of gentry, merchants and farmers owns the most land, if nobody else owns more. Each grain farmer there grows 5% more. Gentry and merchants take 5% of the price of the grain that free people eat there, and farmers 2%. It costs 2,000 coins on a river and 3,000 elsewhere. Gentry and merchants build where the toll repays that in 12 years, farmers where 500 people live.
- **Milling rights:** a privilege of the gentry. Nobody else may build mills, and their toll rises to 8%. Mills that stand keep their owners.
- **At the start** a level 1 manor stands wherever the gentry meet the conditions.
- **Names:** each people can have its own word for a manor, under `names`.

### The assembly

The Assembly page of the Laws tab shows it. The numbers are in `data/assembly.json`, and the rules in `simulation/mechanics/assembly.gd`. `assembly` in `countries.json` gives a nation one, with its name, who has seats and whether the ruler can veto. New Armance, Vesh, Verhaven and the Hospital have none.

- **Meetings** last four months. How often they come is a law, from "only when you call it" to every year. You can also call one early.
- **Issues:** a year ahead, the two estates with the most seats and anger behind them say what they will raise. You may bring one issue: a law, or higher taxes for one or more estates. After a vote, the estates leave a matter alone for ten years.
- **Votes:** an estate's opinion runs from -100 to 100. Once you take a side, its satisfaction above or below 50 counts too, and a deal adds 20. A sum of 0 splits its seats evenly. More than half of all seats passes an issue.
- **Deals** cost coins, a promise or a privilege. Each estate makes one for each issue.
- **Taxes:** you can cut a tax at any time. A rise needs a vote, except in war, and then it falls back at peace. A nearly empty treasury makes estates more willing.
- **Veto:** where the ruler has one, as in Merrow, it stops an issue and angers its backers.
- **Dissolving** a meeting ends every issue. It costs satisfaction and militancy, stops all tax rises until the next meeting, and may start a rebellion. The page shows the chance first.
- **The game stops** one month before a vote only if a privilege, a land or slavery law, or a large tax cut is about to pass and you have not supported it. Change this under Message settings.
- **Petitions** come only where there is no assembly. Ultimatums still come everywhere.

### Faiths

Fifteen faiths are in `faiths.json`. Every pop has one and every state follows one. The rules are in `simulation/mechanics/faith.gd`.

- **The faith law** has three settings. *One faith only* angers other faiths most and converts them fastest. *Tolerated, but taxed* takes 3% more from them. *Free worship* brings more newcomers of other faiths, but angers devout people of the state's faith where others are strong. Related faiths mind less.
- **Conversion:** people take up a faith that is common around them, and the state's faith gains from its law.
- **Office:** under the first two settings only the state's faith may govern provinces and sit in the assembly.
- **The state's faith** can change by a decision in the State tab, once another faith is over 50% of the population. It makes zealot revolts more likely for a year.
- Enslaved people have a faith, but the law on it adds nothing to their anger.

### Militancy and consciousness

Both run from 0 to 10, and every number is in `rules.json` under `unrest`, `petitions` and `revolts`.

- **Militancy** is how angry a pop is. Hunger, a life worse than they expect, high taxes, bad laws, being enslaved and deadly work each add points. A life better than they expect takes some away. A pop moves slowly toward the total.
- **Expected living standard:** what people have come to expect, shown in the pop window. It moves toward 90% of the best life they know: their own, or nearer to the average of their class in the nation the more conscious they are. Above 0.9 they get used to only half of it, so wealth keeps some of its calm. It rises within a few years and falls over about ten. Below it, people also leave and change class sooner. Those who change class expect the life they had before. The numbers are under `expectations` in `rules.json`, and the rule is `simulation/mechanics/expectations.gd`.
- **Consciousness** is how clearly it sees a cause and a remedy. Towns, workshops, service in the army, free land next door and news of risings raise it. It fades very slowly.
- **Slights and consciousness:** anger over a people's standing and over the marriage and ancestry laws counts 25% at consciousness 0 and 100% from 6. This holds for every people except the state's first people.
- **Headmen:** a people that fills over half of a province, and is not the state's first people, is led by its own headmen there. Its militancy is 1 lower, it feels half the anger over the faith law, and it pays 10% less tax. This ends if its land was taken, its estate's tax is above 20%, its faith is forbidden, or it is outlawed. A charter takes its place. No state is named anywhere in this rule.
- **Garrisons:** computer-run states keep one company for every 5,000 people who are enslaved or have a low standing, up to six (`garrison` in `war.json`).
- **Asking for the state:** a majority asks to become the primary people only when its average consciousness is above 5.
- **Causes kept apart:** every cause belongs to a kind of revolt, or to none. The Province tab adds them up for the people there. `KINDS` in `simulation/mechanics/unrest.gd` lists them, and `cause` in the menu of `laws.json` does so for each law.
- **Slow work:** above 4 militancy, workers do up to a third less. Angry gentry and merchants hold back taxes instead.
- **Food riots:** hungry people above 5 militancy take grain without paying.
- **Petitions** come from people who are aware but not yet desperate. Granting one calms them and does what they ask, at the normal price of the law. Refusing or ignoring it angers them, and they ask again after five years.
- **Risings** can start above 7.5 militancy with at least 150 people. Free people also need to be 20% of the free people in the province. First comes a warning: 45 days in which the province shows a plain flag and its people still work. The news and the Province tab say how many will take up arms, what they want, and how many soldiers standing in the province will prevent it.
- **Rebel armies:** when a rising breaks out, 30% of the rebels form units in the province, shown with a red bar. The others stop work and pay no tax. Soldiers of the state who enter the province fight them, like any battle. Rebels fight worse than soldiers but have the good of the ground. If their army breaks, the rising ends. If the soldiers lose, the rising comes closer to winning.
- **Without soldiers**, the rebels are weighed each month against the gentry and calm free people. The rising is decided in six months or more. If they win, enslaved people go free, and others hold the province and take coins. You can make terms at any time, from the warning on.
- **Rebels on the march:** rebels who hold a province may march on the next one, if they have 300 men and look 25% stronger than it. Those who want a law or the state head for the capital by the weakest road. A people that wants to leave takes provinces where it is the majority. Those who want food, land or lower taxes stay home, and so do slave revolts. They never cross a border or the sea.
- They prepare for 30 days, shown by a broken red arrow, and a quarter of them stay home. Without soldiers in the way they need some months to take the province from its gentry and calm people. Followers there join, and they rest for 3 months. Away from home an army loses 3% of its men a month for each province, or 10% once its home is lost. Beaten on the road, it goes home for a year.
- Soldiers in their way have the good of the ground. Computer-run countries raise companies and block the road, or strike the weakest province the rebels hold. The numbers are under `march` in `revolts.json` and the rules in `simulation/mechanics/rebel_marches.gd`.
- **Held provinces** pay no tax, give no soldiers and build nothing, and control there is 0. Rebels at home go back to work. Held provinces that touch and share a cause act as one revolt. Soldiers who beat the rebels take the province back.
- **Support:** a revolt reaches the places that sympathise with its cause. A people, a faith or an estate backs its own, and other causes are backed by everyone who feels the same grievance. Where 25% or more of the free people in the next province back the rebels, a rising for the same cause is up to 5 times as likely there. A new rising adds 0.7 militancy to those who back it next door, and to its own people or faith in the whole state. Those who back a rebel army do not fight it when it arrives. The Province tab of a held province lists where it has support. The numbers are under `sympathy` in `revolts.json` and the rules in `simulation/mechanics/sympathy.gd`.
- **Scale:** what rebels win depends on what they hold. They must keep it for 12 months, or less in a nation worn down by war. Terms give the same at once. The numbers are under `scale` in `revolts.json` and the rules in `simulation/mechanics/rebellions.gd`.
  - **Sooner:** the time gets shorter the more of the nation's people live in the provinces they hold, the more of the nation is occupied or looted, and the more of its soldiers fell in battle lately. At the very least it is 4 months, and 9 for a single province that wants to leave. Rebels who hold 1% of the people or less gain nothing from this, and from 5% on it counts in full. You get three months' notice, and the Laws tab shows the time before and after. The numbers are under `sooner` in `revolts.json`.
  - **Local** (any province): local liberties. Half taxes, at most 50% control, and no militancy from the cause they rose for, until the state ends them in the Province tab. In a land revolt large estates there are divided too.
  - **Regional** (three or more connected provinces with 25% of the people): the law, the lower tax or the privilege they rose for. A majority that wants the state rises one step in standing.
  - **Overthrow** (the capital and three more provinces with over 50% of the people, or every province): a majority that wants the state becomes its primary people.
  - **A people that wants to leave** takes a region out of the state after 12 months, and a single province after five years. Its region is two or more connected provinces with half the people of the area that backs it, however small that area is in the state.
- **Nine kinds of revolt**, in `revolts.json`. The cause that weighs most with the angriest free people picks the kind. What they want:
  - **Religious:** people of other faiths want free worship.
  - **Zealot:** the state's own faith wants no other allowed.
  - **National:** a people takes the province to the nation it calls its own, or out of the state if it has none. With under 30% of the province it asks for a better law. A people that is over 50% of the country and was refused as the primary people wants the state itself.
  - **Hunger and tax:** a lower tax, or money and food.
  - **Land:** 70% of what large owners hold there goes to farmers, or a better land law.
  - **For rights:** seats in the assembly, or a better law. A country without an assembly gets one.
  - **Estate:** a strong estate with satisfaction under 28 wants a lower tax and a privilege. If it wins by force, the state also loses 15% control where it lives.
  - **Restoration:** those who lost by a won revolt undo it, for 20 years after.
  - **Slave:** freedom. See below.
- **Slave revolts** are rare: 2.5% a year for each province with enough angry people, and 12% in the year after a lost war. They break out in neighbouring provinces of the state at the same time. Each one burns half the workshops and 30% of the fields where it breaks out, and part of the stores and the owners' savings are lost, whoever wins. When the last province is put down, the event `slave_revolt_over` sets the militancy of all enslaved people in the state to 0. From there it moves with their lives again, at under half the usual speed. The numbers are under `slave` in `revolts.json`.
- **Chance:** 6% a year in quiet times and 63% in the year after a spark, before awareness, soldiers and laws change it. Sparks are a changed faith law, a tax rise, a failed harvest, a crisis of the landless, a dissolved assembly, a privilege taken away, a war with a people's own nation, a broken charter, a people refused as the primary people, or a lost war.
- **How it spreads:** a religious or national revolt raises the militancy of the same faith or people elsewhere in the country. The game stops when rebels hold a region or the state, and when they win at that scale. Others show a card.
- After a rising, a province stays quiet for eight years. After one that was prevented, for a year and a half.
- Soldiers make risings, riots and escapes less likely. They do not make anyone less angry.
- `listens` in `rulers.json` sets how readily a computer-run country grants petitions or makes terms.

### Pop portraits

Each culture's `genes` code in `cultures.json` draws its pops. For example, change the sixth character to `C` for green clothes. The painted parts are in seven sheets in the `portraits` folder: `faces`, `hair`, `outfits`, `headwear`, `lands`, `settlers` and `clerisy`. Each part is one square of 160 by 160 pixels. `sheets` in `portraits.json` names the squares in order. A part whose name ends in `_woman` is used for women. Without one, both share the plain part.

**The class decides the clothes.** Each class has an outfit and headwear for men and for women, and soldiers have theirs. European and native peoples have separate sets. A people's genes set the dye, the hem and the garment letter, which picks the set: `b`, `c` and `d` are European, the others native.

**Any people or family can have clothes of its own.** Add a picture named after it and it is used at once, such as `outfit_ostren_gentry` or `hat_woodland_farmers_woman`. Names of families are in `cultures.json`. The game looks for the people first, then its families from small to large, then the shared sets. New pictures can go in a sheet of their own: put the PNG in `portraits` and list its squares under `sheets` in `portraits.json`.

Behind each pop is the land where it lives now, so its backdrop changes when it moves. The backdrop follows `ground` in `provinces.json`. Faces that belong to no place have a plain backdrop.

Every pop has a man and a woman. About half of the pops show a woman first, and soldiers show a man. Women dress by the customs of the 1600s. Pops of one people wear different haircuts and beards. `fashions` in `portraits.json` lists the choices, mostly European cuts for European dress. This is only for show, and a people's customs keep their one usual haircut. Beside a company of soldiers stands a woman of the camp, never a woman in a helmet. The round button in the corner of a portrait swaps them. This changes nothing in the world and is not saved.

A mixed pop usually takes its hair colour from one parent, while skin and cloth land in between. Change this with `takes_after_parent` in `portraits.json`: 0 always blends and 1 always copies a parent.

The colours in `portraits.json` can be changed freely, both the pops' own colours under `slots` and the cloth, metal, leaves and sky under `ramps`. The sheets look strange in a paint program because they hold materials and tones instead of colours. This lets one haircut serve every hair colour. `portraits.json` explains the format for adding a part.

The Metsalen, Arrazti, Halmric and Wendlowers have clothes and hats of their own in `portraits/settlers.png`. Where they have none for a class, they wear the shared ones. The Clerisy are painted in `portraits/clerisy.png`.

## Households

Who holds a family's property, and how much paid work women do outside it. All numbers are in `households.json`; the law is `household` in `laws.json`; the rule is `simulation/mechanics/households.gd`.

- **The law** has two settings to choose from. Father's household is where most nations start, and its births and work are the usual ones of the game. Family trade lets paid work rise 10 points. Mothers' house is kept by peoples who begin with it, and nobody else can choose it.
- **Paid work** moves 1 point a year by itself. Workers in works and shops and merchants reach the ceiling. People who work the land reach a third of it. `each` says what it changes: more work done in works and shops, never in the fields; fewer births, home goods and families who settle new land; quicker change to another culture; and more deaths among the jobless.
- **Custom:** `customs` names the household each people or faith thinks normal. A new law that breaks with it makes them militant, and this fades over 30 years. Laws from before the game anger nobody.
- **Estate leaders:** `chance` is how often a woman leads each estate, raised by custom and law. Each has a reason, such as widowhood. A regent hands over to her son when he is grown.

## The Clerisy

The Clerisy are clergy, teachers, printers, lawyers and physicians. They make no goods and live on what others pay them. All numbers are in `clerisy.json`; the rule is `simulation/mechanics/clerisy.gd`.

- **Pay comes from five places:** church land and offerings, gentry patrons, merchant patrons, fees, and the state. When the pay in a province does not reach everyone, the rest have no post, live worse and grow more militant and conscious.
- **State pay:** a slider under Spending in the State tab, from 0 to 10 for each 1,000 people. Estates and institutions still go by four words, none, few, some and many, which begin at 0, 2, 5 and 10. The learned people the state pays work in the capital.
- **Joining:** well-off farmers, artisans, merchants and gentry join in groups of 50 where the pay would support them. Someone who cannot live from it becomes an artisan or a merchant. Tribal societies have no Clerisy.
- **Clerical or secular:** a scale from 0 (clerical) to 100 (secular). It follows who pays them, the faith law, the faith of the state and their privileges, and moves slowly. A clerical Clerisy calms the state's faithful and lowers consciousness. A secular one raises consciousness. Their opinion of laws follows the same scale.
- **Privileges:** Protected endowments keep church land from being sold, Tithes give the church a share of the harvest, and Chartered colleges make the Clerisy more secular.
- **Research and reading:** both come from the people in posts, which `ClerisyMechanic.posts(country)` counts by who pays them. Only people who can read join the Clerisy. See the next section.

## Reading, research and techs

The Learning tab has a page for techs. All numbers and texts are in `research.json`; the rules are `simulation/mechanics/literacy.gd` and `research.gd`.

- **Reading:** each pop has a share who can read. It moves 4% of the way each year to what the Clerisy in posts support, and state-paid teachers support twice as much as others. Without print culture this halves. Some faiths ask everyone to read, and merchants, gentry and Clerisy nearly always do. Readers raise research, grow conscious sooner, and are the only ones who join the Clerisy.
- **Points:** Clerisy in posts make them, each month, by who pays them. The learned people the state pays can teach, do research, or half of each. A university gives 100 people better places. Nations without print culture make half.
- **Cost:** a tech costs more in later ages, for larger nations, and for each year before its date. It costs less when neighbours or trade partners know it, when the nation has a need for it, and when it belongs to an earlier age. A nation keeps the share it has learned.
- **Choosing:** up to five techs wait in a queue. With an empty queue, the Clerisy turn first to techs that bring machines or power to large works of the nation (`works_ask`), and then to the one that takes the fewest points. Computer-run nations always do. They skip fort techs without a fort, ship techs without a coast and weapons worse than the ones they have (`useful_with`).
- **Small techs:** most of the military techs, spinning machines and the rotary engine cost half the points of their age or less (`cost`). This does not move them forward when the Clerisy choose.
- **Spread:** each neighbour or trade partner who knows a tech teaches 1% of it a year, up to 2%. Twenty years after the date of the tech this has doubled, and after forty it is three times as much. The Old World teaches its colonies from the date of the tech. War and embargoes stop this.
- **Foreign masters:** 20 years after the date of a tech, a nation can pay for masters who teach half of it over ten years. **Foreign shipwrights**, who teach Frigates, travel from 1650 to any nation with a Wharf whose neighbour or trade partner knows the tech. They come even before it has embraced Naval Thought, and spread that too, by 3 points a year in its largest coastal area. See `masters` under a tech in `research.json`.
- **Not in the game yet:** 5 of the 62 techs have `waits_for`, because new goods are still to come. Take it out once their part exists.

To add a tech, give it an entry under `techs`. Its `effects` are listed under `effect_words` in `estates.json`. Techs can also open a building or a method, by naming it under `opens`; other rules ask with `ResearchMechanic.opened(state, country, thing)`.

## Institutions

Institutions are ways of doing things, such as print culture, that pass from place to place. The Learning tab has a page for them, and the Institutions map shows how many people of each area live with the one chosen there. All numbers and texts are in `institutions.json`; the rule is `simulation/mechanics/institutions.gd`.

- **Areas hold them:** each area has 0 to 100% of each institution, and teaches others from 50%. An area learns from the three nearest areas that have it, by days of travel, from the best port its ships call at, and from its own state once that has embraced it. Settlers bring what they live with. Each area works this out once a year, in its own month.
- **Pace:** faster where there is plenty of what the institution feeds on, where many Clerisy have posts, between related peoples, and under free worship and a free press. Slower in tribal societies, under one faith or censorship, and where a strong estate objects.
- **Embracing:** possible once 25% of a nation's people live with it. The price is 0.4 coins for each person who does not. Computer-run nations do it when they can keep six months of costs.
- **New ones:** six more can begin between 1720 and 1850, wherever a nation qualifies, with a chance of 5% a year. After ten years in which nobody could, they begin in the Old World.
- **Naval Thought** opens the warship techs. The six colonizers have it from the start, in their areas with Docks. Only areas with a coast can live with it, its share and price count coastal people alone, it passes on at half the usual pace, and harbour works speed it up. The keys are `coastal` and `pace`.
- **Lands off the map:** `places` holds the Old World, which teaches by sea. Take it out once it stands on the map as real provinces.
- **What the later ones do:** natural philosophy, public schooling and industrial science open techs. Public schooling doubles what state teachers do, and industrial science raises the points of universities by half.

To add an institution, give it an entry under `institutions`. Its `effects` are the same words that privileges and laws use, listed under `effect_words` in `estates.json`.

**The law of rank** has six settings: hereditary, informal, martial, wealth-based (after joint-stock companies), renewed by the state and lapsing (both after lapsing rank). **The press law** appears once a nation has print culture. Any law in `laws.json` can use the keys described under `rank_help`: `effects`, `militancy`, `consciousness`, `spread` and `needs_institution`. They are read in `simulation/mechanics/law_effects.gd`.

## How the code is laid out

- `simulation/` is the game itself. It knows nothing about the interface.
- `simulation/mechanics/` has one file per rule. `simulation/simulation.gd` lists the order they run in each month.
- The monthly rules are spread over the first 26 days of the month, always the same parts on the same day. `advance_months` in a script ends with the whole month done. Days pass between two parts, so a rule must not expect that owners, nations and pops are still those of the part before. The weights in `simulation.gd` (`FOR_A_COUNTRY` and so on) share the work out evenly.
- Answers that are kept because they are slow to work out: after a change to `state.pacts` call `DiplomacyMechanic.pacts_changed`, and after a change to `state.roads` call `Travel.road_changed`. While a month is being counted, the interface reads `Country.books()` and `Market.books()`, which are last month's figures.
- `simulation/commands.gd` holds every order a country can give. Computer-run countries use the same orders, from `simulation/mechanics/rulers.gd`.
- `ui/` draws the map and panels. `ui/style.gd` sets the colours, type and frames of the whole interface, and `ui/skin/ledger` holds the painted pictures it uses. To change one, save your own PNG of the same size over it. A new tab gets its button by itself, with the pictures `<name of the tab>_light.png` and `<name of the tab>_ink.png` in `ui/skin/ledger/icons`. `ui/map.gdshader` paints the map. `ui/portraits.gd` turns a gene code into a picture.
