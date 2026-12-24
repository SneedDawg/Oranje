# Project Hughes prototype

A strategy game set in the 1650s. You rule the Commonwealth of Merrow: five provinces, eight cultures and about 22,400 people. Ten other nations share the map and run themselves. Another 108,000 people live in 180 provinces that have no state.

## What is in this folder

| Folder | What is in it |
| --- | --- |
| `data` | The files to edit to change the game: peoples, goods, laws, provinces and every rate |
| `simulation` | The rules of the game |
| `ui` | The map and panels |
| `map`, `portraits` | Pictures the game draws with |
| `tests` | The automatic tests |

Godot makes a hidden `.godot` folder when you first open the project. It is not kept on GitHub.

## Play

1. Open Godot 4.8. In the Project Manager choose **Import**, pick `project.godot` in this folder, then **Import & Edit**.
2. Press **F5**, or the play triangle at the top right.

| Control | What it does |
| --- | --- |
| Space | Pause or play |
| 1 to 5 | Speed |
| Space, while a notice is up | Close it and carry on |
| Left-click a province | Show it on the right |
| Mouse wheel | Zoom |
| Drag the map, or arrow keys | Move the map |
| Left-click a unit, then right-click a province | Send it there, by road or by ship |

- **Clear land** on the Land page of a province. The table shows the price and the room it makes for farmers. Fields are not built any more.
- **Build** works with the +100 buttons on the People or Buildings page of a province. The price is in brackets.
- **Build roads and seat governors** on the Roads page of a province. Hover over a button to see what it needs.
- **Claim land without a state** by clicking it. Under **Claims** in the Province tab, choose a treaty or seizure, and settlers or soldiers. It shows how the people there would answer, and why. A ring on the map marks every claim and closes as it nears its end. Soldiers you raise and march there yourself.
- **Raise a unit** by choosing a pop at the bottom of the Province tab and pressing Company, Supply Company or Porters. It needs 30 days to muster.
- **Rally points:** press **Make this a rally point** in any of your provinces. New units go to the nearest one when they are ready. **Gather everyone** in the Armies tab calls in the rest.
- **Trade** tab: tariffs, embargoes, export bans, what your homeland pays, and who you trade with.
- **Laws** have their own tab. Choose a setting to read what it does and who is for or against it, then bring it to the assembly. The **Assembly** page shows the next meeting, its issues and how the vote would go. Risings show up there too.
- **Militancy and consciousness** are the last two columns of the pop list. Choose a pop to see what makes it angry. Both also have a map mode, and a red flag marks a province in revolt.
- **Who came and left:** the Nations tab shows who came and left last year.
- **The granary** is in the State tab, and taxes are in the Estates tab. Click a culture born during the game in the State tab to rename it.
- **Notices:** risings, the end of slavery and new peoples stop the game and show a card over the map. Petitions show a card without stopping it. **News settings**, above the news list, changes this for each kind of news, and **Important news only** hides the routine lines. Click a line of news to go to the place or people it is about.
- **Map modes** are under the map: nations, terrain, land worth, fields, landowners, culture, living standard, population and control. Stars are capitals and squares are governors. Colonizers are painted solid, native states are striped, and land without a state is bare.
- **Nations** tab: any country's people, laws, treasury and recent news. Clicking a province chooses its country.
- Hover over a job's name to see what it makes and uses.

- **Details of a pop:** double-click it in the list of pops, or choose it and press **Details**. The window shows its portrait, how it lives, how it has grown, and the births and deaths to expect in the next 12 months. Escape closes it.
- **Available workforce**, at the top of the Buildings page of a province, shows the unemployed, people on odd jobs and farmers without fields.
- **Ledger** (key **L**, or the button at the top): graphs of population, classes, peoples, births and deaths, migration, living standard, food, workforce, unrest, soldiers and height, for any country or province. Point at a graph to see the figures of that date in the table. Choose a scale of 1 year, 5 years, 10 years or the whole game. The first three go month by month. The whole game goes year by year once it is longer than ten years. **Provinces** lists all provinces of a country side by side.

