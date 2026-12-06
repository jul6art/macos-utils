"""sim.py: the opening the formant rules give the portraits (spec, § 7.1), replayed from the voice analysis
(`Visage --analyse`): FaceAnimator's jaw and lips, then the portrait's damping. What eval.py measures."""
import math, numpy as np
FPS = 60; DT = 1 / FPS
def targets(f):
    s = f['sound']; l = math.sqrt(f['loudness']) if f['loudness'] > 0 else 0
    jaw = close = funnel = 0.0
    if s == 'vowel':
        jaw = 0.08 + 0.55 * f['openness'] * l + 0.1 * l; funnel = f['rounding'] * 0.7 * l
    elif s == 'nasal': jaw = 0.06; close = f['bilabial']
    elif s == 'closure': jaw = 0.04; close = f['bilabial']
    elif s == 'fricativeS': jaw = 0.1
    elif s == 'fricativeSh': jaw = 0.12; funnel = 0.55
    elif s == 'fricativeF': jaw = 0.08
    return jaw, close, funnel
def follow(value, target, rise, fall):
    tau = rise if target > value else fall
    return value + (target - value) * (1 - math.exp(-DT / tau))
def damp(val, vel, tg, smoothing):
    omega = 2 / smoothing; x = omega * DT; dec = 1 / (1 + x + 0.48 * x * x + 0.235 * x ** 3)
    ch = val - tg; push = (vel + omega * ch) * DT
    return tg + (ch + push) * dec, (vel - omega * push) * dec
def simulate(frames, lead, jaw_speed=(0.035, 0.08), close_speed=(0.025, 0.06), smoothing=0.045, use_close=False, close_after=False, lips=lambda c: 1 - c,
             open_map=lambda j: min(max((j - 0.09) / 0.6, 0), 1)):
    n = int(len(frames) / 100 * FPS) + FPS // 2
    jaw = close = 0.0; val = vel = 0.0; out = []
    for i in range(n):
        t = i / FPS
        hop = int(math.floor((t + lead) * 100))
        f = frames[hop] if 0 <= hop < len(frames) else None
        j, c, _ = targets(f) if f and f['sound'] != 'silence' else (0, 0, 0)
        jaw = follow(jaw, j, *jaw_speed); close = follow(close, c, *close_speed)
        o = open_map(jaw)
        if use_close and not close_after: o *= (1 - close)
        if smoothing: val, vel = damp(val, vel, o, smoothing)
        else: val = o
        shown = val * lips(close) if close_after else val
        out.append((t, jaw, close, o, shown))
    return np.array(out)
