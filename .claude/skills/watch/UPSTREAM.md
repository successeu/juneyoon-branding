# watch — vendored from bradautomates/claude-video

| | |
| --- | --- |
| Upstream | https://github.com/bradautomates/claude-video |
| Skill version | 0.2.0 |
| Vendored commit | `83da59fa78c3eee9e20f515fe75c438bb5166efd` (2026-06-30) |
| License | MIT — Copyright (c) 2026 Bradley Bonanno (see `LICENSE`) |

## Why it's vendored instead of installed as a plugin

Upstream ships this as a Claude Code marketplace plugin:

```
/plugin marketplace add bradautomates/claude-video
/plugin install watch@claude-video
```

That install is per-machine/per-account — it follows *you* across projects but isn't in
the repo, so it doesn't exist in a fresh clone or in a Claude Code web session (whose
container is ephemeral). Copying `skills/watch/` in as a **project skill** makes `/watch`
available to anyone working in this repo.

The plugin install is still the better option on your own laptop. Both work; they're
just different scopes.

## What was and wasn't copied

Copied verbatim from upstream `skills/watch/`: `SKILL.md`, `scripts/`, `.skillignore`.
Plus upstream's `LICENSE`.

**Not** copied: `hooks/` (the plugin's `SessionStart` preflight hook). It only wires up
`hooks/scripts/check-setup.sh`, which duplicates the Step 0 preflight that `SKILL.md`
already runs on every invocation. Adding it would mean a `.claude/settings.json` hook
entry for no extra behavior.

## Prerequisites — none of these are bundled

The skill shells out to external binaries and will refuse to run until they're present.
`python3 scripts/setup.py` auto-installs them on macOS with Homebrew, and prints the
right commands elsewhere.

| Tool | Purpose |
| --- | --- |
| `yt-dlp` | download the video, pull native captions |
| `ffmpeg` / `ffprobe` | extract frames + a 16 kHz mono audio track |

Transcription is **API-based**, not local: audio goes to Groq (`whisper-large-v3`,
preferred) or OpenAI (`whisper-1`). Keys live in `~/.config/watch/.env` at mode `0600`:

```bash
GROQ_API_KEY=...        # console.groq.com/keys
# or
OPENAI_API_KEY=...      # platform.openai.com/api-keys
WATCH_DETAIL=balanced   # transcript | efficient | balanced | token-burner
SETUP_COMPLETE=true
```

Without a key the skill still works — you get frames plus native captions when the
platform provides them, and frames-only when it doesn't.

Note the privacy implication of the keyed path: when captions are missing, extracted
audio leaves the machine for Groq or OpenAI. Only audio, never the video itself, and
only when `--no-whisper` is not set. If a video must not leave the machine, run with
`--no-whisper` and accept frames-only.

## Updating

Replace the directory wholesale and refresh the commit hash above:

```bash
git clone --depth 1 https://github.com/bradautomates/claude-video.git /tmp/cv
rm -rf .claude/skills/watch/scripts .claude/skills/watch/SKILL.md
cp -R /tmp/cv/skills/watch/. .claude/skills/watch/
cp /tmp/cv/LICENSE .claude/skills/watch/LICENSE
git -C /tmp/cv rev-parse HEAD   # paste into the table above
```

Re-read the scripts after updating — they run shell commands and hold API keys.
