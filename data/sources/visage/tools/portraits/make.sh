#!/usr/bin/env bash
#
# Makes a Visage portrait (spec, § 8.1) into Resources/Faces/<id>: a portrait in, a small library out — the
# expressions, frontal and enlarged, and the poses as flows. Only to make a face: the app never needs the models.
#
#   sh tools/portraits/make.sh tools/portraits/sources/nova.png nova
#   sh tools/portraits/make.sh tools/portraits/sources/iris.png iris 0.16,0.38,1.0   # the hair recoloured
#
# Needs, in ${VISAGE_LAB:-~/.cache/visage-lab} (about 1.7 GB, deletable once the faces are made):
#   code/                     LivePortrait (github.com/KwaiVGI/LivePortrait, MIT), its human weights in
#                             code/pretrained_weights (huggingface.co/KlingTeam/LivePortrait: liveportrait/, insightface/);
#                             its 203 landmarks (liveportrait/landmark.onnx) find the inner lips (inside.py) and
#                             the eyes' and the lips' outlines (rings.py)
#   esrgan/RealESRGAN_x4plus.pth   Real-ESRGAN (github.com/xinntao/Real-ESRGAN releases, BSD-3)
#   depth/                    Depth Anything V2 Small (Apache-2.0): its code's depth_anything_v2/ in depth/code
#                             (github.com/DepthAnything/Depth-Anything-V2), its weights depth_anything_v2_vits.pth
#                             (huggingface.co/depth-anything/Depth-Anything-V2-Small)
#   venv/                     Python 3.12 with torch, torchvision, numpy<2, opencv-python, onnxruntime, scipy,
#                             scikit-image, albumentations, imageio, tyro, pykalman, rich, requests, pillow,
#                             realesrgan, basicsr
# The face's name and gender go into Resources/Faces/faces.json by hand.
#
set -euo pipefail

DIR="$(cd "$(dirname "${0}")" && pwd)";
SOURCE="$(cd "$(dirname "${1}")" && pwd)/$(basename "${1}")";
ID="${2}";
COLOUR="${3:-}";
LAB="${VISAGE_LAB:-${HOME}/.cache/visage-lab}";
PY="${LAB}/venv/bin/python";
OUT="${DIR}/../../Resources/Faces/${ID}";
WORK="${DIR}/../../build/portraits/${ID}";
export PYTORCH_ENABLE_MPS_FALLBACK=1;

for need in "${PY}" "${LAB}/code/inference.py" "${LAB}/esrgan/RealESRGAN_x4plus.pth" \
	"${LAB}/depth/depth_anything_v2_vits.pth"; do
	[ -e "${need}" ] || { echo "Missing: ${need} (see this script's header)"; exit 1; };
done;
mkdir -p "${WORK}/expr4" "${WORK}/bin";
swiftc -O "${DIR}/mask.swift" -o "${WORK}/bin/mask" 2>/dev/null;
swiftc -O "${DIR}/landmarks.swift" -o "${WORK}/bin/landmarks" 2>/dev/null;

echo "==> Enlarging ${SOURCE}";
"${PY}" "${DIR}/enlarge.py" "${LAB}/esrgan/RealESRGAN_x4plus.pth" "${SOURCE}" "${WORK}/source.png" 4;
"${WORK}/bin/mask" "${WORK}/source.png" "${WORK}/matte.png";
"${WORK}/bin/landmarks" "${WORK}/source.png" > "${WORK}/landmarks.json";
if [ -n "${COLOUR}" ]; then
	"${PY}" "${DIR}/recolour.py" "${WORK}/source.png" "${WORK}/matte.png" "${WORK}/landmarks.json" \
		"${WORK}/source.png" "${COLOUR}";
fi;
echo "==> Animating (LivePortrait)";
(cd "${LAB}/code" && "${PY}" "${DIR}/portrait_lib.py" "${LAB}/code" "${WORK}/source.png" "${WORK}" 2>&1 \
	| grep -E "^LIBRARY|Error|Traceback");
echo "==> Enlarging the expressions";
"${PY}" "${DIR}/enlarge.py" "${LAB}/esrgan/RealESRGAN_x4plus.pth" "${WORK}/expr/" "${WORK}/expr4/" 4 2>&1 | grep -E "^ENLARGED|Error";
echo "==> Packaging";
rm -rf "${OUT}";
"${PY}" "${DIR}/package.py" "${WORK}" "${OUT}";
"${PY}" "${DIR}/inside.py" "${WORK}" "${OUT}" "${LAB}/code";
"${PY}" "${DIR}/hologram.py" "${WORK}" "${OUT}" "${LAB}/depth";
"${PY}" "${DIR}/rings.py" "${WORK}" "${OUT}" "${LAB}/code";
