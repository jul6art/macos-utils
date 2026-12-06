#!/usr/bin/env bash
#
# Remakes the pictures of data/doc/VISAGE.md from the app itself, offline: --snapshot renders the
# screens, --render films a face speaking a file. Nothing is played aloud and no permission is asked.
# Needs a built app (sh build.sh), ffmpeg and the WebP tools: brew install ffmpeg webp.
#
#   sh tools/doc-images.sh
#
set -euo pipefail

DIR="$(cd "$(dirname "${0}")/.." && pwd)";
APP="${DIR}/build/Visage.app/Contents/MacOS/Visage";
OUT="$(cd "${DIR}/../../doc" && pwd)/images/visage";
VOICE="${VOICE:-Samantha}";

for tool in ffmpeg cwebp img2webp; do
	command -v "${tool}" >/dev/null 2>&1 || { echo "${tool} not found: brew install ffmpeg webp"; exit 1; };
done;
[ -x "${APP}" ] || { echo "Build the app first: sh build.sh"; exit 1; };

WORK="$(mktemp -d)";
trap 'rm -rf "${WORK}"' EXIT;
mkdir -p "${OUT}";

# English, and the settings of a first launch. Given on the command line, they win over the saved ones
# for this run only: nothing is written to the preferences.
visage() {
	"${APP}" "$@" -AppleLanguages '(en)' -AppleLocale en_US -face nova -realism 0.4 -faceScale 2 \
		-windowMode classic -holoColour braise -halo 1 -scanlines 1 -projector YES -glitches YES \
		-camera NO -microphone NO -siri NO -faces '()';
}

echo "==> Screens";
visage --snapshot "${WORK}/shots" >/dev/null;
# <snapshot> <picture>: lossless, text stays sharp. Screens are rendered at twice their size, for Retina.
for pair in welcome:welcome connect-idle:connect connect-permission:permission connect-connected:connected \
	connect-claudecode:claude-code \
	settings:settings settings-hologram:settings-hologram settings-conversation:settings-conversation \
	settings-camera:settings-camera settings-window:settings-window settings-sync:settings-sync; do
	cwebp -quiet -lossless -z 9 "${WORK}/shots/${pair%%:*}.png" -o "${OUT}/${pair##*:}.webp";
done;
# The faces are photographs: lossy, at the size they show.
for sheet in faces faces-real; do
	cwebp -quiet -q 82 -resize 1440 0 "${WORK}/shots/${sheet}.png" -o "${OUT}/${sheet}.webp";
done;

echo "==> A face speaking";
say -v "${VOICE}" -o "${WORK}/voice.aiff" \
	"Hello. I am the voice you already talk to. Now, I have a face, and it moves before I speak.";
# The gauge slides from the hologram to the real face across the clip.
visage --render "${WORK}/voice.aiff" "${WORK}/speaking.mov" --face nova --realism 0-100 --mute >/dev/null;
mkdir "${WORK}/frames";
ffmpeg -loglevel error -i "${WORK}/speaking.mov" -vf "fps=15,scale=360:-1:flags=lanczos" \
	"${WORK}/frames/%04d.png";
# shellcheck disable=SC2046
img2webp -loop 0 -lossy -q 70 -m 6 -d 67 $(find "${WORK}/frames" -name '*.png' | sort) \
	-o "${OUT}/speaking.webp" >/dev/null;

echo "==> The realism gauge: the hologram, the first launch's 40 %, the photograph";
# Over the first launch's blue rain, at rest once the sentence ends: the same face, the gauge alone changes.
say -v "${VOICE}" -o "${WORK}/rest.aiff" "Hello, I am Nova. [[slnc 1500]]";
for realism in 0 40 100; do
	visage --render "${WORK}/rest.aiff" "${WORK}/realism-${realism}.mov" --face nova --realism "${realism}" \
		--backdrop 3 --mute >/dev/null;
	ffmpeg -loglevel error -sseof -0.4 -i "${WORK}/realism-${realism}.mov" -frames:v 1 "${WORK}/realism-${realism}.png";
	cwebp -quiet -q 82 -resize 480 0 "${WORK}/realism-${realism}.png" -o "${OUT}/realism-${realism}.webp";
done;
echo "==> Nova's bust";
# Three sentences, leaning on her hand, the pose at rest; then a silence, and a gesture in it.
say -v "${VOICE}" -o "${WORK}/bust.aiff" "Hello, I am Nova. [[slnc 700]] Now I have a body too. [[slnc 700]] \
And in the silences, I move a little, as you would. [[slnc 7000]]";
visage --render "${WORK}/bust.aiff" "${WORK}/bust.mov" --face nova --realism 100 --bust --mute >/dev/null;
mkdir "${WORK}/bust";
ffmpeg -loglevel error -i "${WORK}/bust.mov" -vf "fps=12,scale=480:-1:flags=lanczos" "${WORK}/bust/%04d.png";
# shellcheck disable=SC2046
img2webp -loop 0 -lossy -q 65 -m 6 -d 83 $(find "${WORK}/bust" -name '*.png' | sort) \
	-o "${OUT}/bust.webp" >/dev/null;

du -h "${OUT}"/*.webp;
