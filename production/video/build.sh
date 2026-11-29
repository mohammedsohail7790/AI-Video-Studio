#!/usr/bin/env bash
# Rebuilds the TECH INSIDE "AI Agents Explained" video from scratch.
# Requires: ffmpeg, node + playwright (chromium), python3 + piper-tts (`pip install piper-tts`).
# Voice model: Piper "en_US-amy-medium" (free, offline neural TTS, female voice).
#   Download once into production/video/voices/ from:
#   https://huggingface.co/rhasspy/piper-voices/resolve/main/en/en_US/amy/medium/en_US-amy-medium.onnx(.json)
# Run from the repository root.
set -euo pipefail

VIDEO_DIR="production/video"
OUT_DIR="$VIDEO_DIR/final"
VOICE_DIR="$VIDEO_DIR/voices"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

FPS=30
VO_SAMPLE_RATE=22050   # Piper's native output rate for this voice

mkdir -p "$OUT_DIR" "$WORK_DIR/vo" "$WORK_DIR/frames"

if [ ! -f "$VOICE_DIR/en_US-amy-medium.onnx" ]; then
  echo "Missing voice model: $VOICE_DIR/en_US-amy-medium.onnx (see header comment for download URL)" >&2
  exit 1
fi

# ---- 1. Voiceover lines (must match the "text" field of each scene in render.html's TIMELINE) ----
lines=(
"What if your business could do more than simply respond to instructions? What if AI could actually plan, coordinate, and complete tasks?"
"AI agents are systems designed to pursue specific goals by interpreting information, deciding what actions to take, and using available tools to complete tasks."
"An agent can understand a request, retrieve information, interact with connected applications, and execute a workflow according to its permissions."
"From customer support to sales operations and reporting, AI agents can help businesses reduce repetitive work and improve productivity."
"But intelligent automation also requires oversight, security, and reliable human approval for important decisions."
"The future of work is evolving. And understanding AI today means being ready for tomorrow."
)

for i in "${!lines[@]}"; do
  n=$((i+1))
  echo "${lines[$i]}" | python3 -m piper -m "$VOICE_DIR/en_US-amy-medium.onnx" -c "$VOICE_DIR/en_US-amy-medium.onnx.json" \
    -f "$WORK_DIR/vo/scene${n}.wav" --length-scale 1.08 --sentence-silence 0.2
done

# ---- 2. Pad each scene's VO with lead-in/trail silence, concat into master VO track ----
# NOTE: these must match the lead/trail values used to compute render.html's embedded TIMELINE.
lead=(0.5 0.4 0.4 0.4 0.5 0.5)
trail=(0.8 0.6 0.6 0.6 0.7 1.8)

: > "$WORK_DIR/vo/concat_list.txt"
for i in 1 2 3 4 5 6; do
  idx=$((i-1))
  ffmpeg -y -loglevel error -f lavfi -i "anullsrc=r=$VO_SAMPLE_RATE:cl=mono" -t "${lead[$idx]}" "$WORK_DIR/vo/lead${i}.wav"
  ffmpeg -y -loglevel error -f lavfi -i "anullsrc=r=$VO_SAMPLE_RATE:cl=mono" -t "${trail[$idx]}" "$WORK_DIR/vo/trail${i}.wav"
  echo "file 'lead${i}.wav'"  >> "$WORK_DIR/vo/concat_list.txt"
  echo "file 'scene${i}.wav'" >> "$WORK_DIR/vo/concat_list.txt"
  echo "file 'trail${i}.wav'" >> "$WORK_DIR/vo/concat_list.txt"
done

ffmpeg -y -loglevel error -f concat -safe 0 -i "$WORK_DIR/vo/concat_list.txt" -ar "$VO_SAMPLE_RATE" -ac 1 "$WORK_DIR/vo_master.wav"
DUR=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$WORK_DIR/vo_master.wav")
echo "Total duration: ${DUR}s"

