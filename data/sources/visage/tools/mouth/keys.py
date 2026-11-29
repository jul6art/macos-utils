"""keys.py <motion dir> <out mouths.npz>: the key mouths of the portraits' library (portrait_lib.py renders them).

The speaking lips (GRID, LivePortrait's six lip keypoints), each speaker against their rest: the median of their
silent frames, as train.py takes it, so that the network's zero and the library's are the same mouth. In the main
modes' space (six of them: 95 % of the movement), each mode at the opening's scale; k-means for K keys, the rest
(all zero) always one of them. A frame of the app mixes the four keys nearest to its mouth (Portrait.keyMouths):
how much of the lips' movement do a few K and widths keep?

Out: coords (K × 6, the keys in the modes, over the scale), lips (K × 18, what each adds to a face's lips), modes,
scale. The keys come rest first, then from the shut mouth to the widest open. k-means pulls its centres inwards,
so the keys are spread by ENLARGE: the widest mouths stay within reach, and a mouth between keys is still mixed
back to where it is, since coordinates and lips grow together.

The lips are drawn DRAWN times as far as GRID's keypoints moved: from GRID's small faces (360 × 288), LivePortrait's
motion reads about half of a mouth's opening. Drawn as read, a key mouth on a portrait opened half as wide as the
speakers' own lips near it (their inner lips' gap over their mouth's width at rest, 0.24 against 0.12); drawn
twice as far, 0.18 to 0.30 against 0.24 to 0.30 (2026-11-29)."""
import glob, os, sys, numpy as np
MOTION, OUT = sys.argv[1:3]
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from mouthlib import LIPS
G = os.path.expanduser('~/.cache/visage-lab/data/grid')
K, M, ENLARGE, DRAWN = int(os.environ.get('K', 32)), 6, 1.25, 2.0
rng = np.random.default_rng(0)

def quiet(spk, name, frames):
    """The frames 150 ms or more from any word (train.py's)."""
    path = f'{G}/raw/align/alignments/{spk}/{name}.align'
    words = [(int(a) / 25000, int(b) / 25000) for a, b, w in (l.split() for l in open(path)) if w != 'sil']
    return np.array([all(not (a - 0.15 <= t < b + 0.15) for a, b in words) for t in np.arange(frames) / 25])

D = []
for spk in sorted(os.listdir(MOTION)):
    E, Q = [], []
    for f in sorted(glob.glob(f'{MOTION}/{spk}/*.npz')):
        lips = np.load(f)['exp'][:, LIPS].reshape(-1, 18)
        E.append(lips); Q.append(lips[quiet(spk, os.path.basename(f)[:-4], len(lips))])
    if E: D.append(np.concatenate(E) - np.median(np.concatenate(Q), 0))
D = np.concatenate(D)
u, s, vt = np.linalg.svd(D - D.mean(0), full_matrices=False)
modes = vt[:M]; scale = float(s[0] / np.sqrt(len(D)))
Z = (D @ modes.T) / scale
# Speech opens the mouth more than it presses it: the opening negative, as the keys' order below takes it.
if np.median(Z[:, 0]) > 0: modes, Z = -modes, -Z
print('frames', len(D), 'modes', M, 'share', round(float((s[:M] ** 2).sum() / (s ** 2).sum()), 3),
      '| mode 0, 5th to 95th percentile:', np.round(np.percentile(Z[:, 0], [5, 95]), 2))

def kmeans(X, k, iters=40):
    C = X[np.random.default_rng(k).choice(len(X), k, replace=False)]   # the same keys, tried first or not
    for _ in range(iters):
        lab = np.argmin(((X[:, None] - C[None]) ** 2).sum(-1), 1)
        C = np.stack([X[lab == j].mean(0) if (lab == j).any() else C[j] for j in range(k)])
    return C

def mix(X, keys, width):
    """Portrait.keyMouths: the four nearest, weighted by their squared distance against the nearest's."""
    d2 = ((X[:, None] - keys[None]) ** 2).sum(-1)
    near = np.argsort(d2, 1)[:, :4]
    d2 = np.take_along_axis(d2, near, 1)
    w = np.exp(-(d2 - d2[:, :1]) / (2 * width ** 2)); w /= w.sum(1, keepdims=True)
    return (keys[near] * w[..., None]).sum(1)

sample = Z[rng.choice(len(Z), 20000, replace=False)]
def kept(keys, width):
    lost = (mix(sample, keys, width) - sample) @ modes
    return 1 - (lost ** 2).sum() / ((sample @ modes) ** 2).sum()
for k in ([] if os.environ.get('QUICK') else (24, 32, 48)):
    keys = np.vstack([np.zeros(M), kmeans(sample, k - 1)]) * ENLARGE
    print(f'K {k}: movement kept ' + ', '.join(f'{kept(keys, w):.3f} (width {w})' for w in (0.15, 0.25, 0.4)))
keys = np.vstack([np.zeros(M), kmeans(sample, K - 1)]) * ENLARGE
keys = np.vstack([keys[:1], keys[1:][np.argsort(-keys[1:, 0])]])
np.savez(OUT, coords=keys.astype(np.float32), lips=((keys @ modes) * scale * DRAWN).astype(np.float32),
         modes=modes.astype(np.float32), scale=np.float32(scale))
print('saved', K, 'keys; mode 0 from', np.round(keys[:, 0].max(), 2), 'to', np.round(keys[:, 0].min(), 2),
      '| movement kept', round(float(kept(keys, 0.25)), 3))