- **Encyclopedia:** the last tab describes every people, class and nation. Under **Where they live**, **+** divides a place by class, and the buttons above show one class only. **Classes**, at the top, shows where a class lives whatever its people. **Nations** tells how each came to be before 1650. Their histories fill in as you play. **About this people**, beside a chosen pop, opens its entry.

### Save and load

- **Save and load**, at the top right, lists your saves. Type a name to save, or press **Load** beside one. **F5** saves quickly and **F9** goes back to that quick save.
- The game saves itself after every five minutes of play and when you close its window. It keeps the last three, called Autosave 1 (newest) to 3. Stopping the game from inside Godot does not save.
- Saves from before land and owners were built cannot be used. After that, you can change the data files and go on with an old save: new prices, rates, laws and texts count at once. A save cannot be used if a province, country, people, class, job, good or unit it needs is gone. Starting pops, treasuries and laws only matter for a new game.
- Saves are in `%APPDATA%\Godot\app_userdata\Project Hughes\saves`. **Open the folder** takes you there.
- For programmers: `simulation/save_game.gd` saves every variable of the classes that hold the world by itself. Only a new class of object has to be added there.

## Test

Open `tests/run_tests.tscn` in Godot and press **F6**. Every line should say PASS.

From a command line, with Godot 4.8 as `godot`, in this folder:

```
godot --headless --path . --import
godot --headless --path . -s res://tests/run_headless.gd
```

The first line is only needed once after downloading.

## Change the game

Everything is in the `data` folder, much like Victoria 2's `common` folder. Any text editor works. Save, then press F5 again.

| File | What is in it |
| --- | --- |
| `goods.json` | The 24 goods and their base prices |
| `jobs.json` | Production: what each job makes and uses. Wool, fiber crops and cotton can all be woven in the same cloth works |
| `classes.json` | The six classes, their colours in graphs, what they buy and what they make at home |
| `cultures.json` | Names, colours, gene codes, prized traits and encyclopedia text |
| `ways.json` | Habits of living that peoples bring, teach and forget |
| `moments.json` | The hard choice each settler people brings, and what every answer changes |
| `encyclopedia.json` | The sentences used to describe peoples born during a game |
| `laws.json` | Every law, which ones the Laws tab shows, and what each group thinks of them |
| `castes.json` | Names of the castes between distant peoples |
| `portraits.json` | What each character of a gene code means, and the colours used to paint portraits |
| `provinces.json` | Owner, neighbours, job places, starting pops, and what the map shows |
| `countries.json` | Countries, their starting laws, and which one you play |
| `roads.json` | The roads at the start of a game |
| `public_works.json` | Road levels, governors, travel speeds, and how control fades |
| `land.json` | Fields, woods, clearing, upkeep, soil and who owns the land, with each province's measured size, trees, marsh, slopes and rain |
| `assembly.json` | Who has seats, how opinions and votes are counted, and what dissolving costs |
| `estates.json` | The five estates: who belongs to them, what they want and how each is taxed |
| `claims.json` | How nations claim land without a state: costs, time, and what makes people welcome or refuse them |
| `histories.json` | What the encyclopedia tells about each nation before the game starts |
| `hospital.json` | The light and hospital of Saint Orlane: dues, gifts, wages and physicians |
| `rulers.json` | How each computer-run country behaves |
| `homeland.json` | What the Old World buys and sells, its prices, and how fast it grows |
| `arrivals.json` | Who comes by ship from the Old World, where and when |
| `slave_trade.json` | The price, credit and deaths in the trade in captives, and which peoples are sold |
| `units.json` | Kinds of army unit, what they cost and what they carry |
| `war.json` | Battles, frigates, occupation, war score and peace |
| `sea_tiles.json` | The tiles of the sea: names, neighbours and coasts. Names can be changed freely |
| `sea.json` | Distances between coasts. Measured from the map, not meant for editing by hand |
| `news.json` | Kinds of news, their colours, and which ones stop the game |
| `rules.json` | Every rate: births, disease, migration, taxes, armies and so on |

If you leave out a comma or misspell a name, the game says which file to look at instead of starting. Setting `seed` in `rules.json` to another number gives different harvests and outbreaks.

