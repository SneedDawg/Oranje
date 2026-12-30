"""python3 ways.py GAME : works out how roads, tracks and railways run between towns, and writes GAME/map/ways.json.
They go around mountains, mines, lakes and other towns, and cross rivers by the shortest way. Needs scikit-image and scipy.
Run again when provinces, places.json, ground.jpg or raised.png change (after dry.py).
"a+b": from the town of a to that of b. "a>3": to the third site of a. "a>wharf". "a>station": to the end of its platform. "a~b": railway, from station to station. Routes share one line where they can.
Each way is a list of numbers of pieces, counted from 1 and negative where it runs through a piece backwards. A piece is x, y, x, y in tenths of a map unit."""
import sys, json, heapq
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
class Net:
    """Roads or railways that are already laid. New ones run along them where that is no great detour, and branch off."""
    def __init__(self, cost, bend):
        self.cost = cost; self.bend = bend; self.x = np.zeros((H, W), np.float32); self.y = np.zeros((H, W), np.float32); self.far = np.full((H, W), 99, np.float32); self.spot = np.full((H, W), -1, np.int32); self.at = []; self.next = []; self.ends = set()
    def price(self, q):
        c, far = self.cost[q], self.far[q]
        return np.where(far < 0.9, 0.3 * np.minimum(c, 3) , c + np.where(far < 5, 1.6, 0))
    def snap(self, line):
        X, Y = line[:, 0].astype(int).clip(0, W - 1), line[:, 1].astype(int).clip(0, H - 1); near = np.stack([self.x[Y, X], self.y[Y, X]], 1)
        d = np.where(self.far[Y, X] < 50, np.hypot(*(near - line).T), 99); w = np.clip((3.2 - d) / 1.4, 0, 1); w[0] = w[-1] = 0
        return line + (near - line) * w[:, None]
    def nearest(self, x, y):
        """The point of the network that is closest, if one is close."""
        X, Y = min(max(int(x), 0), W - 1), min(max(int(y), 0), H - 1); best, least = -1, 1.0
        for v in set(self.spot[max(Y - 1, 0):Y + 2, max(X - 1, 0):X + 2].ravel().tolist()) - {-1}:
            for u in [v] + self.next[v]:
                d = np.hypot(self.at[u][0] - x, self.at[u][1] - y)
                if d < least: best, least = u, d
        return best, least
    def along(self, a, b, most):
        """The way through the network from one of its points to another, if it is no longer than this."""
        seen, heap = {}, [(0.0, a, -1)]
        while heap:
            d, v, back = heapq.heappop(heap)
            if v in seen: continue
            seen[v] = back
            if v == b:
                path = [b]
                while seen[path[-1]] >= 0: path.append(seen[path[-1]])
                return path[::-1]
            for u in self.next[v]:
                far = d + np.hypot(self.at[u][0] - self.at[v][0], self.at[u][1] - self.at[v][1])
                if u not in seen and far <= most: heapq.heappush(heap, (far, u, v))
        return None
    def lay(self, line):
        """Adds a way whose points are half a unit apart. Where it runs along the network it takes the very same points. Returns their numbers."""
        near = [self.nearest(x, y) for x, y in line]; n = len(line); runs = []; k = 0
        while k < n:   # Stretches that lie on what is there, at least two units long, or an end of the way.
            if near[k][1] >= 0.7: k += 1; continue
            e = k
            while e + 1 < n and near[e + 1][1] < 0.7: e += 1
            if e - k >= 4:
                path = self.along(near[k][0], near[e][0], (e - k) * 0.65 + 2.5)
                if path: runs.append((k, e, path))
            k = e + 1
        for k, end in ((0, 0), (n - 1, 1)):
            if near[k][1] < 0.3 and not any(r[0] <= k <= r[1] for r in runs): runs.insert(0 if end == 0 else len(runs), (k, k, [near[k][0]]))
        way, last = [], -1   # last: the point of the line up to which the way is done.
        def new(k, e, start, stop):
            """The points between k and e are new. They bend towards the points they start and stop at."""
            part = line[k:e].copy(); m = len(part)
            for v, order in ((start, range(m)), (stop, range(m - 1, -1, -1))):
                if v is None or not m: continue
                q = k if v == start else e - 1; gap = np.array(self.at[v]) - line[max(k - 1, 0) if v == start else min(e, n - 1)]
                for step, i in enumerate(order):
                    if step >= 5: break
                    part[i] += gap * (1 - (step + 1) / 6)
            back = start
            for x, y in part:
                self.at.append((x, y)); self.next.append([]); v = len(self.at) - 1
                if back is not None: self.next[back].append(v); self.next[v].append(back)
                way.append(v); back = v
            if stop is not None and back is not None and stop not in self.next[back]: self.next[back].append(stop); self.next[stop].append(back)
        for k, e, path in runs:
            new(last + 1, k, way[-1] if way else None, path[0]); way.extend(path if not way or way[-1] != path[0] else path[1:]); last = e
        if last < n - 1: new(last + 1, n, way[-1] if way else None, None)
        way = self.rounded(way); self.ends |= {way[0], way[-1]}
        for v in way:
            x, y = self.at[v]; X, Y = int(x), int(y); q = np.s_[max(Y - 5, 0):min(Y + 6, H), max(X - 5, 0):min(X + 6, W)]; yy, xx = np.mgrid[q]; d = np.hypot(xx + .5 - x, yy + .5 - y); m = d < self.far[q]
            self.far[q][m] = d[m]; self.x[q][m] = x; self.y[q][m] = y; self.spot[q][m] = v
        return way
    def rounded(self, way):
        """Where a way turns sharply from one line into another, it gets a curve of its own."""
        i = 3
        while i < len(way) - 3:
            turn = [self.turn(way, k) for k in range(max(i - 2, 3), min(i + 3, len(way) - 3))]
            if self.turn(way, i) > 0.5 or min(turn) < self.turn(way, i): i += 1; continue
            m = min(self.bend, i, len(way) - 1 - i); a, b, c = (np.array(self.at[way[k]]) for k in (i - m, i, i + m)); new = []
            back = way[i - m]; count = max(2, int(np.hypot(*(b - a)) + np.hypot(*(c - b))) * 2 - 1)
            for t in np.linspace(0, 1, count + 2)[1:-1]:
                self.at.append(tuple(a * (1 - t) ** 2 + 2 * b * t * (1 - t) + c * t * t)); self.next.append([back]); v = len(self.at) - 1; self.next[back].append(v); new.append(v); back = v
            self.next[back].append(way[i + m]); self.next[way[i + m]].append(back)
            way = way[:i - m + 1] + new + way[i + m:]; i = i - m + 1 + len(new) + 2
        return way
    def turn(self, way, i):
        a, b, c = (np.array(self.at[way[k]]) for k in (max(i - 4, 0), i, min(i + 4, len(way) - 1))); u, v = b - a, c - b
        return (u * v).sum() / max(np.hypot(*u) * np.hypot(*v), 1e-6)
    def pieces(self, ways, first):
        """Cuts all ways where they meet or part. Returns the pieces and each way as their numbers, from first + 1 up, negative if it runs back."""
        node = [len(self.next[v]) != 2 or v in self.ends for v in range(len(self.at))]; known, found, out = {}, [], {}
        for key, way in ways.items():
            cuts = [i for i, v in enumerate(way) if node[v]]; out[key] = []
            for i, j in zip(cuts, cuts[1:]):
                part = way[i:j + 1]
                if (part[-1], part[-2], part[1]) in known and part[::-1] == found[known[(part[-1], part[-2], part[1])]]: out[key].append(-first - 1 - known[(part[-1], part[-2], part[1])]); continue
                name = (part[0], part[1], part[-2])
                if name not in known: known[name] = len(found); found.append(part)
                out[key].append(first + 1 + known[name])
        return [pack(np.array([self.at[v] for v in part])) for part in found], out

