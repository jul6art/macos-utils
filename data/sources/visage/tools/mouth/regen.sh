#!/bin/sh
# regen.sh <id>...: a face made before, its mouths remade as the key mouths (portrait_lib.py keys), then packaged
# again; the poses and the source are kept.
set -e
V="$(cd "$(dirname "$0")/../.." && pwd)"
LAB=$HOME/.cache/visage-lab; PY=$LAB/venv/bin/python; DIR=$V/tools/portraits
export PYTORCH_ENABLE_MPS_FALLBACK=1
for id in "$@"; do
  t0=$(date +%s)
  WORK=$V/build/portraits/$id; OUT=$V/Resources/Faces/$id
  rm -f $WORK/expr/o?r?.png $WORK/expr4/o?r?.png $WORK/expr/k??.png $WORK/expr4/k??.png
  (cd $LAB/code && $PY $DIR/portrait_lib.py $LAB/code $WORK/source.png $WORK keys 2>&1 | grep -E "^LIBRARY|Error|Traceback")
  rm -rf $WORK/keys && mkdir -p $WORK/keys && mv $WORK/expr/k??.png $WORK/keys/
  $PY $DIR/enlarge.py $LAB/esrgan/RealESRGAN_x4plus.pth $WORK/keys/ $WORK/expr4/ 4 2>&1 | grep -E "^ENLARGED|Error"
  mv $WORK/keys/k??.png $WORK/expr/ && rmdir $WORK/keys
  mkdir -p $OUT && find $OUT -maxdepth 1 -type f -delete   # its bust, in bust/, stays
  $PY $DIR/package.py $WORK $OUT | grep PACKAGE
  $PY $DIR/inside.py $WORK $OUT $LAB/code 2>&1 | grep -E "^INSIDE|Error|Traceback"
  $PY $DIR/hologram.py $WORK $OUT $LAB/depth 2>&1 | grep -E "^HOLOGRAM|Error|Traceback"
  echo "FACE $id $(( $(date +%s) - t0 )) s"
done