# ---- 3. Original ambient/electronic music bed (sine pad + subtle tremolo pulse) ----
ffmpeg -y -loglevel error \
  -f lavfi -i "sine=frequency=65.41:duration=$DUR" \
  -f lavfi -i "sine=frequency=82.41:duration=$DUR" \
  -f lavfi -i "sine=frequency=98.00:duration=$DUR" \
  -f lavfi -i "sine=frequency=123.47:duration=$DUR" \
  -f lavfi -i "sine=frequency=146.83:duration=$DUR" \
  -filter_complex "\
  [0:a]volume=0.22[a0];[1:a]volume=0.18[a1];[2:a]volume=0.16[a2];[3:a]volume=0.12[a3];[4:a]volume=0.10[a4]; \
  [a0][a1][a2][a3][a4]amix=inputs=5:duration=longest:normalize=0[pad]; \
  [pad]lowpass=f=1800,highpass=f=50,aphaser=in_gain=0.6:out_gain=0.7:delay=3:decay=0.3:speed=0.3[padf]" \
  -map "[padf]" "$WORK_DIR/pad.wav"

ffmpeg -y -loglevel error -f lavfi -i "sine=frequency=220:duration=$DUR" \
  -filter_complex "[0:a]volume=0.0,tremolo=f=2.1:d=0.85,volume=0.07,lowpass=f=900[pulse]" \
  -map "[pulse]" "$WORK_DIR/pulse.wav"

FADE_OUT_START=$(python3 -c "print(float('$DUR')-2.5)")
ffmpeg -y -loglevel error -i "$WORK_DIR/pad.wav" -i "$WORK_DIR/pulse.wav" -filter_complex \
  "[0:a][1:a]amix=inputs=2:duration=longest:normalize=0[mixed]; \
   [mixed]afade=t=in:st=0:d=2.5,afade=t=out:st=$FADE_OUT_START:d=2.5[out]" \
  -map "[out]" "$WORK_DIR/music_bed.wav"

# ---- 4. Duck music under narration (sidechain compression) and mix ----
ffmpeg -y -loglevel error -i "$WORK_DIR/music_bed.wav" -i "$WORK_DIR/vo_master.wav" -filter_complex \
"[0:a][1:a]sidechaincompress=threshold=0.03:ratio=10:attack=30:release=500:makeup=1[ducked]; \
 [1:a]volume=1.6[vo]; \
 [ducked][vo]amix=inputs=2:duration=longest:normalize=0,alimiter=limit=0.95[mix]" \
-map "[mix]" -ar 48000 -ac 2 "$WORK_DIR/final_audio.wav"

# ---- 5. Render animation frames with headless Chromium (deterministic, time-driven) ----
node - "$WORK_DIR/frames" "$DUR" "$FPS" <<'NODE'
const { chromium } = require('playwright');
const path = require('path');
(async () => {
  const outDir = process.argv[2];
  const total = parseFloat(process.argv[3]);
  const fps = parseInt(process.argv[4], 10);
  const frameCount = Math.ceil(total * fps);
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1920, height: 1080 }, deviceScaleFactor: 1 });
  await page.goto('file://' + process.cwd() + '/production/video/render.html');
  await page.waitForTimeout(500);
  for (let i = 0; i < frameCount; i++) {
    await page.evaluate((tt) => window.renderAtTime(tt), i / fps);
    await page.screenshot({ path: path.join(outDir, String(i).padStart(5, '0') + '.png') });
  }
  await browser.close();
})();
NODE

# ---- 6. Encode final MP4 ----
ffmpeg -y -loglevel error -framerate "$FPS" -i "$WORK_DIR/frames/%05d.png" -i "$WORK_DIR/final_audio.wav" \
  -c:v libx264 -pix_fmt yuv420p -crf 19 -preset medium \
  -c:a aac -b:a 192k -shortest \
  "$OUT_DIR/tech-inside-ai-agents-explained.mp4"

echo "Done: $OUT_DIR/tech-inside-ai-agents-explained.mp4"
