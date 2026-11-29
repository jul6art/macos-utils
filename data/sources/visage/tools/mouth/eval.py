"""eval.py <model dir> <eval dir> <Visage binary>: on clips of a speaker the network never heard (eval-lips.py), the
lips' opening as GRID measured it, against the formant rules' (the voice analysis of `Visage --analyse`, then sim.py)
and the network's (its lips, the opening line of train.py); correlation at each one's best lag."""
import glob, json, os, subprocess, sys, tempfile, wave, numpy as np, torch
MODEL, EVAL, APP = sys.argv[1:4]
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from mouthlib import *; from sim import simulate
net = Net(); net.load_state_dict(torch.load(f'{MODEL}/net.pt', map_location='cpu')); net.eval()
n = np.load(f'{MODEL}/norm.npz'); mu, sd, ysd, w = n['mu'], n['sd'], n['ysd'], n['opening']
def best(real, t, sig):
    tr = np.arange(len(real)) / 25
    return max(((lag, np.corrcoef(real, np.interp(tr + lag / 1000, t, sig))[0, 1]) for lag in range(-200, 201, 10)), key=lambda q: q[1])
today, new = [], []
tmp = tempfile.mkdtemp()
for f in sorted(glob.glob(f'{EVAL}/*.npz')):
    d = np.load(f); name = os.path.basename(f)[:-4]
    l = d['lmk'].astype(np.float32); real = np.linalg.norm(l[:, 90] - l[:, 102], axis=1)
    wav = f'{tmp}/{name}.wav'
    with wave.open(wav, 'wb') as h: h.setnchannels(1); h.setsampwidth(2); h.setframerate(16000); h.writeframes(d['audio'].tobytes())
    subprocess.run([APP, '--analyse', wav, f'{tmp}/{name}.json'], capture_output=True)
    sim = simulate(json.load(open(f'{tmp}/{name}.json')), 0.075, smoothing=0.025, close_after=True, close_speed=(0.015, 0.06), jaw_speed=(0.035, 0.05))
    today.append(best(real, sim[:, 0], sim[:, 4]))
    mel = np.pad((features(d['audio'], n['floor']) - mu) / sd, ((PAST, AHEAD), (0, 0)), mode='edge')
    with torch.no_grad(): lips = net(torch.from_numpy(mel.T[None]))[0].T.numpy() * ysd
    new.append(best(real, np.arange(len(lips)) / 100, lips @ w))
for label, rows in (('formant rules', today), ('the network', new)):
    print(f'{label:14s}: r = {np.nanmean([r for _, r in rows]):.3f}, median lag {np.median([l for l, _ in rows]):+.0f} ms ({len(rows)} clips)')