### The map

- `map/provinces.png` says where each province is, like `provinces.bmp` in Victoria 2. The red amount of a colour is the province's `number` in `provinces.json`. White is sea. To move a border, paint with a hard pencil in a neighbour's exact colour. Do not use a soft brush.
- `map/ground.jpg` is the engraved ground under the colours, drawn with height. `map/raised.png` and `map/height.png` say which province shows where on that picture and how high the ground is. `map/seas_fine.png` is `seas.png` with smooth edges.
- `map/objects.png` and `map/shadows.png` hold every house, field, tree, mine and ship, `map/objects.json` says where each is on the sheet, and `map/places.json` where each may stand. `ui/map_objects.gd` picks from the state of a province: houses follow its people, fields its cleared land, trees its woods, ships its harbour.
- After changing borders in `map/provinces.png`, these pictures have to be made again with the scripts in `interface/cabinet/map/world` of the project files. `map/goods` is from the older map and no longer shown. The scripts are not in this repository.
- To give a province to another nation, change its `owner`. Leave it empty for land without a state.
- `player` in `countries.json` can name any nation, though only Merrow has been balanced for play.

### The Hospital of Saint Orlane

One island nation keeps a lighthouse and a hospital for everyone. The numbers are in `hospital.json`, and the rule is `simulation/mechanics/hospital.gd`.

- Merchants pay it 2% of each cargo between nations whose ships pass near its island. The Old World sends it gifts and recruits, and sends fewer if it owns people or joins an embargo.
- The money pays its staff. When it is well funded, its physicians reach about half of all outbreaks on any coast, and those end sooner and kill fewer people.
- If the staff go unpaid for months, the light goes out. Freight on those voyages then costs half as much again until it is lit. You can give it money in the **Nations** tab, and rich nations sometimes do the same.

### Computer-run nations

- Each country names a `ruler` from `rulers.json`. It sets how much the ruler saves, how high it taxes, what it likes to build, when it stores grain, and whether it tightens its laws when its first people are outnumbered.
- How often rulers decide is under `rulers` in `rules.json`.
- They use the same orders as you. They raise tariffs when taxes are not enough, and some close their borders when their first people are outnumbered. They claim land without a state, and raise soldiers only for that. They do not use embargoes or fight each other yet.

### Neglect and good rule

- **Odd jobs:** pops without proper pay live on casual work. A province has enough of it for `odd_jobs_for_share` of its people. When more need it, everyone's pay falls, and some go hungry. New fields and works are the cure. The numbers are under `work` in `rules.json`.
- **Officials:** when the treasury cannot pay for administration, officials lose heart over six months. They then keep part of the taxes, and control falls everywhere. Pay them again and both recover. The numbers are under `government` in `rules.json`, with `when_officials_unpaid` in `public_works.json`.
- **Living standards** decide how many children are born (`births_change_with_living_standard`) and how many ships come from the Old World (`appeal_power` and `appeal_range`). Hunger keeps newcomers away.
- **Grain** is bulky, so shipping it is dear (`bulk` in `goods.json`). Imports ease a bad harvest but no longer cancel it.
- Computer-run nations also build where people wait for work.

### Roads, control and governors

All the numbers are in `public_works.json`.

- **Travel:** every trip is counted in days, from the distance on the map, the `ground` of each province and the road between them. A country's own coasts are also joined by sea. An army takes `days_per_march` in `rules.json` for a step that a traveller makes in `ordinary_step_days`. Supply lines and trade overland get easier in the same way.
- **Control** runs from 0% to 100% and fades with the days from the capital or from a governor, whichever is better. Only that share of the tax arrives, and people keep the rest. Below `to_raise_soldiers`, no units can be raised. It moves slowly, and new land starts at nothing. `capital` in `countries.json` sets the capital.
- **Roads** run from one province to a neighbouring one, and a province can have roads to several neighbours. Each road has three levels of its own. You can build between your own provinces, or out into land without a state. For a longer route, build it province by province. Each level needs goods from your market, coins, and months of labour by the labourers and farmers of the province you build from. A longer or rougher way takes more labour. The roads at the start of a game are in `data/roads.json`. The jobless go first. Everyone else gives up to `most_of_a_pop` of their month and makes less of their usual goods. Without goods, work stops. Enslaved people are not called up.
- **Upkeep** is paid every month for each road, by the country it was built from. After `neglect_months` unpaid, a road loses a level.
- **Governors** hold a distant province almost as well as a capital, and their control spreads from there. They are limited in three ways: the price, `gentry_for_each` gentry in the country for every governor, and `days_apart` from any other seat. One real gentry pop leaves its estates to govern and lives on a salary. If it dies out, another takes over. An unpaid governor has no hold.
- Computer-run countries build a road or a seat when the extra tax repays its price within the years set under `rulers` in `rules.json`. A very rich ruler also seats a governor simply to hold a distant province.

