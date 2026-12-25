# Brief for the second AI: place names of the bigger map

**Status: ready to start. The peoples and nations are in `main` since 25 December 2026.** J has accepted the peoples and nations, and their texts, looks, laws and numbers are in the game. What is left is the names of places.

Read `PROJECT_SPEC.md` first, then the 17 newest entries of `data/cultures.json` and the 5 newest of `data/histories.json` in the `main` branch. They set the voice and hold the facts you must not contradict. You write **names and one line of text for each place**, in separate files. You do not edit any file in `data/`.

## Your job

| Batch | File you deliver | Amount |
|---|---|---|
| A | `drafts/name_lists.json` | Place names for the 17 new peoples |
| B | `drafts/places_text/<region>.json` | A name and one line of text for each of 466 provinces in `docs/place-names/places-to-name.csv` (19 regions) |
| C | `drafts/regions.json` | A name for each of those 19 regions |

`drafts/` is a new folder at the top of the repository. Deliver batch A first. Never write genes, colours, numbers of people, jobs, fertility, owners, neighbours or laws.

## Batch A: `name_lists.json`
```json
{"ullemat": {"settlements": ["..."], "land": ["..."], "water": ["..."]}}
```
- How many names each people needs at least, settlements and land and water together: ullemat 57, wethuan 72, orlokin 18, ombarel 41, yuldar 40, hessok 21, aukelin 17, tushevan 52, zegwen 26, tirrume 31, quillome 26, dekkemu 37, seorin 37, samberu 17, kuhiran 90, engatu 31, kurrawe 48. About half settlements, a third land (hills, valleys, plains) and the rest water (rivers, bays, straits).
- One to three words, at most 18 characters, plain ASCII letters, spaces and hyphens.
- Invent the names. Each people has its own sound (see the table). Do not copy real towns, tribes, persons or gods, and nothing from fiction. No English meanings in brackets.
- No name twice anywhere in the file, and none already in `data/provinces.json`.

## Batch B: `places_text/<region>.json`
`docs/place-names/places-to-name.csv` has a row for each province: id, region, area, the placeholder name to replace, ground, coast or inland, the people who live there ("empty" if nobody does), nation, what it is known for, and `names_from`, the people whose list the name comes from. Return, for each id and nothing else:
```json
{"id_from_the_list": {"name": "from the list of that people", "description": "at most 90 characters"}}
```
- Name about a third of empty provinces after land or water, and the rest after settlements. Only coast provinces get names of bays and straits.
- A description says one concrete thing about the place that fits its ground and what it is known for. Do not repeat a description or an opening word pattern.
- The province whose id equals its area gives the area its name, so choose its name with care.

## Batch C: `regions.json`
```json
{"the_quenanlei_range": "The ... Range"}
```
The ids are in the `region` column of the list, and the placeholder names in `data/regions.json`. At most 24 characters, plain English word for the kind of land, with a name from the list of the people who live there.

## The 17 peoples
"Sound" describes the names. "Inspired by" is for you. Every people mixes several sources on purpose. **Never write a disguised version of one real people.** Start from the land and the problem it sets, and let the customs follow from that. Never use a real name, word, faith or person.

**The dry lands take nothing from Arab, Bedouin, Persian or Saharan cultures.** No veils, turbans, camels, caravans, black tents, bazaars, emirs, date palms or oasis towns, and no names that sound like them.

