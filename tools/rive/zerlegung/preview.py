import cv2, numpy as np, os, sys, glob
d = sys.argv[1]; outp = sys.argv[2]; mode = sys.argv[3]
L = {os.path.basename(p)[:-4]: cv2.imread(p, cv2.IMREAD_UNCHANGED) for p in glob.glob(d + '/*.png')}
H, W = L['01_Koerper'].shape[:2]
can = np.zeros((H, W, 3), np.float32); can[:] = (38, 16, 11)
def over(name, op=1.0, dx=0, dy=0, add=False):
    l = L[name].astype(np.float32); M = np.float32([[1, 0, dx], [0, 1, dy]]); l = cv2.warpAffine(l, M, (W, H))
    a = l[..., 3:] / 255 * op
    global can
    can = can + l[..., :3] * a if add else can * (1 - a) + l[..., :3] * a
order = {'wach': ['04_Laterne_Lichtschein', '07_Fluegel_links', '08_Fluegel_rechts', '01_Koerper', '03_Laterne_Leuchten', '05_Fuss_links', '06_Fuss_rechts', '09_Kopf', '12_Auge_links', '13_Glanz_links', '14_Auge_rechts', '15_Glanz_rechts', '16_Braue_links', '17_Braue_rechts', '18_Schnabel_oben', '19_Schnabel_unten', '21_Muetze'],
 'schlaf': ['07_Fluegel_links', '08_Fluegel_rechts', '01_Koerper', '02_Laterne_aus', '05_Fuss_links', '06_Fuss_rechts', '09_Kopf', '10_Lid_zu_links', '11_Lid_zu_rechts', '16_Braue_links', '17_Braue_rechts', '18_Schnabel_oben', '19_Schnabel_unten', '21_Muetze'],
 'ohne': ['01_Koerper', '09_Kopf']}[mode]
for n in order:
    if n == '04_Laterne_Lichtschein': over(n, 0.6)
    else: over(n)
cv2.imwrite(outp, np.clip(can, 0, 255).astype(np.uint8)[150:1250])
