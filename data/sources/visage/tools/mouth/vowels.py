"""vowels.py [<visemes.npz> <mouths.npz>]: the four vowels the portraits' mouth is mixed from (PortraitHead.vowels,
spec § 8.1), where they stand among the key mouths' modes. tools/portraits/visemes.py measured them on real faces, as
LivePortrait's lip keypoints move from a speaker's rest; the key mouths are drawn twice as far as GRID's lips moved
(keys.py, DRAWN), so a vowel stands where half of it would have been read. Run again whenever keys.py makes the
key mouths anew, and paste its lines into Portrait.swift."""
import os, sys, numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
VISEMES, MOUTHS = (sys.argv[1:3] if len(sys.argv) > 2 else
                   (f'{HERE}/../portraits/visemes.npz', f'{HERE}/../portraits/mouths.npz'))
sys.path.insert(0, HERE); from mouthlib import LIPS
DRAWN = 2.0
v, m = np.load(VISEMES), np.load(MOUTHS)
for name, key in (('a', 'A'), ('i', 'E'), ('ou', 'OU'), ('o', 'O')):
    lips = v[key].reshape(21, 3)[LIPS].reshape(18) / DRAWN
    coords = lips @ m['modes'].T / float(m['scale'])
    kept = 1 - np.linalg.norm(lips - float(m['scale']) * coords @ m['modes']) / np.linalg.norm(lips)
    print(f'        SIMD8({", ".join(f"{x:.4f}" for x in coords)}, 0, 0),  // {name}: {kept:.0%} of it in the modes')
