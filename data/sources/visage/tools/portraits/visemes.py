"""visemes.py <code dir> <landmarks tool> <out.npz>: the mouth's shapes for speaking, measured on real faces.
LivePortrait has no control for an "o": its lip ratio opens the mouth, its pursing only narrows it. Its example
driving clips (assets/examples/driving) are people speaking: for each frame, Vision measures the mouth (its width
and its opening, by the eyes' distance) and the model reads the expression (its 21 implicit keypoints). Per clip,
the closed frames give the rest; the shapes are the mean deformation, from that rest, of the frames that show
them best:
  A    open, not narrowed (each clip's widest speaking "a", not a scream)
  O    open and the narrowest: a round "o"
  OU   barely open and the narrowest: "ou", the lips pushed out
  E    barely open and the widest: "i", "é"
Only their lips count (keypoints 6, 12, 14, 17, 19, 20, the model's own): tools/mouth/vowels.py brings them
among the key mouths, which the portraits' mouth is mixed from (PortraitHead.vowels).
Measured on 2026-11-28; the portraits drew them as a grid of mouths until 2026-11-29."""
import glob, json, os, subprocess, sys, tempfile
CODE, LANDMARKS, OUT = sys.argv[1:4]
sys.path.insert(0, CODE); os.chdir(CODE)
import cv2, numpy as np, torch
from src.config.argument_config import ArgumentConfig
from src.config.inference_config import InferenceConfig
from src.live_portrait_wrapper import LivePortraitWrapper

CLIPS = ["d0", "d3", "d6", "d9", "d10", "d11", "d12", "d13", "d14", "d18", "d19", "d20"]
work = tempfile.mkdtemp()
for clip in CLIPS:
    subprocess.run(["ffmpeg", "-loglevel", "error", "-i", f"assets/examples/driving/{clip}.mp4", "-vf", "fps=12",
                    f"{work}/{clip}-%04d.png"], check=True)
frames = sorted(os.path.basename(p) for p in glob.glob(f"{work}/*.png"))
marks = json.loads(subprocess.run([LANDMARKS] + [f"{work}/{f}" for f in frames], capture_output=True, check=True).stdout)
marks = {os.path.basename(m["path"]): m for m in marks if m.get("found")}
def partial(cls, d): return cls(**{k: v for k, v in d.items() if hasattr(cls, k)})
wrapper = LivePortraitWrapper(inference_cfg=partial(InferenceConfig, ArgumentConfig().__dict__))
names, exp, width, opening = [], [], [], []
for name in frames:
    if name not in marks: continue
    m = marks[name]
    iod = np.linalg.norm(np.array(m["leftPupil"][0]) - np.array(m["rightPupil"][0]))
    outer, inner = np.array(m["outerLips"]), np.array(m["innerLips"])
    image = cv2.cvtColor(cv2.imread(f"{work}/{name}"), cv2.COLOR_BGR2RGB)
    with torch.no_grad():
        info = wrapper.get_kp_info(wrapper.prepare_source(cv2.resize(image, (256, 256))))
    names.append(name); exp.append(info["exp"].cpu().numpy().reshape(21, 3))
    width.append((outer[:, 0].max() - outer[:, 0].min()) / iod); opening.append((inner[:, 1].max() - inner[:, 1].min()) / iod)
exp, width, opening = np.array(exp), np.array(width), np.array(opening)
clip = np.array([n.split("-")[0] for n in names])
rest, closed_width = {}, {}
for c in np.unique(clip):
    idx = np.nonzero(clip == c)[0]; closed = idx[opening[idx] <= np.percentile(opening[idx], 15)]
    rest[c] = exp[closed].mean(0); closed_width[c] = np.median(width[closed])
narrow = np.array([width[i] / closed_width[clip[i]] for i in range(len(names))])
def shape(chosen): return np.mean([exp[i] - rest[clip[i]] for i in chosen], axis=0).astype(np.float32)
a = []
for c in np.unique(clip):
    idx = np.nonzero((clip == c) & (narrow >= 0.95) & (opening >= 0.3) & (opening <= 0.55))[0]
    if len(idx): a.append(idx[np.argmax(opening[idx])])
# The rounded shapes, from the clip that shows them clearly (d6); the others' narrowest are grimaces.
o = [i for i in np.argsort(narrow) if 0.22 <= opening[i] <= 0.6 and clip[i] == "d6"][:6]
ou = [i for i in np.argsort(narrow) if opening[i] < 0.13 and clip[i] == "d6"][:3]
e = [i for i in np.argsort(-narrow) if 0.04 < opening[i] < 0.2][:6]
np.savez(OUT, A=shape(a), O=shape(o), OU=shape(ou), E=shape(e))
print("VISEMES", {k: len(v) for k, v in (("A", a), ("O", o), ("OU", ou), ("E", e))}, "from", len(names), "frames")
