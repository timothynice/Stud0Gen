# Local model and LTX input evaluation — December 21, 2026

## Delivered builds

- Stud0Gen Mac **2.3.0 (20)**, source `17163f4`: Developer ID signed,
  installed and ordinarily relaunched with the original 48-entry library.
  Its `generations.json` remains byte-for-byte unchanged from the pre-install backup.
- Reach **1.1.0 (20261221144931)**, source `6e6b415`: signed and installed.
  Existing startup preference, permissions and paired-phone Stud0Gen access
  remain enabled; library sharing remains off. This is a local signed update,
  not a notarized public release.
- iPhone **1.0.0 (20261221142131)**, source `3b65231`: uploaded to App Store
  Connect, processing **VALID**, internal state **IN_BETA_TESTING**, assigned to
  the existing Internal Testing group. Later product commits affect Mac inference recipes,
  adapter behavior and progress reporting; the phone uses those host changes. Testing notes require the updated hosts.
- App Store Connect build ID: `b57ea657-0209-4c08-acb4-b66894e1dc62`.

## What the image controls mean

LTX 2.5 Fast accepts a start image and optional end image, **or up to ten timed
keyframes** with individual strengths. These are temporal anchors, not independent
subject/style reference sheets. Mac and iPhone expose the same choice, camera
motion, generated-audio toggle and negative prompt. The existing clip-extension
workflow remains separate from these frame controls.

The app validates distinct positions within the chosen duration, strengths from
zero to one, the ten-frame limit and mutually exclusive input modes. Generation
history keeps private copies. The phone imports from Photos or Files, stores
image bytes separately from preferences, and preserves durable upload IDs across
retry. Older hosts retain their supported UI and reject unsupported advanced
requests rather than silently dropping settings.

Reach maps only the authenticated phone owner's uploaded IDs to local paths,
pins images used by unfinished jobs and reserves incomplete-upload capacity.
The per-owner staging budget is 64 references and 512 MiB total, with the existing
20 MiB per-image limit. This accommodates multiple ten-keyframe jobs.

## Image evaluation

All generation ran locally in an isolated native Stud0Gen library on Timothy
Nice's M4 Max Mac with 64 GB memory, using the separately installed Draw Things
engine. One GPU inference process ran at a time. Original weights and the ordinary
library were preserved. Three matched prompts test product photography, exact
text/layout and a person in a scene at 1024 × 1024, seed 214.

| Model | Recipe | Product | Poster | Rainy station |
| --- | --- | ---: | ---: | ---: |
| FLUX.2 klein KV | 4 steps, guidance 1 | 127 s | 249 s | 115 s |
| FLUX.3 klein | 16 steps, guidance 1 | 152 s | 113 s | 107 s |
| MOSS Image SFT | 30 steps, guidance 3 | 506 s | 536 s | 500 s |

Elapsed time includes loading and saving. Other applications and builds were
running and memory pressure varied. These are observations, not controlled
speed benchmarks; three examples cannot establish an overall quality ranking.

All nine outputs were visually reviewed. FLUX.3's poster follows the requested
headline, brand line and three circles. Its product image has credible ceramic
materials and the requested two cups. Both FLUX versions produce convincing
rainy-station scenes, but crop the subject's feet despite the full-body request.
The FLUX.2 scene makes the coastal setting more explicit.

MOSS produces convincing ceramic texture and the correct object count. Its
poster has the requested text and circles with generous spacing. Its scene
includes the full body and feet, with a clear coastal station, umbrella and
raincoat. **FLUX.3 is the practical general-purpose addition; MOSS is a slower
option for text/layout and composition experiments.** Both are integrated into
the shared model catalog and available from the phone when installed on the Mac.

### Reference edit and LTX media checks

The timed-keyframe clip completed in **1,395 seconds**. Full decoding and media
inspection confirmed 49 H.264 frames at 24 fps, 1024 × 576, with stereo AAC at
48 kHz. Opening and final frames reflect their supplied anchors. The middle
frame shows pronounced overlapping/ghosted teapot and cup shapes between the
two different product compositions. This confirms functioning temporal inputs,
not convincing object continuity for this particular two-second transition.