def even(line, step):
    d = np.r_[0, np.cumsum(np.hypot(*np.diff(line, axis=0).T))]; k = max(2, int(round(d[-1] / step)) + 1); t = np.linspace(0, d[-1], k)
    return np.stack([np.interp(t, d, line[:, i]) for i in (0, 1)], 1)
def soften(line, s):
    n = int(s * 4); 
    if len(line) <= n: n = len(line) - 1
    far = np.vstack([2 * line[0] - line[1:n + 1][::-1], line, 2 * line[-1] - line[-n - 1:-1][::-1]])
    return nd.gaussian_filter1d(far, s, axis=0)[n:len(far) - n]
def route(net, a, b, smooth, box=30, most=9.0, ends=0.0):
    """ends: how far from both ends a railway is bent less, because it has to run level through a station."""
    q = np.s_[int(max(min(a[1], b[1]) - box, 0)):int(min(max(a[1], b[1]) + box, H)), int(max(min(a[0], b[0]) - box, 0)):int(min(max(a[0], b[0]) + box, W))]
    x0, y0 = q[1].start, q[0].start; part = net.price(q)
    s, e = [(min(int(v[1]) - y0, part.shape[0] - 1), min(int(v[0]) - x0, part.shape[1] - 1)) for v in (a, b)]
    m = MCP_Geometric(part, sampling=(SQUEEZE, 1.0)); m.find_costs([s], [e])
    line = np.array(m.traceback(e), float)[:, ::-1] + [x0 + .5, y0 + .5]
    line[0], line[-1] = a, b
    over, run = 0, 0
    for x, y in line:
        run = run + 1 if wet[int(y), int(x)] else 0; over = max(over, run)
    if over > most: return None
    line = even(line, 0.8)
    if len(line) > 4:
        soft = soften(line, smooth / 0.8)
        if ends:
            d = np.minimum(np.hypot(*(line - a).T), np.hypot(*(line - b).T)); w = np.clip((d - ends) / 5, 0, 1)[:, None]; soft = soft * w + soften(line, 1.4) * (1 - w)
        line = soft
    if len(line) > 6:   # No way is dead straight.
        ahead = np.gradient(line, axis=0); ahead /= np.maximum(np.hypot(*ahead.T), 1e-6)[:, None]; t = np.arange(len(line)) * 0.8; off = np.minimum(np.hypot(*(line - a).T), np.hypot(*(line - b).T))
        bow = 0.4 * (np.sin(t * 0.42 + a[0]) + 0.6 * np.sin(t * 0.23 + b[1])) * np.clip((off - ends) / 4, 0, 1); line = line + np.stack([-ahead[:, 1], ahead[:, 0]], 1) * bow[:, None]
    line[0], line[-1] = a, b
    line = even(net.snap(line), 0.8); inner = soften(line, 1.2) if len(line) > 4 else line; line = net.snap(inner); line[0], line[-1] = a, b
    return net.lay(even(line, 0.5))
