"""extract-fast.py <GRID raw dir> <out dir> <speaker>...: as extract.py, LivePortrait's motion per frame and the
sound, but cropped once per clip (its first frame's face): GRID's speakers hardly move. No landmarks."""
import glob, os, subprocess, sys, time
RAW, OUT = sys.argv[1:3]; SPEAKERS = sys.argv[3:]
CODE = os.path.expanduser('~/.cache/visage-lab/code'); os.chdir(CODE); sys.path.insert(0, CODE)
import cv2, numpy as np, torch
from src.config.argument_config import ArgumentConfig
from src.config.inference_config import InferenceConfig
from src.config.crop_config import CropConfig
from src.live_portrait_wrapper import LivePortraitWrapper
from src.utils.cropper import Cropper
from src.utils.crop import parse_bbox_from_landmark, crop_image_by_bbox
def partial(cls, d): return cls(**{k: v for k, v in d.items() if hasattr(cls, k)})
args = ArgumentConfig(); inf = partial(InferenceConfig, args.__dict__); crop_cfg = partial(CropConfig, args.__dict__)
wrapper = LivePortraitWrapper(inference_cfg=inf); cropper = Cropper(crop_cfg=crop_cfg)
for spk in SPEAKERS:
    os.makedirs(f'{OUT}/{spk}', exist_ok=True)
    clips = sorted(glob.glob(f'{RAW}/{spk}/{spk}/*.mpg'))[int(os.environ.get('SHARD', 0))::int(os.environ.get('SHARDS', 1))]
    t0 = time.time(); done = 0
    for path in clips:
        name = os.path.basename(path)[:-4]; dst = f'{OUT}/{spk}/{name}.npz'
        if os.path.exists(dst): continue
        cap = cv2.VideoCapture(path); frames = []
        while True:
            ok, f = cap.read()
            if not ok: break
            frames.append(cv2.cvtColor(f, cv2.COLOR_BGR2RGB))
        if len(frames) < 10: print('SHORT', path); continue
        faces = cropper.face_analysis_wrapper.get(np.ascontiguousarray(frames[0][..., ::-1]), flag_do_landmark_2d_106=True, direction='large-small')
        if not faces: print('NOFACE', path); continue
        lmk = cropper.human_landmark_runner.run(frames[0], faces[0].landmark_2d_106)
        box = parse_bbox_from_landmark(lmk, scale=crop_cfg.scale_crop_driving_video, vx_ratio_crop_driving_video=crop_cfg.vx_ratio_crop_driving_video,
                                       vy_ratio=crop_cfg.vy_ratio_crop_driving_video)['bbox']
        bbox = [box[0, 0], box[0, 1], box[2, 0], box[2, 1]]
        crops = [cv2.resize(crop_image_by_bbox(f, bbox, lmk=lmk, dsize=512, flag_rot=False, borderValue=(0, 0, 0))['img_crop'], (256, 256),
                            interpolation=cv2.INTER_AREA) for f in frames]
        x = torch.from_numpy(np.stack(crops).astype(np.float32) / 255).permute(0, 3, 1, 2).to(wrapper.device)
        info = {k: [] for k in ('exp', 'pitch', 'yaw', 'roll', 'scale', 't')}
        for i in range(0, len(x), 40):
            kp = wrapper.get_kp_info(x[i:i + 40])
            for k in info: info[k].append(kp[k].detach().cpu().numpy())
        info = {k: np.concatenate(v).astype(np.float32) for k, v in info.items()}
        pcm = subprocess.run(['ffmpeg', '-loglevel', 'error', '-i', path, '-ac', '1', '-ar', '16000', '-f', 's16le', '-'],
                             capture_output=True, check=True).stdout
        np.savez_compressed(dst, audio=np.frombuffer(pcm, np.int16), fps=25, **info)
        done += 1
        if done % 100 == 0: print(spk, done, '/', len(clips), round(time.time() - t0), 's', flush=True)
    print('DONE', spk, done, round(time.time() - t0), 's', flush=True)
