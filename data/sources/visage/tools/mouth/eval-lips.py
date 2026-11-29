"""eval-lips.py <out dir> <speaker> <count>: the lips GRID's speaker really opened (203 landmarks, tracked frame by
frame) and the sound, for a few clips: the yardstick on a speaker the network never heard."""
import glob, os, subprocess, sys
OUT, SPK, N = sys.argv[1], sys.argv[2], int(sys.argv[3])
CODE = os.path.expanduser('~/.cache/visage-lab/code'); os.chdir(CODE); sys.path.insert(0, CODE)
import cv2, numpy as np
from src.config.argument_config import ArgumentConfig
from src.config.crop_config import CropConfig
from src.utils.cropper import Cropper
def partial(cls, d): return cls(**{k: v for k, v in d.items() if hasattr(cls, k)})
cropper = Cropper(crop_cfg=partial(CropConfig, ArgumentConfig().__dict__))
os.makedirs(OUT, exist_ok=True)
clips = sorted(glob.glob(os.path.expanduser(f'~/.cache/visage-lab/data/grid/raw/{SPK}/{SPK}/*.mpg')))[::1000 // N][:N]
for path in clips:
    cap = cv2.VideoCapture(path); frames = []
    while True:
        ok, f = cap.read()
        if not ok: break
        frames.append(cv2.cvtColor(f, cv2.COLOR_BGR2RGB))
    crop = cropper.crop_driving_video(frames)
    pcm = subprocess.run(['ffmpeg', '-loglevel', 'error', '-i', path, '-ac', '1', '-ar', '16000', '-f', 's16le', '-'], capture_output=True, check=True).stdout
    np.savez_compressed(f'{OUT}/{os.path.basename(path)[:-4]}.npz', lmk=np.stack(crop['lmk_crop_lst']).astype(np.float16), audio=np.frombuffer(pcm, np.int16))
print('EVAL', len(clips))
