import cv2, numpy as np, glob, os, sys, json
src, dst = sys.argv[1], sys.argv[2]; OY = 200; AW, AH = 941, 1040
os.makedirs(dst, exist_ok=True); info = []
for f in sorted(glob.glob(src + '/[0-2]*.png')):
    l = cv2.imread(f, cv2.IMREAD_UNCHANGED); a = l[..., 3]
    ys, xs = np.where(a > 2); pad = 2
    y0, y1 = max(ys.min() - pad, 0), min(ys.max() + 1 + pad, l.shape[0]); x0, x1 = max(xs.min() - pad, 0), min(xs.max() + 1 + pad, l.shape[1])
    c = l[y0:y1, x0:x1]; name = os.path.basename(f)
    cv2.imwrite(os.path.join(dst, name), c, [cv2.IMWRITE_PNG_COMPRESSION, 9])
    info.append(dict(datei=name, breite=int(x1 - x0), hoehe=int(y1 - y0), x_mitte=round((x0 + x1) / 2, 1), y_mitte=round((y0 + y1) / 2 - OY, 1)))
json.dump(dict(artboard=dict(breite=AW, hoehe=AH), hinweis='Koordinaten = Bildmitte im Artboard (Ursprung oben links, y nach unten)', teile=info), open(os.path.join(dst, '_positionen.json'), 'w'), indent=1, ensure_ascii=False)
for i in info: print(f"| {i['datei']} | {i['breite']}×{i['hoehe']} | {i['x_mitte']} | {i['y_mitte']} |")