### Land without a state

People there feed themselves and have no market, taxes or jobs. `stateless` in `rules.json` says how many the land can feed. Their peoples still mix, drift and fall sick like any other.

### Claims

All the numbers are in `claims.json`.

- **Where:** a province without a state that borders your land, or a coast your ships can reach. You must be able to hold at least 25% control there. A nation works on one claim at a time.
- **Settlers** cost 2,000 coins, then 150 a month for about four years. One free farmer or labourer goes for every two inhabitants, and they do not come back unless the claim fails.
- **Soldiers** take about a year with one man for every three inhabitants. They cost their usual pay and supplies.
- **Welcome** runs from 0 to 100, and the Province tab lists every reason. When the claim is complete, 60 or more means the people join willingly, and 30 or more means they join under protest. Below that they refuse. Settlers are then driven out, but soldiers take the land by force: some people die and some flee.
- **Treaty:** the people pay no tax for ten years, and newcomers may not use half of the fields and mines. Their share shows as "Native peoples, by treaty" among the landowners. **Breaking** it opens all the land, angers them, and makes stateless peoples nearby less welcoming for 20 years.
- **Lost land:** people whose land was seized, taken by force or opened by a broken treaty hold a grievance that fades over 30 years.
- **Rivals:** several nations can claim the same province. Whoever finishes first gets it.
- What each computer-run nation likes is under `claims` in `rulers.json`.

### Trade

- Each nation has its own market. Merchants carry goods wherever the price there, less tariff and freight, beats the price at home. The most profitable cargoes go first.
- Merchants limit it: each can carry `trade_value_per_person` coins of goods a month (`merchants` in `rules.json`). Their profit is their income.
- They only sell what the country can spare. Grain needed before the next harvest stays home.
- Freight depends on distance, by land or sea, and on each good's `bulk` in `goods.json`. The rates are under `trade` in `rules.json`.
- Merrow, Karsholm, Verhaven and New Armance can also trade with a homeland (`homeland` in `countries.json`). It pays less the more you send. At most a quarter of merchants' capacity goes there.
- Officials are paid by the cost of living, so cheap imports also make the state cheaper to run.

### Migration

- Pops move to the next province or by sea to another coast, if their class would live better there. Crossing a border or the sea makes a move less likely. The rates are under `migration` in `rules.json`.
- The immigration law decides who may come. **Kindred** lets in peoples up to 20% different from the first people, and any people already living there.
- Poor working people may also settle on empty stateless land. The land stays unclaimed. People already there do not move out.

### The sea

- The sea is divided into 44 tiles. Click one to see its coasts, its ships and who has **presence** there. The **Sea presence** map colours each tile by its leading nation.
- **Presence** runs from 0 to 100%. It comes from harbour works on nearby coasts, a little from their people and merchants, and halves every 220 map units. Rivals in the same water cut it.
- **Proximity:** control crosses the sea as it does the land. At full presence it moves as fast as a ship. With none it takes three times as long.
- **Harbour works** have three levels: Wharf, Docks and Naval yard. Build them in the Province tab of a coast. Better harbours also load more units a month.
- The rates are under `seas` in `rules.json`, the levels under `harbours` in `public_works.json`, and the names of the tiles in `sea_tiles.json`.

### War

