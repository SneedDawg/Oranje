# Writes data/rivers.json: which provinces each river runs through, how much water it carries and where boats can pass.
# Run from the game folder after provinces.py: rivers.py . WORK
import json, pickle, sys
from collections import Counter, defaultdict
import numpy as np
from PIL import Image

Image.MAX_IMAGE_PIXELS = None
FLOW_FOR_ONE = 150.0   # Water carried for each point of capacity. A river that has less than this is left out.
BANK = 5.0             # Map units from the river that ditches can reach, about 23 km.
GAME, WORK = sys.argv[1:]
NAMES = {'ferravesh': 'Veshkar', 'oroorqir': 'Vashkor', 'sainte_aure': 'Port-Royan'}   # Better known by another name.
P = json.load(open(GAME + '/data/provinces.json'))['provinces']
by_number = {p['number']: k for k, p in P.items()}
stage = np.load(WORK + '/stage.npz')
land, water = stage['land'], stage['R'] > 0
pic = np.asarray(Image.open(GAME + '/map/provinces.png').convert('RGB')).astype(int)
pid = pic[:, :, 0] + 256 * pic[:, :, 1]
pid[pic[:, :, 2] > 0] = 65535
ys = (np.arange(land.shape[0]) * pid.shape[0] / land.shape[0]).astype(int)
xs = (np.arange(land.shape[1]) * pid.shape[1] / land.shape[1]).astype(int)
pid = pid[np.ix_(ys, xs)]
S = land.shape[1] / 3000


def spread(a, k):
    for ax in (0, 1):
        c = np.cumsum(np.pad(a.astype(np.int32), [(k + 1, k) if i == ax else (0, 0) for i in (0, 1)]), axis=ax)
        a = (np.take(c, range(2 * k + 1, c.shape[ax]), ax) - np.take(c, range(0, c.shape[ax] - 2 * k - 1), ax)) > 0
    return a


def count(mask):
    ok = (pid < 65535) & mask
    return np.bincount(pid[ok], minlength=max(by_number) + 1)


near = count(spread(water, int(BANK * S)) & land) / np.maximum(count(land), 1)
lines = [np.asarray(a, float) for a in pickle.load(open(WORK + '/riv.pkl', 'rb'))]
part = list(range(len(lines)))


def first(i):
    while part[i] != i:
        i = part[i]
    return i


for i, a in enumerate(lines):
    for j, b in enumerate(lines):
        if i != j and np.hypot(*(b[:, :2] - a[-1, :2]).T).min() < 6:
            part[first(i)] = first(j)
systems = defaultdict(list)
for i in range(len(lines)):
    systems[first(i)].append(i)


def at(x, y):
    a, b = int(y * S), int(x * S)
    if 0 <= a < pid.shape[0] and 0 <= b < pid.shape[1] and land[a, b]:
        return by_number.get(int(pid[a, b]))


rivers = []
for parts in systems.values():
    main = max(parts, key=lambda i: lines[i][:, 2].max())
    flow, ks, links, mouth = lines[main][:, 2].max(), [], [], ''
    if flow < FLOW_FOR_ONE:
        continue
    for i in [main] + [j for j in parts if j != main]:
        before = None
        for x, y, _ in lines[i]:
            k = at(x, y)
            if k is None:
                continue
            if k not in ks:
                ks.append(k)
            if before and k != before and k in P[before]['neighbours'] and sorted((before, k)) not in links:
                links.append(sorted((before, k)))
            before = k
            if i == main:
                mouth = k
    if ks:
        rivers.append({'flow': float(flow), 'ks': ks, 'links': links, 'mouth': mouth})
rivers.sort(key=lambda r: (-r['flow'], r['mouth']))
result, names = {}, Counter()
for r in rivers:
    # Named after the place that matters most to the people there: a capital, a town with a state, or else the mouth.
    size = lambda k: sum(v for g in P[k]['pops'] for c, v in g.items() if c != 'culture')
    held = [k for k in r['ks'] if P[k]['owner']]
    free = [k for k in [r['mouth']] + r['ks'] if k not in result]
    free = [k for k in free if P[k]['name'] not in names] or free
    k = next((k for k in sorted(held, key=size, reverse=True) if k not in result), free[0] if free else r['mouth'] + '_2')
    result[k] = {'name': NAMES.get(k, P[k.removesuffix('_2')]['name']), 'capacity': int(r['flow'] // FLOW_FOR_ONE),
                 'provinces': {q: round(float(near[P[q]['number']]), 3) for q in r['ks']}, 'links': r['links']}
    names[result[k]['name']] += 1
print(len(result), 'rivers', Counter(r['capacity'] for r in result.values()), [n for n, c in names.items() if c > 1])
text = json.dumps({'_help': 'Written by tools/map/rivers.py. capacity: water for great projects. provinces: the share of each that ditches from the river can reach. links: neighbours that boats can pass between.'}, ensure_ascii=False)[:-1]
text += ',\n"rivers": {\n' + ',\n'.join(json.dumps(k) + ': ' + json.dumps(v, ensure_ascii=False) for k, v in result.items()) + '\n}}\n'
open(GAME + '/data/rivers.json', 'w').write(text)
