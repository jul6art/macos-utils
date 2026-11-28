"""hologram.py <work dir> <package dir>: what the hologram's points need (spec, § 8.3), from the package's images
and the work's landmarks.
  features.png     half the portrait's size: the lines the points follow. For each pixel, the way to the nearest
                   line, R across and G down, 0.5 + 0.5 × offset / 0.02 of the portrait's width or height (0.02 at
                   most), and B that line's strength, 0 farther than 0.02. The lines are the photograph's own edges
                   where the landmarks put the eyes, the brows, the nose and the lips; the face's contour; its broad
                   shading, weaker; the silhouette; the hair's main strands, weaker still.
  expressions.bin  float16 [expression][h][w][2], in portrait.json's order: for each point of the expression, where
                   it lies on the face at rest (base.jpg), 0...1 of the portrait, y down; the lines move with the
                   mouth and the lids. Its size goes into portrait.json as expressionFlowSize."""
import json, sys, cv2, numpy as np
from scipy import ndimage
from skimage.morphology import skeletonize
WORK, OUT = sys.argv[1:3]
src = cv2.imread(f"{OUT}/base.jpg"); H, W = src.shape[:2]
face = json.load(open(f"{WORK}/landmarks.json"))[0]
matte = cv2.imread(f"{OUT}/matte.png", cv2.IMREAD_GRAYSCALE).astype(np.float32) / 255
gray = cv2.cvtColor(src, cv2.COLOR_BGR2GRAY).astype(np.float32)
def P(name):
    return np.array([[x * W, (1 - y) * H] for x, y in face[name]], np.float32)
eye = float(np.ptp(P("leftEye")[:, 1]))                  # an eye's height, in pixels
unit = float(np.ptp(P("contour")[:, 0]))                 # the face's width
lines = np.zeros((H, W), np.float32)
def zone(points, grow):
    m = np.zeros((H, W), np.uint8)
    cv2.fillConvexPoly(m, cv2.convexHull(points.astype(np.int32)), 1)
    return cv2.dilate(m, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * grow + 1, 2 * grow + 1))) > 0
def edges(sigma, low, high, where, strength, shortest):
    """The picture's edges at the scale `sigma`, in `where`, longer than `shortest` pixels."""
    found = (cv2.Canny(cv2.GaussianBlur(gray, (0, 0), sigma).astype(np.uint8), low, high) > 0) & where
    n, label, stats, _ = cv2.connectedComponentsWithStats(found.astype(np.uint8), connectivity=8)
    long = np.zeros(n, bool); long[1:] = np.maximum(stats[1:, 2], stats[1:, 3]) >= shortest
    np.maximum(lines, long[label] * strength, out=lines)
eyes = zone(P("leftEye"), int(0.9 * eye)) | zone(P("rightEye"), int(0.9 * eye))
brows = zone(P("leftBrow"), int(0.5 * eye)) | zone(P("rightBrow"), int(0.5 * eye))
nose = zone(np.vstack([P("nose"), P("crest")[3:]]), int(0.5 * eye))
lips = zone(P("outerLips"), int(0.5 * eye))
edges(2.4, 25, 60, eyes, 1.0, unit * 0.04)
edges(2.0, 15, 40, brows, 0.9, unit * 0.04)
edges(2.0, 15, 40, nose, 0.8, unit * 0.03)
edges(2.0, 12, 35, lips, 1.0, unit * 0.04)
contour = P("contour")
cv2.polylines(lines, [contour.astype(np.int32)], False, 0.7, 2)
skin = zone(np.vstack([contour, P("leftBrow"), P("rightBrow")]), 0) & ~eyes & ~brows & ~lips & ~nose
edges(5.0, 8, 22, skin, 0.45, unit * 0.08)
person = (matte > 0.5).astype(np.uint8)
silhouette = cv2.morphologyEx(person, cv2.MORPH_GRADIENT, np.ones((3, 3), np.uint8)) > 0
silhouette[:2] = silhouette[-2:] = False; silhouette[:, :2] = silhouette[:, -2:] = False
np.maximum(lines, silhouette * 0.8, out=lines)
hair = (cv2.erode(person, np.ones((9, 9), np.uint8)) > 0) & ~zone(np.vstack([contour, P("leftBrow"), P("rightBrow")]), int(0.3 * eye))
edges(3.5, 20, 50, hair, 0.4, unit * 0.12)
# Edges a few pixels apart (both sides of a lash line, a lid and its crease) make one line, or the points would
# crowd into a band.
merged = cv2.dilate((lines > 0).astype(np.uint8), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)))
lines = np.where(skeletonize(merged > 0), cv2.dilate(lines, np.ones((7, 7), np.uint8)), 0).astype(np.float32)
# Each pixel: the way to the nearest line's pixel, and its strength.
REACH = 0.02
_, (iy, ix) = ndimage.distance_transform_edt(lines == 0, return_indices=True)
dx = (ix - np.arange(W)[None, :]) / W / REACH
dy = (iy - np.arange(H)[:, None]) / H / REACH
strength = np.where((np.abs(dx) > 1) | (np.abs(dy) > 1), 0, lines[iy, ix])
bgr = np.stack([strength, np.clip(dy, -1, 1) * 0.5 + 0.5, np.clip(dx, -1, 1) * 0.5 + 0.5], -1)
half = cv2.resize((bgr * 255 + 0.5).astype(np.uint8), (W // 2, H // 2), interpolation=cv2.INTER_NEAREST)
cv2.imwrite(f"{OUT}/features.png", half, [cv2.IMWRITE_PNG_COMPRESSION, 9])
# The expressions' flows, as the poses' (package.py): from each, at half size, to the face at rest.
index = json.load(open(f"{OUT}/portrait.json"))
x0, y0, w, h = index["patch"]
dis = cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_MEDIUM)
def small(image):
    return cv2.cvtColor(cv2.resize(image, (W // 2, H // 2), interpolation=cv2.INTER_AREA), cv2.COLOR_BGR2GRAY)
fw = 96; fh = int(round(fw * H / W))
# Only the face moves: each expression was enlarged on its own, and the hair's and the background's fine grain
# differ from one to the next, which the flow would take for motion. The face, its jaw's way down included.
moving = zone(np.vstack([contour, P("leftBrow"), P("rightBrow")]), int(0.08 * unit)).astype(np.uint8)
moving = cv2.dilate(moving, np.ones((int(0.12 * unit), 1), np.uint8), anchor=(0, 0))
moving = cv2.resize(cv2.GaussianBlur(moving.astype(np.float32), (0, 0), 0.03 * unit), (fw, fh), interpolation=cv2.INTER_AREA)
flows = np.zeros((len(index["expressions"]), fh, fw, 2), np.float32)
for k, name in enumerate(index["expressions"]):
    expression = src.copy(); expression[y0:y0 + h, x0:x0 + w] = cv2.imread(f"{OUT}/{name}.jpg")
    f = cv2.resize(dis.calc(small(expression), small(src), None), (fw, fh), interpolation=cv2.INTER_AREA)
    flows[k, ..., 0] = f[..., 0] / (W / 2) * moving; flows[k, ..., 1] = f[..., 1] / (H / 2) * moving
flows.astype("<f2").tofile(f"{OUT}/expressions.bin")
index["expressionFlowSize"] = [fw, fh]
json.dump(index, open(f"{OUT}/portrait.json", "w"), indent=1)
print("HOLOGRAM", OUT, int((lines > 0).sum()), "pixels of lines,", len(flows), "expressions' flows")