All the numbers are in `war.json`. Open the **Nations** tab to declare war, follow a war and make peace.

- **Aims:** one province within your reach, or a payment. A cause is just if your kin live there, if you lost it before, or if you want payment from a nation that embargoes you. Without one your people are angry for as long as the war lasts.
- **Battles:** hostile units in the same province fight every day. Men, supply, morale, ground and luck decide it. A side whose morale breaks falls back, and lays down its arms if it is surrounded.
- **Occupation:** soldiers alone in an enemy province take it over in about 75 days. The owner loses all control there. Striped land is occupied.
- **Frigates** are built like units, in a province with Docks, and take timber, cloth and iron. Right-click a sea tile to send one there. On **patrol** it raises your presence, fights enemy ships, catches troopships and blockades. At rest in a tile with your docks it is repaired.
- **Blockade:** an enemy patrol that you have no ships against. It cuts trade by up to 80%, slows your control across that water and stops supplies by sea.
- **Peace:** the war score runs from -100 to 100. At 60, once you have held the province for three months, you can impose what you want. Below that the other side may agree. A truce lasts five years.
- **Computer nations** leave everyone alone for the first three years. Their appetite is `war` in `rulers.json`.
- **Saint Orlane:** if it is attacked, the light goes out for everyone and its physicians never visit the attacker again.

### Armies

- **Moving:** a march takes 20 days a province. Units can enter your land, stateless land and the land of an enemy. They go by ship when that is at least 15 days quicker.
- **Ships:** 100 coins a unit. Docks load 5 units a month and an open beach 1. A unit at sea moves from tile to tile. Give it a new order to turn it around. A ship carries food for 2 months.
- **Food:** marching units eat up to half as much again, and the state pays for the extra. Supplies from home arrive in full within two provinces of your land. Each province further loses a fifth. Ships also land supplies on open coasts, more where you have presence.
- **Supply units** carry grain, gunpowder and weapons, and share them with your units in the same province. They fill up where supplies from home can reach them.
- **Foraging** takes food from the province a unit is in. The people there go short by the same amount. The land runs out, and recovers over about a year.
- **Weapons** wear out by 1% a month and are replaced from the market or from stores.
- Kinds of unit are in `units.json`, and the rest is under `armies` in `rules.json`.

### Culture rules

- **Assimilation** is in `rules.json` under `assimilation`. A pop drifts toward the culture around it, but mostly notices its own class. Merchants and artisans also look up to the gentry.
- **Blending** is under `blending`. Two cultures with at least 10% each slowly form mixed families, which become a new culture once they number 500 people, reach 10% of the province and have been there 25 years. Its name joins parts of both parents' names, or comes from the province or the land there, and it always differs from every other people by at least three letters. The words are under `names` in `encyclopedia.json`.
- **Ancestry and castes:** every pop records its ancestry in eighths. `distance` in `cultures.json` says how different two peoples are. Close peoples blend directly. Distant ones hardly assimilate, so mixed families are the bridge: half and half first, then three quarters, and at seven eighths they join that people.
- **Caste laws** are in `laws.json` under `castes`, with the class each rank can rise to and how much rank slows marriage. Under the Caste system, mixed families of distant peoples fall into three castes, named in `castes.json`. A caste that meets the same tests as any new culture becomes a people and survives repeal. `first_people` in `countries.json` is the people at the top. The rates are under `castes` in `rules.json`.
- **Contact between classes** is under `contact`. `between_ranks` uses the `rank` numbers in `classes.json`. The same section holds the effects of farm work, crafts and garrisons.

- **Drift and famous traits** are under `drift`. Each year a pop may copy one body trait from its own people, so small, cut-off groups slowly grow alike. A people becomes famous for a trait once 80% share it for 10 years and most outsiders do not. Ordinary looks, listed as `never_famous` in `portraits.json`, never count. A community of 500 or more with no kin in the next province, and almost no newcomers for 60 years, becomes a people of its own.

