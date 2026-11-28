"""enlarge.py <esrgan model> <in> <out> <scale> [sharpness]: Real-ESRGAN, mixed with a plain Lanczos enlargement
(sharpness 0.6: the eyes and hair crisp, the skin keeps its grain instead of turning plastic)."""
import sys, types
import torchvision.transforms.functional as F
sys.modules.setdefault("torchvision.transforms.functional_tensor", types.SimpleNamespace(rgb_to_grayscale=F.rgb_to_grayscale))
import cv2, numpy as np, torch
from basicsr.archs.rrdbnet_arch import RRDBNet
from realesrgan import RealESRGANer
model, src, dst = sys.argv[1:4]; scale = float(sys.argv[4]); k = float(sys.argv[5]) if len(sys.argv) > 5 else 0.6
net = RRDBNet(num_in_ch=3, num_out_ch=3, num_feat=64, num_block=23, num_grow_ch=32, scale=4)
up = RealESRGANer(scale=4, model_path=model, model=net, tile=0, half=False, device=torch.device("mps"))
paths = [(src, dst)] if not src.endswith("/") else [(src + n, dst + n) for n in sorted(__import__("os").listdir(src)) if n.endswith(".png")]
for a, b in paths:
    im = cv2.imread(a); out, _ = up.enhance(im, outscale=scale)
    plain = cv2.resize(im, (out.shape[1], out.shape[0]), interpolation=cv2.INTER_LANCZOS4)
    mix = np.clip(out.astype(np.float32) * k + plain.astype(np.float32) * (1 - k), 0, 255).astype(np.uint8)
    cv2.imwrite(b, mix)
print("ENLARGED", len(paths))
