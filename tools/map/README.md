# How the map is made

Needs Python with numpy, scipy, pillow and opencv-python-headless. WORK is any empty folder outside the game. From the game folder:

1. `python3 tools/map/land.py WORK` shapes the land, rivers and climate and divides it into provinces and areas.
   Then `python3 tools/map/isles.py WORK` adds what came later: two groups of islands, and cuts through provinces that were far too large. To add more, put new lines at the end of its lists: everything it makes gets the last numbers (1033 and up), so older provinces keep theirs.
2. `python3 tools/map/provinces.py . WORK` numbers the provinces, writes `map/provinces.png`, and brings `center`, `neighbours`, `km2` and `data/land.json` up to date.
3. `python3 tools/map/seas.py .` divides the sea into tiles and measures the ways of ships.
   `python3 tools/map/waters.py . WORK` then adds lakes and small rivers (step 3b) and writes `data/lakes.json`. It changes no province and no great river. To add a lake, put a line in its `LAKES` list.
4. `python3 tools/map/ground.py . WORK` draws the engraved ground.
5. `python3 tools/map/places.py . WORK` works out where houses, fields, trees and ships may stand. Run it again after changing `known_for` or the starting people.
6. `python3 tools/map/pieces.py .` gives loose pieces of a province that lie in another region to a province there. The list is in the file.
7. `python3 tools/map/rivers.py . WORK` measures how much water each river carries and writes `data/rivers.json`.

Then open the project once in Godot, or run `godot --headless --path . --import`, and run `tests/write_shapes.gd` if a picture changed size.

- One map unit is about 4.6 km, so one dot of `provinces.png` is 21.16 km². The map is 3000 by 2150 units, from 78 degrees north to 11 degrees south.
- The same seeds always give the same map. Entries for new provinces go into `data/provinces.json`, `areas.json` and `regions.json` by hand; then run step 2 again to fill in their measurements. A change to the shape of the land can change which number a new province has (240 and up), and then `data/provinces.json` no longer fits. Provinces 0 to 239 keep their numbers.
- `ground.jpg` has 4 dots for a unit. Graphics cards take pictures up to 16,384 dots wide, so a map wider than 4,000 units has to be cut into several pictures. `ground.py` already works in blocks.
- Regions and areas are only data: a province names its area in `data/provinces.json`, and an area its region in `data/areas.json`. The map modes Regions and Areas show them. Keep a region on one side of the sea, or make it a group of islands, and keep its provinces together.
- `base.npz` is the first map of 240 provinces, which `land.py` bends and adds to. `harbours.json` lists provinces that have to touch the sea.
- `objects.png`, `shadows.png` and `troops.png` come from `atlas.js` and `troops.js` in the project files (`interface/cabinet/map/world`).
