"""World map, step 1b: later additions. python3 isles.py WORK (a few seconds). Needs step 1 and changes its WORK/stage.npz.
Puts new islands into the open ocean and cuts provinces that are far too large in two. Nothing that was there before moves.
provinces.py gives everything made here the last numbers, so provinces made earlier keep theirs. Add new islands and cuts at the END of the lists for the same reason."""
import sys, numpy as np
from PIL import Image
from scipy import ndimage as nd
from scipy.spatial import cKDTree

O = sys.argv[1]
D = dict(np.load(O + '/stage.npz'))
assert 'first' not in D, 'stage.npz already has these additions: run land.py again first'
land, out, area, lat = D['land'], D['out'], D['area'], D['lat']
H, W = land.shape
Y, X = np.mgrid[0:H, 0:W].astype('f4')
D['first'] = np.array(len(D['seeds']))   # Provinces from here on get the last numbers.
seeds = D['seeds'].tolist()

# Each group: islands as (x, y, half length, half width, turn, provinces), bays cut out of them, and how wet they are.
# Islands with the same area name become one area. Turn is in radians. Sizes are in map units of about 4.6 km.
GROUPS = [
    # A long sliver that broke off the southern land, with its smaller pieces trailing behind it.
    dict(rain=.72, high=.42, isles=[('a', 446, 1596, 50, 25, 1.05, 2), ('b', 452, 1668, 46, 21, 1.95, 3), ('c', 352, 1702, 31, 17, .45, 1), ('c', 384, 1762, 15, 10, 1.2, 1), ('a', 546, 1728, 23, 12, 2.0, 1)],
         bays=[(486, 1636, 17, 9, .5), (404, 1628, 13, 8, 2.6)]),
    # Volcanoes over a rift in the sea floor. The largest one blew its top off, and the sea came in.
    dict(rain=.52, high=.5, isles=[('d', 2134, 992, 47, 37, .5, 4), ('e', 2213, 1064, 22, 15, 1.1, 1), ('e', 2112, 1110, 25, 14, 2.0, 1), ('f', 2176, 1236, 31, 16, 2.2, 1), ('f', 2094, 1318, 19, 10, .9, 1), ('f', 2222, 1356, 22, 13, 1.3, 1)],
         bays=[(2146, 998, 19, 15, .5), (2176, 1016, 22, 7, .55)]),
]
# Provinces to cut: a point in each, and the share of it that becomes the new province.
CUTS = [(2104, 182, .40), (2019, 240, .45), (1999, 132, .36), (2124, 416, .42), (2216, 275, .38), (2085, 586, .45), (1805, 266, .33), (2131, 300, .40), (1994, 654, .37)]


def noise(cells, octaves, seed, fade=.55):
    r = np.random.default_rng(seed)
    a, total = 1., np.zeros((H, W), 'f4')
    for o in range(octaves):
        c = cells * 2 ** o
        g = (r.random((c * 4 // 7 + 2, c + 2)) * 255).astype('u1')
        total += a * (np.asarray(Image.fromarray(g).resize((W, H), Image.BICUBIC), 'f4') / 255 - .5)
        a *= fade
    return total


bend_x, bend_y = X + noise(60, 4, 201) * 30, Y + noise(60, 4, 202) * 30
rough = noise(150, 3, 203)


def oval(x, y, a, b, turn):
    u, v = bend_x - x, bend_y - y
    c, s = np.cos(turn), np.sin(turn)
    return np.hypot((u * c + v * s) / a, (v * c - u * s) / b)


def divide(mask, k, seed, share=None):
    """Cuts a stretch of land into k parts. share: how much of it the second of two parts gets."""
    ys, xs = np.nonzero(mask)
    p = np.c_[bend_x[ys, xs], bend_y[ys, xs]]
    r = np.random.default_rng(seed)
    c = p[r.choice(len(p), k, replace=False)]
    for _ in range(30):
        part = cKDTree(c).query(p)[1]
        c = np.array([p[part == i].mean(0) if (part == i).any() else c[i] for i in range(k)])
    if k == 1:
        part = np.zeros(len(p), int)
    if share is not None:   # Move the border along the line between the two middles.
        along = (p - c[0]) @ (c[1] - c[0]) + rough[ys, xs] * 40 * np.hypot(*(c[1] - c[0]))
        part = (along > np.quantile(along, 1 - share)).astype(int)
    box = (slice(max(0, ys.min() - 1), ys.max() + 2), slice(max(0, xs.min() - 1), xs.max() + 2))
    whole = np.full(mask.shape, -1)
    whole[ys, xs] = part
    result = whole[box]
    for i in range(k):   # Loose ends go to the part around them.
        pieces, n = nd.label(result == i)
        for j in range(1, n + 1):
            if n > 1 and (pieces == j).sum() < np.bincount(pieces.ravel())[1:].max():
                ring = result[nd.binary_dilation(pieces == j) & (pieces != j)]
                ring = ring[(ring >= 0) & (ring != i)]
                if len(ring):
                    result[pieces == j] = np.bincount(ring).argmax()
    return whole


def middle(mask):
    d = nd.distance_transform_edt(np.pad(mask, 1))[1:-1, 1:-1]
    return [int(v) for v in np.unravel_index(d.argmax(), d.shape)]


next_area = int(area.max()) + 1
clear = nd.distance_transform_edt(~land)   # New islands keep away from the old coasts.
for group in GROUPS:
    names = {}
    bays = np.zeros((H, W), bool)
    for x, y, a, b, t in group['bays']:
        bays |= oval(x, y, a, b, t) + rough * .5 < 1
    for i, (name, x, y, a, b, turn, k) in enumerate(group['isles']):
        far = oval(x, y, a, b, turn)
        isle = (far + rough * .9 < 1) & ~bays & (clear > 12) & ~land
        pieces, n = nd.label(isle)
        size = np.bincount(pieces.ravel())
        isle &= size[pieces] > 40   # Rocks smaller than this are left out.
        if name not in names:
            names[name], next_area = next_area, next_area + 1
        parts = divide(isle, k, 300 + i)
        land |= isle
        area[isle] = names[name]
        for j in range(k):
            part = parts == j
            assert part.sum() >= 250, (name, i, j, int(part.sum()))
            out[part] = len(seeds)
            seeds.append(middle(part))
        shore = np.clip(nd.distance_transform_edt(isle) / 14, 0, 1)
        high = np.clip(group['high'] * shore * (1.25 - far * .6 + rough), .02, .6)
        wet = np.clip(group['rain'] + rough * .5 - high * .2, 0, 1.2)
        warm = np.clip((60 - Y * -.0416 - 78.4) / 52, 0, 1.05)
        green = np.where(wet > .62, np.where(warm > .72, 5, 3), np.where(wet > .42, 2, 1))
        green = np.where(high > .45, 7, green)
        for key, value in dict(el=high, rain=wet, temp=warm, veg=green, steep=high > .4, zone=3, ice=0, R=0, lake=False).items():
            D[key][isle] = value[isle] if isinstance(value, np.ndarray) else value
        print('island', name, x, y, 'provinces', [int((parts == j).sum()) for j in range(k)])
for i, (x, y, share) in enumerate(CUTS):
    old = int(out[y, x])
    assert old >= 0, (x, y)
    parts = divide(out == old, 2, 400 + i, share)
    out[parts == 1] = len(seeds)
    seeds.append(middle(parts == 1))
    seeds[old] = middle(parts == 0)
    print('cut', x, y, int((parts == 0).sum()), int((parts == 1).sum()))
D['seeds'] = np.array(seeds)
np.savez(O + '/stage.npz', **D)