- **Traits that are only described:** six characters of the gene code never show on the portrait: height, build, a small mark, table, music and homes. They have `"drawn": false` in `portraits.json`. The Province tab lists them for the chosen pop, and the Encyclopedia gives averages. Food and comfort in childhood add or take a few centimetres of height (`body` in `rules.json`). None of it changes how a pop performs.
- **Beauty:** each people admires up to three traits, under `prizes` in `cultures.json`. Tastes change every few decades: hunger brings in full builds, the rich set fashions, and people ranked low by law may come to prize what sets them apart. Admired traits spread faster within a people. The rates are under `beauty` in `rules.json`.

- **Culture families** are in `cultures.json` under `families`. Each people names its smallest family, and each family can sit `within` a bigger one. The smallest family two peoples share sets how different they are. `varies` lists the looks found among a people, so not everyone is identical.

### Ways of life

A way is a habit, not a trait in the blood. A people starts with the one named under `way` in `cultures.json`. Neighbours in the same province can learn it, and a people can forget it where few still live by it. Every number is in `ways.json`, and the rules are in `simulation/mechanics/ways.gd`. The province panel shows who lives by what.

- **Squatting** (Wendlowers): each year some of them move to land next door without a state. The more of them live there, the more welcome your nation is if you claim it. The peoples who were there first dislike that nobody asked, which lowers the welcome a little and angers them when the claim succeeds.
- **Common purse** (Halmric): farmers, labourers and artisans pool their money each month, and farm 10% better. The village owns its land as one, so none of it is sold. They never rise above artisans and refuse to bear arms, though they will go as porters.
- **Ash farming** (Metsalen): each April they may burn woods for fields. The land law decides who owns the new fields. The grain is rich for three years, poor after seven, and the woods return after 25.
- **Shore whaling** (Arrazti): a coast where they live can have a whaling station, which makes lamp oil. Each of them keeps two people at work there. The hospital of Saint Orlane buys the oil for its light.

### Hard choices

Each settler people brings one choice to a nation, once. The game pauses and a card shows every answer with its effects. You can decide later in the **State** tab, where your earlier answers are also kept. After 12 months without an answer the default is taken. Two choices are at least two years apart.

- **Smoke** (Metsalen): when ash farmers burn a wood that timber workers used. Forbid burning, allow it, or pay wardens to keep them out of the timber.
- **The oak and the charter** (Arrazti): when 200 of them live with you. Swear to their charter, refuse, or pay them to drop it. A sworn oath can be broken later in the State tab, and that costs far more than refusing. They pay half of whatever tax their estate pays.
- **The empty muster** (Halmric): when 300 people share a purse and you have soldiers or a war. Make them serve, excuse them, or take a fee.
- **Cabins** (Wendlowers): when 100 of your people squat on land where others live. Back them, call them home, or look away.

Promises made to a people are listed under **Rights of peoples** in the Estates tab. Texts, triggers and numbers are in `moments.json`. Computer-run nations answer by how far they listen (`listens` in `rulers.json`). The rules are in `simulation/mechanics/moments.gd`.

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
- Gentry who own people do not move to countries that would free them.

### Laws

- **How a law changes:** the assembly votes on it. Where there is none, the ruler decides alone and each estate's satisfaction moves with its opinion.
- **Reaction:** supporters calm down and opponents grow angrier, by `swing`. When forbidding slavery you may pay the owners, which softens them and costs the treasury. The people who were enslaved get nothing.
- **Who wants what:** `views` in `laws.json` scores each setting for each group from -1 to 1. A group's influence is its numbers times its wealth and consciousness.
- **To add a law,** give it a section and a line under `menu` in `laws.json`. The Laws tab shows it by itself. What the law does still needs code.

### Land and owners

The Land page of the Province tab shows both. The numbers are in `data/land.json`, and the rules in `simulation/mechanics/land.gd` and `owners.gd`.

