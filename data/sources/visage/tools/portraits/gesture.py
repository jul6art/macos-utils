"""gesture.py <code dir> <mask binary> <pose> <still.png> <clip.mp4> <out dir> <gesture>: a bust's gesture (spec,
§ 8.4), from a clip the video model made out of the pose's still.

The video model keeps the hands and the body, but its face drifts as the expression changes: the app lays the pose's
own face, speaking, over every frame. Writes, into <out dir>:
  <gesture>.mp4    the clip there and back (it ends on its first frame: the pose), each frame over its matte (Vision's
                   person, as mask.swift gives the stills'), one picture twice as high: H.264 has no alpha
  <gesture>.bin    for each frame, where each of its points lies on the pose's still (the body's way, by optical flow:
                   the hologram's points ride on it), half floats, 64 × 53 as the poses' flows, as an offset in the
                   picture's 0...1
  <gesture>.json   the pose, the frames' rate and count (one way), and for each frame the face's place: the affine
                   that takes the frame's 0...1 to the still's, from a similarity (place, size, tilt) between
                   LivePortrait's 203 landmarks on the still and on the frame, smoothed over the frames; the face's
                   oval on the still (centre, 0...1; radii, in the picture's heights; angle, radians, y down)."""
import json, os, subprocess, sys, tempfile
CODE, MASK, STILL, CLIP, OUT = [os.path.abspath(a) for a in sys.argv[1:3] + sys.argv[4:7]]
POSE, NAME = sys.argv[3], sys.argv[7]
sys.path.insert(0, CODE); os.chdir(CODE)
import cv2, numpy as np
from src.config.argument_config import ArgumentConfig
from src.config.crop_config import CropConfig
from src.utils.cropper import Cropper

FLOW = (64, 53)

def partial(cls, d): return cls(**{k: v for k, v in d.items() if hasattr(cls, k)})
cropper = Cropper(crop_cfg=partial(CropConfig, ArgumentConfig().__dict__))
capture = cv2.VideoCapture(CLIP); fps = capture.get(cv2.CAP_PROP_FPS); frames = []
while True:
    ok, frame = capture.read()
    if not ok: break
    frames.append(cv2.cvtColor(frame, cv2.COLOR_BGR2RGB))
H, W = frames[0].shape[:2]
still = cv2.cvtColor(cv2.imread(STILL), cv2.COLOR_BGR2RGB)
assert abs(still.shape[1] / still.shape[0] - W / H) < 0.01, "the clip must be framed as the still"
still = cv2.resize(still, (W, H), interpolation=cv2.INTER_AREA)

def landmarks(image): return cropper.crop_source_image(image, cropper.crop_cfg)["lmk_crop"].astype(np.float32)

# The face: a similarity from the still's landmarks to each frame's, in pixels; the first frame is the still itself.
at_rest = landmarks(still)
moves = [np.array([[1, 0, 0], [0, 1, 0]], np.float64)]
for frame in frames[1:]:
    # A frame whose face cannot be found (a hand over it, a blur) keeps the last one's place.
    try:
        M, _ = cv2.estimateAffinePartial2D(at_rest, landmarks(frame), method=cv2.LMEDS)
    except Exception:
        M = None
    moves.append(M if M is not None else moves[-1])
# Smoothed over the frames, both ways: the landmarks jitter by a pixel from one frame to the next, the face must not.
moves = np.array(moves)
kernel = np.exp(-0.5 * (np.arange(-3, 4) / 1.2) ** 2); kernel /= kernel.sum()
padded = np.concatenate([np.repeat(moves[:1], 3, 0), moves, np.repeat(moves[-1:], 3, 0)])
smooth = np.array([np.tensordot(kernel, padded[n : n + 7], axes=1) for n in range(len(moves))])
smooth[0] = moves[0]
# From the frame's 0...1 to the still's: the similarity in the picture's units, inverted.
units = np.diag([W, H, 1.0])
faces = []
for M in smooth:
    full = np.linalg.inv(units) @ np.vstack([M, [0, 0, 1]]) @ units
    faces.append([round(float(v), 6) for v in np.linalg.inv(full)[:2].ravel()])

# The face's oval on the still: the landmarks' hull, as an ellipse.
(cx, cy), (width, height), angle = cv2.fitEllipse(cv2.convexHull(at_rest))
oval = [cx / W, cy / H, width / 2 / H, height / 2 / H, float(np.radians(angle))]

# The body: where each point of a frame lies on the still, as the frames' optical flow to it.
dis = cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_MEDIUM)
grey = cv2.cvtColor(still, cv2.COLOR_RGB2GRAY)
layers = []
for n, frame in enumerate(frames):
    flow = np.zeros((H, W, 2), np.float32) if n == 0 else dis.calc(cv2.cvtColor(frame, cv2.COLOR_RGB2GRAY), grey, None)
    flow = cv2.resize(flow / np.float32([W, H]), FLOW, interpolation=cv2.INTER_AREA)
    layers.append(flow.astype(np.float16))
os.makedirs(OUT, exist_ok=True)
np.stack(layers).tofile(f"{OUT}/{NAME}.bin")

# Each frame over its matte, there and back.
work = tempfile.mkdtemp(prefix="gesture-")
for n, frame in enumerate(frames):
    cv2.imwrite(f"{work}/c{n:03d}.png", cv2.cvtColor(frame, cv2.COLOR_RGB2BGR))
    subprocess.run([MASK, f"{work}/c{n:03d}.png", f"{work}/m{n:03d}.png"], check=True, capture_output=True)
order = list(range(len(frames))) + list(range(len(frames) - 2, -1, -1))
for k, n in enumerate(order):
    matte = cv2.imread(f"{work}/m{n:03d}.png", cv2.IMREAD_GRAYSCALE)
    stacked = np.vstack([cv2.imread(f"{work}/c{n:03d}.png"), cv2.cvtColor(matte, cv2.COLOR_GRAY2BGR)])
    cv2.imwrite(f"{work}/s{k:03d}.png", stacked)
subprocess.run(["ffmpeg", "-nostdin", "-loglevel", "error", "-y", "-framerate", str(fps), "-i", f"{work}/s%03d.png",
                "-c:v", "libx264", "-crf", "18", "-pix_fmt", "yuv420p", "-colorspace", "bt709", "-color_primaries",
                "bt709", "-color_trc", "bt709", "-color_range", "tv", "-movflags", "+faststart",
                f"{OUT}/{NAME}.mp4"], check=True)

with open(f"{OUT}/{NAME}.json", "w") as f:
    json.dump({"pose": POSE, "fps": fps, "frames": len(frames), "size": [W, H],
               "flowSize": list(FLOW), "oval": [round(v, 5) for v in oval], "faces": faces}, f, indent=1)
print("GESTURE", NAME, len(frames), "frames,", len(order), "there and back")
