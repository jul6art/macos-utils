"""package.py <work dir> <package dir>: a Visage portrait (spec, § 8.1) from portrait_lib.py's work.
  base.jpg            the enlarged portrait, frontal, mouth closed
  <expression>.jpg    the face's patch for each expression (open x round, half, blink), pasted at `patch`
  matte.png           the person against the background (Vision): the nights show around them
  flows.bin           float16 [yaw][pitch][h][w][2]: for each pose of the grid, where each point of the turned
                      portrait lies on the frontal one (0...1 of the portrait, y down)
  portrait.json       the grids, the patch, the eyes' band, the head's box, the flows' size, the expressions'
                      names"""
import json, os, sys
import cv2, numpy as np
WORK, OUT = sys.argv[1:3]
os.makedirs(OUT, exist_ok=True)
info = json.load(open(f"{WORK}/crop.json"))
src = cv2.imread(f"{WORK}/source.png"); H, W = src.shape[:2]
mask = np.load(f"{WORK}/paste_mask.npy").astype(np.float32)
if mask.ndim == 2: mask = mask[..., None]
# Only the face moves: the expressions are laid in over the face, its jaw's way down included, and fade out
# around it, so that they hold the face alone (and the package, a third of the portrait).
face = json.load(open(f"{WORK}/landmarks.json"))[0]
def P(name):
    return np.array([[x * W, (1 - y) * H] for x, y in face[name]], np.float32)
contour = P("contour"); unit = float(np.ptp(contour[:, 0]))
moving = np.zeros((H, W), np.uint8)
cv2.fillConvexPoly(moving, cv2.convexHull(np.vstack([contour, P("leftBrow"), P("rightBrow")]).astype(np.int32)), 1)
grow = int(0.08 * unit); moving = cv2.dilate(moving, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * grow + 1,) * 2))
drop = int(0.12 * unit); moving = cv2.dilate(moving, np.ones((drop, 1), np.uint8), anchor=(0, drop - 1))
mask = mask * cv2.GaussianBlur(moving.astype(np.float32), (0, 0), 0.03 * unit)[..., None]
M = np.array(info["M_c2o"], np.float64)[:2]
scale = float(np.linalg.norm(M[:, 0]))                  # a pixel of the model's 512 crop, in the portrait
def paste(expr4):
    """An enlarged 2048 crop, brought to its size in the portrait, then laid in by LivePortrait's own mask."""
    side = max(8, int(round(512 * scale)))
    small = cv2.resize(expr4, (side, side), interpolation=cv2.INTER_AREA)
    m = M.copy(); m[:, :2] *= 512 / side
    warped = cv2.warpAffine(small, m, (W, H), flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
    return (warped * mask + src * (1 - mask)).astype(np.uint8)
ys, xs = np.nonzero(mask[..., 0] > 0.004)
x0, x1 = max(0, xs.min() - 4), min(W, xs.max() + 5); y0, y1 = max(0, ys.min() - 4), min(H, ys.max() + 5)
names = [f"o{i}r{j}" for i in range(len(info["open"])) for j in range(len(info["round"]))] + ["half", "blink", "smile"]
cv2.imwrite(f"{OUT}/base.jpg", paste(cv2.imread(f"{WORK}/expr4/o0r0.png")), [cv2.IMWRITE_JPEG_QUALITY, 92])
for n in names:
    cv2.imwrite(f"{OUT}/{n}.jpg", paste(cv2.imread(f"{WORK}/expr4/{n}.png"))[y0:y1, x0:x1], [cv2.IMWRITE_JPEG_QUALITY, 92])
matte = cv2.imread(f"{WORK}/matte.png", cv2.IMREAD_GRAYSCALE)
cv2.imwrite(f"{OUT}/matte.png", cv2.resize(matte, (W, H), interpolation=cv2.INTER_LINEAR))
# The poses: optical flow from each turned portrait to the frontal one, at half size, kept coarse.
dis = cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_MEDIUM)
gray = lambda im: cv2.cvtColor(cv2.resize(im, (W // 2, H // 2), interpolation=cv2.INTER_AREA), cv2.COLOR_BGR2GRAY)
ny, npch = len(info["yaw"]), len(info["pitch"]); fw = 64; fh = int(round(fw * H / W))
front = gray(cv2.imread(f"{WORK}/pose/y{info['yaw'].index(0)}p{info['pitch'].index(0)}.png"))
flows = np.zeros((ny, npch, fh, fw, 2), np.float32)
for yi in range(ny):
    for pi in range(npch):
        f = cv2.resize(dis.calc(gray(cv2.imread(f"{WORK}/pose/y{yi}p{pi}.png")), front, None), (fw, fh),
                       interpolation=cv2.INTER_AREA)
        flows[yi, pi, ..., 0] = f[..., 0] / (W / 2); flows[yi, pi, ..., 1] = f[..., 1] / (H / 2)
flows.astype("<f2").tofile(f"{OUT}/flows.bin")
# The eyes' band (0...1 of the portrait, y down): where a blink lays the closed lids.
eyes = np.array(face["leftEye"] + face["rightEye"] + face["leftBrow"] + face["rightBrow"])
band = [eyes[:, 0].min() - 0.06, 1 - eyes[:, 1].max() - 0.03, eyes[:, 0].max() + 0.06, 1 - eyes[:, 1].min() + 0.05]
# The head's box, hair included, down to the chin (0...1 of the portrait, y down): the window frames it.
chin = 1 - min(p[1] for p in face["contour"])
person = cv2.resize(matte, (W, H), interpolation=cv2.INTER_LINEAR) > 127
rows = np.arange(H)[:, None] < int(chin * H)
ys, xs = np.nonzero(person & rows)
head = [xs.min() / W, ys.min() / H, (xs.max() + 1) / W, chin]
json.dump({"size": [W, H], "patch": [int(x0), int(y0), int(x1 - x0), int(y1 - y0)], "open": info["open"],
           "round": info["round"], "yaw": info["yaw"], "pitch": info["pitch"], "flowSize": [fw, fh],
           "eyes": [round(float(v), 4) for v in band], "head": [round(float(v), 4) for v in head],
           "expressions": names}, open(f"{OUT}/portrait.json", "w"), indent=1)
total = sum(os.path.getsize(f"{OUT}/{f}") for f in os.listdir(OUT))
print("PACKAGE", OUT, len(os.listdir(OUT)), "files,", round(total / 1e6, 2), "MB")