def bare(line, most=0.07):
    """Leaves out points that lie on the line between their neighbours."""
    if len(line) < 3: return line
    a, b = line[0], line[-1]; d = b - a; n = np.hypot(*d)
    far = np.hypot(*(line - a).T) if n < 1e-6 else np.abs(d[0] * (line[:, 1] - a[1]) - d[1] * (line[:, 0] - a[0])) / n
    i = int(far.argmax()); return np.stack([a, b]) if far[i] <= most or i in (0, len(line) - 1) else np.vstack([bare(line[:i + 1], most)[:-1], bare(line[i:], most)])
def pack(line): return [int(round(v * 10)) for v in bare(line).ravel()]

number = np.array(Image.open(G + '/map/raised.png').resize((W, H), Image.NEAREST)); number = number[..., 0].astype(int) + 256 * (127 - number[..., 1].astype(int) % 128)
ids = sorted(k for k in data if k in P); town = {k: P[k]['town'] for k in ids}; out = {}; station = {}
hub = lambda k: [town[k][0] + .4, town[k][1] + 1.4]
for k in ids:   # The railway stops beside the town, best in front of it, where houses do not hide it.
    x, y = hub(k); n = number[int(y), int(x)]; best = None
    for r in (1.15, .95, .75, 1.4):
        for i in range(16):
            t = i * np.pi / 8; at = (x + 16 * r * np.cos(t), y + 11 * r * np.sin(t)); X, Y = int(at[0]), int(at[1])
            if not (6 < X < W - 6 and 4 < Y < H - 4) or number[Y, X] != n: continue
            v = -3 * np.sin(t) + cost[Y - 3:Y + 3, X - 6:X + 7].mean() * 2 + abs(r - 1.15) * 5
            if dry[Y - 3:Y + 2, X - 5:X + 6].all() and (best is None or v < best[0]): best = (v, at)
        if best: break
    if best: station[k] = [round(v, 1) for v in best[1]]
