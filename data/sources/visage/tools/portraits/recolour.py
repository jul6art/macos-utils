"""recolour.py <portrait> <matte> <landmarks.json> <out> <r,g,b>: the hair takes another colour, keeping its
light. The hair: the person (matte), outside the face's landmarks, dark and not skin-coloured, above the chin."""
import json, sys
import numpy as np
from PIL import Image
photo_p, matte_p, marks_p, out_p, colour = sys.argv[1:6]
rgb = np.asarray(Image.open(photo_p).convert("RGB"), dtype=np.float32) / 255
matte = np.asarray(Image.open(matte_p).convert("L").resize(rgb.shape[1::-1]), dtype=np.float32) / 255
H, W = matte.shape; aspect = W / H
face = json.load(open(marks_p))[0]
names = ["contour", "leftEye", "rightEye", "leftBrow", "rightBrow", "nose", "crest", "outerLips", "innerLips"]
lm = np.array([p for n in names for p in face[n]]) * [aspect, 1]        # x scaled: distances are square
chin_y = min(p[1] for p in face["contour"])
gx, gy = np.meshgrid((np.arange(W) + 0.5) / W * aspect, 1 - (np.arange(H) + 0.5) / H)
def hull(points):
    pts = sorted(map(tuple, points)); cross = lambda o, a, b: (a[0]-o[0])*(b[1]-o[1]) - (a[1]-o[1])*(b[0]-o[0])
    lo, hi = [], []
    for p in pts:
        while len(lo) >= 2 and cross(lo[-2], lo[-1], p) <= 0: lo.pop()
        lo.append(p)
    for p in reversed(pts):
        while len(hi) >= 2 and cross(hi[-2], hi[-1], p) <= 0: hi.pop()
        hi.append(p)
    return np.array(lo[:-1] + hi[:-1])
poly = hull(lm); c0 = poly.mean(0); q = np.stack([gx, gy], -1); inside = np.full((H, W), np.inf)
for i in range(len(poly)):
    p0, p1 = poly[i], poly[(i + 1) % len(poly)]; e = p1 - p0; n = np.array([e[1], -e[0]]) / np.linalg.norm(e)
    if n @ (c0 - p0) < 0: n = -n
    inside = np.minimum(inside, (q - p0) @ n)
lum = rgb @ [0.299, 0.587, 0.114]; r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
skin = (r > g * 1.05) & (r > b * 1.1) & (lum > 0.25)
hair = ((matte > 0.2) & (gy > chin_y + 0.02) & ~skin & (inside < -0.01)).astype(np.float32)
for _ in range(2 + W // 400):
    p = np.pad(hair, 1, mode="edge"); hair = (p[:-2, 1:-1] + p[2:, 1:-1] + p[1:-1, :-2] + p[1:-1, 2:] + hair) / 5
shade = np.clip(lum / 0.35, 0, 1.6)[..., None] ** 0.8
coloured = np.clip(np.array([float(v) for v in colour.split(",")]) * shade + 0.15 * np.clip(lum - 0.35, 0, 1)[..., None], 0, 1)
out = rgb * (1 - hair[..., None]) + coloured * hair[..., None]
Image.fromarray((out * 255 + 0.5).astype(np.uint8)).save(out_p)
print("RECOLOURED", out_p)
