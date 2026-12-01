#!/usr/bin/env bash
# speech_energy.sh: find pauses and retakes in a phone take without trusting the transcript.
#
# Usage:
#   scripts/speech_energy.sh <take.mp4> [silence_db=-35] [min_silence_s=0.25]
#
# Prints:
#   1. Every silence (start, end, length) from ffmpeg silencedetect.
#   2. A 50 ms loudness envelope (time, RMS dB) written to <take>.envelope.tsv, so you can see
#      restarts inside what Whisper reports as one long word.
#   3. "Long words": stretches of continuous speech over 1.2 s with an internal dip of 12 dB or more,
#      which usually means a retake glued together. Re-transcribe those stretches on their own.
#
# Needs ffmpeg and awk.
set -euo pipefail

if [[ $# -lt 1 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  sed -n '2,15p' "$0"; exit 0
fi

IN="$1"; DB="${2:--35}"; MIN="${3:-0.25}"
ENV="${IN%.*}.envelope.tsv"

echo "== silences (threshold ${DB} dB, min ${MIN} s)"
ffmpeg -hide_banner -nostats -i "${IN}" -vn -af "silencedetect=noise=${DB}dB:d=${MIN}" -f null - 2>&1 |
  awk '/silence_start/{s=$NF} /silence_end/{printf "  %7.2f -> %7.2f  (%.2f s)\n", s, $5, $8}'

# 50 ms windows: 48000 Hz * 0.05 = 2400 samples per frame
ffmpeg -hide_banner -nostats -i "${IN}" -vn -ac 1 \
  -af "aresample=48000,asetnsamples=n=2400:p=0,astats=metadata=1:reset=1,ametadata=print:key=lavfi.astats.Overall.RMS_level:file=-" \
  -f null - 2>/dev/null |
  awk '/pts_time/{split($0,a,"pts_time:"); t=a[2]} /RMS_level/{split($0,b,"="); v=b[2]; if(v=="-inf")v=-120; printf "%.2f\t%.1f\n", t, v}' > "${ENV}"
echo "== envelope written to ${ENV} ($(wc -l < "${ENV}" | tr -d ' ') frames of 50 ms)"

echo "== possible glued retakes (speech run > 1.2 s with a dip >= 12 dB inside)"
awk -v thr="${DB}" -v min="${MIN}" -F'\t' '
  # A run of speech ends only after min_silence_s below threshold, so a 50-150 ms gap
  # (a breath before a retake) stays inside the run, which is how Whisper sees it too.
  function close_run() { if (last-st > 1.2 && dip >= 12) printf "  %6.2f -> %6.2f  dip %.0f dB at %.2f s\n", st, last, dip, dt; run=0 }
  { t=$1; v=$2+0
    if (v > thr) {
      if (!run) { run=1; st=t; peak=v; dip=0; pend=0 }
      # a short gap that speech came back after counts as a dip inside the run
      if (below && pend>dip) { dip=pend; dt=pt }
      if (v>peak) peak=v; if (peak-v>dip) { dip=peak-v; dt=t }
      last=t; below=0; pend=0
    } else if (run) {
      if (!below) below=t
      if (peak-v>pend) { pend=peak-v; pt=t }
      if (t-below >= min) close_run()
    }
  }
  END { if (run) close_run() }' "${ENV}"