- **Fields:** all crops in a province share the same fields. Improved fields take 60% more farmers.
- **Clearing:** farmers and people without work clear land by themselves when they are short of it. Woods and steep land are slow, and open grass is quick. When little is left to clear, they improve what they have.
- **Paid clearing:** you pay the full price at once. Local people then clear up to a third of the farmland over about five years. A nation can have two works under way, and one more for each governor.
- **Upkeep:** owners pay for improved land from what is left after taxes and food. Unpaid, it falls back to plain fields in ten years. Fields that nobody works go wild, and then turn to woods.
- **Soil:** resting and manure keep it good. Farming everything without improving wears it out.
- **Owners** hold shares of a province's land, counted by what it earns. Free workers pay 40% of what they earn on other people's land as rent. About 2% changes hands each year, and goes to those with money to spare.
- **Too much land in few hands** angers farmers and labourers. `starts` says what each nation puts up with. People without land or work are angrier still, twice as much once they are more than 30% for a year.
- **Land law** decides who gets new land and how fast it is cleared. It is one of the laws in `laws.json`. Every setting except No land law is also a privilege of one estate.

### Estates

The Estates tab shows them. Everything is in `data/estates.json`, with an explanation above each part.

- **Who belongs:** every free person, by class: gentry, merchants, craftsmen, farmers and labourers.
- **Taxes:** each estate has its own rate, from 0% to 30%. Starting rates are in `countries.json`: `tax` for all, and `"taxes": {"gentry": 0.05}` for an exception. Computer rulers move within `lowest_tax` and `highest_tax` in `rulers.json`.
- **Power** adds up to 100% together with the state. An estate counts its numbers times wealth and awareness, and 20% more for each privilege. The state counts control, paid officials and soldiers.
- **Satisfaction** starts at 50. Causes are taxes, living standards, fair shares, privileges, and laws and memories. The numbers are under `rules`.
- **Help and harm:** above 55 an estate helps you and below 40 it harms you, more so if it is powerful (`gifts` and `threats`).
- **Ultimatums:** a strong estate below 28 may send one. Refuse, or let it lapse, and it does its worst for two years.
- **Land:** what an estate owns counts for its power. Each estate is content or not with its share next to what it is used to, and dislikes another estate that owns too much.
- **Privileges:** each one does something for the country, something for the estate, and annoys its rivals. Nations begin with some, under `privileges` in `countries.json`. Gratitude fades over 20 years and the added power stays. An estate with more than 50% of all power refuses to give one back.
- **Purse:** people pay 3% of their income into a common purse. The estate builds from it without asking you, spends it on fights over laws, and pays it for bargains and loans.

### The assembly

The Assembly page of the Laws tab shows it. The numbers are in `data/assembly.json`, and the rules in `simulation/mechanics/assembly.gd`. `assembly` in `countries.json` gives a nation one, with its name, who has seats and whether the ruler can veto. New Armance, Vesh, Verhaven and the Hospital have none.

- **Meetings** last four months. How often they come is a law, from "only when you call it" to every year. You can also call one early.
- **Issues:** a year ahead, the two estates with the most seats and anger behind them say what they will raise. You may bring one issue: a law, or higher taxes for one or more estates. After a vote, the estates leave a matter alone for ten years.
- **Votes:** an estate's opinion runs from -100 to 100. Once you take a side, its satisfaction above or below 50 counts too, and a deal adds 20. A sum of 0 splits its seats evenly. More than half of all seats passes an issue.
- **Deals** cost coins, a promise or a privilege. Each estate makes one for each issue.
- **Taxes:** you can cut a tax at any time. A rise needs a vote, except in war, and then it falls back at peace. A nearly empty treasury makes estates more willing.
- **Veto:** where the ruler has one, as in Merrow, it stops an issue and angers its backers.
- **Dissolving** a meeting ends every issue. It costs satisfaction and militancy, stops all tax rises until the next meeting, and may start a rebellion. The page shows the chance first.
- **The game stops** one month before a vote only if a privilege, a land or slavery law, or a large tax cut is about to pass and you have not supported it. Change this under News settings.
- **Petitions** come only where there is no assembly. Ultimatums still come everywhere.

### Militancy and consciousness

Both run from 0 to 10, and every number is in `rules.json` under `unrest`, `petitions` and `revolts`.

