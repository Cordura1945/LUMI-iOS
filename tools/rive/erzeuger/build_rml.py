#!/usr/bin/env python3
"""Erzeugt scene.rml fuer Lumi (Rive) aus den zugeschnittenen Teilen."""
import json, math, base64, sys, os
import numpy as np, cv2
from scipy.spatial import Delaunay

PROJ = sys.argv[1]
POS = json.load(open(sys.argv[2]))
BILD = os.path.join(PROJ, 'bilder')
P = {t['datei'][:-4]: t for t in POS['teile']}
def _add(name, src, dx=0.0, dy=0.0):
    t = dict(P[src]); t['datei'] = name + '.png'; t['x_mitte'] += dx; t['y_mitte'] += dy; P[name] = t
_add('22_Lachauge_links', '10_Lid_zu_links'); _add('22_Lachauge_rechts', '11_Lid_zu_rechts')
_add('23_Halblid_links', '10_Lid_zu_links', 0, -3); _add('23_Halblid_rechts', '11_Lid_zu_rechts', 0, -3)
_add('24_Wange', '10_Lid_zu_links', -48, 72); _add('24_Wange_r', '11_Lid_zu_rechts', 52, 76)
FPS = 60

_id = [100]
def nid():
    _id[0] += 1
    return f"0:{_id[0]}"

def f(v):
    return f"{v:.4f}".rstrip('0').rstrip('.') if isinstance(v, float) else str(v)

def center(name):
    t = P[name]; return (t['x_mitte'], t['y_mitte'])

# ---------------------------------------------------------------- meshes
def varuint(n):
    out = bytearray()
    while True:
        b = n & 0x7F; n >>= 7
        if n: out.append(b | 0x80)
        else: out.append(b); return bytes(out)

def smooth(x):
    x = min(max(x, 0.0), 1.0); return x * x * (3 - 2 * x)

