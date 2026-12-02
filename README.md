# talking-head-ad-edit

Turn a phone recording into a finished talking-head ad: find retakes, cut, caption, add a music bed under the voice and master the sound to -14 LUFS. Includes ffmpeg scripts.

A Claude Code skill. It is part of [cosmisk-skills](https://github.com/vishant-art/cosmisk-skills), a set of skills for running Meta ads for D2C brands. The lessons come from Smashed, our performance marketing agency. Published by [Cosmisk](https://cosmisk.com).

## Install

```bash
git clone https://github.com/vishant-art/talking-head-ad-edit ~/.claude/skills/talking-head-ad-edit
```

Start a new Claude Code session and the skill loads. To use it in one project only, clone it into that project's `.claude/skills/` folder.

## Needs

- ffmpeg 4.4 or newer and awk (`brew install ffmpeg` on macOS, `sudo apt install ffmpeg` on Ubuntu). Burning in captions needs an ffmpeg built with libass; check with `ffmpeg -hide_banner -filters | grep subtitles`.
- Python 3 with faster-whisper for word timestamps (`pip install faster-whisper`). Not needed for the first run.
- A licensed music bed and real recorded sound effects, with their licences noted.
- Optional: a video editor for graphics and the end card.

## First run

Make a 6-second test take (a tone with pauses and one short dip, standing in for speech) and a test music bed, then run both scripts:

```bash
ffmpeg -y -f lavfi -i "testsrc=size=1080x1920:rate=30:duration=6" -f lavfi -i "aevalsrc=0.3*sin(2*PI*220*t)*(between(t\,0.5\,1.5)+between(t\,1.6\,3.0)+between(t\,3.6\,5))+0.003*sin(2*PI*50*t):s=48000:d=6" -c:v libx264 -pix_fmt yuv420p -c:a aac -shortest take.mp4
ffmpeg -y -f lavfi -i "anoisesrc=color=pink:amplitude=0.2:d=4" bed.wav
bash ~/.claude/skills/talking-head-ad-edit/scripts/speech_energy.sh take.mp4
bash ~/.claude/skills/talking-head-ad-edit/scripts/mix_and_master.sh take.mp4 bed.wav final.mp4
```

`speech_energy.sh` lists three silences (0.00 to 0.50, 3.00 to 3.60, 5.00 to the end) and one possible glued retake, 0.50 to 2.95 with a dip at 1.50 s. `mix_and_master.sh` prints the loudness of the mix and then "final: -14.0 LUFS integrated" with the true peak. Then run them on your own take, or tell Claude "edit this talking head into an ad" and give it the file.

## Inside

- `SKILL.md`: the method and the rules, with the reason for each.
- `scripts/`: helper scripts. Run any of them with `--help` first.

## Use with care

Read the rules in SKILL.md and check what Claude produces before you use it. Example numbers are labelled as examples. Nothing here promises a result.

## Licence

MIT. See [LICENSE](LICENSE).