| Id, name | Home | Inspired by | Sound | Look | Way of life, already written in the game |
|---|---|---|---|---|---|
| `ullemat` Ullemat | Cold northwest headland, pine woods and inlets | Peasants of the Alps and northwest Russia who slept through winter, northern river fishers | ll, m, t, short vowels | Light tan, brown hair in long braids, heavy coats | From first ice to thaw the whole village sleeps in one hall, waking once a day to eat. Two people keep watch, in turns. Debts, quarrels and pregnancies are counted in waking days |
| `wethuan` Wethuan | Steep rainy woods on the eastern shore, beyond the high chain, where the ground shakes and the sea sometimes comes in | Tsunami stones of Japan, villages of the North Pacific, light Malay houses | w, th, u, soft endings | Tan, long dark hair, wraps, shell necklaces | Carved posts mark how high each great wave came. Below the posts nothing is owned and everything is light enough to carry. Above them land never leaves the family |
| `orlokin` Orlokin | Old harbour towns on the same coast, further south | Ship's articles, castaway settlements, mutineers who had to farm | rl, k, o, n | Brown, dark curly hair, short coats, gold earrings | Descend from Tirrume crews whose ships never sailed home, and from Sahvari families. Each town is still run as a ship: a captain, watches, bells, rations, and a lawful way to hold a mutiny |
| `ombarel` Ombarel | Hot jungle capes in the south | Living root bridges of Meghalaya, orchard gardeners of many forests | mb, r, l, open vowels | Bronze, bobbed dark hair, bright wraps, red face paint | They grow their houses and bridges from living figs. A tree is planted at a child's birth and is a house by the wedding. Killing a house tree is tried as killing a person |
| `yuldar` Yuldar | Arctic grass and the dry steppe south of the neck | Yakut (Sakha) herders | y, l, d, ur | Light tan, dark hair in topknots, heavy coats | Shaggy horses that dig for grass under snow. Summer is a festival with a deadline |
| `hessok` Hessok | The few warm valleys of the arctic, all year | Nothing real | ss, k, short words | Tan with copper hair, inked chins, hide clothes | They heat houses from the ground, sell sulphur and shelter, and charge a guest one story and one day's work |
| `aukelin` Aukelin | Foggy volcanic islands from the arctic southward | Fowlers of St Kilda, Norse and Irish fostering, island sailors | k, l, n, au | Tan, dark hair, hide coats, inked cheeks | At seven every child goes to live on another island for ten years, so no island can attack another without hurting its own. They cross the fog by sound: stone horns, cliffs, and which birds are calling |
| `tushevan` Tushevan | Forest and grass in the north of the eastern land | Svan and Tushetian highlanders | v, sh, consonant clusters | Fair, dark hair, moustaches, coats | Every family has a stone tower. Feuds have a price list, and the oldest woman can end one by dropping her scarf |
| `zegwen` Zegwen | The high central ridge of the eastern land | Highland Ethiopia, with early Irish monks | z, g, w, e, and saints' names worn down by use | Deep brown, heavy curls, a few families with auburn hair, white wraps | Christian since Old World monks in hide boats landed about 790. Cliff monasteries, iron bells, married priests. Anyone wronged may fast at the wrongdoer's door |
| `tirrume` Tirrume | The dry shores of a long gulf with enormous tides | Mudflat fishers of the North Sea, tide mills of Brittany, dry coasts of South America | t, rr, m, u | Brown, bobbed dark hair, short capes, white salt paste in stripes across the face against the glare | They live by the tide and not the sun, so noon means nothing and market day moves. White houses of cut salt. They cross the mud on sledges, and divers fill skins at fresh springs on the sea floor |
| `quillome` Quillome | The cold-sea desert west of the gulf, where real rain comes once in several years and fog comes in most mornings | Fog oases and nitrate coasts of South America, the Namib | qu, ll, m, soft endings | Brown, everyone's hair cropped short, ponchos, red face paint | They drink fog, caught on great nets along the ridges. Everyone's hair goes into the family's net, first at seven years old and last at death, so a family drinks through its ancestors. They sell saltpetre and bird dung |
| `dekkemu` Dekkemu | The dry floor of the rift, between the two ridges, where rain falls somewhere every year and nowhere twice | Desert farmers of the American southwest, bottle trees of southern Africa and Australia | d, kk, m, short words | Deep brown, beaded locks, fringed hides, copper mirrors worn on the chest | Watchers on the hills flash mirrors where rain has fallen. The whole people walks there with its seed and harvests in sixty days. Water is kept in hollowed living trees, and seed is their money |
| `seorin` Seorin | The wet strip east of the mountains | Korea and highland Vietnam, blended with Pueblo towns and the Natchez | s, y, r, n, soft endings | Tan, dark hair in topknots, wide-collared coats, shell collars | Descend from rice growers and from people who crossed the islands with maize. Stacked clay towns with tiled roofs, entered by ladder. Rank sinks one step each generation, and only a spoken examination lifts it |
| `samberu` Samberu | The northeast arm of the southern land, where the wind blows one way for half the year and back for the other half | Monsoon ports of many coasts, peoples who changed their form of rule with the season | s, m, b, r, u | Brown, dark hair, bright wraps, gold earrings | Their towns double in size when the ships wait for the wind. They have two councils, two calendars and two sets of prices, and change over on the day the wind turns |
| `kuhiran` Kuhiran | The great equatorial forest | Upper Xingu garden towns | k, h, m, r, many vowels | Bronze, bobbed dark hair, red face paint, feather cloaks | Round towns joined by straight roads. They make black earth, and it still feeds them |
| `engatu` Engatu | Cool uplands above the forest | New Guinea highlanders | ng, t, u, p | Deep brown, heavy curls, feather cloaks, shell necklaces | No chiefs: a man leads while his feasts are the biggest. Ditched gardens of roots, and fights that stop for rain |
| `kurrawe` Kurrawe | Dry grass in the southwest of the southern land | Nothing real | rr, w, e | Ebony, long loose hair, plain wraps | They herd birds taller than a man, ride none of them, and measure distance in eggs |

