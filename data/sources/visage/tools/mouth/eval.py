"""eval.py <eval dir> <Visage binary>: on clips of a speaker kept apart (eval-lips.py), the lips' opening as GRID
measured it, against the formant rules' (the voice analysis of `Visage --analyse`, then sim.py); correlation at its
best lag. The yardstick of the portraits' mouth: 0.57 on s20's 50 sentences (2026-11-29)."""
import glob, json, os, subprocess, sys, tempfile, wave, numpy as np
EVAL, APP = sys.argv[1:3]
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from sim import simulate
def best(real, t, sig):
    tr = np.arange(len(real)) / 25
    return max(((lag, np.corrcoef(real, np.interp(tr + lag / 1000, t, sig))[0, 1]) for lag in range(-200, 201, 10)), key=lambda q: q[1])
rows = []
tmp = tempfile.mkdtemp()
for f in sorted(glob.glob(f'{EVAL}/*.npz')):
    d = np.load(f); name = os.path.basename(f)[:-4]
    l = d['lmk'].astype(np.float32); real = np.linalg.norm(l[:, 90] - l[:, 102], axis=1)
    wav = f'{tmp}/{name}.wav'
    with wave.open(wav, 'wb') as h: h.setnchannels(1); h.setsampwidth(2); h.setframerate(16000); h.writeframes(d['audio'].tobytes())
    subprocess.run([APP, '--analyse', wav, f'{tmp}/{name}.json'], capture_output=True)
    sim = simulate(json.load(open(f'{tmp}/{name}.json')), 0.075, smoothing=0.025, close_after=True, close_speed=(0.015, 0.06), jaw_speed=(0.035, 0.05))
    rows.append(best(real, sim[:, 0], sim[:, 4]))
print(f'formant rules: r = {np.nanmean([r for _, r in rows]):.3f}, median lag {np.median([l for l, _ in rows]):+.0f} ms ({len(rows)} clips)')
