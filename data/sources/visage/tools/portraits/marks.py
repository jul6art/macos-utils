"""marks.py: LivePortrait's 203 landmarks (code/pretrained_weights/liveportrait/landmark.onnx), for the tools that
need a portrait's features' outlines (inside.py, rings.py): an eye 0 to 23, the other 24 to 47, the outer lips 48
to 83, the inner lips 84 to 107 (the upper 84 to 96, the lower 96 to 107 then 84)."""
import json, sys, numpy as np
EYES = (slice(0, 24), slice(24, 48))
OUTER, INNER = slice(48, 84), slice(84, 108)
def runner(work, size, code):
    """The landmarks of a BGR picture of the portrait (`size`: its height, its width), in pixels. The model frames
    the face from Vision's five points on the face at rest (the work's landmarks.json: the eyes, the nose, the
    mouth's corners), then again from its own landmarks: from Vision's alone, they lay 30 pixels too high on the
    lips."""
    sys.path.insert(0, code)
    from src.utils.human_landmark_runner import LandmarkRunner
    model = LandmarkRunner(ckpt_path=f"{code}/pretrained_weights/liveportrait/landmark.onnx", onnx_provider="cpu")
    H, W = size
    face = json.load(open(f"{work}/landmarks.json"))[0]
    def P(name):
        return np.array([[x * W, (1 - y) * H] for x, y in face[name]], np.float32)
    lips = P("outerLips")
    seed = np.stack([P("leftPupil").mean(0), P("rightPupil").mean(0), P("nose").mean(0),
                     lips[lips[:, 0].argmin()], lips[lips[:, 0].argmax()]])
    if seed[0, 0] > seed[1, 0]: seed[[0, 1]] = seed[[1, 0]]
    def landmarks(image):
        rgb = np.ascontiguousarray(image[..., ::-1])
        return model.run(rgb, model.run(rgb, seed))
    return landmarks
