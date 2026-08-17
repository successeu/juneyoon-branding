#!/usr/bin/env bash
# Install the system-level tools the video skills in .claude/skills/ shell out to.
#
# These cannot be vendored into the repo the way a skill can — they are binaries and
# Python/Node environments. In an ephemeral Claude Code web container they are gone
# when the session ends, so this script exists to rebuild them in one step.
#
# Idempotent: safe to re-run. Installs nothing that is already present.
#
#   bash scripts/install-video-tools.sh              # install + reachability probes
#   bash scripts/install-video-tools.sh --no-probe   # skip the network probes
#   bash scripts/install-video-tools.sh --no-chrome  # skip the 115 MB Chrome fetch

set -euo pipefail

PROBE=1
CHROME=1
for arg in "$@"; do
  case "$arg" in
    --no-probe)  PROBE=0 ;;
    --no-chrome) CHROME=0 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

log() { printf '\033[1m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m==> warning:\033[0m %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

# Returns 0 if the host answered anything at the HTTP layer (even 401/403 from the
# API itself), 1 if the connection never got that far. An unauthenticated request
# to a models endpoint returns 401 when reachable, which is the success signal
# here — we are testing egress, not credentials.
probe_endpoint() {
  local url="$1" code
  code="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 10 "$url" 2>/dev/null || true)"
  [[ -n "$code" && "$code" != "000" ]]
}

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

# --- Whisper API reachability ----------------------------------------------
# watch uploads extracted audio to Groq (preferred) or OpenAI when a video has no
# native captions. Some environments — Claude Code web sessions among them — deny
# those hosts by egress policy, and the failure surfaces only after the download
# and frame extraction have already run. Probe up front instead.
#
# A blocked host is NOT fixable from here: a proxy 403 is an organization policy
# denial, and routing around it is not an option. Ask for an allowlist entry.
if [[ "$PROBE" == "1" ]]; then
  if probe_endpoint "https://api.groq.com/openai/v1/models"; then
    log "api.groq.com reachable — watch can transcribe with GROQ_API_KEY set"
  elif probe_endpoint "https://api.openai.com/v1/models"; then
    warn "api.groq.com unreachable, but api.openai.com is up."
    printf '    Force the working backend:  --whisper openai  (needs OPENAI_API_KEY)\n'
  else
    warn "Neither api.groq.com nor api.openai.com is reachable from here."
    cat <<'NOTE'
    Videos WITH native captions still work: yt-dlp pulls the subtitles and no API
    call is made. Videos WITHOUT captions come back frames-only.

    Setting an API key will not change this — the key resolves fine, then the
    request fails at the network. Confirm the cause with:

        curl -sS "$HTTPS_PROXY/__agentproxy/status"

    A 403 there is an org egress-policy denial. The fix is an allowlist entry for
    api.groq.com, which an admin makes; do not try to route around it. Until then
    run watch with --no-whisper to skip the attempt cleanly.
NOTE
  fi

  # hyperframes' `init` scaffold loads GSAP from cdn.jsdelivr.net. When that host is
  # blocked the render still exits 0 — it just emits [sub_timeline_script_failure]
  # and produces a static video with no animation. Easy to miss, so probe for it.
  if probe_endpoint "https://cdn.jsdelivr.net/npm/gsap/package.json"; then
    log "cdn.jsdelivr.net reachable — scaffolded compositions can load GSAP from CDN"
  else
    warn "cdn.jsdelivr.net unreachable — hyperframes animations will silently no-op."
    cat <<'NOTE'
    `hyperframes init` writes an index.html with a CDN <script> tag for GSAP. With
    that host blocked the render still SUCCEEDS but drops every animation, warning
    only "[sub_timeline_script_failure] A sub-composition timeline script failed to
    load". Vendor GSAP from npm instead (registry.npmjs.org is reachable):

        npm install gsap

    then in index.html replace the CDN tag with:

        <script src="./node_modules/gsap/dist/gsap.min.js"></script>

    Verify: the warning disappears and the render log shows
    "pollSubCompositionTimelines complete (ready)".
NOTE
  fi
else
  log "skipping reachability probes (--no-probe)"
fi

# --- Chrome for hyperframes rendering --------------------------------------
# hyperframes renders through headless Chrome. It does NOT reuse a Playwright
# Chromium already on the box (e.g. under $PLAYWRIGHT_BROWSERS_PATH) — it resolves
# or downloads its own ~115 MB Chrome Headless Shell into ~/.cache/hyperframes.
# That cache is container-local, so in an ephemeral web session this is a fresh
# download every time. `ensure` is idempotent and a no-op once the cache is warm;
# `--no-chrome` skips it when you only need the watch skill.
if [[ "$CHROME" == "1" ]]; then
  if ! have node; then
    warn "node absent — skipping Chrome fetch; hyperframes needs Node 22+ to render"
  elif CHROME_PATH="$(npx --yes hyperframes@latest browser path 2>/dev/null)" \
       && [[ -n "$CHROME_PATH" ]]; then
    log "hyperframes Chrome present: $CHROME_PATH"
  else
    log "fetching Chrome Headless Shell for hyperframes (~115 MB)"
    npx --yes hyperframes@latest browser ensure \
      || warn "browser ensure failed — hyperframes can still lint/check, but not render"
  fi
else
  log "skipping Chrome fetch (--no-chrome)"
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
if [[ "$CHROME" == "1" ]] && have node; then
  HF_CHROME="$(npx --yes hyperframes@latest browser path 2>/dev/null || true)"
  printf '  %-9s %s\n' "chrome" "${HF_CHROME:-(absent — hyperframes cannot render)}"
fi