def build_mesh(name, chain, tendon_ids, blend_w, rows, n_out=20):
    """chain: list of world points [p0,p1,...]; bones = segments."""
    img = cv2.imread(os.path.join(BILD, name + '.png'), cv2.IMREAD_UNCHANGED)
    h, w = img.shape[:2]; a = img[..., 3]
    cx, cy = center(name)
    ox, oy = cx - w / 2, cy - h / 2          # world of pixel (0,0)
    m = (a > 26).astype(np.uint8) * 255
    m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, np.ones((31, 31), np.uint8))
    m = cv2.dilate(m, np.ones((7, 7), np.uint8))
    cs, _ = cv2.findContours(m, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    c = max(cs, key=cv2.contourArea)
    peri = cv2.arcLength(c, True)
    eps = max(peri / (n_out * 3.0), 4.0)
    poly = cv2.approxPolyDP(c, eps, True)[:, 0, :].astype(float)
    # push outline slightly outward from centroid so fur stays inside
    M = cv2.moments(c); gx, gy = M['m10'] / M['m00'], M['m01'] / M['m00']
    out = []
    for x, y in poly:
        d = np.hypot(x - gx, y - gy) + 1e-6
        out.append((min(max(x, 0), w), min(max(y, 0), h)))
    out = np.array(out)
    # chain in pixel space
    cp = np.array([(px - ox, py - oy) for px, py in chain])
    seg = [(cp[i], cp[i + 1]) for i in range(len(cp) - 1)]
    lens = [np.linalg.norm(b - a_) for a_, b in seg]
    cum = np.concatenate([[0], np.cumsum(lens)])
    def chain_t(p):
        best = (1e18, 0)
        for i, (a_, b) in enumerate(seg):
            ab = b - a_; tt = np.clip(np.dot(p - a_, ab) / np.dot(ab, ab), 0, 1)
            d = np.linalg.norm(a_ + ab * tt - p)
            if d < best[0]: best = (d, cum[i] + tt * lens[i])
        return best[1]
    # interior points: rows across the chain at given arc fractions
    er = cv2.erode(m, np.ones((15, 15), np.uint8))
    inner = []
    total = cum[-1]
    for frac in rows:
        tt = frac * total
        i = min(np.searchsorted(cum, tt, side='right') - 1, len(seg) - 1)
        a_, b = seg[i]; dirv = (b - a_) / lens[i]; nrm = np.array([-dirv[1], dirv[0]])
        base = a_ + dirv * (tt - cum[i])
        for off in np.arange(-400, 401, 34):
            q = base + nrm * off
            if 0 <= q[0] < w and 0 <= q[1] < h and er[int(q[1]), int(q[0])]:
                inner.append(q)
    pts = np.vstack([out, np.array(inner)]) if inner else out
    # drop near-duplicates
    keep = []
    for p in pts:
        if all(np.hypot(*(p - k)) > 12 for k in keep): keep.append(p)
    n_c = sum(1 for p in keep[:len(out)])
    pts = np.array(keep)
    tri = Delaunay(pts)
    cpoly = out.astype(np.float32).reshape(-1, 1, 2)
    tris = []
    for t3 in tri.simplices:
        cen = pts[t3].mean(0)
        if cv2.pointPolygonTest(cpoly, (float(cen[0]), float(cen[1])), False) >= 0:
            p0, p1, p2 = pts[t3]
            if abs((p1[0]-p0[0])*(p2[1]-p0[1])-(p1[1]-p0[1])*(p2[0]-p0[0])) > 1: tris.append([int(v) for v in t3])
    # weights
    joints = cum[1:-1]
    def weights(p):
        t = chain_t(p)
        s = [smooth((t - J) / blend_w + 0.5) for J in joints]
        ws = []
        for k in range(len(seg)):
            lo = 1.0 if k == 0 else s[k - 1]
            hi = s[k] if k < len(s) else 0.0
            ws.append(max(lo - hi, 0))
        ws = np.array(ws); ws[ws < 0.02] = 0; ws /= ws.sum()
        q = np.floor(ws * 255).astype(int); q[np.argmax(ws)] += 255 - q.sum()
        idx = [i for i in range(len(q)) if q[i] > 0][:4]
        ind = sum((i + 1) << (8 * j) for j, i in enumerate(idx))
        val = sum(int(q[i]) << (8 * j) for j, i in enumerate(idx))
        return ind, val
    lines = []
    for k, p in enumerate(pts):
        tag = 'ContourMeshVertex' if k < n_c else 'MeshVertex'
        ind, val = weights(p)
        lines.append(f'<{tag} x="{f(float(p[0] - w / 2))}" y="{f(float(p[1] - h / 2))}" '
                     f'u="{f(float(p[0] / w))}" v="{f(float(p[1] / h))}">'
                     f'<Weight values="{val}" indices="{ind}"/></{tag}>')
    tb = base64.b64encode(b''.join(varuint(i) for t3 in tris for i in t3)).decode()
    # skin: image world transform (identity rot), tendons: bone world transforms
    sk = [f'<Skin tx="{f(float(cx))}" ty="{f(float(cy))}" name="Skin">']
    for (bid, (A, B)) in zip(tendon_ids, [(chain[i], chain[i + 1]) for i in range(len(chain) - 1)]):
        ang = math.atan2(B[1] - A[1], B[0] - A[0])
        sk.append(f'<Tendon boneId="{bid}" xx="{f(math.cos(ang))}" xy="{f(math.sin(ang))}" '
                  f'yx="{f(-math.sin(ang))}" yy="{f(math.cos(ang))}" tx="{f(float(A[0]))}" ty="{f(float(A[1]))}" name="T"/>')
    sk.append('</Skin>')
    info = dict(vertices=len(pts), triangles=len(tris))
    return (f'<Mesh triangleIndexBytes="{tb}" name="Mesh">' + ''.join(lines) + ''.join(sk) + '</Mesh>'), info

def bone_chain_xml(chain, parent_world, names, ids):
    """RootBone + Bones; rotations relative; root x/y relative to parent node."""
    angs = [math.atan2(chain[i + 1][1] - chain[i][1], chain[i + 1][0] - chain[i][0]) for i in range(len(chain) - 1)]
    lens = [math.dist(chain[i], chain[i + 1]) for i in range(len(chain) - 1)]
    xml = ''; close = ''
    for k in range(len(angs)):
        rel = angs[k] - (angs[k - 1] if k else 0)
        rel = (rel + math.pi) % (2 * math.pi) - math.pi
        if k == 0:
            xml += (f'<RootBone x="{f(chain[0][0] - parent_world[0])}" y="{f(chain[0][1] - parent_world[1])}" '
                    f'length="{f(lens[k])}" rotation="{f(rel)}" name="{names[k]}" id="{ids[k]}">')
            close = '</RootBone>' + close
        else:
            xml += f'<Bone length="{f(lens[k])}" rotation="{f(rel)}" name="{names[k]}" id="{ids[k]}">'
            close = '</Bone>' + close
    rels = []
    for k in range(len(angs)):
        rel = angs[k] - (angs[k - 1] if k else 0)
        rels.append((rel + math.pi) % (2 * math.pi) - math.pi)
    return xml + close, rels

# ---------------------------------------------------------------- scene graph
W_ROOT = (495.0, 940.0)
W_HEAD = (500.0, 600.0)
W_LAMP = (500.0, 735.0)
ID = {}
def reg(n):
    ID[n] = nid(); return ID[n]

asset_ids = {n: nid() for n in P if n not in ('00_Referenz_komplett', '24_Wange_r')}
asset_ids['24_Wange_r'] = asset_ids['24_Wange']

def image(name, parent_world, obj=None, extra='', mesh=''):
    cx, cy = center(name)
    i = reg(obj) if obj else nid()
    body = f'>{mesh}</Image>' if mesh else '/>'
    return (f'<Image x="{f(cx - parent_world[0])}" y="{f(cy - parent_world[1])}" assetId="{asset_ids[name]}" '
            f'name="{obj or name}" id="{i}"{extra}{body}')

def node(obj, world, parent_world, children, extra=''):
    return (f'<Node x="{f(world[0] - parent_world[0])}" y="{f(world[1] - parent_world[1])}" name="{obj}" '
            f'id="{reg(obj)}"{extra}>' + ''.join(children) + '</Node>')

# bones
HAT = [(480.0, 230.0), (300.0, 110.0), (190.0, 260.0), (135.0, 395.0)]
WL = [(290.0, 560.0), (237.0, 725.0), (185.0, 890.0)]
WR = [(700.0, 555.0), (750.0, 718.0), (800.0, 880.0)]
for n in ['M1', 'M2', 'M3', 'FL1', 'FL2', 'FR1', 'FR2']: reg(n)
hat_bones, HAT_REL = bone_chain_xml(HAT, W_HEAD, ['Muetze_1', 'Muetze_2', 'Muetze_3'], [ID['M1'], ID['M2'], ID['M3']])
wl_bones, WL_REL = bone_chain_xml(WL, W_ROOT, ['Fluegel_L1', 'Fluegel_L2'], [ID['FL1'], ID['FL2']])
wr_bones, WR_REL = bone_chain_xml(WR, W_ROOT, ['Fluegel_R1', 'Fluegel_R2'], [ID['FR1'], ID['FR2']])
hat_mesh, hi = build_mesh('21_Muetze', HAT, [ID['M1'], ID['M2'], ID['M3']], blend_w=90,
                          rows=[0.15, 0.33, 0.45, 0.55, 0.7, 0.82, 0.92], n_out=26)
wl_mesh, wli = build_mesh('07_Fluegel_links', WL, [ID['FL1'], ID['FL2']], blend_w=120,
                          rows=[0.12, 0.3, 0.42, 0.5, 0.58, 0.75, 0.9], n_out=22)
wr_mesh, wri = build_mesh('08_Fluegel_rechts', WR, [ID['FR1'], ID['FR2']], blend_w=120,
                          rows=[0.12, 0.3, 0.42, 0.5, 0.58, 0.75, 0.9], n_out=22)
print('mesh', hi, wli, wri, file=sys.stderr)

def eye(side, eyen, glanzn):
    c = center(eyen)
    return node(f'Auge_{side}', c, W_HEAD, [image(glanzn, c), image(eyen, c, f'AugeBild_{side}')])

head_children = [
    image('21_Muetze', W_HEAD, 'Muetze', mesh=hat_mesh),
    node('Braue_L', center('16_Braue_links'), W_HEAD, [image('16_Braue_links', center('16_Braue_links'))]),
    node('Braue_R', center('17_Braue_rechts'), W_HEAD, [image('17_Braue_rechts', center('17_Braue_rechts'))]),
    image('18_Schnabel_oben', W_HEAD),
    node('Schnabel_unten', (507.0, 490.0), W_HEAD, [image('19_Schnabel_unten', (507.0, 490.0))]),
    image('20_Mund_innen', W_HEAD, 'Mund', extra=' opacity="0"'),
    image('22_Lachauge_links', W_HEAD, 'Lachauge_L', extra=' opacity="0"'),
    image('22_Lachauge_rechts', W_HEAD, 'Lachauge_R', extra=' opacity="0"'),
    image('10_Lid_zu_links', W_HEAD, 'Lid_L', extra=' opacity="0"'),
    image('11_Lid_zu_rechts', W_HEAD, 'Lid_R', extra=' opacity="0"'),
    node('Halblid_L', center('23_Halblid_links'), W_HEAD, [image('23_Halblid_links', center('23_Halblid_links'))], extra=' opacity="0"'),
    node('Halblid_R', center('23_Halblid_rechts'), W_HEAD, [image('23_Halblid_rechts', center('23_Halblid_rechts'))], extra=' opacity="0"'),
    eye('L', '12_Auge_links', '13_Glanz_links'),
    eye('R', '14_Auge_rechts', '15_Glanz_rechts'),
    image('24_Wange', W_HEAD, 'Wange_L', extra=' opacity="0"'),
    image('24_Wange_r', W_HEAD, 'Wange_R', extra=' opacity="0"'),
    image('09_Kopf', W_HEAD),
    hat_bones,
]
body_children = [
    node('Kopf', W_HEAD, W_ROOT, head_children),
    node('Laterne', W_LAMP, W_ROOT, [image('03_Laterne_Leuchten', W_LAMP, 'Leuchten', extra=' opacity="0.85"'),
                                     image('02_Laterne_aus', W_LAMP)]),
    image('01_Koerper', W_ROOT),
    image('07_Fluegel_links', W_ROOT, 'Fluegel_L', mesh=wl_mesh),
    image('08_Fluegel_rechts', W_ROOT, 'Fluegel_R', mesh=wr_mesh),
    wl_bones, wr_bones,
]
root_children = [
    image('05_Fuss_links', W_ROOT), image('06_Fuss_rechts', W_ROOT),
    node('Koerper', W_ROOT, W_ROOT, body_children),
    image('04_Laterne_Lichtschein', W_ROOT, 'Sprechglanz', extra=' opacity="0"'),
    image('04_Laterne_Lichtschein', W_ROOT, 'Lichtschein', extra=' opacity="0.5"'),
]
TOP = 130.0
scene_nodes = node('Buehne', (0.0, TOP), (0.0, 0.0), [node('Wurzel', W_ROOT, (0.0, 0.0), root_children)])

# ---------------------------------------------------------------- base values
BRL = (center('16_Braue_links')[0] - W_HEAD[0], center('16_Braue_links')[1] - W_HEAD[1])
BRR = (center('17_Braue_rechts')[0] - W_HEAD[0], center('17_Braue_rechts')[1] - W_HEAD[1])
SU_Y = 490.0 - W_HEAD[1]
HEAD_Y = W_HEAD[1] - W_ROOT[1]
BASE = {
    ('Wurzel', 'y'): W_ROOT[1], ('Wurzel', 'scaleX'): 1.0, ('Koerper', 'scaleY'): 1.0,
    ('Kopf', 'rotation'): 0.0, ('Kopf', 'y'): HEAD_Y,
    ('Lid_L', 'opacity'): 0.0, ('Lid_R', 'opacity'): 0.0,
    ('Auge_L', 'opacity'): 1.0, ('Auge_R', 'opacity'): 1.0,
    ('Auge_L', 'scaleY'): 1.0, ('Auge_R', 'scaleY'): 1.0,
    ('Leuchten', 'opacity'): 0.85, ('Lichtschein', 'opacity'): 0.5,
    ('FL1', 'rotation'): WL_REL[0], ('FL2', 'rotation'): WL_REL[1],
    ('FR1', 'rotation'): WR_REL[0], ('FR2', 'rotation'): WR_REL[1],
    ('M2', 'rotation'): HAT_REL[1], ('M3', 'rotation'): HAT_REL[2],
}
SLEEP = {('Lid_L', 'opacity'): 1.0, ('Lid_R', 'opacity'): 1.0, ('Auge_L', 'opacity'): 0.0, ('Auge_R', 'opacity'): 0.0,
         ('Leuchten', 'opacity'): 0.0, ('Lichtschein', 'opacity'): 0.0, ('Kopf', 'rotation'): -0.03,
         ('Kopf', 'y'): HEAD_Y + 4}
DELTA = {('FL1', 'rotation'), ('FL2', 'rotation'), ('FR1', 'rotation'), ('FR2', 'rotation'), ('M2', 'rotation'), ('M3', 'rotation')}

def objid(o):
    return ID[o]

def anim(name, dur, loop, tracks, keyset, base):
    """tracks: {(obj,prop): [(frame, value[, 'hold'])]}; values for DELTA props are offsets."""
    aid = nid(); out = [f'<LinearAnimation loopValue="{loop}" fps="{FPS}" duration="{dur}" name="{name}" id="{aid}">']
    byobj = {}
    for k in keyset:
        keys = tracks.get(k)
        if keys is None: keys = [(0, base.get(k, BASE[k]) if k not in DELTA else 0.0)]
        byobj.setdefault(k[0], []).append((k[1], keys, k in DELTA))
    for o, props in byobj.items():
        out.append(f'<KeyedObject objectId="{objid(o)}">')
        for prop, keys, isdelta in props:
            out.append(f'<KeyedProperty property="{prop}">')
            for j, kf in enumerate(keys):
                fr, v = kf[0], kf[1]
                if isdelta: v = BASE[(o, prop)] + v
                last = j == len(keys) - 1
                if len(kf) > 2 and kf[2] == 'hold':
                    out.append(f'<KeyFrameDouble value="{f(float(v))}" frame="{fr}" interpolationType="hold"/>')
                elif last:
                    out.append(f'<KeyFrameDouble value="{f(float(v))}" frame="{fr}" interpolationType="linear"/>')
                else:
                    out.append(f'<KeyFrameDouble value="{f(float(v))}" frame="{fr}" interpolationType="cubic">'
                               f'<CubicEaseInterpolator x1="0.42" y1="0" x2="0.58" y2="1"/></KeyFrameDouble>')
            out.append('</KeyedProperty>')
        out.append('</KeyedObject>')
    out.append('</LinearAnimation>')
    return aid, ''.join(out)

L1 = list(BASE.keys())
SB = dict(BASE); SB.update(SLEEP)
anims = {}
def blink(at, scale=1.0):
    return {('Auge_L', 'scaleY'): [(0, scale), (at, scale), (at + 5, 0.1), (at + 12, scale)],
            ('Auge_R', 'scaleY'): [(0, scale), (at, scale), (at + 5, 0.1), (at + 12, scale)],
            ('Lid_L', 'opacity'): [(0, 0, 'hold'), (at + 4, 1, 'hold'), (at + 9, 0, 'hold')],
            ('Lid_R', 'opacity'): [(0, 0, 'hold'), (at + 4, 1, 'hold'), (at + 9, 0, 'hold')]}

t = {('Koerper', 'scaleY'): [(0, 1.0), (120, 1.022), (240, 1.0)],
     ('Kopf', 'rotation'): [(0, -0.03), (120, -0.055), (240, -0.03)],
     ('M3', 'rotation'): [(0, 0.0), (120, 0.07), (240, 0.0)],
     ('M2', 'rotation'): [(0, 0.0), (120, 0.025), (240, 0.0)]}
anims['schlafen'] = anim('schlafen', 240, 'loop', t, L1, SB)

t = {('Kopf', 'y'): [(0, HEAD_Y + 4), (24, HEAD_Y - 3), (40, HEAD_Y)],
     ('Kopf', 'rotation'): [(0, -0.03), (24, 0.02), (40, 0.0)],
     ('Lid_L', 'opacity'): [(0, 1, 'hold'), (30, 0, 'hold')], ('Lid_R', 'opacity'): [(0, 1, 'hold'), (30, 0, 'hold')],
     ('Auge_L', 'opacity'): [(0, 0, 'hold'), (24, 0), (28, 1)], ('Auge_R', 'opacity'): [(0, 0, 'hold'), (24, 0), (28, 1)],
     ('Auge_L', 'scaleY'): [(0, 0.1), (24, 0.1), (36, 1.06), (44, 1.0)],
     ('Auge_R', 'scaleY'): [(0, 0.1), (24, 0.1), (36, 1.06), (44, 1.0)],
     ('Leuchten', 'opacity'): [(0, 0.0), (44, 0.0), (96, 0.85)],
     ('Lichtschein', 'opacity'): [(0, 0.0), (44, 0.0), (96, 0.5)],
     ('Koerper', 'scaleY'): [(0, 1.0), (30, 1.04), (60, 1.0)],
     ('FL1', 'rotation'): [(0, 0.0), (36, 0.0), (58, 0.16), (84, 0.0)],
     ('FL2', 'rotation'): [(0, 0.0), (40, 0.0), (64, 0.12), (90, 0.0)],
     ('FR1', 'rotation'): [(0, 0.0), (36, 0.0), (58, -0.16), (84, 0.0)],
     ('FR2', 'rotation'): [(0, 0.0), (40, 0.0), (64, -0.12), (90, 0.0)],
     ('M2', 'rotation'): [(0, 0.0), (30, -0.05), (54, 0.03), (80, 0.0)],
     ('M3', 'rotation'): [(0, 0.0), (34, -0.14), (60, 0.09), (84, -0.03), (96, 0.0)]}
anims['aufwachen'] = anim('aufwachen', 96, 'oneShot', t, L1, SB)

t = {('Koerper', 'scaleY'): [(0, 1.0), (150, 1.012), (300, 1.0)],
     ('Leuchten', 'opacity'): [(0, 0.85), (150, 1.0), (300, 0.85)],
     ('Lichtschein', 'opacity'): [(0, 0.5), (150, 0.68), (300, 0.5)],
     ('Kopf', 'rotation'): [(0, 0.0), (90, 0.02), (210, -0.015), (300, 0.0)],
     ('M3', 'rotation'): [(0, 0.0), (100, 0.035), (220, -0.02), (300, 0.0)]}
t.update(blink(190))
anims['wach'] = anim('wach', 300, 'loop', t, L1, BASE)

t = {('Kopf', 'rotation'): [(0, 0.1), (90, 0.135), (180, 0.1)],
     ('Kopf', 'y'): [(0, HEAD_Y - 2)],
     ('Leuchten', 'opacity'): [(0, 0.7)], ('Lichtschein', 'opacity'): [(0, 0.35)],
     ('Koerper', 'scaleY'): [(0, 1.0), (90, 1.01), (180, 1.0)],
     ('M3', 'rotation'): [(0, 0.05), (90, 0.08), (180, 0.05)]}
t.update(blink(120, 1.06))
anims['zuhoeren'] = anim('zuhoeren', 180, 'loop', t, L1, BASE)

t = {('Wurzel', 'y'): [(0, W_ROOT[1]), (16, W_ROOT[1] - 26), (32, W_ROOT[1]), (42, W_ROOT[1] - 8), (52, W_ROOT[1])],
     ('Koerper', 'scaleY'): [(0, 1.0), (8, 0.95), (18, 1.04), (32, 0.97), (44, 1.0)],
     ('FL1', 'rotation'): [(0, 0.0), (12, 0.36), (22, 0.06), (32, 0.32), (52, 0.0)],
     ('FL2', 'rotation'): [(0, 0.0), (15, 0.22), (25, -0.04), (35, 0.2), (56, 0.0)],
     ('FR1', 'rotation'): [(0, 0.0), (12, -0.36), (22, -0.06), (32, -0.32), (52, 0.0)],
     ('FR2', 'rotation'): [(0, 0.0), (15, -0.22), (25, 0.04), (35, -0.2), (56, 0.0)],
     ('Auge_L', 'scaleY'): [(0, 1.0), (10, 0.6), (50, 0.6), (68, 1.0)],
     ('Auge_R', 'scaleY'): [(0, 1.0), (10, 0.6), (50, 0.6), (68, 1.0)],
     ('Leuchten', 'opacity'): [(0, 0.85), (18, 1.0), (72, 0.85)],
     ('Lichtschein', 'opacity'): [(0, 0.5), (18, 1.0), (72, 0.5)],
     ('M3', 'rotation'): [(0, 0.0), (16, 0.16), (32, -0.12), (48, 0.05), (66, 0.0)],
     ('M2', 'rotation'): [(0, 0.0), (16, 0.05), (34, -0.04), (60, 0.0)]}
anims['freuen'] = anim('freuen', 72, 'oneShot', t, L1, BASE)

t = {('Leuchten', 'opacity'): [(0, 0.85), (120, 0.0)], ('Lichtschein', 'opacity'): [(0, 0.5), (120, 0.0)],
     ('Auge_L', 'scaleY'): [(0, 1.0), (50, 0.75), (60, 0.85), (92, 0.35)],
     ('Auge_R', 'scaleY'): [(0, 1.0), (50, 0.75), (60, 0.85), (92, 0.35)],
     ('Auge_L', 'opacity'): [(0, 1, 'hold'), (96, 0, 'hold')], ('Auge_R', 'opacity'): [(0, 1, 'hold'), (96, 0, 'hold')],
     ('Lid_L', 'opacity'): [(0, 0, 'hold'), (95, 1, 'hold')], ('Lid_R', 'opacity'): [(0, 0, 'hold'), (95, 1, 'hold')],
     ('Kopf', 'rotation'): [(0, 0.0), (150, -0.03)], ('Kopf', 'y'): [(0, HEAD_Y), (150, HEAD_Y + 4)],
     ('M3', 'rotation'): [(0, 0.0), (150, 0.0)]}
anims['einschlafen'] = anim('einschlafen', 150, 'oneShot', t, L1, BASE)


flap_l, flap_r, flap_l2, flap_r2 = [(0, 0.0)], [(0, 0.0)], [(0, 0.0)], [(0, 0.0)]
for i, fr in enumerate(range(6, 118, 8)):
    up = i % 2 == 0
    flap_l.append((fr, 0.55 if up else -0.08)); flap_r.append((fr, -0.55 if up else 0.08))
    flap_l2.append((fr + 2, 0.35 if up else -0.12)); flap_r2.append((fr + 2, -0.35 if up else 0.12))
for L_ in (flap_l, flap_r, flap_l2, flap_r2): L_.append((140, 0.0))
t = {('Wurzel', 'y'): [(0, W_ROOT[1]), (10, W_ROOT[1] + 6), (42, W_ROOT[1] - 70), (72, W_ROOT[1] - 82),
                      (100, W_ROOT[1] - 64), (132, W_ROOT[1] + 3), (144, W_ROOT[1])],
     ('Koerper', 'scaleY'): [(0, 1.0), (10, 0.94), (34, 1.04), (60, 1.0), (132, 0.95), (150, 1.0)],
     ('FL1', 'rotation'): flap_l, ('FR1', 'rotation'): flap_r, ('FL2', 'rotation'): flap_l2, ('FR2', 'rotation'): flap_r2,
     ('Kopf', 'rotation'): [(0, 0.0), (40, -0.04), (90, 0.04), (150, 0.0)],
     ('Leuchten', 'opacity'): [(0, 0.85), (30, 1.0), (120, 1.0), (150, 0.85)],
     ('Lichtschein', 'opacity'): [(0, 0.5), (30, 0.8), (120, 0.8), (150, 0.5)],
     ('M3', 'rotation'): [(0, 0.0), (20, -0.14), (50, 0.1), (80, -0.06), (110, 0.08), (136, -0.12), (150, 0.0)],
     ('M2', 'rotation'): [(0, 0.0), (24, -0.05), (60, 0.04), (110, 0.03), (140, -0.04), (150, 0.0)]}
anims['fliegen'] = anim('fliegen', 150, 'oneShot', t, L1, BASE)

t = {('Wurzel', 'scaleX'): [(0, 1.0), (16, 0.06), (30, -1.0), (44, 0.06), (60, 1.0)],
     ('Wurzel', 'y'): [(0, W_ROOT[1]), (8, W_ROOT[1] - 14), (52, W_ROOT[1] - 14), (64, W_ROOT[1])],
     ('FL1', 'rotation'): [(0, 0.0), (14, 0.22), (46, 0.22), (64, 0.0)],
     ('FR1', 'rotation'): [(0, 0.0), (14, -0.22), (46, -0.22), (64, 0.0)],
     ('M3', 'rotation'): [(0, 0.0), (20, 0.16), (40, -0.12), (60, 0.06), (72, 0.0)],
     ('Lichtschein', 'opacity'): [(0, 0.5), (30, 0.8), (72, 0.5)]}
anims['drehen'] = anim('drehen', 72, 'oneShot', t, L1, BASE)

# mouth poses
MB = {('Schnabel_unten', 'y'): SU_Y, ('Mund', 'opacity'): 0.0, ('Mund', 'scaleY'): 1.0, ('Sprechglanz', 'opacity'): 0.0}
BASE.update(MB)
L2 = list(MB.keys())
anims['sprechen_zu'] = anim('sprechen_zu', 6, 'oneShot', {}, L2, MB)
anims['sprechen_auf'] = anim('sprechen_auf', 6, 'oneShot',
                             {('Schnabel_unten', 'y'): [(0, SU_Y + 9)], ('Mund', 'opacity'): [(0, 1.0)],
                              ('Mund', 'scaleY'): [(0, 1.3)], ('Sprechglanz', 'opacity'): [(0, 0.45)]}, L2, MB)
# mood poses (Gesichtsausdruecke)
AL = (center('12_Auge_links')[0] - center('12_Auge_links')[0], 0.0)
BB = {('Braue_L', 'y'): BRL[1], ('Braue_R', 'y'): BRR[1], ('Braue_L', 'rotation'): 0.0, ('Braue_R', 'rotation'): 0.0,
      ('Lachauge_L', 'opacity'): 0.0, ('Lachauge_R', 'opacity'): 0.0,
      ('Halblid_L', 'opacity'): 0.0, ('Halblid_R', 'opacity'): 0.0,
      ('Halblid_L', 'y'): center('23_Halblid_links')[1] - W_HEAD[1], ('Halblid_R', 'y'): center('23_Halblid_rechts')[1] - W_HEAD[1],
      ('Halblid_L', 'rotation'): 0.0, ('Halblid_R', 'rotation'): 0.0,
      ('Wange_L', 'opacity'): 0.0, ('Wange_R', 'opacity'): 0.0,
      ('AugeBild_L', 'x'): 0.0, ('AugeBild_L', 'y'): 0.0, ('AugeBild_R', 'x'): 0.0, ('AugeBild_R', 'y'): 0.0,
      ('AugeBild_L', 'scaleX'): 1.0, ('AugeBild_L', 'scaleY'): 1.0, ('AugeBild_R', 'scaleX'): 1.0, ('AugeBild_R', 'scaleY'): 1.0}
BASE.update(BB)
L3 = list(BB.keys())
HLY, HRY = BB[('Halblid_L', 'y')], BB[('Halblid_R', 'y')]
def k(v): return [(0, v)]
def both(prop_l, prop_r, v_l, v_r=None):
    return {prop_l: k(v_l), prop_r: k(v_l if v_r is None else v_r)}
def look(dx, dy, sc=1.0):
    d = {('AugeBild_L', 'x'): k(dx), ('AugeBild_L', 'y'): k(dy), ('AugeBild_R', 'x'): k(dx), ('AugeBild_R', 'y'): k(dy)}
    if sc != 1.0:
        for o in ('AugeBild_L', 'AugeBild_R'):
            d[(o, 'scaleX')] = k(sc); d[(o, 'scaleY')] = k(sc)
    return d
def brows(dl, dr, rl=0.0, rr=0.0):
    return {('Braue_L', 'y'): k(BRL[1] + dl), ('Braue_R', 'y'): k(BRR[1] + dr),
            ('Braue_L', 'rotation'): k(rl), ('Braue_R', 'rotation'): k(rr)}
def halblid(op, drop=0.0, tilt=0.0):
    return {('Halblid_L', 'opacity'): k(op), ('Halblid_R', 'opacity'): k(op),
            ('Halblid_L', 'y'): k(HLY + drop), ('Halblid_R', 'y'): k(HRY + drop),
            ('Halblid_L', 'rotation'): k(tilt), ('Halblid_R', 'rotation'): k(-tilt)}
def cheeks(op): return both(('Wange_L', 'opacity'), ('Wange_R', 'opacity'), op)
def merge(*ds):
    out = {}
    for d in ds: out.update(d)
    return out
moods = {
    'ruhig': {},
    'froh': merge(brows(-7, -7, 0.04, -0.04), cheeks(0.5), look(0, 0, 1.03)),
    'lachen': merge(brows(-9, -9, 0.05, -0.05), cheeks(0.85),
                    both(('Lachauge_L', 'opacity'), ('Lachauge_R', 'opacity'), 1.0)),
    'traurig': merge(brows(-4, -4, -0.3, 0.3), halblid(1.0, 3.0, -0.14), look(0, 5)),
    'muede': merge(brows(3, 3, -0.1, 0.1), halblid(1.0, 10.0), look(0, 3)),
    'wach': merge(brows(-5, -5), look(0, -1, 1.07)),
    'neugierig': merge(brows(-15, 1, -0.12, 0.04), look(6, -2, 1.04)),
    'ueberrascht': merge(brows(-13, -13), look(0, 0, 1.12)),
    'nachdenklich': merge(brows(2, -10, 0.08, -0.14), look(-6, -6)),
    'schuechtern': merge(brows(-4, -4, -0.12, 0.12), cheeks(0.95), look(5, 6), halblid(1.0, -2.0)),
}
for k_, v in moods.items():
    anims['stimmung_' + k_] = anim('stimmung_' + k_, 6, 'oneShot', v, L3, BB)

# ---------------------------------------------------------------- view model
VM = nid(); VMI = nid(); EN = nid()
props = {n: nid() for n in ['wake', 'sleep', 'cheer', 'fly', 'spin', 'isListening', 'isSpeaking', 'speechLevel', 'mood']}
moodval = {k: nid() for k in moods}
vm_xml = (f'<DataEnumCustom name="LumiMood" id="{EN}">' +
          ''.join(f'<DataEnumValue key="{k}" value="{k}" id="{moodval[k]}"/>' for k in moods) + '</DataEnumCustom>'
          f'<ViewModel defaultInstanceId="{VMI}" name="LumiVM" id="{VM}">'
          f'<ViewModelPropertyTrigger name="wake" id="{props["wake"]}"/>'
          f'<ViewModelPropertyTrigger name="sleep" id="{props["sleep"]}"/>'
          f'<ViewModelPropertyTrigger name="cheer" id="{props["cheer"]}"/>'
          f'<ViewModelPropertyTrigger name="fly" id="{props["fly"]}"/>'
          f'<ViewModelPropertyTrigger name="spin" id="{props["spin"]}"/>'
          f'<ViewModelPropertyBoolean name="isListening" id="{props["isListening"]}"/>'
          f'<ViewModelPropertyBoolean name="isSpeaking" id="{props["isSpeaking"]}"/>'
          f'<ViewModelPropertyNumber name="speechLevel" id="{props["speechLevel"]}"/>'
          f'<ViewModelPropertyEnumCustom enumId="{EN}" name="mood" id="{props["mood"]}"/>'
          f'<ViewModelInstance exports="true" name="Standard" id="{VMI}">'
          f'<ViewModelInstanceTrigger viewModelPropertyId="{props["wake"]}"/>'
          f'<ViewModelInstanceTrigger viewModelPropertyId="{props["sleep"]}"/>'
          f'<ViewModelInstanceTrigger viewModelPropertyId="{props["cheer"]}"/>'
          f'<ViewModelInstanceTrigger viewModelPropertyId="{props["fly"]}"/>'
          f'<ViewModelInstanceTrigger viewModelPropertyId="{props["spin"]}"/>'
          f'<ViewModelInstanceBoolean propertyValue="false" viewModelPropertyId="{props["isListening"]}"/>'
          f'<ViewModelInstanceBoolean propertyValue="false" viewModelPropertyId="{props["isSpeaking"]}"/>'
          f'<ViewModelInstanceNumber propertyValue="0" viewModelPropertyId="{props["speechLevel"]}"/>'
          f'<ViewModelInstanceEnum propertyValue="{moodval['ruhig']}" viewModelPropertyId="{props["mood"]}"/>'
          '</ViewModelInstance></ViewModel>')

def path(p): return f'{VM}-{props[p]}'
def cond_trigger(p):
    return (f'<TransitionViewModelCondition><TransitionPropertyViewModelComparator><BindablePropertyTrigger>'
            f'<DataBindContext sourcePathIds="{path(p)}" propertyKey="686"/></BindablePropertyTrigger>'
            f'</TransitionPropertyViewModelComparator><TransitionValueTriggerComparator/></TransitionViewModelCondition>')
def cond_bool(p, v):
    return (f'<TransitionViewModelCondition opValue="equal"><TransitionPropertyViewModelComparator><BindablePropertyBoolean>'
            f'<DataBindContext sourcePathIds="{path(p)}" propertyKey="634"/></BindablePropertyBoolean>'
            f'</TransitionPropertyViewModelComparator><TransitionValueBooleanComparator value="{v}"/></TransitionViewModelCondition>')
def cond_enum(k):
    return (f'<TransitionViewModelCondition opValue="equal"><TransitionPropertyViewModelComparator><BindablePropertyEnum>'
            f'<DataBindContext sourcePathIds="{path("mood")}" propertyKey="637"/></BindablePropertyEnum>'
            f'</TransitionPropertyViewModelComparator><TransitionValueEnumComparator value="{moodval[k]}"/></TransitionViewModelCondition>')
def tr(to, dur, conds='', exit_=False, early=False):
    a = f'stateToId="{to}" duration="{dur}"'
    if exit_: a += ' enableExitTime="true" exitTimeIsPercetange="true" exitTime="100"'
    if early: a += ' enableEarlyExit="true"'
    return f'<StateTransition {a}>{conds}</StateTransition>' if conds else f'<StateTransition {a}/>'

S = {n: nid() for n in ['schlafen', 'aufwachen', 'wach', 'zuhoeren', 'freuen', 'fliegen', 'drehen', 'einschlafen', 'stumm', 'sprechen'] + ['m_' + k for k in moods]}
def st(n, anim_name, x, y, trans, reset=False):
    r = ' reset="true"' if reset else ''
    return f'<AnimationState x="{x}" y="{y}" animationId="{anims[anim_name][0]}"{r} id="{S[n]}">' + ''.join(trans) + '</AnimationState>'

layer1 = ('<StateMachineLayer name="Verhalten" id="%s"><AnyState x="0" y="-200"/><ExitState x="900" y="-200"/>' % nid() +
          f'<EntryState x="0" y="0">{tr(S["schlafen"], 0)}</EntryState>' +
          st('schlafen', 'schlafen', 160, 0, [tr(S['aufwachen'], 200, cond_trigger('wake'))]) +
          st('aufwachen', 'aufwachen', 320, 0, [tr(S['wach'], 300, exit_=True)], reset=True) +
          st('wach', 'wach', 480, 0, [tr(S['zuhoeren'], 250, cond_bool('isListening', 'true'), early=True),
                                      tr(S['freuen'], 150, cond_trigger('cheer')),
                                      tr(S['fliegen'], 150, cond_trigger('fly')),
                                      tr(S['drehen'], 120, cond_trigger('spin')),
                                      tr(S['einschlafen'], 300, cond_trigger('sleep'))]) +
          st('zuhoeren', 'zuhoeren', 480, 160, [tr(S['wach'], 250, cond_bool('isListening', 'false'), early=True),
                                               tr(S['freuen'], 150, cond_trigger('cheer')),
                                               tr(S['fliegen'], 150, cond_trigger('fly')),
                                               tr(S['drehen'], 120, cond_trigger('spin')),
                                               tr(S['einschlafen'], 300, cond_trigger('sleep'))]) +
          st('freuen', 'freuen', 640, 0, [tr(S['wach'], 300, exit_=True)], reset=True) +
          st('fliegen', 'fliegen', 800, 0, [tr(S['wach'], 300, exit_=True)], reset=True) +
          st('drehen', 'drehen', 800, 160, [tr(S['wach'], 250, exit_=True)], reset=True) +
          st('einschlafen', 'einschlafen', 640, 320, [tr(S['schlafen'], 400, exit_=True)], reset=True) +
          '</StateMachineLayer>')
blend = (f'<BlendState1DViewModel x="320" y="0" id="{S["sprechen"]}"><BindablePropertyNumber>'
         f'<DataBindContext sourcePathIds="{path("speechLevel")}" propertyKey="636"/></BindablePropertyNumber>'
         f'<BlendAnimation1D animationId="{anims["sprechen_zu"][0]}" value="0"/>'
         f'<BlendAnimation1D animationId="{anims["sprechen_auf"][0]}" value="100"/>'
         f'<BlendStateTransition stateToId="{S["stumm"]}" duration="150" enableEarlyExit="true">{cond_bool("isSpeaking", "false")}</BlendStateTransition>'
         '</BlendState1DViewModel>')
layer2 = ('<StateMachineLayer name="Mund" id="%s"><AnyState x="0" y="-200"/><ExitState x="600" y="-200"/>' % nid() +
          f'<EntryState x="0" y="0">{tr(S["stumm"], 0)}</EntryState>' +
          st('stumm', 'sprechen_zu', 160, 0, [tr(S['sprechen'], 100, cond_bool('isSpeaking', 'true'), early=True)]) +
          blend + '</StateMachineLayer>')
ms = list(moods)
l3 = []
for i, k in enumerate(ms):
    l3.append(st('m_' + k, 'stimmung_' + k, 160 + 160 * (i % 5), 160 * (i // 5),
                 [tr(S['m_' + o], 300, cond_enum(o), early=True) for o in ms if o != k]))
layer3 = ('<StateMachineLayer name="Stimmung" id="%s"><AnyState x="0" y="-200"/><ExitState x="900" y="-200"/>' % nid() +
          f'<EntryState x="0" y="0">{tr(S["m_ruhig"], 0)}</EntryState>' + ''.join(l3) + '</StateMachineLayer>')
SM = nid()
sm_xml = f'<StateMachine name="Lumi" id="{SM}">' + layer1 + layer2 + layer3 + '</StateMachine>'

STYLE = nid(); AB = nid()
assets_xml = ''.join(f'<ImageAsset file="bilder/{n}.png" name="{n}" id="{i}"/>' for n, i in asset_ids.items() if n != '24_Wange_r')
doc = (f'<Rive version="1" kind="fragment">'
       f'<Artboard defaultStateMachineId="{SM}" styleId="{STYLE}" viewModelId="{VM}" viewModelInstanceId="{VMI}" '
       f'width="{POS["artboard"]["breite"]}" height="{int(POS["artboard"]["hoehe"] + TOP)}" name="Lumi" id="{AB}">'
       f'<LayoutComponentStyle name="Artboard Style" id="{STYLE}"/>' + scene_nodes + sm_xml +
       ''.join(a[1] for a in anims.values()) + '</Artboard>' + assets_xml + vm_xml + '</Rive>')
open(os.path.join(PROJ, 'scene.rml'), 'w').write(doc)
print('ok', len(doc), file=sys.stderr)
