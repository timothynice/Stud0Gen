# Generate with Codex, Claude, or scripts

Stud0Gen has a JSON command-line interface and a small MCP stdio adapter. Both
submit jobs to the native Mac app, so automated work appears in the same library
as interactive generations. The app owns inference, cancellation and history.
There is no HTTP listener, account, cloud inference or separate agent model store.

## Command-line setup

The installed app includes its helper at:

```sh
/Applications/Stud0Gen.app/Contents/MacOS/Stud0GenControl doctor
/Applications/Stud0Gen.app/Contents/MacOS/Stud0GenControl models
/Applications/Stud0Gen.app/Contents/MacOS/Stud0GenControl schema
```

For source development, build with `swift build -c release --product Stud0GenControl`
and use `.build/release/Stud0GenControl`. `doctor` identifies the selected library and
whether its app is running. `models` lists IDs, default settings and required
model filenames. Model-drive and inference-engine setup stays in the app's Model
setup panel; `doctor` is a control connection check, not a weight hash verifier.
The original H3 backend still uses its separately configured H3 model folder.

## Generate an image

Save a request as `image-request.json`:

```json
{
  "modelID": "flux2-klein",
  "prompt": "An elegant transparent glass kinetic sculpture, a luminous amber ribbon suspended within, on a dark slate architectural plinth. Warm cinematic side light, precise reflections, no text.",
  "width": 768,
  "height": 448,
  "steps": 4,
  "guidance": 1,
  "seed": 214
}
```

Submit it once, then read the returned job UUID:

```sh
/Applications/Stud0Gen.app/Contents/MacOS/Stud0GenControl generate --request image-request.json
/Applications/Stud0Gen.app/Contents/MacOS/Stud0GenControl status JOB_UUID
/Applications/Stud0Gen.app/Contents/MacOS/Stud0GenControl wait JOB_UUID --timeout 60
```

A completed status includes absolute `output`, `preview` and `thumbnail` paths.
Open or export those local files. The normal library also retains the prompt,
seed, model and settings. A multiline prompt can be passed safely as JSON through
`--request -` on stdin; no shell interpolation is used by the engine bridge.

To submit and wait in one process, append `--wait --timeout 60` to `generate`.
Exit code 0 means success, 1 means invalid input or a failed terminal job, and 2
means the wait timed out while the job continues. Continue with `status` or
`wait`; submitting again creates another generation. The default wait timeout is
one hour, so agents should supply a shorter interval and continue polling.

## Animate an existing image

Use the completed image's absolute `output` path in a second request:

```json
{
  "modelID": "ltx23-distilled-i8",
  "prompt": "The glass kinetic sculpture turns gently as its suspended amber ribbon flows slowly. A subtle camera push reveals warm reflections against dark slate architecture. Quiet ambient resonance, no dialogue, no music, no text.",
  "inputImage": "/absolute/path/from/image-status/image.png",
  "width": 512,
  "height": 320,
  "frames": 49,
  "steps": 8,
  "guidance": 1,
  "seed": 214
}
```

Submit the second JSON file with the same `generate` command. LTX renders at
25 fps: 49 frames is about 1.96 seconds. Its MP4 can include generated stereo
audio. Wan produces silent video. H3 uses 24 fps and its own model folder.
Reference images are copied into each generation folder to preserve provenance.
The current bridge uses strength 0.75 for input images and center-crops them to
the chosen canvas.

Supported model IDs:

| ID | Output | Reference image |
| --- | --- | --- |
| `flux2-klein` | Image | Yes |
| `ernie-turbo` | Image | No |
| `sdxl` | Image | Yes |
| `ltx23-distilled` | Video | Yes |
| `ltx23-distilled-i8` | Video | Yes |
| `wan22-ti2v` | Video | Yes |
| `h3` | Video | No |

Use dimensions divisible by 64 for Draw Things models. LTX frame counts follow
8n+1, Wan follows 4n+1, and H3 supports 22, 56 or 124 frames. Start with the
catalog defaults. Video model loading from a large external checkpoint can take
several minutes before sampling begins. Jobs run one at a time in the app.

