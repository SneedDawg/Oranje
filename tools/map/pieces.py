"""World map, after step 2 and step 4: loose pieces. python3 pieces.py GAME (a few seconds). Safe to run again.
A province can have a second piece that lies in another region, such as a strip on the far bank of an inlet. This gives the pieces
in GIVEN to another province, in map/provinces.png and map/raised.png, moves their trees in map/places.json, and brings km2,
neighbours and the sizes in data/land.json up to date."""
import json, os, re, sys
import cv2
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import province_numbers as pn

GIVEN = [   # The province that has the piece now, about where the middle of the piece is in map units, and who gets it.
    ("patepec", (1240, 910), "xochitar"),    # The far bank of the inlet.
    ("nelanoke", (840, 556), "lindborg"),    # An islet in the Karsholm Sound.
    ("onamonee", (840, 556), "lindborg"),
    ("olengai", (2000, 306), "velkut"),      # The far side of the northern passage.
    ("tamsung", (2020, 753), "zacalli"),     # An islet by Hilkaun, 1,200 km from the rest.
    ("tshiduri", (1810, 1875), "urukuti"),    # Two clearings beyond the border.
    ("rashasari", (1056, 1629), "suath"),     # A strip of shore that cut Kovambi off from the sea.
    ("rashasari", (1053, 1596), "suath"),
    ("rashasari", (1055, 1678), "javepur"),
]
KM = 4.6                           # Kilometres in one map unit.
LIFT = 10                          # raised.png shows land at most this many map units further up.

game = sys.argv[1]
text = open(game + "/data/provinces.json").read()
provinces = json.loads(text)["provinces"]
name = {p["number"]: k for k, p in provinces.items()}
flat = pn.read(game + "/map/provinces.png").astype(int)
packed = np.asarray(Image.open(game + "/map/raised.png"))
raised = packed[..., 0].astype(int) + 256 * (127 - packed[..., 1].astype(int) % 128)
wet = packed[..., 1] < 128
fine = raised.shape[1] / flat.shape[1]


def pieces(picture, number):
    ys, xs = np.nonzero(picture == number)
    y, x = ys.min(), xs.min()
    mask = np.pad((picture[y:ys.max() + 1, x:xs.max() + 1] == number).astype("u1"), 1)
    count, labels, stats, middles = cv2.connectedComponentsWithStats(mask, connectivity=8)
    order = sorted(range(1, count), key=lambda i: -stats[i][4])
    return [(np.nonzero(labels == i)[0] + y - 1, np.nonzero(labels == i)[1] + x - 1) for i in order]


def neighbours():
    touch = {}
    for a, b in ((flat[:, :-1], flat[:, 1:]), (flat[:-1], flat[1:])):
        edge = (a != b) & (a != pn.SEA) & (b != pn.SEA)
        pairs, dots = np.unique(np.sort(np.c_[a[edge], b[edge]], 1), axis=0, return_counts=True)
        for (x, y), n in zip(pairs.tolist(), dots.tolist()):
            touch[x, y] = touch.get((x, y), 0) + n
    result = {n: [] for n in name}
    for (x, y), n in sorted(touch.items()):
        if n >= 5:
            result[x].append(y)
            result[y].append(x)
    return result


moved = []
for loser, (x, y), winner in GIVEN:
    number = provinces[loser]["number"]
    for ys, xs in pieces(flat, number)[1:]:   # Never the largest piece.
        if np.hypot(xs.mean() - x, ys.mean() - y) < 25:
            moved.append((number, provinces[winner]["number"], ys, xs))

places = json.load(open(game + "/map/places.json"))
for number, to, ys, xs in moved:
    flat[ys, xs] = to
    x0, x1, y0, y1 = xs.min() - 2, xs.max() + 2, ys.min() - LIFT, ys.max() + 2
    for high, wide in pieces(raised, number):
        x, y = wide.mean() / fine, high.mean() / fine
        if x0 <= x <= x1 and y0 <= y <= y1:
            raised[high, wide] = to
    land = set(zip(xs.tolist(), ys.tolist()))
    trees, kept = places[name[number]]["trees"], []
    for i in range(0, len(trees), 6):
        (places[name[to]]["trees"] if (int(trees[i]), int(trees[i + 1])) in land else kept).extend(trees[i:i + 6])
    places[name[number]]["trees"] = kept
    print("%d dots of %s now belong to %s" % (len(xs), name[number], name[to]))

if moved:
    dots = np.dstack([flat & 255, flat >> 8, np.where(flat == pn.SEA, 255, 0)]).astype("u1")
    Image.fromarray(dots).save(game + "/map/provinces.png")
    pn.write_packed(game + "/map/raised.png", raised, wet)
    json.dump(places, open(game + "/map/places.json", "w"), separators=(",", ":"))
    size = np.bincount(flat[flat != pn.SEA], minlength=max(name) + 1)
    beside = neighbours()
    lines, now = text.split("\n"), None
    changed = {n for number, to, _, _ in moved for n in (number, to)}
    touched = changed | {n for n in name if any(q in changed for q in beside[n])} | {provinces[q]["number"] for n in changed for q in provinces[name[n]]["neighbours"]}
    for i, line in enumerate(lines):
        found = re.search(r'"number": (\d+)', line)
        if found:
            now = int(found[1])
        if now in changed:
            line = re.sub(r'"km2": \d+', '"km2": %d' % round(size[now] * KM * KM), line)
        if now in touched:
            line = re.sub(r'"neighbours": \[.*?\]', lambda _: '"neighbours": ' + json.dumps([name[q] for q in beside[now]]), line)
        lines[i] = line
    open(game + "/data/provinces.json", "w").write("\n".join(lines))
    land = open(game + "/data/land.json").read()
    for n in changed:
        land = re.sub(r'("%s": \{"size": )[\d.]+' % name[n], lambda found: found[1] + str(float(size[n])), land)
    open(game + "/data/land.json", "w").write(land)
