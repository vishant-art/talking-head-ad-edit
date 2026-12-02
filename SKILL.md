---
name: talking-head-ad-edit
description: Turn a phone take of someone talking to camera into a finished paid-social ad. Transcribe with word timestamps and check for retakes Whisper hides, cut on speech energy, punch-ins, captions, real sound effects, a music bed at about -24 LUFS ducked under the voice, master to -14 LUFS with alimiter, then a QA checklist. Concrete ffmpeg commands. Use for "edit this talking head", "cut my selfie video into an ad", "add music and captions", "master the audio for Meta".
---

# Talking-head ad edit

From a raw phone take (one person talking to camera, often with retakes) to a 9:16 ad that is ready to upload: clean cut, captions, sound, music bed, correct loudness, checked frame by frame.

## When to use

- A founder, creator or staff member recorded a selfie or tripod take and you need the ad cut from it.
- You have a rough cut that sounds thin, quiet or uneven against other ads in the feed.
- Before uploading any talking-head ad, as the QA pass.

## Inputs you need

1. The raw take (MOV or MP4 from the phone). Keep the original untouched.
2. The approved script, so you know which line is which.
3. Output format: 9:16 for Reels and Stories first; ask whether 4:5 or 16:9 is also needed before you start, not after.
4. A licensed music bed and any sound effects (with source and licence noted).
5. The live product page, to check every price, offer and date shown on screen.

Tools: ffmpeg 4.4 or newer, Python with `faster-whisper` for word timestamps. Optional public skills that fit well around this method: `video-captions` (styled captions from audio), `video-effects` (graphics behind the head with a person mask), `video-editing-skill` (silence and filler removal), `ffmpeg-skill`, `sfxwright` (CC0 sound effects with a licence per file).

## Method

### 1. Transcribe, then do not trust the transcript

```bash
ffmpeg -i take.mov -vn -ac 1 -ar 16000 take16k.wav
```

```python
# transcribe.py: word-level timestamps
from faster_whisper import WhisperModel
m = WhisperModel("medium", compute_type="int8")
segs, _ = m.transcribe("take16k.wav", word_timestamps=True, vad_filter=False)
for s in segs:
    for w in s.words:
        print(f"{w.start:7.2f} {w.end:7.2f} {w.word}")
```

Use `vad_filter=False` so Whisper does not silently drop the false starts you need to see.

Then check the audio itself:

```bash
scripts/speech_energy.sh take.mov            # silences, 50 ms envelope, likely glued retakes
```

Why: Whisper smears retakes into one long word. In one take a single spoken number was reported as one word lasting 2.3 s; it hid two retakes. Any word longer than about 0.8 s, or any stretch the script flags as "possible glued retake", gets cut out on its own and re-transcribed:

```bash
ffmpeg -ss 12.40 -to 15.10 -i take.mov -vn -ac 1 -ar 16000 doubt.wav   # then run transcribe.py on doubt.wav
```

### 2. Cut on speech energy

- Keep the last clean retake of each line. People get better on the third try.
- Drop weak openers ("So,", "Okay so", "Hi guys"). The first word on screen should be the hook.
- Put cut points inside silences from step 1, not on word boundaries from Whisper.
- Aim for as few cuts as possible. Cover a jump cut with a punch-in (scale the next segment to about 115%).
- Add 15 to 20 ms audio fades at every cut so there is no click.

```bash
# segment A: 0.62-4.10 s, normal framing
ffmpeg -ss 0.62 -to 4.10 -i take.mov -vf "scale=1080:1920" \
  -af "afade=t=in:d=0.02,afade=t=out:st=3.46:d=0.02" -c:v libx264 -crf 17 -c:a pcm_s16le a.mov
# segment B: 7.85-14.20 s, 115% punch-in to hide the jump
ffmpeg -ss 7.85 -to 14.20 -i take.mov \
  -vf "scale=1242:2208,crop=1080:1920:(iw-1080)/2:(ih-1920)/2-60" \
  -af "afade=t=in:d=0.02,afade=t=out:st=6.33:d=0.02" -c:v libx264 -crf 17 -c:a pcm_s16le b.mov
printf "file 'a.mov'\nfile 'b.mov'\n" > list.txt
ffmpeg -f concat -safe 0 -i list.txt -c:v libx264 -crf 17 -c:a aac -b:a 192k cut.mp4
```

The out-fade start is (segment length - 0.02). The crop offset `-60` keeps the eyes in the upper third after the punch-in; adjust by eye.

Then re-transcribe `cut.mp4` and compare it word for word with the script. If a word is clipped at a cut, move the cut 40 to 80 ms into the silence.

