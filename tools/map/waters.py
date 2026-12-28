"""World map, step 3b: lakes and small rivers. python3 waters.py GAME WORK (about 20 seconds). Needs steps 1, 1b and 2.
Writes WORK/waters.npz (lakes, salt lakes), WORK/streams.pkl (small rivers) for ground.py, and data/lakes.json for the game.
Provinces, borders and the great rivers of land.py stay as they are, so data/rivers.json does not change.
A lake belongs to the provinces it lies in, and always leaves the middle of a province dry."""
import heapq, json, pickle, sys
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
import province_numbers as pn

GAME, WORK = sys.argv[1:]
KM = 4.6          # Kilometres in one map unit.
STEP = 2          # The small rivers are worked out on a grid of this many map units.
SOURCE = 260.0    # Land in square map units that feeds a river where it begins. Dry land counts for less.
DRY_MIDDLE = 9.0  # Map units around the middle of a province that no lake covers.
# Words that are left out where a lake takes the name of a province.
GROUNDS = {'Bay', 'Ridge', 'Cape', 'Woods', 'River', 'Plain', 'Crag', 'Glade', 'Strait', 'Rock', 'Isthmus', 'Pass', 'Steppe', 'Inlet', 'Moor', 'Falls', 'Pan', 'Cove', 'Bluff', 'Bight', 'Flats', 'Cay', 'Isle'}
NAMED = 110       # Lakes of at least this many square map units have a name and are listed for the game.

# Lakes as (x, y, half length, half width, turn, kind). They move to the best place within REACH of the point.
# Turn is in radians, clockwise from east. Kinds: "" and "salt", for dry basins that no river leaves.
REACH = 22
LAKES = [
    # Basins dug by old ice in the northwestern forests.
    (880, 470, 17, 10, .5, ''), (800, 590, 19, 9, .9, ''), (905, 620, 13, 8, 2.2, ''), (745, 640, 12, 6, .3, ''), (985, 560, 12, 8, 1.4, ''),
    # Long narrow lakes on the slopes east of the great range, all dug the same way.
    (1690, 880, 19, 5, 1.9, ''), (1735, 905, 16, 4.5, 1.8, ''), (1720, 985, 14, 5, 2.0, ''), (1610, 560, 13, 6, .8, ''), (1450, 760, 15, 7, 1.2, ''),
    # The far north.
    (1830, 390, 15, 9, .4, ''), (1965, 440, 13, 8, 1.1, ''), (2050, 580, 14, 6, 2.4, ''), (1760, 420, 11, 6, .2, ''),
    # High basins between the mountains.
    (1590, 810, 14, 8, .9, ''), (2745, 1190, 16, 7, 2.2, ''), (930, 1445, 11, 6, 1.0, ''),
    # Cracks in the crust of the eastern and the southern land, filled with deep water.
    (2660, 1130, 27, 6, 2.25, ''), (2610, 1000, 15, 9, 2.4, ''), (2540, 1050, 13, 8, .6, ''),
    (1740, 1780, 28, 6, 2.5, ''), (1610, 1900, 20, 6, 2.6, ''), (1330, 1960, 14, 9, .3, ''), (1880, 1800, 18, 10, 2.7, ''),
    # Shallow lakes of the low plains.
    (1080, 960, 14, 8, 2.8, ''), (900, 960, 12, 7, .5, ''), (1240, 1290, 13, 8, .4, ''), (820, 1280, 12, 7, 1.3, ''), (1650, 1350, 12, 6, 1.5, ''),
    # Dry basins.
    (1190, 815, 15, 9, .3, 'salt'), (1325, 830, 13, 8, 1.2, 'salt'), (1275, 1370, 15, 8, .1, 'salt'), (2480, 1250, 19, 11, 1.9, 'salt'), (2420, 1330, 12, 7, .8, 'salt'), (1430, 1465, 11, 7, 2.6, 'salt'), (890, 1990, 14, 9, 1.1, 'salt'),
]

stage = np.load(WORK + '/stage.npz')
land, high, rain, veg, lat, old_lakes = [stage[k] for k in ('land', 'el', 'rain', 'veg', 'lat', 'lake')]
H, W = land.shape
Y, X = np.mgrid[0:H, 0:W].astype('f4')
provinces = json.load(open(GAME + '/data/provinces.json'))['provinces']
by_number = {p['number']: k for k, p in provinces.items()}
numbers = pn.read(GAME + '/map/provinces.png')
great = pickle.load(open(WORK + '/riv.pkl', 'rb'))


