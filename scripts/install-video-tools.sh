#!/usr/bin/env bash
# Install the system-level tools the video skills in .claude/skills/ shell out to.
#
# These cannot be vendored into the repo the way a skill can — they are binaries and
# Python/Node environments. In an ephemeral Claude Code web container they are gone
# when the session ends, so this script exists to rebuild them in one step.
#
# Idempotent: safe to re-run. Installs nothing that is already present.
#
#   bash scripts/install-video-tools.sh            # ffmpeg + yt-dlp  (watch skill)
#   bash scripts/install-video-tools.sh --whisperx # also whisperX    (large, ~7 GB)

set -euo pipefail

WITH_WHISPERX=0
[[ "${1:-}" == "--whisperx" ]] && WITH_WHISPERX=1

log() { printf '\033[1m==>\033[0m %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

# --- ffmpeg / ffprobe -------------------------------------------------------
# Needed by: watch, watch-video, hyperframes (encode step).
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
# Needed by: watch, watch-video (download + native captions).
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

# --- whisperX (optional) ---------------------------------------------------
# NOT required by any skill currently in this repo:
#   - watch       transcribes via the Groq / OpenAI Whisper API
#   - watch-video transcribes locally via whisper.cpp
# whisperX is a third, independent path (faster-whisper + forced alignment +
# optional diarization). Installed on request; wire it in yourself if you want it.
if [[ "$WITH_WHISPERX" == "1" ]]; then
  if have whisperx; then
    log "whisperx present: $(whisperx --version 2>&1 | head -1)"
  elif have uv; then
    log "installing whisperX (pulls torch — several GB, several minutes)"
    uv tool install whisperx
  else
    echo "Need uv to install whisperX in an isolated environment." >&2
    exit 1
  fi

  cat <<'NOTE'

  whisperX model downloads come from huggingface.co at first run.
  If you are in a Claude Code web session, that host may be blocked by the
  egress policy — the install succeeds but the first transcription fails with
  a proxy 403. Check with:

      curl -sS "$HTTPS_PROXY/__agentproxy/status"

  Do not try to route around a 403; it is an org policy denial. Run whisperX
  where huggingface.co is reachable, or pre-populate ~/.cache/huggingface.

  Speaker diarization additionally needs a Hugging Face token and acceptance
  of the gated pyannote model terms:  whisperx --hf_token <token> --diarize

NOTE
fi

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
for t in ffmpeg ffprobe yt-dlp whisperx node; do
  if have "$t"; then printf '  %-9s %s\n' "$t" "$(command -v "$t")"
  else printf '  %-9s (absent)\n' "$t"; fi
done
