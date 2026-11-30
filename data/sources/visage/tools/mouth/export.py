"""export.py <model dir> <mouths.npz> <out dir> <probe.json> [<name>]: the network for the app (LipReader.swift), as
<name>.json and <name>.bin: lips (the default), or lips-now for the one trained with VISAGE_LIPS_AHEAD=0.

lips.json: its shape, the voice's level rule, the features' floor and the people's mean mouth (mouthlib.adapt).
lips.bin (float32): the bands' mean and spread, each layer's weights [out][in × kernel] and biases, the head's.
The head gives the key mouths' coordinates directly: the lips it predicts, in the main modes, over the scale.

probe.json, for the app's tests (LipReaderTests.swift): a voice-like sound (probe()) and the mouth this network reads
in it, hop by hop, but for the last hops, which see past the sound's end (silence in the app, the last frame again
here)."""
import base64, json, os, sys, numpy as np, torch
MODEL, MOUTHS, OUT, PROBE = sys.argv[1:5]
NAME = sys.argv[5] if len(sys.argv) > 5 else 'lips'
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from mouthlib import *
# How far the network was trained to hear ahead, from the model itself.
trained = json.load(open(f'{MODEL}/net.json')); PAST, AHEAD = trained['past'], trained['ahead']
state = torch.load(f'{MODEL}/net.pt', map_location='cpu'); n = np.load(f'{MODEL}/norm.npz'); k = np.load(MOUTHS)
# The keys were scaled up with their coordinates (mouths.npz): the network's coordinates are the lips' own.
project = k['modes'] / float(k['scale'])                      # 6 × 18
hw = state['head.weight'][:, :, 0].numpy() * n['ysd'][:, None]   # 18 × channels, in the lips' units
hb = state['head.bias'].numpy() * n['ysd']
head_w = project @ hw; head_b = project @ hb
blobs = [n['mu'], n['sd']]
convs = [key for key in state if key.startswith('body.') and key.endswith('.weight')]
for key in convs:
    blobs += [state[key].numpy().reshape(state[key].shape[0], -1), state[key.replace('weight', 'bias')].numpy()]
blobs += [head_w, head_b]
os.makedirs(OUT, exist_ok=True)
np.concatenate([b.astype('<f4').ravel() for b in blobs]).tofile(f'{OUT}/{NAME}.bin')
json.dump(dict(bands=BANDS, channels=int(state[convs[0]].shape[0]), kernel=5, dilations=[1, 2, 4, 8], past=PAST,
               ahead=AHEAD, outputs=int(head_w.shape[0]),
               level=dict(start=LEVEL0, gate=GATE, rise=RISE, fall=FALL), floor=[float(v) for v in n['floor']],
               voice=dict(mean=[float(v) for v in project @ n['speaking']], time=VOICE)),
          open(f'{OUT}/{NAME}.json', 'w'), indent=1)
print('EXPORTED', os.path.getsize(f'{OUT}/{NAME}.bin'), 'bytes', head_w.shape)

def probe(seconds=1.2):
    """A 120 Hz buzz whose harmonics follow moving formants, a hiss, a silence: a sound anyone can make again."""
    t = np.arange(int(seconds * SR)) / SR
    f1 = 550 + 250 * np.sin(2 * np.pi * 1.7 * t); f2 = 1600 + 600 * np.sin(2 * np.pi * 1.1 * t + 1)
    # The glottis' slope (a harmonic's strength falls as its rank), then the resonances.
    buzz = sum(np.sin(2 * np.pi * 120 * h * t) / h * (0.2 + 4 * np.exp(-((120 * h - f1) / 160) ** 2)
                                                      + 3 * np.exp(-((120 * h - f2) / 220) ** 2)
                                                      + 2 * np.exp(-((120 * h - 2600) / 300) ** 2)) for h in range(1, 60))
    hiss = np.random.default_rng(7).standard_normal(len(t)) * 0.05
    x = np.where(t < 0.6, buzz * 0.08, np.where(t < 0.75, hiss, np.where(t < 0.9, 0, buzz * 0.05)))
    return np.round(x * 32767).astype('<i2')

pcm = probe()
mel = np.pad((features(pcm, n['floor']) - n['mu']) / n['sd'], ((PAST, AHEAD), (0, 0)), mode='edge')
net = Net(); net.load_state_dict(state); net.eval()
with torch.no_grad(): lips = net(torch.from_numpy(mel.T[None]))[0].T.numpy() * n['ysd']
mouth = adapt(lips @ project.T, spoken(pcm), project @ n['speaking'])[:len(lips) - AHEAD]
json.dump(dict(rate=SR, samples=base64.b64encode(pcm.tobytes()).decode(), mouth=np.round(mouth, 5).tolist()),
          open(PROBE, 'w'))
print('PROBE', len(pcm), 'samples', len(mouth), 'hops')
