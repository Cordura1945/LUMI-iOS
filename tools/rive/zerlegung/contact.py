import sys, cv2, numpy as np, os
fs = sys.argv[2:]; out = sys.argv[1]; tiles = []
for f in fs:
    im = cv2.imread(f); im = cv2.resize(im, (376, 416))
    cv2.putText(im, os.path.basename(f)[:-4], (8, 24), 0, 0.7, (80, 220, 255), 2); tiles.append(im)
while len(tiles) % 4: tiles.append(np.zeros_like(tiles[0]))
rows = [np.hstack(tiles[i:i + 4]) for i in range(0, len(tiles), 4)]
cv2.imwrite(out, np.vstack(rows))
