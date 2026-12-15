import re, sys, base64, cv2, numpy as np
rml = open(sys.argv[1]).read(); name = sys.argv[2]
m = re.search(r'<Image [^>]*name="%s"[^>]*>(<Mesh triangleIndexBytes="([^"]+)".*?</Mesh>)' % name, rml)
mesh = m.group(1); tb = base64.b64decode(m.group(2))
idx = []; cur = 0; sh = 0
for b in tb:
    cur |= (b & 0x7F) << sh; sh += 7
    if not b & 0x80: idx.append(cur); cur = 0; sh = 0
vs = [(float(a), float(b), float(u), float(v)) for a, b, u, v in re.findall(r'MeshVertex x="([-\d.]+)" y="([-\d.]+)" u="([\d.]+)" v="([\d.]+)"', mesh)]
img = cv2.imread(sys.argv[3], cv2.IMREAD_UNCHANGED); h, w = img.shape[:2]
can = np.full((h, w, 3), 40, np.uint8); al = img[..., 3:] / 255.; can = (can * (1 - al) + img[..., :3] * al).astype(np.uint8)
can = cv2.resize(can, None, fx=2, fy=2)
for i in range(0, len(idx), 3):
    pts = np.array([[vs[j][2] * w * 2, vs[j][3] * h * 2] for j in idx[i:i + 3]], np.int32)
    cv2.polylines(can, [pts], True, (0, 255, 0), 1)
for k, v in enumerate(vs): cv2.circle(can, (int(v[2] * w * 2), int(v[3] * h * 2)), 3, (0, 0, 255), -1)
print(len(vs), len(idx) // 3, max(idx))
cv2.imwrite(sys.argv[4], can)