## The 5 nations

**Seora** (`seora`, Seorin). The king is the Kept Sun: he is carried everywhere, because he must stay wherever his feet touch the ground. Examined officials decide where he is carried and run everything else. A noble's child is born one rank lower, so after four generations a family without an examination farms again. Records are kept twice, on paper and in belts of shell beads. One harbour is open to foreigners, on an island with a bridge and a clerk. The largest state of the eastern land.

**The Nine Harbours** (`nine_harbours`, Tirrume). A league of ports with no prince. It elects a Tide Judge, who hears any quarrel between harbours at low water on the open mud, and must rule before the sea comes back. The harbours count eleven; two joined later and nobody changed the name.

**Zegwa** (`zegwa`, Zegwen). Abbots hold the valleys and choose a king from the great lords. If he offends them they do not ring the bells for him. The court moves its tents every year so that no valley has to feed it twice. Kings have been brought to terms by one person fasting at the tent door. The Tushevan hills to the north share some of its faith and none of its taxes.

**Samber** (`samber`, Samberu). Two governments in turn. The Wind Council of ship owners rules while the ships are in, and the Rain Council of farmers and house owners rules when they are gone. Each spends its first week undoing the other's last. In 1641 the Verhaven Company bought sole rights to the pepper from the Wind Council. Five months later the Rain Council had never heard of it.

**The Upper Storehouses** (`upper_storehouses`, Illacan, who already exist: read their entry). The empire ended when two brothers quarrelled over it. The storekeepers of the southern mountains declined to choose, and have governed for both brothers ever since, in front of two empty chairs. People owe days of work and the storehouses feed them in bad years. Both families still send letters. Nobody in the storehouses is in a hurry to answer.

## Facts you must keep
- The game starts in **1650**. The Old World lies west, over the Western Ocean. The eastern land lies east, over a deep ocean. The Isthmus joins the two halves of the main continent; Sahvar holds it.
- Settlers have been on the west coast of the main continent since 1592 (Merrow). The Castaran colony came about a century earlier and failed. Castaran explorers saw the eastern ocean in 1506.
- Contact with the eastern land is thin. Verhaven captains reached Samber in 1641 and Seora's open harbour in 1646. Merrow, Concord, Karsholm and New Armance have only heard stories. Sahvar and the Orlokin knew the Tirrume long before anyone.
- No captain living in 1650 knows the northern passage. The Hessok and Aukelin know it and have not been asked, and the Zegwen have the monks' voyage in writing.
- About 790, forty monks of the Old Church sailed from the Old World in hide boats, passed the northern ice with Aukelin help and landed in the eastern land. The Zegwen took up their faith, now the Cave Church: abbots, no bishops, feast days eleven days off the Old Church calendar. They sing in the monks' tongue, with an accent a Brannoch would recognise. The Old World has forgotten the voyage. Christ, scripture, saints and abbots may be named; real saints, popes, councils and churches may not.
- The Pelao raft people pass these coasts every nine years. Any people on the eastern ocean may mention them. Do not explain them.
- The southern and eastern lands have had fevers and wars of their own. Do not write that they are empty, untouched or waiting.
- Do not promise anything the game must then do: no secret treasures, prophecies, lost heirs or future wars.

## Voice
Dry, exact, plain. Short sentences. Name a thing, a number or a custom, and let the reader draw the conclusion. Every people is as clever and as petty as every other. No "proud warriors", "mystical", "ancient wisdom", "noble", "savage", "exotic", "primitive" or "tapestry". No dashes used as commas. Avoid ending every paragraph on a joke, and avoid "x, not y".

## Before you deliver
1. The JSON parses, with no comments, no extra keys and no missing keys.
2. All lengths are inside the limits. Count characters with a script; do not guess.
3. No name appears twice, and none is a real place, people or person. List any you doubt.
4. End with a list of every fact you invented that is not in this brief, so Claude can check it against the game.