- **Militancy** is how angry a pop is. Hunger, poverty, falling living standards, high taxes, bad laws, being enslaved and deadly work each add points. Good living takes some away. A pop moves slowly toward the total.
- **Consciousness** is how clearly it sees a cause and a remedy. Towns, workshops, service in the army, free land next door and news of risings raise it. It fades very slowly.
- **Slow work:** above 4 militancy, workers do up to a third less. Angry gentry and merchants hold back taxes instead.
- **Food riots:** hungry people above 5 militancy take grain without paying.
- **Petitions** come from people who are aware but not yet desperate. Granting one calms them and does what they ask, at the normal price of the law. Refusing or ignoring it angers them, and they ask again after five years.
- **Risings** can start above 7.5 militancy with at least 150 people. Rebels stop working and pay no tax. Each month their strength is compared with the soldiers, gentry and calm free people there. The Province tab shows both numbers. March soldiers in, give the rebels what they want, or wait. If they win, enslaved people go free, and others force their demand and take coins.
- After a rising, a province stays quiet for eight years.
- Soldiers make risings, riots and escapes less likely. They do not make anyone less angry.
- `listens` in `rulers.json` sets how readily a computer-run country grants petitions or makes terms.

### Pop portraits

Each culture's `genes` code in `cultures.json` draws its pops. For example, change the sixth character to `C` for green clothes. The painted parts are in six sheets in the `portraits` folder: `faces`, `hair`, `outfits`, `headwear`, `lands` and `settlers`. Each part is one square of 160 by 160 pixels. `sheets` in `portraits.json` names the squares in order. A part whose name ends in `_woman` is used for women. Without one, both share the plain part.

**The class decides the clothes.** Each class has an outfit and headwear for men and for women, and soldiers have theirs. European and native peoples have separate sets. A people's genes set the dye, the hem and the garment letter, which picks the set: `b`, `c` and `d` are European, the others native.

**Any people or family can have clothes of its own.** Add a picture named after it and it is used at once, such as `outfit_ostren_gentry` or `hat_woodland_farmers_woman`. Names of families are in `cultures.json`. The game looks for the people first, then its families from small to large, then the shared sets. New pictures can go in a sheet of their own: put the PNG in `portraits` and list its squares under `sheets` in `portraits.json`.

Behind each pop is the land where it lives now, so its backdrop changes when it moves. The backdrop follows `ground` in `provinces.json`. Faces that belong to no place have a plain backdrop.

Every pop has a man and a woman. About half of the pops show a woman first, and soldiers show a man. Women dress by the customs of the 1600s. Pops of one people wear different haircuts and beards. `fashions` in `portraits.json` lists the choices, mostly European cuts for European dress. This is only for show, and a people's customs keep their one usual haircut. Beside a company of soldiers stands a woman of the camp, never a woman in a helmet. The round button in the corner of a portrait swaps them. This changes nothing in the world and is not saved.

A mixed pop usually takes its hair colour from one parent, while skin and cloth land in between. Change this with `takes_after_parent` in `portraits.json`: 0 always blends and 1 always copies a parent.

The colours in `portraits.json` can be changed freely, both the pops' own colours under `slots` and the cloth, metal, leaves and sky under `ramps`. The sheets look strange in a paint program because they hold materials and tones instead of colours. This lets one haircut serve every hair colour. `portraits.json` explains the format for adding a part.

The Metsalen, Arrazti, Halmric and Wendlowers have clothes and hats of their own in `portraits/settlers.png`. Where they have none for a class, they wear the shared ones.

## How the code is laid out

- `simulation/` is the game itself. It knows nothing about the interface.
- `simulation/mechanics/` has one file per rule. `simulation/simulation.gd` lists the order they run in each month.
- `simulation/commands.gd` holds every order a country can give. Computer-run countries use the same orders, from `simulation/mechanics/rulers.gd`.
- `ui/` draws the map and panels. `ui/style.gd` sets the colours, type and frames of the whole interface, and `ui/skin/ledger` holds the painted pictures it uses. To change one, save your own PNG of the same size over it. A new tab gets its button by itself, with the pictures `<name of the tab>_light.png` and `<name of the tab>_ink.png` in `ui/skin/ledger/icons`. `ui/map.gdshader` paints the map. `ui/portraits.gd` turns a gene code into a picture.
