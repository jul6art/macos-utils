"""train.py <motion dir> <out dir>: a small network from the voice to the lips, trained on GRID.

In: log-mel, 80 bands, 25 ms windows every 10 ms (16 kHz), less the voice's level as the app knows it live
(mouthlib.level), never below a floor per band, then the corpus' mean and spread per band. Out: LivePortrait's six lip keypoints (18 numbers)
against the speaker's rest (the median of the silent frames), every 10 ms. Each output sees 500 ms of the past and
100 ms ahead. Held out: one speaker whole (s20, eval-lips.py), and a tenth of the others' clips."""
import glob, json, math, os, sys, time
import numpy as np, torch, torch.nn as nn
MOTION, OUT = sys.argv[1:3]
os.makedirs(OUT, exist_ok=True)
G = os.path.expanduser('~/.cache/visage-lab/data/grid')
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mouthlib import *
def align(spk, name):
    path = f'{G}/raw/align/alignments/{spk}/{name}.align'
    return [(int(a) / 25000, int(b) / 25000, w) for a, b, w in (l.split() for l in open(path))]

def load(spk):
    clips = []
    for f in sorted(glob.glob(f'{MOTION}/{spk}/*.npz')):
        d = np.load(f); name = os.path.basename(f)[:-4]
        lips = d['exp'][:, LIPS].reshape(len(d['exp']), -1)
        t = np.arange(len(lips)) / 25
        words = align(spk, name)
        quiet = np.array([all(not (a - 0.15 <= x < b + 0.15) for a, b, w in words if w != 'sil') for x in t])
        clips.append(dict(name=name, mel=features(d['audio']), lips=lips, quiet=quiet, speech=spoken(d['audio']),
                          opening=None if 'lmk' not in d else
                          np.linalg.norm(d['lmk'][:, 90].astype(np.float32) - d['lmk'][:, 102].astype(np.float32), axis=1)))
    rest = np.median(np.concatenate([c['lips'][c['quiet']] for c in clips]), axis=0)
    for c in clips:
        target = c['lips'] - rest
        # From 25 frames a second to 100: linear.
        n = len(c['mel']); tt = np.arange(n) / 100; tv = np.arange(len(target)) / 25
        c['target'] = np.stack([np.interp(tt, tv, target[:, k]) for k in range(target.shape[1])], 1).astype(np.float32)
    return clips

speakers = sorted(os.listdir(MOTION))
data = {s: load(s) for s in speakers}
print({s: len(c) for s, c in data.items()}, flush=True)
TEST = 's20'
rng = np.random.default_rng(1)
train, val = [], []
for s, clips in data.items():
    if s == TEST: continue
    for c in clips: (val if rng.random() < 0.1 else train).append(c)
test = data.get(TEST, [])
# A floor per band, the quietest GRID gets (its 1st percentile, against the level): a synthetic voice's silences are
# digital, far below any room's, and the network, which never heard them, kept the mouth open in them.
floor = np.percentile(np.concatenate([c['mel'] for c in train]), 1, axis=0).astype(np.float32)
for c in train + val + test: c['mel'] = np.maximum(c['mel'], floor)
allmel = np.concatenate([c['mel'] for c in train]); mu, sd = allmel.mean(0), allmel.std(0) + 1e-5
ally = np.concatenate([c['target'] for c in train]); ysd = ally.std(0) + 1e-6

def batch(clips, n, T=200):
    xs, ys = [], []
    for _ in range(n):
        c = clips[rng.integers(len(clips))]
        mel = np.pad((c['mel'] - mu) / sd, ((PAST, AHEAD), (0, 0)), mode='edge')
        y = c['target'] / ysd
        start = rng.integers(0, max(1, len(y) - T))
        seg = slice(start, start + T)
        x = mel[start:start + T + PAST + AHEAD]
        # Other voices: the spectrum stretched or squeezed (a longer or shorter vocal tract), up to 15 %.
        alpha = rng.uniform(0.85, 1.15)
        pos = np.clip(np.arange(BANDS) * alpha, 0, BANDS - 1)
        lo = np.floor(pos).astype(int); hi = np.minimum(lo + 1, BANDS - 1); f = (pos - lo).astype(np.float32)
        x = x[:, lo] * (1 - f) + x[:, hi] * f
        x = x + rng.uniform(-0.9, 0.9) / sd  # ±4 dB in log power, in the normalised units
        xs.append(x); ys.append(y[seg])
    m = min(len(y) for y in ys)
    return (torch.from_numpy(np.stack([x[:m + PAST + AHEAD] for x in xs])).permute(0, 2, 1),
            torch.from_numpy(np.stack([y[:m] for y in ys])).permute(0, 2, 1))

