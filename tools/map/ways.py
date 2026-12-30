"""python3 ways.py GAME : works out how roads, tracks and railways run between towns, and writes GAME/map/ways.json.
They go around mountains, mines, lakes and other towns, and cross rivers by the shortest way. Needs scikit-image and scipy.
Run again when provinces, places.json, ground.jpg or raised.png change (after dry.py).
"a+b": from the town of a to that of b. "a>3": to the third site of a. "a>wharf". "a~b": railway, from station to station. Points as x, y, x, y in tenths of a map unit."""
import sys, json
import numpy as np
from PIL import Image
from scipy import ndimage as nd
from skimage.graph import MCP_Geometric
Image.MAX_IMAGE_PIXELS = None
G = sys.argv[1]
data = json.load(open(G + '/data/provinces.json')); data = data.get('provinces', data)
P = json.load(open(G + '/map/places.json'))
dry = np.array(Image.open(G + '/map/dry.png').convert('L')) > 127
H, W = dry.shape
wet = ~dry
deep = nd.distance_transform_edt(wet)
shore = nd.distance_transform_edt(dry)
rng = np.random.default_rng(5)
def noise(s): n = nd.gaussian_filter(rng.standard_normal((H, W)), s); return n / n.std()
height = np.array(Image.open(G + '/map/height.png').convert('L').resize((W, H), Image.BICUBIC)).astype(float)
steep = nd.gaussian_gradient_magnitude(height, 2.0)
cost = 1.0 + np.clip(0.45 * noise(4) + 0.3 * noise(9), -0.6, 2.0) + np.clip(steep, 0, 6) * 0.5
cost += np.where(dry, np.clip(3.0 - shore, 0, 3) * 0.7, 0)
cost += np.where(wet, 5.0 + 9.0 * np.clip(deep - 1.0, 0, 30), 0)
def around(at, a, up, down, add):
    x0, x1, y0, y1 = int(at[0] - a), int(at[0] + a) + 1, int(at[1] - up), int(at[1] + down) + 1
    x0, y0 = max(x0, 0), max(y0, 0); cost[y0:y1, x0:x1] += add
for p in P.values():
    for m in p['peaks']: around(m, 5.5, 8 if m[2] == 1 else 5, 1, 22)
    for s in p['sites']: around(s[1:], 4 if s[0] != 'wool' else 5, 4, 1.5, 12)
    for f in p['plots'][:6]: x, y = f[0] + 2.3, f[1] - 2; around((x, y), 4, 2, 2, 0.7)

SQUEEZE = 1.6   # a step away from the viewer is longer than it looks
def route(c, a, b, smooth, box=30, most=9.0):
    x0, x1 = int(max(min(a[0], b[0]) - box, 0)), int(min(max(a[0], b[0]) + box, W))
    y0, y1 = int(max(min(a[1], b[1]) - box, 0)), int(min(max(a[1], b[1]) + box, H))
    part = c[y0:y1, x0:x1]
    s = (min(int(a[1]) - y0, part.shape[0] - 1), min(int(a[0]) - x0, part.shape[1] - 1)); e = (min(int(b[1]) - y0, part.shape[0] - 1), min(int(b[0]) - x0, part.shape[1] - 1))
    m = MCP_Geometric(part, sampling=(SQUEEZE, 1.0)); m.find_costs([s], [e])
    line = np.array(m.traceback(e), float)[:, ::-1] + [x0 + .5, y0 + .5]
    line[0], line[-1] = a, b
    over, run = 0, 0
    for x, y in line:
        run = run + 1 if wet[int(y), int(x)] else 0; over = max(over, run)
    if over > most: return None
    if len(line) > 4:
        n = int(smooth * 4); far = np.vstack([2 * line[0] - line[1:n + 1][::-1], line, 2 * line[-1] - line[-n - 1:-1][::-1]]) if len(line) > n else None
        if far is None: line = np.stack([np.linspace(a[i], b[i], len(line)) * .5 + line[:, i] * .5 for i in (0, 1)], 1)
        else: line = nd.gaussian_filter1d(far, smooth, axis=0)[n:-n]
    line[0], line[-1] = a, b
    d = np.r_[0, np.cumsum(np.hypot(*np.diff(line, axis=0).T))]; k = max(2, int(round(d[-1] / 1.6)) + 1); t = np.linspace(0, d[-1], k)
    return np.stack([np.interp(t, d, line[:, i]) for i in (0, 1)], 1)
def pack(line): return [int(round(v * 10)) for v in line.ravel()]

number = np.array(Image.open(G + '/map/raised.png').resize((W, H), Image.NEAREST)); number = number[..., 0].astype(int) + 256 * (127 - number[..., 1].astype(int) % 128)
ids = sorted(k for k in data if k in P); town = {k: P[k]['town'] for k in ids}; out = {}; station = {}
hub = lambda k: [town[k][0] + .4, town[k][1] + 1.4]
for k in ids:   # The railway stops beside the town, best in front of it, where houses do not hide it.
    x, y = hub(k); n = number[int(y), int(x)]; best = None
    for r in (1.0, .8, 1.25):
        for i in range(16):
            t = i * np.pi / 8; at = (x + 14 * r * np.cos(t), y + 9.5 * r * np.sin(t)); X, Y = int(at[0]), int(at[1])
            if not (4 < X < W - 4 and 4 < Y < H - 4) or number[Y, X] != n: continue
            v = -3 * np.sin(t) + cost[Y - 2:Y + 3, X - 4:X + 5].mean() * 2 + abs(r - 1) * 4
            if dry[Y - 2:Y + 3, X - 4:X + 5].all() and (best is None or v < best[0]): best = (v, at)
        if best: break
    if best: station[k] = [round(v, 1) for v in best[1]]
rail = cost.copy()
yy, xx = np.mgrid[-9:10, -14:15]; ring = (((xx / 13) ** 2 + (yy / 8.5) ** 2) < 1) * 6.0
for k in ids:
    X, Y = int(hub(k)[0]), int(hub(k)[1])
    if 14 <= X < W - 15 and 9 <= Y < H - 10: rail[Y - 9:Y + 10, X - 14:X + 15] += ring
rail += np.clip(steep, 0, 6) * 0.5
lost = 0
for k in ids:
    for o in data[k]['neighbours']:
        if o in P and (k < o or k not in data[o]['neighbours']):
            a, b = min(k, o), max(k, o); line = route(cost, hub(a), hub(b), 2.4)
            if line is None: lost += 1; continue
            out[a + '+' + b] = pack(line)
            if a in station and b in station:
                line = route(rail, station[a], station[b], 5.0, 40)
                if line is not None: out[a + '~' + b] = pack(line)
    for i, s in enumerate(P[k]['sites']):
        if s[0] in ('wool', 'canal'): continue
        line = route(cost, hub(k), [s[1], s[2] + .6], 2.0, 15)
        if line is not None: out['%s>%d' % (k, i)] = pack(line)
    if P[k]['wharf']:
        line = route(cost, hub(k), P[k]['wharf'][1:3], 2.0, 15)
        if line is not None: out[k + '>wharf'] = pack(line)
json.dump({'stations': station, 'ways': out}, open(G + '/map/ways.json', 'w'), separators=(',', ':'))
print(len(out), 'ways', len(station), 'stations of', len(ids), 'over too much water', lost)
