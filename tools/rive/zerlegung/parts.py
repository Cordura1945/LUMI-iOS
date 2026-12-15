import cv2, numpy as np, os, sys
src, awake_p, out = sys.argv[1], sys.argv[2], sys.argv[3]
os.makedirs(out, exist_ok=True)
img = cv2.imread(src); H, W = img.shape[:2]
aw = cv2.imread(awake_p)
m = cv2.imread(sys.argv[4], 0); full = np.zeros((H, W), np.uint8); full[:m.shape[0]] = m
b, g, r = [img[..., i].astype(int) for i in range(3)]
mx = np.maximum(np.maximum(r, g), b)
YY, XX = np.mgrid[0:H, 0:W]
# remove dark blue shadow / background remnants
bgish = (mx < 80) & (b >= r)
full[bgish] = 0
n, lab, st, _ = cv2.connectedComponentsWithStats(full)
full = np.where(lab == 1 + np.argmax(st[1:, 4]), 255, 0).astype(np.uint8)
full = cv2.morphologyEx(full, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))

def poly(pts):
    p = np.zeros((H, W), np.uint8); cv2.fillPoly(p, [np.array(pts, np.int32)], 255); return p
def ell(c, ax, ang=0):
    p = np.zeros((H, W), np.uint8); cv2.ellipse(p, c, ax, ang, 0, 360, 255, -1); return p
def fillholes(x):
    ff = x.copy(); mm = np.zeros((H + 2, W + 2), np.uint8); cv2.floodFill(ff, mm, (0, 0), 255); return x | cv2.bitwise_not(ff)
def biggest(x):
    n, lab, st, _ = cv2.connectedComponentsWithStats(x)
    return np.where(lab == 1 + np.argmax(st[1:, 4]), 255, 0).astype(np.uint8) if n > 1 else x

# --- Hat
blue = ((b - r) > 15) & (b > 70) & (full > 0) & (YY < 680)
hat = cv2.morphologyEx(blue.astype(np.uint8) * 255, cv2.MORPH_CLOSE, np.ones((31, 31), np.uint8))
hat = biggest(fillholes(hat)) & full
hat = cv2.morphologyEx(hat, cv2.MORPH_OPEN, np.ones((5, 5), np.uint8))

# --- Wings (inner edge hand-traced, outer edge from silhouette)
wingL = poly([(300, 745), (215, 735), (120, 780), (95, 900), (110, 1040), (180, 1100), (215, 1070),
               (255, 1020), (288, 960), (305, 890), (312, 820)]) & full
wingR = poly([(695, 740), (780, 740), (870, 790), (885, 940), (860, 1070), (800, 1095), (775, 1060),
              (735, 1005), (708, 940), (690, 870), (688, 800)]) & full
# --- Feet
feet = (full > 0) & (YY > 1128) & (((XX > 300) & (XX < 445)) | ((XX > 520) & (XX < 665)))
rf = np.maximum(r, 1)
toe = (g / rf < 0.70) & (b / rf < 0.42) & (mx > 60)
feet = (feet & toe).astype(np.uint8) * 255
feet = cv2.morphologyEx(feet, cv2.MORPH_OPEN, np.ones((5, 5), np.uint8))
feet = cv2.morphologyEx(feet, cv2.MORPH_CLOSE, np.ones((11, 11), np.uint8))
n_, lab_, st_, _ = cv2.connectedComponentsWithStats(feet)
feet = np.isin(lab_, [i for i in range(1, n_) if st_[i, 4] > 400]).astype(np.uint8) * 255
feet = fillholes(feet)
feetL = feet & poly([(0, 0), (482, 0), (482, H), (0, H)]); feetR = feet & ~feetL
# --- Head / body split along neck curve
neck = poly([(0, 0), (W, 0), (W, 735), (800, 735), (700, 760), (600, 785), (500, 795), (400, 785),
             (300, 760), (200, 735), (0, 735)])
head_vis = biggest(full & ~hat & neck & ~wingL & ~wingR)
warm = (((r - b) > 40) & (mx > 110)).astype(np.uint8) * 255
body_vis = full & ~hat & ~neck & ~wingL & ~wingR & ~feet

# --- Face features (in sleep image)
dark = (mx < 110)
lash = np.zeros((H, W), np.uint8)
for (x0, y0, x1, y1) in [(340, 645, 465, 695), (555, 635, 665, 685)]:
    sub = np.zeros((H, W), bool); sub[y0:y1, x0:x1] = True; lash |= ((dark & sub) * 255).astype(np.uint8)
lash = cv2.dilate(lash, np.ones((5, 5), np.uint8))
brown = (r - b > 60) & (mx < 190) & (r < 190)
brows = np.zeros((H, W), np.uint8)
for (x0, y0, x1, y1) in [(350, 535, 420, 575), (575, 520, 645, 555)]:
    sub = np.zeros((H, W), bool); sub[y0:y1, x0:x1] = True; brows |= ((brown & sub) * 255).astype(np.uint8)
