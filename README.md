# Stud0Gen

A native SwiftUI Mac workspace for local image and video generation, by
**Timothy Nice**. Built with the slate, white and yellow Studi0
identity, a shared media library and a separate local inference process.

## Included model recipes

Stud0Gen reuses these existing Draw Things downloads without converting or
copying their checkpoint weights:

- LTX-2.3 22B [distilled] 1.1
- LTX-2.3 22B [distilled] 1.1 (8-bit S)
- ERNIE Image Turbo 1.0 (8-bit S)
- Wan 2.2 TI2V 5B (8-bit)
- SDXL Base v1.0 (8-bit)
- FLUX.2 [klein] 9B KV (8-bit S)
- FLUX.3 [klein] 5.6B (8-bit S)
- MOSS Image SFT (8-bit S)

The separately installed **LTX 2.5 Fast** engine supports start/end images or up
to ten timed image anchors, individual keyframe strengths, camera motion,
negative prompts and optional generated audio across Mac and iPhone. See
[LTX setup and controls](docs/ltx-video.md). Timed anchors control positions in
the video; they are not independent subject/style reference images.

The original MiniMax H3 native engine remains available. Model support is a
specific recipe including companion encoders and VAE files; arbitrary `.ckpt`
files are not assumed interchangeable. See [LOCAL-ENGINE.md](LOCAL-ENGINE.md).

## Use

Requires Apple silicon and macOS 26+. The current validation machine is an
M4 Max with 64 GB unified memory. Hardware and storage requirements vary by
model; H3 specifically requires 48 GB+ memory, approximately 128 GB of model
files and 45 GiB free scratch space. Larger video presets can take minutes or
longer and need substantially more memory.

1. Run `scripts/setup-draw-things.sh` once to install the pinned official local
   Draw Things CLI separately from the application. No Python or Homebrew needed.
2. Build with `scripts/build-app.sh` and open `release/Stud0Gen.app`.
3. In Model setup, choose the folder holding the existing Draw Things models
   (on this Mac, `/Volumes/Fast HD/AIModels`). Keep the external drive mounted.
4. Click a model to select it immediately; click it again or outside to close.
   Write a prompt, set the canvas and Generate. Supported models
   also accept a reference image. Controls change for images and videos.
5. Reuse settings, import images/MP4s, export results or show them in Finder.

The Draw Things application does not need to be open. The CLI runs explicitly
with local, offline and no-download flags. It uses existing local custom model
metadata for community variants; see the engine notes before moving that data.

Prompts, settings, reference inputs, PNG/MP4 outputs, thumbnails and runtime logs
are saved in `~/Library/Application Support/Stud0Gen/`. On first launch, existing
history and media are copied into the new library; the original library
is preserved. Missing external weights are reported rather than downloaded
silently. H3 has its own resumable download/verification flow with pinned
revisions and hashes. Deleting a library item moves its folder to macOS Trash.

## Automation

Stud0Gen includes a JSON control helper and an optional MCP adapter for Codex
and Claude. Agents can list model recipes, check readiness, queue requests,
monitor progress, wait in bounded intervals, cancel a job and collect local
output paths. The native app owns the queue, generation and saved library.
There is no listening network port or inference API account.

```sh
/Applications/Stud0Gen.app/Contents/MacOS/Stud0GenControl models
/Applications/Stud0Gen.app/Contents/MacOS/Stud0GenControl doctor
/Applications/Stud0Gen.app/Contents/MacOS/Stud0GenControl generate --request shot.json
```

For a short `stud0gen` command, run `scripts/install-agent-tools.sh` after
installing the app. `scripts/connect-agents.py --codex --claude-code --claude-desktop` registers the optional MCP adapter with installed clients,
preserving unrelated server settings. Restart existing agent sessions to load
new MCP tools; Claude may request its normal project-server approval.

See [the agent guide](docs/agent-control.md) for request schemas, safe waiting,
reference-image workflows, MCP setup and the reproducible trailer workflow.
The helper is a native executable; only the optional MCP adapter needs Python 3.
Trailer editing additionally uses Pillow and FFmpeg on the development machine; those tools are not bundled.

## Privacy and licenses

No telemetry, accounts, uploads or generation credits. Setup downloads the
engine from GitHub and H3 weights from Hugging Face; generation stays local.
Credits/license links open in the browser. The marketing website is https://stud0gen.vercel.app/.

The application is MIT licensed. The separately installed Draw Things engine is
GPLv3 and is not bundled in the app. Model licenses remain separate; H3 has
regional authorization requirements. See [LOCAL-ENGINE.md](LOCAL-ENGINE.md) and
[THIRD-PARTY.md](Resources/THIRD-PARTY.md) for engine and redistribution details.

## Development

Swift 6 and Xcode command-line tools are required. `swift test` exercises model
recipes, legacy history decoding, validation, library protection and process
handling. `swift build -c release` builds the `Stud0Gen` executable. Internal
Swift targets retain their H3 names to keep source and test imports stable.

`scripts/build-app.sh` assembles and Developer ID signs the app. It uses a source
H3 runtime at `STUD0GEN_RUNTIME_ROOT`, or reuses the matching helper, frameworks
and notices from `/Applications/Stud0Gen.app`. Set `STUD0GEN_LEGACY_APP` for another
location. The signing identity is configured in the script. No credentials are
stored here. Public release packaging and notarization follow [the save workflow](docs/save-workflow.md).

To rebuild H3 itself, use `scripts/build-runtime.sh` with the pinned upstream
source and patches in `patches/`. FFmpeg source/build instructions are retained
in the bundle. The original H3 runtime comparison and measured limitations are
recorded in [VALIDATION.md](VALIDATION.md).

## Creative workspace (2.2)

Open **Create** for Explore & compare, Project Looks, and Asset Kits. Explore queues
2/4 drafts and preserves comparison sessions; Project Looks saves style guidance,
palettes and copied references; kits expand a website/app/game brief into three
coordinated images with portable manifest export. Looks protect unsaved edits and
let you choose a primary reference. Kits show readiness, progress and safe retries. See
[the short feature tour](docs/creative-workspace/index.html) for testing steps.

A private library `EngineMetadata` folder can retain a known working local
Draw Things metadata snapshot, avoiding repeated reads from another app's protected
container. It contains JSON metadata only, never checkpoint weights. Isolated
validation can set `STUD0GEN_MODELS_ROOT` and `STUD0GEN_METADATA_ROOT`; ordinary
launches retain the user's configured model folder.

## iPhone and iPad companion

The native companion is available through the existing private TestFlight group;
it is not a public App Store release. Pair the iPhone or iPad with your Mac in Reach,
then disconnect the remote desktop session and open Stud0Gen. The companion
reuses that verified pairing and reconnects to the saved Mac at launch
and while active, using LAN or an already configured private relay. Explicit
disconnect stays respected. iOS suspension closes the connection; reopening
restores it when possible, while generation continues on the Mac.

Remove deletes this device’s entry and downloaded copy from Library and Queue.
Active requests must be cancelled on the Mac first. Mac originals stay intact.
The phone shows this client’s recent jobs, not the complete desktop library.
See [mobile setup and limits](Mobile/README.md).