Why: cutting on transcript times alone clips the first consonant of the next word. Energy and silence are what the ear hears.

### 3. Captions

- Small, left-aligned or centred at chest height, below the chin and above the bottom UI (roughly 55 to 70% of the frame height on 9:16). Never covering the mouth.
- Two to five words per caption, timed to word timestamps from the re-transcribed cut.
- One emphasis style at most (a colour or weight on the number or price), not every word.
- Check that the font has every glyph you need. In our renders some display serifs (Instrument Serif, for example) showed a box for the rupee sign; Playfair Display showed it. Fonts get updated, so render a test still.

Burn in from an SRT or ASS file:

```bash
ffmpeg -i cut.mp4 -vf "subtitles=cut.ass" -c:v libx264 -crf 17 -c:a copy captioned.mp4
```

The `subtitles` filter needs an ffmpeg built with libass. Check with `ffmpeg -hide_banner -filters | grep subtitles`; if nothing prints, your build leaves it out (the default Homebrew ffmpeg 8 build we tested did). Use a fuller build, or burn captions in your editor.

Why: big centred bold captions on every word, with a coloured serif emphasis word, read as an AI template. Viewers and clients notice. Small type placed with intent looks edited.

### 4. Graphics and effects (optional)

- Words or numbers placed behind the head (person mask) look edited; flat cards on top look templated. If you use an effects engine, put your own effects in a wrapper module that imports it, so the engine stays untouched and can be updated.
- A large word behind the head should sit in the upper part of the frame and be partly hidden by the head and hair (about the bottom 30% tucked behind). Keep it out of the top 250 px on 9:16, where the profile name and caption sit.
- A card or screenshot beside a selfie face stays right of about 62% of the frame width and below the chin, or it covers the mouth.
- Render stills at the key timestamps first (a few seconds of render) before the full render.

### 5. Sound effects

Use real recorded sounds only (licensed libraries or CC0 packs). Synthesised sine-wave "whooshes" and beeps are what makes an edit sound cheap.

- Find each sound's peak and place the peak on the frame it belongs to, not the file start.

```bash
# prints "<time in s> <peak dBFS>" for the first loudest 10 ms window (480 samples at 48 kHz)
ffmpeg -hide_banner -nostats -i whoosh.wav -af "asetnsamples=n=480,astats=metadata=1:reset=1,ametadata=print:key=lavfi.astats.Overall.Peak_level" -f null - 2>&1 | awk '/pts_time/{split($0,a,"pts_time:");t=a[2]+0} /Peak_level=/{split($0,b,"=");print t, b[2]}' | sort -s -k2,2 -gr | head -1
```

- Log each file's source, id and licence in a `SOURCES.txt` next to the project. Library download links often expire within an hour, so download once and keep the file.

### 6. Music bed and master

Every talking-head ad gets a quiet licensed music bed by default. A voice-only phone take feels empty in the feed; in one case the first reaction to a voice-only cut was "no background music?", and the version with a bed is the one that went live.

```bash
scripts/mix_and_master.sh captioned.mp4 bed.wav final.mp4          # bed -24 LUFS, target -14 LUFS
scripts/mix_and_master.sh captioned.mp4 none final.mp4             # master only
```

What it runs, if you want to do it by hand:

```bash
# 1. bed: loop to length, normalise to -24 LUFS, 1.5 s fade at the end
ffmpeg -stream_loop -1 -i bed.wav -t 24.0 -af "loudnorm=I=-24:TP=-3:LRA=11,afade=t=out:st=22.5:d=1.5" -ac 2 -ar 48000 bed24.wav
# 2. duck the bed under the voice and mix
ffmpeg -i bed24.wav -i voice.wav -filter_complex \
  "[1:a]asplit=2[sc][v];[0:a][sc]sidechaincompress=threshold=0.03:ratio=5:attack=20:release=300[d];[v][d]amix=inputs=2:duration=first:normalize=0[m]" \
  -map "[m]" mix.wav
# 3. measure, then gain + limiter to -14 LUFS
ffmpeg -i mix.wav -af ebur128=peak=true -f null - 2>&1 | tail -12
ffmpeg -i mix.wav -af "volume=9.6dB,alimiter=limit=0.82:attack=5:release=50:level=false" master.wav
# 4. re-measure; repeat step 3 with the corrected gain until within 0.5 LU
```

Targets:

| Item | Target |
|---|---|
| Music bed before ducking | about -24 LUFS |
| Ducking | threshold 0.03, ratio 5, attack 20 ms, release 300 ms |
| Final integrated loudness | -14 LUFS (within 0.5) |
| True peak | under -1 dBTP |

