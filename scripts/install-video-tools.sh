#!/usr/bin/env bash
# Install the system-level tools the video skills in .claude/skills/ shell out to.
#
# These cannot be vendored into the repo the way a skill can — they are binaries and
# Python/Node environments. In an ephemeral Claude Code web container they are gone
# when the session ends, so this script exists to rebuild them in one step.
#
# Idempotent: safe to re-run. Installs nothing that is already present.
#
#   bash scripts/install-video-tools.sh

set -euo pipefail

log() { printf '\033[1m==>\033[0m %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

# --- ffmpeg / ffprobe -------------------------------------------------------
# Needed by: watch, hyperframes (encode step).
#
# Deliberately a package install, not a source build from github.com/FFmpeg/FFmpeg.
# The skills need the `ffmpeg`/`ffprobe` *binaries* on PATH; a from-source build
# takes 20-40 min, needs a toolchain plus every codec dev library, and produces a
# worse result than the distro package unless you need a specific unreleased patch
# or a non-default codec. Build from source only if you have that reason.
if have ffmpeg && have ffprobe; then
  log "ffmpeg present: $(ffmpeg -version | head -1)"
else
  log "installing ffmpeg"
  if have apt-get; then
    apt-get update -qq || true   # a blocked third-party PPA is a warning, not fatal
    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq ffmpeg
  elif have brew; then
    brew install ffmpeg
  elif have dnf; then
    dnf install -y ffmpeg
  else
    echo "No supported package manager found. Install ffmpeg manually." >&2
    exit 1
  fi
fi

# --- yt-dlp ----------------------------------------------------------------
# Needed by: watch (download + native captions).
# Installed from PyPI rather than apt on purpose: distro builds go stale fast and
# YouTube extraction breaks when they do.
if have yt-dlp; then
  log "yt-dlp present: $(yt-dlp --version)"
elif have uv; then
  log "installing yt-dlp (uv tool)"
  uv tool install yt-dlp
elif have pip3; then
  log "installing yt-dlp (pip)"
  pip3 install --upgrade yt-dlp
else
  echo "Need uv or pip3 to install yt-dlp." >&2
  exit 1
fi

# --- Transcription: not installed here -------------------------------------
# Deliberately absent. `watch` transcribes through the Groq / OpenAI Whisper API,
# configured by key in ~/.config/watch/.env (or a GROQ_API_KEY env var), so it
# needs no local ASR install. hyperframes' `media-use` resolves its own local ASR
# (Parakeet, falling back to whisper.cpp built by the CLI on first use).
#
# whisperX was evaluated and dropped: it duplicated both paths, and its models
# download from huggingface.co, which some environments block by egress policy
# (a proxy 403 that must not be routed around). If you do want it:
#   uv tool install whisperx
# then wire it into a skill yourself — nothing here calls it.

# --- Node (hyperframes) ----------------------------------------------------
if have node; then
  NODE_MAJOR="$(node -v | sed 's/^v\([0-9]*\).*/\1/')"
  if (( NODE_MAJOR >= 22 )); then
    log "node $(node -v) — ok for hyperframes"
  else
    log "node $(node -v) is too old; hyperframes needs Node 22+"
  fi
else
  log "node not found; hyperframes needs Node 22+ (skills that don't render still load)"
fi

log "done"
printf '\nInstalled:\n'
for t in ffmpeg ffprobe yt-dlp node; do
  if have "$t"; then printf '  %-9s %s\n' "$t" "$(command -v "$t")"
  else printf '  %-9s (absent)\n' "$t"; fi
done
