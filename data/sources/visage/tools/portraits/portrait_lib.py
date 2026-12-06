"""portrait_lib.py <code dir> <source portrait> <work dir> [<expression>...]: LivePortrait's part of a Visage
portrait (make.sh). Writes, for the source (already enlarged):
  expr/<name>.png   the face's 512-pixel crop, frontal, one per expression: the key mouths k00 to k31 (mouths.npz:
                    real speakers' lips, their rest first), the blinks, a smile (LivePortrait's own, as its
                    editor's slider makes it: the corners up, the teeth just showing) and the brows raised (its
                    editor's eyebrow slider)
  pose/<name>.png   the whole portrait turned (closed mouth), one per pose of the grid: their flows give the poses
  crop.json         the crop's affine to the source, the paste mask's file, the grids, the eye ratio
Given expressions' names, it makes those alone (a face made before they were added)."""
import json, os, sys, time
CODE, SRC, WORK = sys.argv[1:4]; ONLY = sys.argv[4:]
MOUTHS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "mouths.npz")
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

# The key mouths, from real speakers (tools/mouth): each, their lips' keypoints against their rest, laid on the
# portrait's lips only.
KEYS = np.load(MOUTHS)
LIPS = [6, 12, 14, 17, 19, 20]
def key(j): return f"k{j:02d}"

# LivePortrait's smile, as its editor's slider moves the keypoints (src/gradio_pipeline.py, update_delta_new_smile).
SMILE = {(20, 1): -0.01, (14, 1): -0.02, (17, 1): 0.0065, (17, 2): 0.003, (13, 1): -0.00275, (16, 1): -0.00275,
         (3, 1): -0.0035, (7, 1): -0.0035}

# LivePortrait's brows, as its editor's slider raises them (src/gradio_pipeline.py, update_delta_new_eyebrow): at 15,
# as high as a question lifts them, the eyes and the forehead left as they are.
BROW = {(1, 1): 0.001, (2, 1): -0.001}
RAISED = 15

@torch.no_grad()
def render(yaw=0.0, pitch=0.0, mouth=None, eye=None, smile=0.0, brow=0.0):
    R_d = get_rotation_matrix(x_info["pitch"] + pitch, x_info["yaw"] + yaw, x_info["roll"])
    exp = x_info["exp"].clone()
    if mouth is not None:
        exp[0, LIPS, :] += torch.from_numpy(KEYS["lips"][mouth].reshape(6, 3)).to(exp.device, exp.dtype)
    for (point, axis), step in SMILE.items():
        exp[0, point, axis] += smile * step
    for (point, axis), step in BROW.items():
        exp[0, point, axis] += brow * step
    x_d = x_info["scale"] * (x_info["kp"] @ R_d + exp) + x_info["t"]
    if eye is not None: x_d = x_d + wrapper.retarget_eye(x_s, wrapper.calc_combined_eye_ratio([[eye]], lmk))
    x_d = wrapper.stitching(x_s, x_d)
    return wrapper.parse_output(wrapper.warp_decode(f_s, x_s, x_d)["out"])[0]

YAW = [-15, -10, -5, 0, 5, 10, 15]; PITCH = [-6, -3, 0, 3, 6]
os.makedirs(f"{WORK}/expr", exist_ok=True); os.makedirs(f"{WORK}/pose", exist_ok=True)
t0 = time.time()
def save(path, rgb): cv2.imwrite(path, cv2.cvtColor(rgb, cv2.COLOR_RGB2BGR))
if ONLY:
    # A face made before: these expressions alone (the key mouths: "keys"), its crop.json brought up to date.
    made = {"smile": lambda: render(smile=0.9), "brow": lambda: render(brow=RAISED)}
    made.update({key(j): (lambda j=j: render(mouth=j)) for j in range(len(KEYS["lips"]))})
    names = [key(j) for j in range(len(KEYS["lips"]))] if ONLY == ["keys"] else ONLY
    for name in names: save(f"{WORK}/expr/{name}.png", made[name]())
    info = json.load(open(f"{WORK}/crop.json"))
    info.pop("open", None); info.pop("round", None); info["keys"] = KEYS["coords"].round(4).tolist()
    json.dump(info, open(f"{WORK}/crop.json", "w"))
    print("LIBRARY", round(time.time() - t0, 1), "s,", len(names), "expressions"); sys.exit(0)
for j in range(len(KEYS["lips"])):
    save(f"{WORK}/expr/{key(j)}.png", render(mouth=j))
save(f"{WORK}/expr/blink.png", render(eye=0.0))
save(f"{WORK}/expr/half.png", render(eye=eye0 * 0.45))
save(f"{WORK}/expr/smile.png", render(smile=0.9))
save(f"{WORK}/expr/brow.png", render(brow=RAISED))
for yi, yaw in enumerate(YAW):
    for pi, pitch in enumerate(PITCH):
        save(f"{WORK}/pose/y{yi}p{pi}.png", paste_back(render(yaw=yaw, pitch=pitch), crop["M_c2o"], img, mask))
np.save(f"{WORK}/paste_mask.npy", mask)
json.dump({"M_c2o": np.asarray(crop["M_c2o"]).tolist(), "size": [img.shape[1], img.shape[0]],
           "keys": KEYS["coords"].round(4).tolist(), "yaw": YAW, "pitch": PITCH, "eye0": eye0, "lip0": lip0},
          open(f"{WORK}/crop.json", "w"))
print("LIBRARY", round(time.time() - t0, 1), "s")