Why gain plus limiter: one-pass `loudnorm` on peaky phone voice lands about 2 dB short of the target because it backs off to protect peaks. Measure, apply gain, limit, measure again.

### 7. End card

Reuse the campaign's 9:16 static as the last 2 to 3 seconds so the ad and the static look like one campaign. Bring overlays in over about 200 ms with an ease-out, not a hard pop and not a long fade. No crossfade to black at the end, and no blank first or last frame.

### 8. QA before anyone else sees it

```bash
# 8-frame contact sheet
ffmpeg -i final.mp4 -vf "fps=8/$(ffprobe -v error -show_entries format=duration -of csv=p=0 final.mp4),scale=270:-1,tile=4x2" -frames:v 1 sheet.png
# last frame
ffmpeg -sseof -0.1 -i final.mp4 -frames:v 1 last.png
# loudness
ffmpeg -i final.mp4 -af ebur128=peak=true -f null - 2>&1 | tail -12
```

Checklist:

- [ ] Re-transcribed final matches the script; no clipped word at any cut.
- [ ] First frame has content (no black or blank frame); hook is the first spoken word.
- [ ] Captions never cover the mouth or sit under the platform UI; font shows every glyph (currency signs).
- [ ] Every price, offer, date and product name on screen matches the live product page today.
- [ ] The product shown is in stock.
- [ ] Music bed is audible but under the voice everywhere; it fades out on the end card.
- [ ] -14 LUFS integrated (within 0.5), true peak under -1 dBTP.
- [ ] Each sound effect is a real recording with its source and licence logged.
- [ ] Contact sheet and last frame looked at by eye at full size, not only generated.
- [ ] On-screen text read once more for plain language: no slogans, no "it's not X, it's Y".
- [ ] Exports in every format agreed at the start (9:16, and 4:5 or 16:9 if asked).

## Common traps

- **Trusting Whisper on retakes.** A long "word" is often two retakes glued together. Check the energy envelope.
- **Cutting on transcript boundaries.** Cut inside silences; fade 15 to 20 ms.
- **One-pass loudnorm on phone voice.** Lands short. Use gain plus limiter and re-measure.
- **No music bed.** A dry voice sounds unfinished next to other ads.
- **Synthetic sound effects and template captions.** These two together make an edit look machine-made.
- **Fonts without the currency glyph.** Render a still with the price before the full render.
- **Shell variable expansion in zsh.** `$VAR[...]` is read as an array index and `$VAR:l` as a modifier. Write `${VAR}` before `[` or `:`.
- **Recording a web page for a split-screen with the OS screen recorder.** It captures everything on screen, including private windows. Record the page itself frame by frame with a headless browser (Playwright) instead.
- **Prices checked last week.** Check them on the day of export.

## Worked example (shortened)

Example: a 41 s take, script of 92 words, target 24 s.

1. Transcript shows "nine ninety nine" as one 2.3 s word at 11.2 s. `speech_energy.sh` reports "10.95 -> 13.40 dip 18 dB at 12.10 s". Re-transcribing 10.9 to 13.5 alone shows two false starts. Keep the third.
2. Cuts at 0.62 (drops "So,"), 4.10 to 7.85 (drops a retake). The jump at 7.85 is covered with a 115% punch-in. Re-transcribe: matches the script.
3. Captions, 3 to 4 words each, left-aligned at 62% height; price in the accent colour. Still at 9 s shows the rupee sign renders.
4. Two real sound effects: a paper swipe peak placed on the price reveal frame, a soft click on the end card.
5. `mix_and_master.sh cut.mp4 bed.wav final.mp4` reports: mix -23.6 LUFS, final -14.1 LUFS, true peak -1.6 dBTP.
6. Contact sheet viewed, last frame is the end card, price matches the live page. Ready to upload.

## What good output looks like

- A 9:16 file (plus any agreed crops) that starts on the hook with no dead first frame.
- Speech sounds continuous; no clicks, no clipped words, no visible jump without a punch-in.
- Captions are small, placed, readable, and never on the mouth.
- Music bed present and ducked; final -14 LUFS, true peak under -1 dBTP.
- A short QA note with the loudness numbers, the contact sheet, and a line confirming prices were checked against the live page on the export date.

## Scripts

- `scripts/speech_energy.sh <take> [silence_db] [min_silence_s]`: silences, a 50 ms RMS envelope (.tsv), and likely glued retakes.
- `scripts/mix_and_master.sh <cut.mp4> <music|none> <out.mp4> [bed_lufs] [target_lufs]`: ducked music bed and master with gain plus alimiter, re-measured until within 0.5 LU. Video stream is copied untouched.

Both need ffmpeg 4.4 or newer and awk. Run either with `--help`.
