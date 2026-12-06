"""mouthlib.py: what the scripts of tools/mouth share: the lips' keypoints, the voice's level, its quiet frames."""
import os, numpy as np
LIPS = [6, 12, 14, 17, 19, 20]
SR, HOP, WIN, NFFT, BANDS = 16000, 160, 400, 512, 80

def mel_bank():
    hz = lambda m: 700 * (10 ** (m / 2595) - 1); mel = lambda f: 2595 * np.log10(1 + f / 700)
    edges = hz(np.linspace(mel(50), mel(7600), BANDS + 2)); bins = np.fft.rfftfreq(NFFT, 1 / SR)
    bank = np.zeros((BANDS, len(bins)), np.float32)
    for b in range(BANDS):
        lo, mid, hi = edges[b:b + 3]
        bank[b] = np.clip(np.minimum((bins - lo) / (mid - lo), (hi - bins) / (hi - mid)), 0, None)
    return bank
BANK = mel_bank(); WINDOW = np.hanning(WIN + 1)[:-1].astype(np.float32)

# The voice's level, as the app could know it live: a level that rises with the
# loud frames in RISE seconds and falls in FALL, frames more than GATE below it (silence) leaving it be, from LEVEL0,
# a voice's usual level. In nats of the power over the window's energy and the transform's length, which no sample
# rate changes: GRID's and the system voices' sentences sit between -13.5 and -10.5.
LEVEL0, GATE, RISE, FALL = -12.0, 6.0, 0.2, 3.0

def level(energy):
    """Each frame's level, from the frames up to it."""
    rise, fall = 1 - np.exp(-HOP / SR / RISE), 1 - np.exp(-HOP / SR / FALL)
    out = np.empty(len(energy), np.float32); value = LEVEL0
    for i, e in enumerate(energy):
        if e > value - GATE: value += (rise if e > value else fall) * (e - value)
        out[i] = value
    return out

def energy(pcm):
    """Each frame's mean log-mel, as features() and the level take it."""
    x = pcm.astype(np.float32) / 32768
    n = 1 + max(0, (len(x) - WIN) // HOP)
    frames = np.lib.stride_tricks.sliding_window_view(np.pad(x, (0, WIN)), WIN)[::HOP][:n] * WINDOW
    return np.log(np.abs(np.fft.rfft(frames, NFFT)) ** 2 / ((WINDOW ** 2).sum() * NFFT) @ BANK.T + 1e-12).mean(1)

def quiet(align, pcm, frames):
    """Which of a clip's `frames` (25 a second) lie 150 ms or more from any word: from GRID's alignment, when it
    is the clip's (s11's and s20's name other sentences), or else from the voice itself, its frames over the
    level's gate."""
    t = np.arange(frames) / 25
    if os.path.exists(align):
        words = [(int(a) / 25000, int(b) / 25000) for a, b, w in (l.split() for l in open(align)) if w != 'sil']
        return np.array([all(not (a - 0.15 <= x < b + 0.15) for a, b in words) for x in t])
    e = energy(pcm); spoken = np.nonzero(e > level(e) - GATE)[0] * HOP / SR
    return np.array([not len(spoken) or np.abs(spoken - x).min() >= 0.15 for x in t])
