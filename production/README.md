# TECH INSIDE — "AI Agents Explained" Production Package

A fully rendered 16:9 video plus the complete supporting production package.

- `video/final/tech-inside-ai-agents-explained.mp4` — the rendered master video (1920x1080, 30fps, H.264/AAC, ~56s). Motion graphics, synthesized narration, and an original ambient/electronic music bed, all generated programmatically (headless-browser animation + ffmpeg).
- `video/render.html` — the animation source (single-file HTML/CSS/JS, deterministic `renderAtTime(t)` driver) used to produce every frame.
- `video/build.sh` — end-to-end rebuild script: synthesizes the voiceover (flite TTS, female voice), synthesizes the music bed, ducks music under narration, renders frames, and encodes the final MP4.
- `script/master-script.md` — full shot-by-shot script: VO, on-screen text, visual direction, sound design.
- `captions/ai-agents-explained.srt` — subtitles timed to the actual rendered audio.
- `social/instagram-reel-30s.md`, `social/youtube-short-45s.md`, `social/linkedin-video-30s.md`, `social/instagram-carousel.md` — social cutdown scripts/copy.
- `thumbnail/thumbnail.html` + `thumbnail/youtube-thumbnail.png` — rendered YouTube thumbnail (2560x1440, 16:9).

## Known limitations (honest scope notes)

- **Voiceover**: synthesized with [Piper](https://github.com/rhasspy/piper) (voice `en_US-amy-medium`), a free, offline neural TTS engine — a real step up from a formant synthesizer, natural-sounding and clearly a step toward "professional," though still not an actual voice-actor take. For broadcast-quality narration, swap in a premium TTS provider (e.g. ElevenLabs/OpenAI TTS) and re-run `build.sh` with that audio. The voice model (`en_US-amy-medium.onnx` + `.onnx.json`, ~63MB) is not committed to the repo to keep it lean — `build.sh` prints the download URL if it's missing.
- **Music**: a simple original ambient pad + subtle pulse, synthesized from sine waves — functional and royalty-free, but not a produced composer score.
- **Runtime**: the brief specified 90 seconds; because the TTS narrator reads faster than a human voice actor's documentary pacing, the natural result is ~61 seconds. Padding was added between scenes for breathing room rather than artificially stretching speech or inserting dead air.
- **Vertical (9:16) cutdowns**: not yet produced. The current scene layouts are composed for 16:9 and a naive center-crop clips text (verified and rejected). A proper vertical cut needs scene-specific reframing in `render.html`, which can be built next if wanted.
