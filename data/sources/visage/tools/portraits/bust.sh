#!/usr/bin/env bash
#
# Makes a face's bust (spec, § 8.4) into Resources/Faces/<id>/bust: the same person from the waist up, clothed, in a
# few poses, each a portrait of its own (make.sh's chain, without the enlargement: the still is drawn full size).
# What the person looks like and what each pose does are prompts, in tools/portraits/busts/<id>: person.txt,
# negative.txt, poses.txt. The face's portrait comes first (make.sh): its enlarged still is who the poses draw.
#
#   sh tools/portraits/bust.sh nova
#
# Each step keeps what it made in build/busts/<id>: run again, it makes only what is missing or older than what it
# comes from (delete a still to draw it again). A still takes about 18 minutes, a pose's portrait a few.
#
# Needs, besides make.sh's (its header), in ${VISAGE_LAB:-~/.cache/visage-lab}, deletable once the bust is made:
#   body-venv/   Python 3.12 with mflux 0.24 (github.com/mflux-community/mflux, MIT): Qwen-Image-Edit on MLX
#   hf/          a Hugging Face cache holding Qwen/Qwen-Image-Edit-2511 (Apache-2.0), about 55 GB, run 4-bit
#
set -euo pipefail

DIR="$(cd "$(dirname "${0}")" && pwd)";
ID="${1}";
RECIPE="${DIR}/busts/${ID}";
LAB="${VISAGE_LAB:-${HOME}/.cache/visage-lab}";
PY="${LAB}/venv/bin/python";
BODY="${LAB}/body-venv/bin";
PORTRAIT="${DIR}/../../build/portraits/${ID}/source.png";
WORK="${DIR}/../../build/busts/${ID}";
OUT="${DIR}/../../Resources/Faces/${ID}/bust";
export PYTORCH_ENABLE_MPS_FALLBACK=1;

for need in "${RECIPE}/poses.txt" "${PORTRAIT}" "${PY}" "${BODY}/mflux-generate-qwen-edit" \
	"${LAB}/code/inference.py" "${LAB}/esrgan/RealESRGAN_x4plus.pth" "${LAB}/depth/depth_anything_v2_vits.pth"; do
	[ -e "${need}" ] || { echo "Missing: ${need} (see this script's header)"; exit 1; };
done;
mkdir -p "${WORK}/stills" "${WORK}/bin" "${OUT}";
swiftc -O "${DIR}/mask.swift" -o "${WORK}/bin/mask" 2>/dev/null;
swiftc -O "${DIR}/landmarks.swift" -o "${WORK}/bin/landmarks" 2>/dev/null;

# still <pose> <words>: the person drawn anew by the image editor, from the portrait, in the pose's words.
still() {
	local still="${WORK}/stills/${1}.png";
	[ -f "${still}" ] && return;
	echo "==> Drawing ${1} (Qwen-Image-Edit)";
	HF_HOME="${LAB}/hf" HF_HUB_OFFLINE=1 "${BODY}/mflux-generate-qwen-edit" --model qwen-image-edit-2511 --quantize 4 \
		--image-paths "${PORTRAIT}" --prompt "$(cat "${RECIPE}/person.txt") ${2}" \
		--negative-prompt "$(cat "${RECIPE}/negative.txt")" --guidance 5.0 --width 1152 --height 960 --steps 30 \
		--seed 7 --output "${still}" > "${WORK}/stills/${1}.log" 2>&1 \
		|| { echo "The still failed: ${WORK}/stills/${1}.log"; exit 1; };
}

# pose <pose> <draw> <lips>: the still, its lips shut if asked, made a portrait framed whole.
pose() {
	local still="${WORK}/stills/${1}.png" work="${WORK}/${1}" out="${OUT}/${1}";
	if [ "${3}" = "shut" ]; then
		if [ ! "${WORK}/stills/${1}-shut.png" -nt "${still}" ]; then
			"${PY}" "${DIR}/closelips.py" "${LAB}/code" "${still}" "${WORK}/stills/${1}-shut.png" 2>&1 \
				| grep -E "^CLOSED|Error|Traceback";
		fi;
		still="${WORK}/stills/${1}-shut.png";
	fi;
	[ "${out}/portrait.json" -nt "${still}" ] && return;
	echo "==> Animating ${1} (LivePortrait, the mouths drawn × ${2})";
	mkdir -p "${work}/expr4";
	cp "${still}" "${work}/source.png";
	"${WORK}/bin/mask" "${work}/source.png" "${work}/matte.png";
	"${WORK}/bin/landmarks" "${work}/source.png" > "${work}/landmarks.json";
	(cd "${LAB}/code" && VISAGE_DRAW="${2}" "${PY}" "${DIR}/portrait_lib.py" "${LAB}/code" "${work}/source.png" \
		"${work}" 2>&1 | grep -E "^LIBRARY|Error|Traceback");
	"${PY}" "${DIR}/enlarge.py" "${LAB}/esrgan/RealESRGAN_x4plus.pth" "${work}/expr/" "${work}/expr4/" 4 2>&1 \
		| grep -E "^ENLARGED|Error";
	rm -rf "${out}";
	"${PY}" "${DIR}/package.py" "${work}" "${out}";
	"${PY}" "${DIR}/inside.py" "${work}" "${out}" "${LAB}/code";
	"${PY}" "${DIR}/hologram.py" "${work}" "${out}" "${LAB}/depth";
	# A bust's window frames the whole picture, not the head.
	"${PY}" -c 'import json, sys; p = sys.argv[1]; d = json.load(open(p)); d["frame"] = [0.0, 0.0, 1.0, 1.0]
json.dump(d, open(p, "w"), indent=1)' "${out}/portrait.json";
}

POSES="";
while read -r pose draw lips words; do
	case "${pose}" in "#"*|"") continue;; esac;
	still "${pose}" "${words}";
	pose "${pose}" "${draw}" "${lips}";
	POSES="${POSES} ${pose}";
done < "${RECIPE}/poses.txt";

# bust.json: the poses, in the recipe's order, the first one at rest.
"${PY}" -c 'import json, sys; json.dump({"poses": sys.argv[2:]}, open(sys.argv[1], "w"), indent=1)' \
	"${OUT}/bust.json" ${POSES};
echo "==> ${OUT}";
