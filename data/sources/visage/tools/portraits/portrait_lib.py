"""portrait_lib.py <code dir> <source portrait> <work dir> [<expression>...]: LivePortrait's part of a Visage
portrait (make.sh). Writes, for the source (already enlarged):
  expr/<name>.png   the face's 512-pixel crop, frontal, one per expression: the mouth open x round, made of real
                    mouths' shapes (visemes.npz: from closed to "a", and from "ou" to "o"), the blinks, and a
                    smile (LivePortrait's own, as its editor's slider makes it: the corners up, the teeth just
                    showing)
  pose/<name>.png   the whole portrait turned (closed mouth), one per pose of the grid: their flows give the poses
  crop.json         the crop's affine to the source, the paste mask's file, the grids, the eye ratio
Given expressions' names, it makes those alone (a face made before they were added)."""
import json, os, sys, time
CODE, SRC, WORK = sys.argv[1:4]; ONLY = sys.argv[4:]
VISEMES = os.path.join(os.path.dirname(os.path.abspath(__file__)), "visemes.npz")
sys.path.insert(0, CODE); os.chdir(CODE)
import cv2, numpy as np, torch
from src.config.argument_config import ArgumentConfig
from src.config.inference_config import InferenceConfig
from src.config.crop_config import CropConfig
from src.live_portrait_wrapper import LivePortraitWrapper
from src.utils.cropper import Cropper
from src.utils.camera import get_rotation_matrix
from src.utils.crop import prepare_paste_back, paste_back
from src.utils.retargeting_utils import calc_eye_close_ratio, calc_lip_close_ratio

def partial(cls, d): return cls(**{k: v for k, v in d.items() if hasattr(cls, k)})
args = ArgumentConfig(); inf = partial(InferenceConfig, args.__dict__); crop_cfg = partial(CropConfig, args.__dict__)
wrapper = LivePortraitWrapper(inference_cfg=inf); cropper = Cropper(crop_cfg=crop_cfg)
img = cv2.cvtColor(cv2.imread(SRC), cv2.COLOR_BGR2RGB)
img = img[: img.shape[0] // 2 * 2, : img.shape[1] // 2 * 2]
crop = cropper.crop_source_image(img, cropper.crop_cfg)
I_s = wrapper.prepare_source(crop["img_crop_256x256"]); lmk = crop["lmk_crop"]
x_info = wrapper.get_kp_info(I_s); f_s = wrapper.extract_feature_3d(I_s); x_s = wrapper.transform_keypoint(x_info)
mask = prepare_paste_back(inf.mask_crop, crop["M_c2o"], dsize=(img.shape[1], img.shape[0]))
eye0 = float(calc_eye_close_ratio(lmk[None]).mean()); lip0 = float(calc_lip_close_ratio(lmk[None])[0][0])

# The mouth's shapes, measured on real faces (visemes.py), laid on the lips' keypoints only.
SHAPES = {k: torch.from_numpy(v).reshape(1, 21, 3) for k, v in np.load(VISEMES).items()}
LIPS = [6, 12, 14, 17, 19, 20]

# LivePortrait's smile, as its editor's slider moves the keypoints (src/gradio_pipeline.py, update_delta_new_smile).
SMILE = {(20, 1): -0.01, (14, 1): -0.02, (17, 1): 0.0065, (17, 2): 0.003, (13, 1): -0.00275, (16, 1): -0.00275,
         (3, 1): -0.0035, (7, 1): -0.0035}

@torch.no_grad()
def render(yaw=0.0, pitch=0.0, mouth=None, eye=None, smile=0.0):
    R_d = get_rotation_matrix(x_info["pitch"] + pitch, x_info["yaw"] + yaw, x_info["roll"])
    exp = x_info["exp"].clone()
    for name, weight in (mouth or {}).items():
        if weight: exp[:, LIPS, :] += weight * SHAPES[name].to(exp.device, exp.dtype)[:, LIPS, :]
    for (point, axis), step in SMILE.items():
        exp[0, point, axis] += smile * step
    x_d = x_info["scale"] * (x_info["kp"] @ R_d + exp) + x_info["t"]
    if eye is not None: x_d = x_d + wrapper.retarget_eye(x_s, wrapper.calc_combined_eye_ratio([[eye]], lmk))
    x_d = wrapper.stitching(x_s, x_d)
    return wrapper.parse_output(wrapper.warp_decode(f_s, x_s, x_d)["out"])[0]

def mouth(o, r):
    """Open o (0 closed, 1 a speaking "a"), round r: unrounded, closed to "a", a little "i" in its width; rounded,
    always a small "o" at least (a rounded vowel barely opens the jaw: as "ou" alone, the lips hardly showed it),
    up to a full one, the lips pushed out the more the less it opens."""
    rounded = min(1.0, 0.4 + 1.2 * o)
    return {"A": (1 - r) * o, "E": 0.3 * (1 - r) * min(1.0, o * 3), "OU": 1.3 * r * (1 - rounded), "O": r * rounded}

OPEN = [i / 7 for i in range(8)]; ROUND = [0.0, 0.5, 1.0]
YAW = [-15, -10, -5, 0, 5, 10, 15]; PITCH = [-6, -3, 0, 3, 6]
os.makedirs(f"{WORK}/expr", exist_ok=True); os.makedirs(f"{WORK}/pose", exist_ok=True)
t0 = time.time()
def save(path, rgb): cv2.imwrite(path, cv2.cvtColor(rgb, cv2.COLOR_RGB2BGR))
if ONLY:
    made = {"smile": lambda: render(smile=0.9)}
    for name in ONLY: save(f"{WORK}/expr/{name}.png", made[name]())
    print("LIBRARY", round(time.time() - t0, 1), "s,", ", ".join(ONLY)); sys.exit(0)
for oi, o in enumerate(OPEN):
    for ri, r in enumerate(ROUND):
        save(f"{WORK}/expr/o{oi}r{ri}.png", render(mouth=mouth(o, r)))
save(f"{WORK}/expr/blink.png", render(eye=0.0))
save(f"{WORK}/expr/half.png", render(eye=eye0 * 0.45))
save(f"{WORK}/expr/smile.png", render(smile=0.9))
for yi, yaw in enumerate(YAW):
    for pi, pitch in enumerate(PITCH):
        save(f"{WORK}/pose/y{yi}p{pi}.png", paste_back(render(yaw=yaw, pitch=pitch), crop["M_c2o"], img, mask))
np.save(f"{WORK}/paste_mask.npy", mask)
json.dump({"M_c2o": np.asarray(crop["M_c2o"]).tolist(), "size": [img.shape[1], img.shape[0]], "open": OPEN,
           "round": ROUND, "yaw": YAW, "pitch": PITCH, "eye0": eye0, "lip0": lip0}, open(f"{WORK}/crop.json", "w"))
print("LIBRARY", round(time.time() - t0, 1), "s")
