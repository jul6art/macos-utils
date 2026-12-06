#!/usr/bin/env bash
#
# Makes a face's bust (spec, § 8.4) into Resources/Faces/<id>/bust: the same person from the waist up, clothed, in a
# few poses, each a portrait of its own (make.sh's chain, without the enlargement: the still is drawn full size),
# and gestures, each a clip that leaves its pose and comes back to it (gesture.py). What the person looks like, what
# each pose and each gesture does, are prompts, in tools/portraits/busts/<id>: person.txt, negative.txt, poses.txt,
# gestures.txt. The face's portrait comes first (make.sh): its enlarged still is who the poses draw.
#
#   sh tools/portraits/bust.sh nova
#   sh tools/portraits/bust.sh nova poses   # the stills and the poses only: to look at them before filming
#
# Each step keeps what it made in build/busts/<id>: run again, it makes only what is missing or older than what it
# comes from (delete a still or a clip to draw it again). A still takes about 18 minutes, a pose's portrait a few,
# a clip about 6.
#
# Needs, besides make.sh's (its header), in ${VISAGE_LAB:-~/.cache/visage-lab}, only to draw a still or film a clip:
# deletable once the bust is made (its poses can still be made again from their stills, a clip's face laid again).
#   body-venv/   Python 3.12 with mflux 0.24 (github.com/mflux-community/mflux, MIT): Qwen-Image-Edit on MLX
#                and mlx-video (github.com/Blaizzy/mlx-video, MIT): Wan2.2 on MLX
#   hf/          a Hugging Face cache holding Qwen/Qwen-Image-Edit-2511 (Apache-2.0), about 55 GB, run 4-bit, and
#                Wan-AI/Wan2.2-TI2V-5B (Apache-2.0), about 30 GB
#   models/wan22-ti2v-5b-q8   Wan2.2 converted for MLX, in 8 bits: python -m mlx_video.models.wan_2.convert
#                --checkpoint-dir <its snapshot> --output-dir models/wan22-ti2v-5b-bf16, then again with
#                --quantize-only --bits 8 into models/wan22-ti2v-5b-q8 (about 18 GB; 39 GB of memory while it runs)
#
set -euo pipefail

DIR="$(cd "$(dirname "${0}")" && pwd)";
ID="${1}";
STAGE="${2:-all}";
RECIPE="${DIR}/busts/${ID}";
LAB="${VISAGE_LAB:-${HOME}/.cache/visage-lab}";
PY="${LAB}/venv/bin/python";
BODY="${LAB}/body-venv/bin";
PORTRAIT="${DIR}/../../build/portraits/${ID}/source.png";
WORK="${DIR}/../../build/busts/${ID}";
OUT="${DIR}/../../Resources/Faces/${ID}/bust";
export PYTORCH_ENABLE_MPS_FALLBACK=1;

for need in "${RECIPE}/poses.txt" "${PORTRAIT}" "${PY}" "${LAB}/code/inference.py" \
	"${LAB}/esrgan/RealESRGAN_x4plus.pth" "${LAB}/depth/depth_anything_v2_vits.pth"; do
	[ -e "${need}" ] || { echo "Missing: ${need} (see this script's header)"; exit 1; };
done;
mkdir -p "${WORK}/stills" "${WORK}/clips" "${WORK}/bin" "${OUT}/gestures";
swiftc -O "${DIR}/mask.swift" -o "${WORK}/bin/mask" 2>/dev/null;
swiftc -O "${DIR}/landmarks.swift" -o "${WORK}/bin/landmarks" 2>/dev/null;

# still <pose> <words>: the person drawn anew by the image editor, from the portrait, in the pose's words.
still() {
	local still="${WORK}/stills/${1}.png";
	[ -f "${still}" ] && return;
	[ -e "${BODY}/mflux-generate-qwen-edit" ] \
		|| { echo "Missing: ${BODY}/mflux-generate-qwen-edit (see this script's header)"; exit 1; };
	echo "==> Drawing ${1} (Qwen-Image-Edit)";
	HF_HOME="${LAB}/hf" HF_HUB_OFFLINE=1 "${BODY}/mflux-generate-qwen-edit" --model qwen-image-edit-2511 --quantize 4 \
		--image-paths "${PORTRAIT}" --prompt "$(cat "${RECIPE}/person.txt") ${2}" \
		--negative-prompt "$(cat "${RECIPE}/negative.txt")" --guidance 5.0 --width 1152 --height 960 --steps 30 \
		--seed 7 --output "${still}" < /dev/null > "${WORK}/stills/${1}.log" 2>&1 \
		|| { echo "The still failed: ${WORK}/stills/${1}.log"; exit 1; };
}