brows = biggest_two = brows
brows = cv2.morphologyEx(brows, cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8))
browL = brows & poly([(0, 0), (500, 0), (500, H), (0, H)]); browR = brows & ~browL
orange = (r > 170) & (b < 110) & (r - b > 110)
beak = np.zeros((H, W), np.uint8); sub = np.zeros((H, W), bool); sub[645:725, 462:552] = True
beak = fillholes(biggest(((orange & sub) * 255).astype(np.uint8)))
beak = cv2.morphologyEx(beak, cv2.MORPH_CLOSE, np.ones((9, 9), np.uint8))
beak = fillholes(beak)
beak_core = beak.copy(); beak = cv2.dilate(beak, np.ones((3, 3), np.uint8))

# --- helpers to fill hidden areas: inpaint + re-add feather texture
def texture_fill(base, known, region, patch_box, seed):
    rng = np.random.default_rng(seed)
    hole = (region & ~known).astype(np.uint8)
    hole = (hole > 0).astype(np.uint8) * 255
    work = base.copy()
    filled = cv2.inpaint(work, ((known == 0) * 255).astype(np.uint8), 9, cv2.INPAINT_TELEA)
    filled = cv2.GaussianBlur(filled, (0, 0), 6) * (hole[..., None] > 0) + filled * (hole[..., None] == 0)
    filled = filled.astype(np.uint8)
    x0, y0, x1, y1 = patch_box
    patch = img[y0:y1, x0:x1].astype(np.float32)
    hf = patch - cv2.GaussianBlur(patch, (0, 0), 6)
    ph, pw = hf.shape[:2]
    tex = np.zeros((H, W, 3), np.float32)
    for ty in range(0, H, ph // 2):
        for tx in range(0, W, pw // 2):
            fl = hf if rng.random() < .5 else hf[:, ::-1]
            yy, xx = ty, tx
            h2, w2 = min(ph, H - yy), min(pw, W - xx)
            wgt = np.ones((h2, w2, 1), np.float32)
            tex[yy:yy + h2, xx:xx + w2] = tex[yy:yy + h2, xx:xx + w2] * 0.5 + fl[:h2, :w2] * 0.5 * 1.4
    soft = np.maximum(cv2.GaussianBlur(cv2.dilate(hole, np.ones((7,7),np.uint8)).astype(np.float32) / 255, (0, 0), 3), hole.astype(np.float32)/255)[..., None]
    outimg = filled.astype(np.float32) + tex * soft
    res = base.astype(np.float32) * (1 - soft) + outimg * soft
    return np.clip(res, 0, 255).astype(np.uint8)

def save(name, rgb, alpha, crop_pad=4, feather=1.0):
    a = alpha.astype(np.float32)
    if feather: a = cv2.GaussianBlur(a, (0, 0), feather)
    rgba = np.dstack([rgb, np.clip(a, 0, 255).astype(np.uint8)])
    cv2.imwrite(os.path.join(out, name + '.png'), rgba)

# HEAD full shape (incl. area under hat)
head_shape = (head_vis | (ell((505, 610), (292, 215)) & neck & ~wingL & ~wingR)).astype(np.uint8)
head_shape = fillholes(cv2.morphologyEx(head_shape, cv2.MORPH_CLOSE, np.ones((15, 15), np.uint8)))
facefeat = lash | brows | beak
head_img = texture_fill(img, cv2.erode(head_vis, np.ones((7,7),np.uint8)) & warm & ~cv2.dilate(hat, np.ones((15,15),np.uint8)) & ~facefeat, head_shape | facefeat, (430, 470, 580, 545), 1)
# clean hat-tinted rim inside head
headrgb = head_img

# BODY full shape (incl. under head, wings, feet)
body_shape = body_vis | (ell((495, 945), (330, 225)) & ~neck) | poly([(240, 700), (760, 700), (800, 820), (200, 820)])
body_shape = body_shape | (ell((495, 1080), (250, 75)))
body_shape = fillholes(cv2.morphologyEx(body_shape, cv2.MORPH_CLOSE, np.ones((15, 15), np.uint8)))
body_shape = body_shape & ((YY < 1146) * 255).astype(np.uint8)
body_img = texture_fill(img, cv2.erode(body_vis, np.ones((9,9),np.uint8)) & warm, body_shape, (690, 1000, 760, 1100) if False else (250, 1040, 360, 1120), 2)

lantern = poly([(420, 790), (500, 782), (580, 790), (632, 828), (656, 900), (650, 972), (620, 1032),
                (560, 1075), (500, 1098), (440, 1075), (380, 1030), (350, 970), (344, 900), (366, 830)]) & full
lantern = cv2.erode(lantern, np.ones((9, 9), np.uint8))

save('01_Koerper', body_img, body_shape, feather=1.2)
save('02_Laterne_aus', img, lantern, feather=2)
# lit lantern: warm glow version of lantern
lf = img.astype(np.float32)
gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY).astype(np.float32) / 255
cx, cy = 500, 935
d = np.sqrt(((XX - cx) / 165.) ** 2 + ((YY - cy) / 160.) ** 2)
glow = np.clip(1 - d, 0, 1) ** 0.8
lit = np.zeros_like(lf)
lit[..., 2] = 235 + 20 * glow; lit[..., 1] = 140 + 95 * glow; lit[..., 0] = 35 + 175 * glow ** 2.5
detail = (gray - cv2.GaussianBlur(gray, (0, 0), 8))[..., None]
lit = lit * (0.85 + 0.3 * gray[..., None]) + detail * 60
# keep the ribs darker
ribs = (cv2.GaussianBlur(gray, (0, 0), 1) < cv2.GaussianBlur(gray, (0, 0), 6) - 0.04)[..., None]
rs = cv2.GaussianBlur(ribs[..., 0].astype(np.float32), (0, 0), 1.5)[..., None]
lit = lit * (1 - 0.18 * rs)
save('03_Laterne_Leuchten', np.clip(lit, 0, 255).astype(np.uint8), lantern, feather=2)
# outer glow halo (gold #F5C451)
halo_a = np.clip(1 - np.sqrt(((XX - cx) / 260.) ** 2 + ((YY - cy) / 250.) ** 2), 0, 1) ** 2 * 200
halo = np.zeros((H, W, 3), np.uint8); halo[:] = (0x51, 0xC4, 0xF5)
save('04_Laterne_Lichtschein', halo, halo_a, feather=0)

save('05_Fuss_links', img, feetL, feather=1)
save('06_Fuss_rechts', img, feetR, feather=1)
save('07_Fluegel_links', img, wingL, feather=1.2)
save('08_Fluegel_rechts', img, wingR, feather=1.2)
save('09_Kopf', headrgb, head_shape & ~facefeat | (head_shape & facefeat), feather=1.2)

# closed eyelids (sleeping eyes) cut from sleep image
lidL = ell((400, 638), (62, 52)); lidR = ell((607, 628), (60, 50))
save('10_Lid_zu_links', img, lidL, feather=3)
save('11_Lid_zu_rechts', img, lidR, feather=3)

# open eyes from awake image, transplanted
def eye(c_aw, rad, c_sl, name_eye, name_glint):
    x, y = c_aw; R = rad + 8
    crop = aw[y - R:y + R, x - R:x + R].copy()
    cm = np.zeros(crop.shape[:2], np.uint8); cv2.circle(cm, (R, R), rad + 3, 255, -1)
    cg = cv2.cvtColor(crop, cv2.COLOR_BGR2GRAY)
    glint = ((cg > 215) & (cm > 0) & (cv2.circle(np.zeros_like(cm), (R, R), rad - 8, 255, -1) > 0)).astype(np.uint8) * 255
    glint = cv2.dilate(glint, np.ones((3, 3), np.uint8))
    nog = cv2.inpaint(crop, cv2.dilate(glint, np.ones((5, 5), np.uint8)), 5, cv2.INPAINT_TELEA)
    E = np.zeros((H, W, 3), np.uint8); EA = np.zeros((H, W), np.uint8)
    G = np.zeros((H, W, 3), np.uint8); GA = np.zeros((H, W), np.uint8)
    X0, Y0 = c_sl[0] - R, c_sl[1] - R
    E[Y0:Y0 + 2 * R, X0:X0 + 2 * R] = nog; EA[Y0:Y0 + 2 * R, X0:X0 + 2 * R] = cm
    G[Y0:Y0 + 2 * R, X0:X0 + 2 * R] = 255; GA[Y0:Y0 + 2 * R, X0:X0 + 2 * R] = glint
    save(name_eye, E, EA, feather=1.5); save(name_glint, G, GA, feather=0.8)
eye((565, 497), 55, (400, 640), '12_Auge_links', '13_Glanz_links')
eye((774, 477), 53, (607, 630), '14_Auge_rechts', '15_Glanz_rechts')

save('16_Braue_links', img, browL, feather=0.8)
save('17_Braue_rechts', img, browR, feather=0.8)
# beak split: upper / lower (lower opens for speaking)
split_y = 690
bu = beak & poly([(0, 0), (W, 0), (W, split_y), (0, split_y)])
bl = beak & ~bu
save('18_Schnabel_oben', img, bu, feather=0.8)
save('19_Schnabel_unten', img, bl, feather=0.8)
mouth = np.zeros((H, W, 3), np.uint8); mouth[:] = (40, 30, 70)
save('20_Mund_innen', mouth, ell((507, 692), (22, 10)), feather=1.5)
save('21_Muetze', img, hat, feather=1.2)
save('00_Referenz_komplett', img, full, feather=1.2)
np.save(os.path.join(out, '_masks.npy'), np.stack([head_shape, body_shape]))
print('ok')