def predict(net, c, dev):
    mel = np.pad((c['mel'] - mu) / sd, ((PAST, AHEAD), (0, 0)), mode='edge')
    with torch.no_grad():
        y = net(torch.from_numpy(mel.T[None]).to(dev))[0].T.cpu().numpy()
    return y * ysd

def score(net, clips, dev):
    """Correlation, over all frames, of each lip coordinate, and of the two that follow the opening most."""
    P = np.concatenate([predict(net, c, dev) for c in clips]); Y = np.concatenate([c['target'] for c in clips])
    r = np.array([np.corrcoef(P[:, k], Y[:, k])[0, 1] for k in range(18)])
    return r, np.sqrt(((P - Y) ** 2).mean() / (Y ** 2).mean())

dev = 'mps' if torch.backends.mps.is_available() else 'cpu'
torch.manual_seed(1)
net = Net().to(dev)
opt = torch.optim.AdamW(net.parameters(), lr=2e-3, weight_decay=1e-4)
steps = int(os.environ.get('STEPS', 12000))
sched = torch.optim.lr_scheduler.OneCycleLR(opt, max_lr=2e-3, total_steps=steps)
t0 = time.time()
for step in range(steps):
    x, y = batch(train, 32)
    p, y = net(x.to(dev)), y.to(dev)
    # Where the lips are, and how fast they go there: a mouth that only averages mumbles.
    loss = ((p - y) ** 2).mean() + ((p.diff(dim=2) - y.diff(dim=2)) ** 2).mean() * 4
    opt.zero_grad(); loss.backward(); opt.step(); sched.step()
    if (step + 1) % 1000 == 0:
        rv, ev = score(net, val, dev); rt, et = score(net, test, dev) if test else (np.zeros(18), 0)
        print(f'step {step + 1} loss {loss.item():.3f} val r {np.nanmean(rv):.3f} (kp19y {rv[13]:.2f}) err {ev:.2f} | '
              f'unseen speaker r {np.nanmean(rt):.3f} (kp19y {rt[13]:.2f}) err {et:.2f}  {time.time() - t0:.0f}s', flush=True)
torch.save(net.state_dict(), f'{OUT}/net.pt')
# How the lips open, as a line through the lip keypoints: fitted on the clips with landmarks (eval.py's yardstick).
measured = [c for c in train if c['opening'] is not None]
L = np.concatenate([c['target'][::4][:len(c['opening'])] for c in measured]); O = np.concatenate([c['opening'][:len(c['target'][::4])] for c in measured])
A = np.c_[L, np.ones(len(L))]; coef, *_ = np.linalg.lstsq(A, O, rcond=None)
print('opening from the lips: R² %.3f over %d frames' % (1 - np.var(O - A @ coef) / np.var(O), len(O)))
# The network's movements, brought back to the size of the speakers' (on the held-out clips): its spread per
# coordinate against theirs, at most twice.
P = np.concatenate([predict(net, c, dev) for c in val]); Y = np.concatenate([c['target'] for c in val])
gain = np.clip(Y.std(0) / np.maximum(P.std(0), 1e-6), 1, 2)
print('gain per coordinate', np.round(gain, 2))
# The people's mean mouth as they speak, where adapt() brings every voice's.
speaking = np.concatenate([c['target'][c['speech'][:len(c['target'])]] for c in train]).mean(0)
np.savez(f'{OUT}/norm.npz', mu=mu, sd=sd, ysd=ysd * gain, opening=coef[:-1], gain=gain, floor=floor,
         speaking=speaking)
json.dump(dict(past=PAST, ahead=AHEAD, bands=BANDS, sr=SR, hop=HOP, win=WIN, nfft=NFFT, lips=LIPS, test=TEST,
               params=sum(p.numel() for p in net.parameters())), open(f'{OUT}/net.json', 'w'))
print('saved', sum(p.numel() for p in net.parameters()), 'parameters')