# pose <pose> <lips>: the still, its lips shut if asked, made a portrait framed whole.
pose() {
	local still="${WORK}/stills/${1}.png" work="${WORK}/${1}" out="${OUT}/${1}";
	if [ "${2}" = "shut" ]; then
		if [ ! "${WORK}/stills/${1}-shut.png" -nt "${still}" ]; then
			"${PY}" "${DIR}/closelips.py" "${LAB}/code" "${still}" "${WORK}/stills/${1}-shut.png" 2>&1 \
				| grep -E "^CLOSED|Error|Traceback";
		fi;
		still="${WORK}/stills/${1}-shut.png";
	fi;
	[ "${out}/portrait.json" -nt "${still}" ] && return;
	echo "==> Animating ${1} (LivePortrait)";
	mkdir -p "${work}/expr4";
	cp "${still}" "${work}/source.png";
	"${WORK}/bin/mask" "${work}/source.png" "${work}/matte.png";
	"${WORK}/bin/landmarks" "${work}/source.png" > "${work}/landmarks.json";
	(cd "${LAB}/code" && "${PY}" "${DIR}/portrait_lib.py" "${LAB}/code" "${work}/source.png" \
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

# clip <gesture> <pose> <words>: two seconds of the pose's still moving, by the video model (768 × 640, 24 a second).
# Filmed again only when the person is drawn anew: lips shut afterwards change nothing the clip shows, the pose's own
# face being laid over it (gesture).
clip() {
	local clip="${WORK}/clips/${1}.mp4" still="${WORK}/${2}/source.png";
	[ "${clip}" -nt "${WORK}/stills/${2}.png" ] && return;
	[ -e "${BODY}/python" ] || { echo "Missing: ${BODY}/python (see this script's header)"; exit 1; };
	echo "==> Filming ${1}, from ${2} (Wan2.2)";
	# Its text encoder's tokenizer is looked for under google/umt5-xxl, from where it runs.
	mkdir -p "${LAB}/wan-run";
	ln -sfn "$(ls -d "${LAB}"/hf/hub/models--Wan-AI--Wan2.2-TI2V-5B/snapshots/*/google | head -1)" "${LAB}/wan-run/google";
	(cd "${LAB}/wan-run" && HF_HUB_OFFLINE=1 "${BODY}/python" -m mlx_video.models.wan_2.generate \
		--model-dir "${LAB}/models/wan22-ti2v-5b-q8" --image "${still}" --prompt "${3}" --width 768 --height 640 \
		--num-frames 49 --seed 7 --output-path "${clip}" < /dev/null > "${WORK}/clips/${1}.log" 2>&1) \
		|| { echo "The clip failed: ${WORK}/clips/${1}.log"; exit 1; };
}

# gesture <gesture> <pose>: the clip made a gesture, against its pose's still.
gesture() {
	local clip="${WORK}/clips/${1}.mp4" json="${OUT}/gestures/${1}.json";
	[ "${json}" -nt "${clip}" ] && [ "${json}" -nt "${WORK}/${2}/source.png" ] && return;
	echo "==> Laying the face on ${1}";
	"${PY}" "${DIR}/gesture.py" "${LAB}/code" "${WORK}/bin/mask" "${2}" "${WORK}/${2}/source.png" "${clip}" \
		"${OUT}/gestures" "${1}" < /dev/null 2>&1 | grep -E "^GESTURE|Error|Traceback";
}

POSES="";
while read -r pose lips words; do
	case "${pose}" in "#"*|"") continue;; esac;
	still "${pose}" "${words}";
	pose "${pose}" "${lips}";
	POSES="${POSES} ${pose}";
done < "${RECIPE}/poses.txt";
[ "${STAGE}" = "poses" ] && { echo "==> ${WORK}/stills"; exit 0; };

GESTURES="";
if [ -f "${RECIPE}/gestures.txt" ]; then
	while read -r gesture pose words; do
		case "${gesture}" in "#"*|"") continue;; esac;
		clip "${gesture}" "${pose}" "${words}";
		gesture "${gesture}" "${pose}";
		GESTURES="${GESTURES},${gesture}";
	done < "${RECIPE}/gestures.txt";
fi;

# bust.json: the poses, in the recipe's order, the first one at rest; the gestures.
"${PY}" -c 'import json, sys
json.dump({"poses": sys.argv[2].split(), "gestures": [g for g in sys.argv[3].split(",") if g]}, open(sys.argv[1], "w"),
          indent=1)' "${OUT}/bust.json" "${POSES}" "${GESTURES}";
echo "==> ${OUT}";