def noise(cells, octaves, seed, fade=.55):
    r = np.random.default_rng(seed)
    a, total = 1., np.zeros((H, W), 'f4')
    for o in range(octaves):
        c = cells * 2 ** o
        g = (r.random((c * 5 // 7 + 2, c + 2)) * 255).astype('u1')
        total += a * (np.asarray(Image.fromarray(g).resize((W, H), Image.BICUBIC), 'f4') / 255 - .5)
        a *= fade
    return total


# --- Lakes ---

dry = np.ones((H, W), bool)
for p in provinces.values():
    dry[p['center'][1], p['center'][0]] = False
from_middle = nd.distance_transform_edt(dry)
from_sea = nd.distance_transform_edt(land)
bend_x, bend_y, rough = noise(130, 3, 501) * 14, noise(130, 3, 502) * 14, noise(260, 2, 503)
lakes, salt = old_lakes & land, np.zeros((H, W), bool)


def lake_at(x, y, a, b, turn, keep):
    """The dots of a lake, in one piece. keep: how far it stays from the sea and from other lakes."""
    m = int(a * 1.6) + 6
    box = (slice(max(0, int(y) - m), int(y) + m), slice(max(0, int(x) - m), int(x) + m))
    u, v = X[box] - x + bend_x[box], Y[box] - y + bend_y[box]
    c, s = np.cos(turn), np.sin(turn)
    far = np.hypot((u * c + v * s) / a, (v * c - u * s) / b) + rough[box] * .85
    wet = (far < 1) & (from_middle[box] > DRY_MIDDLE + rough[box] * 5) & (from_sea[box] > keep) & ~apart[box]
    wet = nd.binary_opening(wet, iterations=1)
    pieces, n = nd.label(wet)
    if n > 1:
        wet = pieces == np.bincount(pieces.ravel())[1:].argmax() + 1
    return box, wet


apart = nd.binary_dilation(lakes, iterations=6)
for x, y, a, b, turn, kind in LAKES:
    best = None
    for dy in range(-REACH, REACH + 1, 4):
        for dx in range(-REACH, REACH + 1, 4):
            if dx * dx + dy * dy <= REACH * REACH:
                box, wet = lake_at(x + dx, y + dy, a, b, turn, 7)
                worth = wet.sum() - .004 * wet.sum() * np.hypot(dx, dy)
                if best is None or worth > best[0]:
                    best = (worth, box, wet)
    share = best[2].sum() / (np.pi * a * b)
    if share < .45:
        print('left out, no room for', (x, y, a, b), 'share', round(float(share), 2))
        continue
    lakes[best[1]] |= best[2]
    if kind == 'salt':
        salt[best[1]] |= best[2]
    apart = nd.binary_dilation(lakes, iterations=6)
# Ponds that the ice left behind in the wet north, most of them stretched the same way.
r, ponds = np.random.default_rng(504), 0
north = land & (Y < np.argmin(np.abs(lat - 49))) & np.isin(veg, (3, 4, 6, 8)) & (high < .3) & (from_middle > 14) & (from_sea > 14)
ys, xs = np.nonzero(north)
for i in r.permutation(len(ys))[:900]:
    if ponds < 85 and not apart[ys[i], xs[i]]:
        size = r.uniform(2.6, 5.6)
        box, wet = lake_at(xs[i], ys[i], size * r.uniform(1.1, 1.8), size * .8, .9 + r.normal(0, .35), 7)
        if wet.sum() >= 14:
            lakes[box] |= wet
            ponds += 1
            near = (slice(max(0, ys[i] - 24), ys[i] + 24), slice(max(0, xs[i] - 24), xs[i] + 24))
            apart[near] |= nd.binary_dilation(lakes[near], iterations=8)

# --- Small rivers ---

# Water runs down from every spot to the sea. The great rivers and the lakes lie lowest, so small ones find their way to them.
gl = land[::STEP, ::STEP]
GH, GW = gl.shape
mark, carried = Image.new('L', (GW, GH)), Image.new('F', (GW, GH))
for l in sorted(great, key=len):
    for a, b in zip(l[:-1], l[1:]):
        ends = [(float(p[0]) / STEP, float(p[1]) / STEP) for p in (a, b)]
        ImageDraw.Draw(mark).line(ends, fill=1)
        ImageDraw.Draw(carried).line(ends, fill=float(b[2]))
old, carried = (np.asarray(mark) > 0) & gl, np.asarray(carried)
wet, basin = lakes[::STEP, ::STEP] & gl, salt[::STEP, ::STEP] & gl
hill = (nd.gaussian_filter(high, 2) + .0035 * from_sea + noise(90, 5, 505, .62) * .30)[::STEP, ::STEP]
hill = np.where(old, -2, np.where(wet, -1, hill))
low, down, order, heap = np.full((GH, GW), np.inf), {}, [], []
AROUND = ((0, 1), (1, 0), (0, -1), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1))
for y, x in np.argwhere((~gl & nd.binary_dilation(gl)) | basin):   # Water also ends in a salt lake.
    low[y, x] = 0
    heapq.heappush(heap, (0., int(y), int(x)))
while heap:
    e, y, x = heapq.heappop(heap)
    if gl[y, x]:
        order.append((y, x))
    for dy, dx in AROUND:
        a, b = y + dy, x + dx
        if 0 <= a < GH and 0 <= b < GW and gl[a, b] and low[a, b] == np.inf:
            low[a, b] = max(e + 1e-4, hill[a, b])
            down[a, b] = (y, x)
            heapq.heappush(heap, (low[a, b], a, b))
fed = np.clip(rain, .05, 1.3)[::STEP, ::STEP] ** 1.5 / .5 * np.where(veg[::STEP, ::STEP] == 0, .35, 1) * np.where(veg[::STEP, ::STEP] == 9, 0, 1)
flow = np.where(gl, fed * STEP * STEP, 0.)
great_flow = np.where(old, carried, 0.)
for y, x in reversed(order):
    if (y, x) in down:
        a, b = down[y, x]
        flow[a, b] += flow[y, x]
        great_flow[a, b] = max(great_flow[a, b], great_flow[y, x])
seen, streams = old | wet, []
start = gl & (flow > SOURCE)
for y, x in sorted(map(tuple, np.argwhere(start).tolist()), key=lambda t: flow[t]):
    if seen[y, x]:
        continue
    above = [(y + dy, x + dx) for dy, dx in AROUND if down.get((y + dy, x + dx)) == (y, x) and (old[y + dy, x + dx] or wet[y + dy, x + dx])]
    line = [(above[0][1] * STEP, above[0][0] * STEP, 0)] if above else []   # It leaves a lake, or carries a great river on.
    while True:
        line.append((x * STEP, y * STEP, max(flow[y, x] * .11, great_flow[y, x])))
        if not gl[y, x] or seen[y, x] or (y, x) not in down:
            break
        seen[y, x] = True
        y, x = down[y, x]
    if len(line) >= 6 or (above and len(line) >= 3):
        line = np.array(line, 'f8')
        if above:
            line[0, 2] = line[1, 2]
        line[:, :2] = nd.gaussian_filter1d(line[:, :2], 1.1, axis=0, mode='nearest')
        streams.append((line, bool(above)))
np.savez_compressed(WORK + '/waters.npz', lakes=lakes, salt=salt)
pickle.dump(streams, open(WORK + '/streams.pkl', 'wb'))

# --- The list for the game ---

result = {}
pieces, n = nd.label(lakes)
for i in np.argsort(-np.bincount(pieces.ravel())[1:]) + 1:
    m = pieces == i
    size = int(m.sum())
    if size < NAMED:
        break
    on = np.bincount(numbers[m])
    ks = [by_number[int(q)] for q in np.argsort(-on) if on[q] > 0 and int(q) in by_number]
    k = next((k for k in ks if k not in result), None)
    if k is None:
        continue
    inside = nd.distance_transform_edt(m)
    y, x = np.unravel_index(inside.argmax(), inside.shape)
    is_salt = bool(salt[m].any())
    name = ' '.join(w for w in provinces[k]['name'].split() if w not in GROUNDS) or provinces[k]['name']
    result[k] = {'name': name + ' Salt Lake' if is_salt else 'Lake ' + name, 'km2': round(size * KM * KM), 'salt': is_salt, 'center': [int(x), int(y)], 'provinces': ks}
text = json.dumps({'_help': 'Written by tools/map/waters.py. center: where the name stands on the map. provinces: those the lake lies in, the largest part first.'})[:-1]
text += ',\n"lakes": {\n' + ',\n'.join(json.dumps(k) + ': ' + json.dumps(v, ensure_ascii=False) for k, v in result.items()) + '\n}}\n'
open(GAME + '/data/lakes.json', 'w').write(text)
print(len(result), 'lakes with a name,', ponds, 'ponds,', len(streams), 'small rivers. Largest:', [(v['name'], v['km2']) for v in list(result.values())[:6]])
