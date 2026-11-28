"""hologram.py <work dir> <package dir> <depth dir>: what the frames and the hologram's points need (spec, § 8.1,
§ 8.3), from the package's images (inside.py's cavity.png among them) and the work's landmarks.
  features.png     half the portrait's size: the lines along which the points dot the features. For each pixel,
                   the way to the nearest line, R across and G down, 0.5 + 0.5 × offset / 0.02 of the portrait's
                   width or height (0.02 at most), and B that line's strength, 0 farther than 0.02. The lines are
                   the photograph's own edges where the landmarks put the eyes (1), the brows (0.9), the nose (0.8)
                   and the lips (1); the face's contour (0.7); its broad shading (0.45); the silhouette (0.8); the
                   hair's main strands (0.4). The app dots those of 0.85 and more: the relief draws the rest.
  expressions.bin  float16 [expression][h][w][2], in portrait.json's order: for each point of the expression, where
                   it lies on the face at rest (base.jpg), 0...1 of the portrait, y down; over the moving face only,
                   portrait.json's expressionFlowBox (x0, y0, x1, y1), at expressionFlowSize.
  relief.png       half the portrait's size: the surface's normal, from Depth Anything V2 Small's depth (in the
                   depth dir: its code in code/, its weights): R across, G up, 0.5 + 0.5 × the normal's; B its part
                   towards the viewer."""
import json, sys, cv2, numpy as np
from scipy import ndimage
from skimage.morphology import skeletonize
WORK, OUT, DEPTH = sys.argv[1:4]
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
# The expressions' flows: from each, at full size, to the face at rest. A frame brings each expression it mixes
# onto one shape before mixing them (spec, § 8.1): smoothed, so that a mouth between two of them is one mouth.
index = json.load(open(f"{OUT}/portrait.json"))
x0, y0, w, h = index["patch"]
dis = cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_MEDIUM)
def grey(image):
    return cv2.cvtColor(image, cv2.COLOR_BGR2GRAY)
# Only the face moves: each expression was enlarged on its own, and the hair's and the background's fine grain
# differ from one to the next, which the flow would take for motion. The face, its jaw's way down included.
moving = zone(np.vstack([contour, P("leftBrow"), P("rightBrow")]), int(0.08 * unit)).astype(np.uint8)
drop = int(0.12 * unit)
moving = cv2.dilate(moving, np.ones((drop, 1), np.uint8), anchor=(0, drop - 1))
moving = cv2.GaussianBlur(moving.astype(np.float32), (0, 0), 0.03 * unit)
# Stored over the moving zone only, a value every STEP pixels.
STEP = 6
ys, xs = np.nonzero(moving > 0.01)
bx0, by0 = max(0, xs.min() - STEP), max(0, ys.min() - STEP)
fw, fh = (min(W, xs.max() + STEP) - bx0) // STEP + 1, (min(H, ys.max() + STEP) - by0) // STEP + 1
bx1, by1 = bx0 + fw * STEP, by0 + fh * STEP
def box(a):
    padded = np.zeros((max(H, by1), max(W, bx1)) + a.shape[2:], a.dtype); padded[:H, :W] = a
    return cv2.resize(padded[by0:by1, bx0:bx1], (fw, fh), interpolation=cv2.INTER_AREA)
moving = box(moving)
# Inside the mouth (inside.py's cavity.png), the flow finds nothing to follow: the teeth have no place on the face
# at rest. It is taken from the lips around, so that the inside goes where they go.
cavity = cv2.imread(f"{OUT}/cavity.png", cv2.IMREAD_GRAYSCALE).astype(np.float32) / 255
cw, ch = cavity.shape[1], cavity.shape[0] // len(index["expressions"])
cx0, cy0 = int(round(index["mouthBox"][0] * W)), int(round(index["mouthBox"][1] * H))
def hollow(f, k):
    inside = np.zeros((H, W), np.float32); inside[cy0:cy0 + ch, cx0:cx0 + cw] = cavity[k * ch:(k + 1) * ch]
    hole = cv2.dilate((inside > 0.3).astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
    if not hole.any():
        return f
    valid = (~hole).astype(np.float32)
    around = cv2.GaussianBlur(f * valid[..., None], (0, 0), 0.05 * unit)
    weight = cv2.GaussianBlur(valid, (0, 0), 0.05 * unit)
    return np.where(hole[..., None], around / np.maximum(weight, 1e-6)[..., None], f)
flows = np.zeros((len(index["expressions"]), fh, fw, 2), np.float32)
for k, name in enumerate(index["expressions"]):
    expression = src.copy(); expression[y0:y0 + h, x0:x0 + w] = cv2.imread(f"{OUT}/{name}.jpg")
    f = box(cv2.GaussianBlur(hollow(dis.calc(grey(expression), grey(src), None), k), (0, 0), 6))
    flows[k, ..., 0] = f[..., 0] / W * moving; flows[k, ..., 1] = f[..., 1] / H * moving
flows.astype("<f2").tofile(f"{OUT}/expressions.bin")
index["expressionFlowSize"] = [int(fw), int(fh)]
index["expressionFlowBox"] = [round(bx0 / W, 5), round(by0 / H, 5), round(bx1 / W, 5), round(by1 / H, 5)]
# The relief (spec, § 8.3): Depth Anything V2 Small's depth of the portrait, as normals, half size: the hologram's
# points light up where the surface turns away, as the 3D heads' did.
sys.path.insert(0, f"{DEPTH}/code")
import torch
from depth_anything_v2.dpt import DepthAnythingV2
model = DepthAnythingV2(encoder="vits", features=64, out_channels=[48, 96, 192, 384])
model.load_state_dict(torch.load(f"{DEPTH}/depth_anything_v2_vits.pth", map_location="cpu", weights_only=True))
model = model.to("mps" if torch.backends.mps.is_available() else "cpu").eval()
with torch.no_grad():
    near = model.infer_image(src, input_size=770).astype(np.float32)
person = matte > 0.5
low, high = np.percentile(near[person], 1), np.percentile(near[person], 99.5)
z = cv2.GaussianBlur(np.clip((near - low) / (high - low), 0, 1.2), (0, 0), 2) * 0.65 * unit
gx = cv2.Sobel(z, cv2.CV_32F, 1, 0, ksize=3) / 8; gy = cv2.Sobel(z, cv2.CV_32F, 0, 1, ksize=3) / 8
normal = np.dstack([-gx, -gy, np.ones_like(z)]); normal /= np.linalg.norm(normal, axis=2, keepdims=True)
bgr = np.dstack([normal[..., 2], -normal[..., 1] * 0.5 + 0.5, normal[..., 0] * 0.5 + 0.5])   # R x, G up, B toward
cv2.imwrite(f"{OUT}/relief.png", cv2.resize((bgr * 255 + 0.5).astype(np.uint8), (W // 2, H // 2), interpolation=cv2.INTER_AREA),
            [cv2.IMWRITE_PNG_COMPRESSION, 9])
json.dump(index, open(f"{OUT}/portrait.json", "w"), indent=1)
print("HOLOGRAM", OUT, int((lines > 0).sum()), "pixels of lines,", len(flows), "expressions' flows", (fw, fh))
