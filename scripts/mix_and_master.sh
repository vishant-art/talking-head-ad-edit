#!/usr/bin/env bash
# mix_and_master.sh: put a ducked music bed under a talking-head cut and master to -14 LUFS.
#
# Usage:
#   scripts/mix_and_master.sh <cut.mp4> <music.(wav|mp3)> <out.mp4> [bed_lufs=-24] [target_lufs=-14]
#   scripts/mix_and_master.sh <cut.mp4> none <out.mp4>          (no music, master only)
#
# What it does:
#   1. Takes the voice from the cut as 48 kHz stereo WAV.
#   2. Loops/trims the music to the video length, normalises it to about -24 LUFS, fades the last 1.5 s.
#   3. Ducks the music under the voice with a sidechain compressor (threshold 0.03, ratio 5).
#   4. Masters with gain + alimiter (limit 0.82, about -1.7 dBFS) to the target, re-measuring up to 4 times.
#      One-pass loudnorm tends to land about 2 dB short on peaky phone voice, so we do not rely on it.
#   5. Copies the video stream untouched and writes AAC 192k audio.
#   6. Prints integrated loudness and true peak of the result.
#
# Needs ffmpeg 4.4+ and awk. No other dependencies.
set -euo pipefail

if [[ $# -lt 3 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  sed -n '2,20p' "$0"; exit 0
fi

IN="$1"; MUSIC="$2"; OUT="$3"; BED="${4:--24}"; TARGET="${5:--14}"
WORK="$(mktemp -d)"; trap 'rm -rf "${WORK}"' EXIT

DUR="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "${IN}")"
FADE_ST="$(awk -v d="${DUR}" 'BEGIN{s=d-1.5; if(s<0)s=0; printf "%.3f", s}')"

measure() { # prints "I TP" for a file
  ffmpeg -hide_banner -nostats -i "$1" -af ebur128=peak=true -f null - 2>&1 |
    awk '/Integrated loudness:/{f=1} f&&/ I:/{i=$2} /True peak:/{t=1} t&&/Peak:/{p=$2} END{print i, p}'
}

ffmpeg -hide_banner -loglevel error -y -i "${IN}" -vn -ac 2 -ar 48000 "${WORK}/voice.wav"

if [[ "${MUSIC}" != "none" ]]; then
  ffmpeg -hide_banner -loglevel error -y -stream_loop -1 -i "${MUSIC}" -t "${DUR}" \
    -af "loudnorm=I=${BED}:TP=-3:LRA=11,afade=t=out:st=${FADE_ST}:d=1.5" \
    -ac 2 -ar 48000 "${WORK}/bed.wav"
  ffmpeg -hide_banner -loglevel error -y -i "${WORK}/bed.wav" -i "${WORK}/voice.wav" -filter_complex \
    "[1:a]asplit=2[sc][v];[0:a][sc]sidechaincompress=threshold=0.03:ratio=5:attack=20:release=300[duck];[v][duck]amix=inputs=2:duration=first:normalize=0[mix]" \
    -map "[mix]" -ar 48000 "${WORK}/mix.wav"
else
  cp "${WORK}/voice.wav" "${WORK}/mix.wav"
fi

read -r I0 _ < <(measure "${WORK}/mix.wav")
GAIN="$(awk -v t="${TARGET}" -v i="${I0}" 'BEGIN{printf "%.2f", t-i}')"
for _ in 1 2 3 4; do
  ffmpeg -hide_banner -loglevel error -y -i "${WORK}/mix.wav" \
    -af "volume=${GAIN}dB,alimiter=limit=0.82:attack=5:release=50:level=false" -ar 48000 "${WORK}/master.wav"
  read -r I TP < <(measure "${WORK}/master.wav")
  OFF="$(awk -v t="${TARGET}" -v i="${I}" 'BEGIN{d=t-i; if(d<0)d=-d; print (d<=0.5)?"ok":"no"}')"
  [[ "${OFF}" == "ok" ]] && break
  GAIN="$(awk -v g="${GAIN}" -v t="${TARGET}" -v i="${I}" 'BEGIN{printf "%.2f", g+(t-i)}')"
done

ffmpeg -hide_banner -loglevel error -y -i "${IN}" -i "${WORK}/master.wav" \
  -map 0:v:0 -map 1:a:0 -c:v copy -c:a aac -b:a 192k -shortest -movflags +faststart "${OUT}"

read -r FI FTP < <(measure "${OUT}")
echo "mix before master: ${I0} LUFS"
echo "final: ${FI} LUFS integrated, true peak ${FTP} dBTP (target ${TARGET} LUFS, peak under -1)"
awk -v p="${FTP}" 'BEGIN{exit !(p > -1.0)}' && echo "WARNING: true peak above -1 dBTP, lower the limiter (e.g. limit=0.78)" || true
