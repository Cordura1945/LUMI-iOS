import cv2, numpy as np, glob, os, sys
fs = sorted(glob.glob(sys.argv[1] + '/[0-2]*.png')); tiles = []
for f in fs:
    l = cv2.imread(f, cv2.IMREAD_UNCHANGED); a = l[..., 3]
    ys, xs = np.where(a > 8); y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    c = l[y0:y1, x0:x1].astype(np.float32)
    h, w = c.shape[:2]; s = 220 / max(h, w); c = cv2.resize(c, (max(1, int(w * s)), max(1, int(h * s))))
    t = np.zeros((250, 250, 3), np.float32); t[:] = 200; t[(np.indices((250, 250)).sum(0) // 1) % 2 == 0] = 200
    yy, xx = np.indices((250, 250)); t[((yy // 12 + xx // 12) % 2) == 0] = 160
    h, w = c.shape[:2]; oy, ox = 22, (250 - w) // 2
    al = c[..., 3:] / 255; t[oy:oy + h, ox:ox + w] = t[oy:oy + h, ox:ox + w] * (1 - al) + c[..., :3] * al
    t = t.astype(np.uint8); cv2.putText(t, os.path.basename(f)[:-4], (3, 14), 0, 0.4, (0, 0, 0), 1); tiles.append(t)
while len(tiles) % 6: tiles.append(np.full((250, 250, 3), 255, np.uint8))
rows = [np.hstack(tiles[i:i + 6]) for i in range(0, len(tiles), 6)]
cv2.imwrite(sys.argv[2], np.vstack(rows).astype(np.uint8))
