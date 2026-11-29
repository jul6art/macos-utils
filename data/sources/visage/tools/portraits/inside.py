"""inside.py <work dir> <package dir> <LivePortrait code dir>: the mouth's inside (spec, § 8.1), one for the face.

LivePortrait draws each expression's teeth and tongue anew: a row of teeth here, two there, a tongue in a third.
Mixed, even brought onto one shape, they flickered. The frames show one inside instead, the widest open
expression's, as two layers behind the lips: the upper teeth, still with the skull, and the lower teeth and the
tongue, which go down with the jaw. Each expression keeps its lips: where its own inside lies is cut out.

  cavity.png   one layer per expression (portrait.json's order), stacked downwards, each over mouthBox: how much
               of each point is the inside, 0 to 255; LivePortrait's 203 landmarks (code/pretrained_weights/
               liveportrait/landmark.onnx) find the inner lips, GrabCut sets them on the picture's own edges.
  upper.png    over mouthBox: the upper teeth (RGB), and where they hide what lies behind (A): from the top of
               the box down to the line between the upper and the lower teeth, a little lower than halfway.
  lower.jpg    over mouthBox: the lower teeth and the tongue, as the widest open expression shows them.
  portrait.json  mouthBox (x0, y0, x1, y1, 0 to 1 of the portrait), jaw (each expression's lower lip, in
               its middle, below the face at rest's, in the portrait's heights), insideJaw (the widest open expression's),
               tilt (the face's own, in radians, y down: its jaw goes down along it).

A face tilted sideways (a pose leaning on a hand) is measured upright: its pictures are turned about the lips until
the eyes lie level, and its layers are turned back onto the portrait. Under 10°, as every portrait made from a still
(at most 6°), the face is measured as it stands."""
import json, sys, cv2, numpy as np
WORK, OUT, CODE = sys.argv[1:4]
sys.path.insert(0, CODE)
from src.utils.human_landmark_runner import LandmarkRunner
model = LandmarkRunner(ckpt_path=f"{CODE}/pretrained_weights/liveportrait/landmark.onnx", onnx_provider="cpu")
src = cv2.imread(f"{OUT}/base.jpg"); H, W = src.shape[:2]
index = json.load(open(f"{OUT}/portrait.json"))
x0, y0, w, h = index["patch"]
face = json.load(open(f"{WORK}/landmarks.json"))[0]
def P(name):
    return np.array([[x * W, (1 - y) * H] for x, y in face[name]], np.float32)
# Where the model looks: the eyes, the nose, the mouth's corners, found by Vision on the face at rest.
lips = P("outerLips")
seed = np.stack([P("leftPupil").mean(0), P("rightPupil").mean(0), P("nose").mean(0),
                 lips[lips[:, 0].argmin()], lips[lips[:, 0].argmax()]])
if seed[0, 0] > seed[1, 0]: seed[[0, 1]] = seed[[1, 0]]
tilt = float(np.arctan2(seed[1, 1] - seed[0, 1], seed[1, 0] - seed[0, 0]))
upright = abs(np.degrees(tilt)) < 10
if upright: tilt = 0.0
TURN = cv2.getRotationMatrix2D(tuple(float(v) for v in lips.mean(0)), float(np.degrees(tilt)), 1.0)
seed = (seed @ TURN[:, :2].T + TURN[:, 2]).astype(np.float32)
def turn(image):
    return image if upright else cv2.warpAffine(image, TURN, (W, H), flags=cv2.INTER_LINEAR,
                                                borderMode=cv2.BORDER_REPLICATE)
def landmarks(image):
    """Twice: the model frames the face better from its own landmarks than from Vision's five points (30 pixels
    too high on the lips, the first time)."""
    rgb = np.ascontiguousarray(image[..., ::-1])
    return model.run(rgb, model.run(rgb, seed))
# The lower lip's inner edge, in its middle, rides on the lower teeth: the jaw. (The chin's landmarks hardly
# follow LivePortrait's jaw.)
OUTER, INNER, JAW = slice(48, 84), slice(84, 108), slice(101, 104)
def expression(name):
    image = src.copy(); image[y0:y0 + h, x0:x0 + w] = cv2.imread(f"{OUT}/{name}.jpg")
    return turn(image)
