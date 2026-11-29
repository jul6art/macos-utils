"""closelips.py <code dir> <still.png> <out.png>: a bust's still with its lips brought together (spec, § 8.4).

The image editor keeps a smile's teeth even when asked for a closed mouth, and a portrait speaks from its mouth at
rest: with teeth already showing, its inside never matched them. LivePortrait's own lip retargeting (its ratio at 0,
shut) moves the lips alone, its paste mask lays the face back on the whole still; nothing else of the picture moves,
the face stays the same."""
import os, sys
CODE, SRC, OUT = [os.path.abspath(a) for a in sys.argv[1:4]]
sys.path.insert(0, CODE); os.chdir(CODE)
import cv2, torch
from src.config.argument_config import ArgumentConfig
from src.config.inference_config import InferenceConfig
from src.config.crop_config import CropConfig
from src.live_portrait_wrapper import LivePortraitWrapper
from src.utils.cropper import Cropper
from src.utils.crop import prepare_paste_back, paste_back

def partial(cls, d): return cls(**{k: v for k, v in d.items() if hasattr(cls, k)})
args = ArgumentConfig(); inf = partial(InferenceConfig, args.__dict__); crop_cfg = partial(CropConfig, args.__dict__)
wrapper = LivePortraitWrapper(inference_cfg=inf); cropper = Cropper(crop_cfg=crop_cfg)
img = cv2.cvtColor(cv2.imread(SRC), cv2.COLOR_BGR2RGB)
img = img[: img.shape[0] // 2 * 2, : img.shape[1] // 2 * 2]
crop = cropper.crop_source_image(img, cropper.crop_cfg)
I_s = wrapper.prepare_source(crop["img_crop_256x256"])
x_info = wrapper.get_kp_info(I_s); f_s = wrapper.extract_feature_3d(I_s); x_s = wrapper.transform_keypoint(x_info)
mask = prepare_paste_back(inf.mask_crop, crop["M_c2o"], dsize=(img.shape[1], img.shape[0]))
with torch.no_grad():
    x_d = x_s + wrapper.retarget_lip(x_s, wrapper.calc_combined_lip_ratio([[0.0]], crop["lmk_crop"]))
    x_d = wrapper.stitching(x_s, x_d)
    out = wrapper.parse_output(wrapper.warp_decode(f_s, x_s, x_d)["out"])[0]
cv2.imwrite(OUT, cv2.cvtColor(paste_back(out, crop["M_c2o"], img, mask), cv2.COLOR_RGB2BGR))
print("CLOSED", OUT)
