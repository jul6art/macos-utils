"""rings.py <work dir> <package dir> <LivePortrait code dir>: the rings of points around the eyes and the mouth
(spec, § 8.3).

The 3D heads' mesh ran in loops around the eyes and the mouth, as the muscles that close them do; its points drew
those loops. Here, around each eye and the mouth: how far each point lies from the feature's edge, and where along
the loop through it, so that the hologram lays its points on loops there, its grid elsewhere.

  rings.bin     float16 [layer][h][w][2], a quarter of the portrait's size over portrait.json's ringsBox (x0, y0,
                x1, y1, 0 to 1 of the portrait), at ringsSize. Layer 0: the way out from the nearest feature's edge
                (negative within), in portrait heights; that edge's length, in portrait heights, negative for an
                eye (no loop within an eye; the lips have theirs, down to the line between them). Layer 1: where
                along its loop the point lies, as the cosine and the sine of a turn (they blend where a sum
                would jump). The edges are LivePortrait's landmarks' (marks.py), rounded: an eye's outline, the
                outer lips'. A loop at a distance d from an edge of length L is L + 2πd long."""
import json, os, sys, cv2, numpy as np
from scipy.interpolate import splev, splprep
from scipy.spatial import cKDTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from marks import EYES, OUTER, runner
WORK, OUT, CODE = sys.argv[1:4]
src = cv2.imread(f"{OUT}/base.jpg"); H, W = src.shape[:2]
marks = runner(WORK, (H, W), CODE)(src).astype(np.float64)
# How far the loops reach, in portrait heights: an eye's to the brow and the cheekbone, the mouth's to the nose and
# the chin. The app ends them a little before.
REACH = {"eye": 0.05, "other eye": 0.05, "lips": 0.065}
OUTLINES = {"eye": marks[EYES[0]], "other eye": marks[EYES[1]], "lips": marks[OUTER]}
def edge(points, samples=720):
    """The feature's edge: its landmarks' hull, rounded by a closed spline, evenly resampled, turning positively.
    Its samples, the way to each along it, how far it has turned there, and its length, in pixels."""
    hull = cv2.convexHull(points.astype(np.float32)).reshape(-1, 2).astype(np.float64)
    closed = np.vstack([hull, hull[:1]])
    tck, _ = splprep([closed[:, 0], closed[:, 1]], s=len(hull) * 2.0, per=1)
    dense = np.array(splev(np.linspace(0, 1, 4000, endpoint=False), tck)).T
    step = np.linalg.norm(np.diff(np.vstack([dense, dense[:1]]), axis=0), axis=1)
    at = np.concatenate([[0], np.cumsum(step)])
    even = np.linspace(0, at[-1], samples, endpoint=False)
    curve = np.stack([np.interp(even, at, np.append(dense[:, k], dense[0, k])) for k in (0, 1)], 1)
    for _ in range(2):
        tangent = np.roll(curve, -1, 0) - np.roll(curve, 1, 0)
        turn = np.unwrap(np.arctan2(tangent[:, 1], tangent[:, 0]))
        if turn[-1] > turn[0]:
            break
        curve = curve[::-1].copy()
    step = np.linalg.norm(np.roll(curve, -1, 0) - curve, axis=1)
    return curve, np.concatenate([[0], np.cumsum(step)[:-1]]), turn - turn[0], float(step.sum())
features = {name: edge(OUTLINES[name]) for name in REACH}
# The box: every feature's edge and its reach, a little beyond.
corners = np.vstack([np.vstack([c.min(0) - (REACH[n] + 0.02) * H, c.max(0) + (REACH[n] + 0.02) * H])
                     for n, (c, *_) in features.items()])
bx0, by0 = np.maximum(np.floor(corners.min(0)), 0).astype(int)
bx1, by1 = np.minimum(np.ceil(corners.max(0)), [W, H]).astype(int)
rw, rh = (bx1 - bx0) // 4, (by1 - by0) // 4
bx1, by1 = bx0 + rw * 4, by0 + rh * 4
gx, gy = np.meshgrid(bx0 + (np.arange(rw) + 0.5) * 4, by0 + (np.arange(rh) + 0.5) * 4)
points = np.stack([gx.ravel(), gy.ravel()], 1)
best = np.full(len(points), np.inf)
way, length, cos, sin = (np.zeros(len(points)) for _ in range(4))
for name, (curve, along, turn, perimeter) in features.items():
    gap, nearest = cKDTree(curve).query(points)
    inside = np.array([cv2.pointPolygonTest(curve.astype(np.float32), (float(x), float(y)), False) > 0
                       for x, y in points])
    d = np.where(inside, -gap, gap)
    # Along the loop through the point: its foot's way along the edge, and as much again as the loop has turned
    # by then, times its distance (a loop's way grows by d for each radian it turns).
    loop = perimeter + 2 * np.pi * d
    turnOfLoop = (along[nearest] + d * turn[nearest]) / np.maximum(loop, 1e-6)
    nearer = d / (REACH[name] * H) < best
    best = np.where(nearer, d / (REACH[name] * H), best)
    way = np.where(nearer, d / H, way)
    length = np.where(nearer, perimeter / H * (-1 if name.endswith("eye") else 1), length)
    cos = np.where(nearer, np.cos(2 * np.pi * turnOfLoop), cos)
    sin = np.where(nearer, np.sin(2 * np.pi * turnOfLoop), sin)
rings = np.stack([np.stack([way, length], 1), np.stack([cos, sin], 1)]).reshape(2, rh, rw, 2)
rings.astype("<f2").tofile(f"{OUT}/rings.bin")
index = json.load(open(f"{OUT}/portrait.json"))
index["ringsBox"] = [round(bx0 / W, 5), round(by0 / H, 5), round(bx1 / W, 5), round(by1 / H, 5)]
index["ringsSize"] = [int(rw), int(rh)]
json.dump(index, open(f"{OUT}/portrait.json", "w"), indent=1)
print("RINGS", OUT, (rw, rh), {n: round(f[3] / H, 3) for n, f in features.items()})