The start/end retry completed in **1,369 seconds** with the same 49-frame,
24 fps, 1024 × 576 format and **no audio stream**. Full decoding passed. Its
opening/final compositions follow the supplied images; the middle shows motion
blur and distorted/duplicated object shapes. Dolly-in and negative-prompt settings
reached the runtime, but this single short example does not establish camera
accuracy or negative-prompt effectiveness. Both jobs preserved byte-identical
private image copies and their submitted settings.

The initial FLUX.3 reference edit completed in 92 seconds but failed the requested
yellow-to-cobalt-blue color change. Its generic 0.75 img2img strength resulted in
only three actual sampling steps. The corrected model-specific **1.0-strength** reference recipe completed the same
request through the updated native app in **281 seconds**, using all 16 sampling
steps. Visual review confirms cobalt-blue pottery with the two cups, composition,
camera angle, slate table and background closely preserved. The unsuccessful
initial output is retained beside the corrected result in the gallery. The
successful edit UUID is `CFDB797E-6E15-4EE7-A074-1FC2D0F6492D`. Two-second clips
establish request plumbing and valid media, not long-form production quality or
every camera mode.

## Fixes found during real execution

The pinned LTX Fast pipeline ignores its audio-output flag and always emits
audio. Stud0Gen now enforces silent output with the runtime's PyAV, copying video
packets without re-encoding. The first endpoint render finished inference but
failed delivery because Stud0Gen's minimal bundled FFmpeg cannot demux MP4.
The adapter now uses PyAV and retains the expensive source render outside the
temporary runtime if delivery fails. A real-media regression fixture confirms
silent output, unchanged encoded video packets and retained audio when enabled;
a failure test verifies recoverability.

Actual LTX logs also exposed progress counters that the old parser ignored.
The installed Mac build recognizes LTX sampling counters and loading/denoising
stages. The audio toggle now updates the duration summary to “Silent video”.

## Validation and retained evidence

- Swift: **59 tests passed** (32 app and 27 core), including the FLUX.3
  reference recipe and ten-anchor boundary checks.
- MCP/adapter: **five tests passed**, including actual installed-runtime PyAV
  media checks and recovery after post-processing failure.
- Reach service checks passed, including owner isolation, mapping, retry,
  reference retention, 64-reference quota and 512 MiB reserved capacity.
- iPhone suite: 11 unit tests (one pairing fixture skipped), eight UI tests
  (two explicit live-host fixtures skipped), no failures. The final targeted
  camera-control UI check passed and its screenshot was reviewed.
- Signing, hardened runtime, embedded helper and no-debug-hook checks passed.
  Ordinary Mac relaunch restored the original library. Paired physical-phone
  end-to-end fixtures were not run; those skips are not reported as passes.

Requests, UUID receipts, outputs, media metadata, gallery, screenshots and upload
receipts are retained under `output/model-evaluation`; the isolated native
library is under `output/review/session-5wso__kf/library`. Recoverable app,
library and preference backups are under `output/backups/2026-12-21-*`.
No cloud inference was used.

The signed Reach package is retained at
`../Reach/build/mac-distribution/20261221144931`. The phone archive/export is at
`Mobile/build/release/20261221142131`. Task-owned build staging caches and the
raw-app FFmpeg copy were removed; isolated inference processes were stopped.
The installed Stud0Gen and Reach apps remain running normally.

## Sources and integration boundaries

- [Draw Things release notes](https://drawthings.ai/downloads/) document engine
  support for FLUX.3 and MOSS.
- [FLUX.3 documentation](https://huggingface.co/docs/diffusers/v0.43.0/en/api/pipelines/flux3)
  describes text generation and reference-image editing. This release exposes
  one image input through Draw Things; upstream multi-reference editing and
  bounding-box layout are not advertised as shipped controls.
- [MOSS Image](https://github.com/OpenMOSS/MOSS-Image) documents the SFT
  text-to-image model used here.

The LTX controls target the installed local Fast image-conditioning workflow
at the existing 540p/720p portrait/landscape presets, 24 fps. The separate upstream
runtime also contains audio-source conditioning, IC-LoRA, retake and user-LoRA
pipeline families. These are not integrated in this release and are not
represented as interchangeable reference-image slots. The app does not claim
support for every upstream pipeline or every resolution/hardware combination.
