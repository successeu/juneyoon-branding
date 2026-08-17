# hyperframes — vendored from heygen-com/hyperframes

| | |
| --- | --- |
| Upstream | https://github.com/heygen-com/hyperframes |
| Vendored commit | `67edb01bf4aa2f5931e838e46e14e0f51a5809ee` |
| CLI verified | `hyperframes` 0.7.109 (via `npx`) |
| License | Apache-2.0 — HeyGen (see `LICENSE`) |

HyperFrames renders MP4 video from HTML: a composition is an HTML file whose DOM
declares timing in `data-*` attributes, animated by a seekable runtime and encoded
by FFmpeg through headless Chrome.

## What's vendored: the `core-skills` set, not all 20

Upstream's marketplace manifest offers two bundles and explicitly recommends the
smaller one — *"install this one: the `/hyperframes` router, the `hyperframes-*`
domain skills, and media-use. The router installs each creation workflow on demand."*

So this repo carries those 9 (5.9 MB):

`hyperframes` (router) · `hyperframes-animation` · `hyperframes-audio` ·
`hyperframes-cli` · `hyperframes-core` · `hyperframes-creative` ·
`hyperframes-keyframes` · `hyperframes-registry` · `media-use`

The other 11 are per-workflow skills (`talking-head-recut`, `music-to-video`,
`embedded-captions`, `pr-to-video`, `slideshow`, `faceless-explainer`,
`product-launch-video`, `motion-graphics`, `general-video`,
`remotion-to-hyperframes`, `figma`) totalling another 13 MB. The router pulls the
one it needs on demand:

```bash
npx hyperframes skills update <workflow-name>
```

## Caveat: the router expects to manage its own skill directory

This is the one place where vendoring fights the design. `npx hyperframes skills
update` writes into the *agent's* skills directory (`~/.claude/skills`), not into
`.claude/skills/` here. In an ephemeral web-session container that write is lost
when the session ends, so the router may re-fetch a workflow every session.

If you use HyperFrames heavily, prefer upstream's own install on a persistent
machine — it keeps the router and its on-demand workflows in one place it controls:

```bash
npx skills add heygen-com/hyperframes --full-depth
# or, in Claude Code:
/plugin marketplace add heygen-com/hyperframes
/plugin install core-skills@hyperframes
```

The vendored copy is here so the skills exist at all in a fresh clone. Treat it as
the floor, not the recommended setup.

## Prerequisites

| Requirement | Status in this repo's tooling |
| --- | --- |
| Node.js 22+ | needed for `npx hyperframes` |
| FFmpeg | shared with the `watch` skill — see `scripts/install-video-tools.sh` |
| Local ASR (optional) | `media-use` prefers Parakeet, falling back to whisper.cpp built by the CLI on first use — independent of `watch`'s API-based transcription |
| Headless Chrome | `npx hyperframes browser ensure` — wired into `scripts/install-video-tools.sh` |

No API keys and no per-render fees; rendering is local (optional AWS Lambda / Cloud
Run paths exist but are opt-in).

Run `npx hyperframes doctor` for a full readiness report. Optional items it flags —
whisper-cpp, Kokoro TTS, MusicGen — are only needed for `media-use`'s local audio
generation, not for rendering.

## Known environment traps

Both of these were hit and verified in a Claude Code web session. Neither is a
misinstall; both are environment limits that produce *misleading success*.

### Chrome is a fresh ~115 MB download per container

`hyperframes browser ensure` resolves or downloads its own Chrome Headless Shell into
`~/.cache/hyperframes`. It does **not** reuse a Playwright Chromium already present
under `$PLAYWRIGHT_BROWSERS_PATH`, and exposes no override to point at one — the
`browser` subcommand takes only `ensure` / `path` / `clear`. Since that cache is
container-local, an ephemeral session re-downloads it every time.
`install-video-tools.sh` handles this; `--no-chrome` skips it.

Without Chrome, `lint` and `check` still work — only `render` and `preview` fail.

### A blocked CDN silently strips every animation

`hyperframes init` scaffolds an `index.html` that loads GSAP from
`cdn.jsdelivr.net`. If that host is blocked by egress policy — as it is in Claude
Code web sessions, along with `unpkg.com` — the render still **exits 0** and writes a
valid MP4. It just has no animation, and the only signal is one line:

```
[sub_timeline_script_failure] A sub-composition timeline script failed to load
```

Fix by vendoring GSAP from npm (`registry.npmjs.org` is reachable):

```bash
npm install gsap
```

then in `index.html`:

```html
<!-- was: <script src="https://cdn.jsdelivr.net/npm/gsap@3.14.2/dist/gsap.min.js"></script> -->
<script src="./node_modules/gsap/dist/gsap.min.js"></script>
```

Confirmed working: after the swap the warning disappears, the log reports
`pollSubCompositionTimelines complete (ready)`, and a GSAP opacity tween measurably
progresses across the output frames. The same applies to any other CDN asset a
composition pulls — fonts, Lottie JSON, Three.js — so prefer local files throughout.

## Relationship to the `watch` skill

No overlap in direction: `watch` **reads** video (frames + transcript in),
HyperFrames **writes** it (HTML in, MP4 out). They do share FFmpeg.

Be aware the router's description claims a broad mandate — *"Mandatory entry
point… for any request to make, create, edit, animate, or render a video"* and
*"HyperFrames is the default output framework unless the user explicitly chooses
another"*. That is upstream's wording, and it means Claude will route most
video-creation requests here by default. Say so explicitly if you want a different
tool for a given job.

## Updating

```bash
git clone --depth 1 https://github.com/heygen-com/hyperframes.git /tmp/hf
for s in hyperframes hyperframes-animation hyperframes-audio hyperframes-cli \
         hyperframes-core hyperframes-creative hyperframes-keyframes \
         hyperframes-registry media-use; do
  rm -rf ".claude/skills/$s" && cp -R "/tmp/hf/skills/$s" ".claude/skills/$s"
done
cp /tmp/hf/LICENSE .claude/skills/hyperframes/LICENSE
git -C /tmp/hf rev-parse HEAD   # paste into the table above
```