Cancel a particular queued or running job with:

```sh
/Applications/Stud0Gen.app/Contents/MacOS/Stud0GenControl cancel JOB_UUID
```

## Claude MCP setup

The repository's `.mcp.json` registers `python3 scripts/stud0gen-mcp.py` as the
`stud0gen` server for Claude when this repository is the project working directory.
Enable that project server in your MCP client. The wrapper is Python standard
library only; it does not load model weights or start a network listener.

The installed app also includes the stable adapter at
`/Applications/Stud0Gen.app/Contents/Resources/automation/stud0gen-mcp.py`.
The connection helper can register installed clients while preserving unrelated
servers:

```sh
python3 scripts/connect-agents.py --codex --claude-code --claude-desktop
```

Use the flags for the clients you use. Claude Code uses the user-scoped alias
`stud0gen-local`; the optional project `.mcp.json` alias remains `stud0gen`.
Claude Desktop uses `stud0gen` and loads the change after a normal app restart.
The helper keeps a recoverable backup before changing an existing Desktop
configuration. Set `STUD0GEN_CLI` only when selecting a different helper.

For manual Claude Desktop configuration, merge this entry into its existing
`mcpServers` object:

```json
{
  "mcpServers": {
    "stud0gen": {
      "command": "python3",
      "args": ["/Applications/Stud0Gen.app/Contents/Resources/automation/stud0gen-mcp.py"]
    }
  }
}
```

This optional adapter requires Python 3's standard library; model inference runs
in the native engines.

## Codex MCP setup

From this repository, register the local adapter with:

```sh
codex mcp add stud0gen -- python3 /Applications/Stud0Gen.app/Contents/Resources/automation/stud0gen-mcp.py
```

The adapter exposes `models`, `doctor`, `generate`, `status`, `wait` and `cancel`.
`generate` returns immediately with a queued job ID. MCP `wait` defaults to
30 seconds and accepts at most 60; a timeout leaves the job running. A useful
agent instruction is:

> Use Stud0Gen to create a glass sculpture image with FLUX, wait for completion,
> then animate that saved image with LTX. Keep one GPU job active and report the
> output paths and generation settings.

## Storage and development

Control files live under `~/Library/Application Support/Stud0Gen/control/` in
private request and status directories. Requests and statuses are JSON with
owner-only permissions. Agents should use the CLI or MCP instead of editing the
library's `generations.json`. The app is the only writer of generation history.

For isolated tests, pass `--library /absolute/test/library` to the CLI and start
the app with `STUD0GEN_LIBRARY` set to that same directory. A custom-library CLI
request does not launch or switch an everyday app automatically. The MCP adapter
also accepts `STUD0GEN_LIBRARY` for this purpose. Ordinary icon launches use the
normal library; keep smoke testing separate from the user's profile.

Run `swift test` for native control and app checks, and
`python3 -m unittest discover -s Tests/MCP -v` for the real stdio protocol test.

## Recorded control validation — December 3, 2026

The release checks exercised the real installed app through both interfaces on
an M4 Max with 64 GB unified memory, using a separate trailer library:

- MCP `generate` produced a fresh FLUX image at 768 × 448, four steps, seed 214
  in 126.99 seconds. Its glass/amber/slate scene was visually reviewed.
- CLI `generate` then used that PNG as the reference for LTX distilled i8x at
  384 × 256, 49 frames, eight requested steps, seed 214. The saved reference
  matched the generated image byte for byte. The engine reported three effective
  sampling steps under the reference-image strength/schedule and completed in
  588.47 seconds; the app completed preview handling in 593.27 seconds.
- The resulting MP4 has 49 distinct decoded frames at 25 fps, 1.96 seconds,
  H.264 video and stereo AAC at 48 kHz. All frames were reviewed together:
  the source sculpture remains coherent, with subdued movement and reflection
  changes. Full video/audio decoding succeeded. All 185,280 decoded audio samples
  were finite, peak amplitude 0.08985 and RMS 0.01425.