rail = cost.copy()
yy, xx = np.mgrid[-13:14, -20:21]; ring = 7.0 * np.clip(1.5 - np.hypot(xx / 14, yy / 9), 0, .8)
for k in ids:
    X, Y = int(hub(k)[0]), int(hub(k)[1]); q = np.s_[max(Y - 13, 0):Y + 14, max(X - 20, 0):X + 21]; rail[q] += ring[max(13 - Y, 0):, max(20 - X, 0):][:rail[q].shape[0], :rail[q].shape[1]]
rail += np.clip(steep, 0, 6) * 0.5
for x, y in station.values():   # Trains come in at either end of the platform. The building stands behind it.
    X, Y = int(x), int(y); rail[Y - 4:Y + 4, X - 5:X + 6] += 30; rail[Y, X - 6:X + 7] = 0.5
    cost[Y - 3:Y + 1, X - 4:X + 5] += 25
roads = Net(cost, 5); lost = 0
pairs = sorted({(min(k, o), max(k, o)) for k in ids for o in data[k]['neighbours'] if o in P}, key=lambda p: np.hypot(*np.subtract(hub(p[0]), hub(p[1]))))
for a, b in pairs:
    line = route(roads, hub(a), hub(b), 2.4)
    if line is None: lost += 1; continue
    out[a + '+' + b] = line
rail[roads.far < 4.5] += 2.5; rails = Net(rail, 11); tracks = {}   # A railway keeps off the roads beside it, but may cross them.
for a, b in pairs:
    if a + '+' + b in out and a in station and b in station:
        line = route(rails, station[a], station[b], 4.0, 40, ends=5.0)
        if line is not None: tracks[a + '~' + b] = line
for k in ids:
    if k in station:   # To the end of the platform that is nearer to the town.
        x, y = station[k]; side = -1 if hub(k)[0] < x else 1
        line = route(roads, hub(k), [x + side * 4.3, y - 1.1], 1.8, 15)
        if line is not None: out[k + '>station'] = line
    for i, s in enumerate(P[k]['sites']):
        if s[0] in ('wool', 'canal'): continue
        line = route(roads, hub(k), [s[1], s[2] + .6], 2.0, 15)
        if line is not None: out['%s>%d' % (k, i)] = line
    if P[k]['wharf']:
        line = route(roads, hub(k), P[k]['wharf'][1:3], 2.0, 15)
        if line is not None: out[k + '>wharf'] = line
one, out = roads.pieces(out, 0); two, tracks = rails.pieces(tracks, len(one)); out.update(tracks)
json.dump({'stations': station, 'pieces': one + two, 'ways': out}, open(G + '/map/ways.json', 'w'), separators=(',', ':'))
print(len(out), 'ways', len(one) + len(two), 'pieces', len(station), 'stations of', len(ids), 'over too much water', lost)