names = index["expressions"]
images = [expression(n) for n in names]
marks = [landmarks(i) for i in images]
rest = landmarks(turn(src))
seam = rest[JAW, 1].mean()
# The lids' expressions only lay their eyes: their mouth is the face at rest's. Closed (k00), the lips' seam is
# no inside.
mouths = [n.startswith("k") or n == "smile" for n in names]
shut = [n == "k00" for n in names]
jaw = [float((m[JAW, 1].mean() - seam) / H) if mouth else 0.0 for m, mouth in zip(marks, mouths)]
# The box: every expression's lips, and room around them.
outer = np.vstack([m[OUTER] for m in marks])
width = float(np.ptp(rest[OUTER, 0]))
bx0, by0 = (outer.min(0) - 0.3 * width).astype(int)
bx1, by1 = (outer.max(0) + 0.3 * width).astype(int)
bx0, by0, bx1, by1 = max(bx0, 0), max(by0, 0), min(bx1, W), min(by1, H)
crop = np.s_[by0:by1, bx0:bx1]
def polygon(points):
    m = np.zeros((H, W), np.uint8)
    cv2.fillPoly(m, [np.round(points).astype(np.int32)], 1)
    return m > 0
def disc(r):
    return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))
BAND = max(2, int(0.045 * width))
def cavity(image, m):
    """The inside, 0 to 1: the inner lips' polygon, set on the picture's edges by GrabCut, between the lips seen
    for sure (the outer lips, away from the inner ones) and the inside seen for sure (well within the inner)."""
    inner, lips = polygon(m[INNER]), polygon(m[OUTER])
    opening = float(np.ptp(m[INNER][:, 1])) if inner.any() else 0
    if inner.sum() < BAND * BAND or opening < 2:
        return np.zeros((H, W), np.float32)
    near = cv2.dilate(inner.astype(np.uint8), disc(BAND)) > 0
    core = cv2.erode(inner.astype(np.uint8), disc(BAND // 2)) > 0
    label = np.full((H, W), cv2.GC_BGD, np.uint8)
    label[near] = cv2.GC_PR_BGD
    label[inner] = cv2.GC_PR_FGD
    label[core] = cv2.GC_FGD
    label[~lips & ~near] = cv2.GC_BGD
    sub = label[crop].copy()
    if not (sub == cv2.GC_FGD).any() and not (sub == cv2.GC_PR_FGD).any():
        return np.zeros((H, W), np.float32)
    background, foreground = np.zeros((1, 65)), np.zeros((1, 65))
    cv2.grabCut(np.ascontiguousarray(image[crop]), sub, None, background, foreground, 5, cv2.GC_INIT_WITH_MASK)
    found = ((sub == cv2.GC_FGD) | (sub == cv2.GC_PR_FGD)).astype(np.uint8)
    # Only what touches the inner lips' polygon, and not a speck in a corner; its holes filled (a glint on a
    # tooth is the inside too).
    n, parts, stats, _ = cv2.connectedComponentsWithStats(found)
    keep = np.zeros(n, bool); keep[np.unique(parts[inner[crop]])] = True; keep[0] = False
    keep &= stats[:, cv2.CC_STAT_AREA] >= 0.15 * stats[1:, cv2.CC_STAT_AREA].max(initial=0)
    found = keep[parts].astype(np.uint8)
    filled = found.copy(); flood = np.zeros((found.shape[0] + 2, found.shape[1] + 2), np.uint8)
    cv2.floodFill(filled, flood, (0, 0), 1)
    found = found | (1 - filled)
    out = np.zeros((H, W), np.float32)
    out[crop] = cv2.GaussianBlur(found.astype(np.float32), (0, 0), 0.8)
    return out
masks = [cavity(i, m) if mouth and not closed else np.zeros((H, W), np.float32)
         for i, m, mouth, closed in zip(images, marks, mouths, shut)]
# The inside shown: the widest open key mouth's.
t = max((i for i, n in enumerate(names) if n.startswith("k")), key=lambda i: float(np.ptp(marks[i][INNER][:, 1])))
widest = names[t]
# Its edge, a pixel or two, is still the lips': left out, or it would show as a pale line inside a mouth less open.
inside = cv2.erode((masks[t] > 0.5).astype(np.uint8), disc(2)) > 0
m = marks[t]
upper_lip, lower_lip = m[84:97], np.vstack([m[96:108], m[84:85]])
xs = np.arange(W, dtype=np.float32)
def edge(points):
    order = np.argsort(points[:, 0])
    return np.interp(xs, points[order, 0], points[order, 1])
top, bottom = edge(upper_lip), edge(lower_lip)
split = top + 0.45 * (bottom - top)
rows = np.arange(H, dtype=np.float32)[:, None]
above = rows < split[None, :]
# What the widest open mouth does not show is the mouth's shadow: its darkest tenth. Smeared teeth there showed,
# pale, in the corners of a mouth less open, where the lower teeth come up behind the lips.
image = images[t][crop]
seen = image[inside[crop]].astype(np.float32)
luma = seen @ np.array([0.114, 0.587, 0.299], np.float32)
shadow = np.median(seen[luma <= np.percentile(luma, 10)], axis=0)
def layer(where, upwards):
    """The inside's colours where `where`; a few pixels beyond, the nearest ones; farther, the shadow. The upper
    teeth go on upwards, as they would above an upper lip raised more than the widest open one's."""
    known = (where & inside)[crop]
    if upwards:
        reached = np.maximum.accumulate(known[::-1], axis=0)[::-1]
        known = known | reached
    near = cv2.inpaint(image, (~(where & inside)[crop]).astype(np.uint8), 5, cv2.INPAINT_TELEA).astype(np.float32)
    far = cv2.distanceTransform((~known).astype(np.uint8), cv2.DIST_L2, 5)
    fade = np.clip((far - 2) / 6, 0, 1)[..., None]
    return (near * (1 - fade) + shadow * fade + 0.5).astype(np.uint8)
upper = layer(above, True)
lower = layer(~above, False)
cover = cv2.GaussianBlur(above[crop].astype(np.float32), (0, 0), 0.8)
upper = np.dstack([upper, (cover * 255 + 0.5).astype(np.uint8)])
cavities = [(mask[crop] * 255 + 0.5).astype(np.uint8) for mask in masks]
if not upright:
    # Turned back onto the portrait: the box around the upright one's corners, each of its points read where it
    # lay upright (the teeth and their cover carried on past the edges, the inside not).
    BACK = cv2.invertAffineTransform(TURN)
    corners = np.array([[bx0, by0], [bx1, by0], [bx0, by1], [bx1, by1]], np.float64) @ BACK[:, :2].T + BACK[:, 2]
    nx0, ny0 = np.maximum(np.floor(corners.min(0)), 0).astype(int)
    nx1, ny1 = np.minimum(np.ceil(corners.max(0)), [W, H]).astype(int)
    M = TURN.copy(); M[:, 2] = TURN[:, :2] @ [nx0, ny0] + TURN[:, 2] - [bx0, by0]
    def back(layer, border):
        return cv2.warpAffine(layer, M, (int(nx1 - nx0), int(ny1 - ny0)),
                              flags=cv2.INTER_LINEAR | cv2.WARP_INVERSE_MAP, borderMode=border)
    upper, lower = back(upper, cv2.BORDER_REPLICATE), back(lower, cv2.BORDER_REPLICATE)
    cavities = [back(c, cv2.BORDER_CONSTANT) for c in cavities]
    bx0, by0, bx1, by1 = int(nx0), int(ny0), int(nx1), int(ny1)
cv2.imwrite(f"{OUT}/upper.png", upper, [cv2.IMWRITE_PNG_COMPRESSION, 9])
cv2.imwrite(f"{OUT}/lower.jpg", lower, [cv2.IMWRITE_JPEG_QUALITY, 92])
cv2.imwrite(f"{OUT}/cavity.png", np.vstack(cavities), [cv2.IMWRITE_PNG_COMPRESSION, 9])
index["mouthBox"] = [round(bx0 / W, 5), round(by0 / H, 5), round(bx1 / W, 5), round(by1 / H, 5)]
index["jaw"] = [round(j, 5) for j in jaw]
index["insideJaw"] = round(jaw[t], 5)
index["tilt"] = round(tilt, 5)
json.dump(index, open(f"{OUT}/portrait.json", "w"), indent=1)
print("INSIDE", OUT, widest, (bx1 - bx0, by1 - by0), "jaw", round(min(jaw), 4), "to", round(max(jaw), 4))