- A third queued request was cancelled through MCP while LTX was active. It
  reached `Cancelled` without starting another engine. Exactly one inference
  process was active during that check.
- A bounded MCP wait returned a running status after timeout, without cancelling
  the image job. Protocol tests cover initialization, notifications, tool listing,
  literal multiline prompts, strict arguments, timeouts and terminal failures.
- The full check run passed 28 Swift tests and two Python MCP tests. Regressions
  cover replaying cancelled/rejected receipts and cancellation behind a queue
  exceeding the generation batch size.

Machine-local receipts, JSON requests, status records, frame reviews and probes
are retained under `output/trailer/`; the generated jobs remain in the isolated
`output/trailer-library/`. These checks establish actual image-to-video control
and reference preservation, rather than a benchmark of longer or larger clips.

## Imported Hugging Face models

Models added through native Model setup have stable `hf-…` IDs. Run `models` and
`schema` against the same `--library` as the app to discover them. The helper reads
that library's `imported-models.json`; only the native app writes this registry.
Imported recipes carry family-aware defaults, local companion paths and pinned
source provenance. Submit an imported model ID just like a built-in ID. Keep its
registry and model folder with the library so history/reuse can resolve the model.

## Asset kit requests (2.2)

MCP `asset_kit` accepts `template` (`website`, `app-launch`, `game`), `brief`,
`modelID` (installed image model), and optional `seed`. It returns named job IDs
and a request/receipt manifest. Use `status`/bounded `wait` for each ID. The native
app still executes one job at a time. On partial submission, keep all IDs and
check uncertain receipts before retrying. Agent kits return a manifest directly;
they do not create native Asset Kits panel records. The panel owns its own saved
kit groups and export flow. Include Project Look guidance in the agent brief.

## Extend a local video

With the [LTX 2.5 engine and weights installed](ltx-video.md), use `ltx25-fast`.
For a fresh 20-second clip, omit reference fields and use `frames: 481` at
`width: 1024`, `height: 576`. For an extension, pass both `inputVideo`
(an absolute local MP4 or MOV path) and `extendSeconds` (4, 6, 8, 10 or 12).
Example:

```json
{
  "modelID": "ltx25-fast",
  "prompt": "The camera slowly pans right to reveal the rest of the coastline.",
  "inputVideo": "/absolute/path/from/video-status/video.mp4",
  "extendSeconds": 10
}
```

The Mac writes a new combined MP4 and keeps the source. A paired phone uses
its own completed job ID instead of sending file paths.

## Image input roles in Stud0Gen

`inputImage` is a start image for video and a reference image for stills. Draw
Things recipes expose one image. LTX 2.5 Fast additionally accepts `videoInputs`:

```json
{
  "modelID": "ltx25-fast",
  "prompt": "The yellow teapot turns slowly in warm studio light.",
  "inputImage": "/absolute/start.png",
  "frames": 49,
  "videoInputs": {
    "endImage": "/absolute/end.png",
    "audio": true,
    "cameraMotion": "dolly_in"
  }
}
```

Instead of start/end images, omit `inputImage` and `endImage` and pass
`videoInputs.keyframes`: up to ten objects with `imagePath`, `frameIndex` and
`strength` (0–1). Frame indices are zero-based, distinct and within the chosen
clip. These are temporal anchors, not independent subject/style references.
Start/end conditioning does not promise pixel-identical output frames.

Camera choices: `none`, `dolly_in`, `dolly_out`, `dolly_left`, `dolly_right`,
`jib_up`, `jib_down`, `static`, `focus_shift`. Negative prompts are passed to
local LTX negative guidance. `audio` defaults to true. Extension is a separate
operation and cannot combine these generation inputs. All images are copied
into the job folder. Reuse preserves the settings and available images.

FLUX.3 klein (`flux3-klein`) defaults to 16 steps/guidance 1; MOSS Image SFT
(`moss-image`) defaults to 30 steps/guidance 3. Both use existing separately
installed Draw Things weights and remain offline during generation.
