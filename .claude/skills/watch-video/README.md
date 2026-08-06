# watch-video — setup

Source: https://gist.github.com/conradcaffier03/ef914685fc9d7da91b6591947fa1ddb2
("Give Claude Eyes", @buildwith.conrad)

This skill is installed as a **project skill** (`.claude/skills/watch-video/`), so it travels
with the repo and is available in any clone or Claude Code web session. To make it available
everywhere on your own machine instead, copy `SKILL.md` to
`~/.claude/skills/watch-video/SKILL.md` and restart Claude Code.

## One-time prerequisites

The skill shells out to three CLI tools that are **not** bundled here:

| Tool | Purpose |
| --- | --- |
| `yt-dlp` | download the video (YouTube, Instagram, Loom, TikTok, direct URL) |
| `ffmpeg` / `ffprobe` | extract frames + a 16 kHz mono audio track |
| `whisper.cpp` (`whisper-cli`) | local, free transcription when the source has no captions |

macOS (Homebrew):

```bash
brew install yt-dlp ffmpeg whisper-cpp

# small, fast local transcription model (~150 MB, one time)
mkdir -p ~/.claude/models
curl -L -o ~/.claude/models/ggml-base.en.bin \
  https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.en.bin
```

Linux / Windows: install `yt-dlp`, `ffmpeg`, and `whisper.cpp` from their own repos — same three
tools, same model download.

Note: on Claude Code web/remote sessions these tools are usually **not** present in the container,
and downloading media from social platforms may be blocked by the environment's network policy.
The skill is intended for local Claude Code runs.

## Usage

```
/watch-video https://www.instagram.com/reel/XXXXXXXXX/
```

or just "watch this video and break down why it works: <url>".
