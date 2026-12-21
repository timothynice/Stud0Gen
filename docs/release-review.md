# Full review — Stud0Gen 2.1.0 (build 4)

Review date: December 3, 2026. Scope covers the entire batch since the last
committed original 1.0.0 review: Stud0Gen branding, six-model image/video
integration, local agent controls, trailer, website and marketing refresh.

## Shipping matrix

| Platform | Validation | Artifact | Destination |
| --- | --- | --- | --- |
| macOS arm64 / macOS 26+ | Full Swift suite, MCP protocol, native UI/library continuity, real local agent workflow | Developer ID signed/notarized app and DMG with corresponding source | `/Applications/Stud0Gen.app`; existing website downloads |
| Static website | Source/public parity, links/media, desktop/mobile browser review | `website/public` | Existing Vercel `stud0gen` production project |

No phone target or TestFlight destination exists. No new GitHub release or
LinkedIn publication is part of delivery; the LinkedIn launch text is a draft.
The Vercel project has no Git auto-deploy linkage; deployment is manual.

## Reviewed source and maintenance

- Reviewed model/history/control schemas, engine subprocesses, local/offline
  flags, literal arguments, private control files, queue cancellation, UUID
  replay and heartbeat readiness. The external engine stays separately installed.
- Updated README, agent guide, AGENTS guidance, changelog, third-party/engine
  notes, website/privacy and LinkedIn draft. Credits read the bundle version.
- Reviewed actual native screenshots and generated examples. Trailer titles and
  editing are separate from inference; the trailer does not imply real-time
  speed. No narration or hosted generation was used.
- Preserved the established H3 helper and FFmpeg distribution/patches. Exact
  corresponding FFmpeg source is included in app and source downloads.
- Kept task render libraries, checkpoints, credentials, caches, client backups
  and disposable previews outside git. Complete source credential-pattern scan
  and `git diff --check` passed. Python and shell syntax checks passed.
- Final review corrected conflicting H3 mode/step requests and normalized their
  saved settings. Packaging now rejects dirty source or an app revision that
  differs from HEAD. Documented build scripts are directly executable.

## Verified tests and real generation

- **29 Swift tests passed**, including H3/history, model defaults, request
  validation, native completion, cancellation, replay, heartbeat and large queues.
- **2 Python MCP tests passed** using real stdio JSON-RPC, initialization,
  discovery, literal prompts, strict arguments, status, failure and bounded waits.
- MCP FLUX generated a 768 × 448 amber-glass image in 126.99 seconds.
  Job: `72BB1D4A-E1F8-4B8E-85D6-9CBD861F42CE`.
- CLI LTX reference job `5950907F-E42B-4C43-B36E-169A8D82F146` used that exact
  PNG (SHA-256 matched), at 384 × 256, 49 frames and seed 214. It completed in
  593.27 seconds. All 49 unique frames were reviewed and remain coherent.
  H.264 video at 25 fps and stereo 48 kHz AAC fully decode.
- Eight requested LTX steps led to three effective sampling steps under fixed
  reference strength 0.75 and center crop. Both requested settings and runtime
  evidence are retained. This is a small reference-workflow validation.
- MCP cancellation of queued ERNIE request
  `46906CAE-C745-424B-B8DD-296DC1F67349` reached Cancelled without starting
  another GPU process. A bounded wait left the running image job intact.
- Final trailer is exactly 15 seconds: 450 frames, 1920 × 1080, 30 fps,
  H.264/AAC. Full decode and a 15-frame scene contact sheet passed. Source
  motion is slowed from 1.96 seconds to 3 seconds; its quiet ambience is mixed
  underneath. Original image, video/audio, logs and receipts remain in ignored
  `output/trailer/`; native jobs remain in `output/trailer-library/`.
- Website browser checks passed at desktop 1440 and mobile 390: no horizontal
  overflow, valid loaded images/fonts, zero console errors/warnings. The actual
  trailer loaded at 1080p/15 seconds and playback advanced without media errors.
  `scripts/check-site.py` passed source/public parity, every local HTML link,
  trailer metadata and source archive checks.

## User state and installed controls

The actual pre-install profile was identified through its live `.library.lock`:
`~/Library/Application Support/Stud0Gen`, with three history items and one saved
output. After graceful shutdown, library and preferences were backed up to
`~/Library/Application Support/Stud0Gen Backups/20261203-004031-pre-agent-controls`.
The original library hash, IDs, counts and preference values matched before
installation. Trailer validation used a separate durable task library.

The final notarized app was installed and launched normally, without a test
library environment override. Its process holds the original profile lock; all
three original IDs and the saved output remain. Strict nested signature and
Gatekeeper assessment pass. The unrelated previous-version app was left alone.

Installed the `~/.local/bin/stud0gen` shortcut. Registered the stable bundled
stdio adapter with Codex (`stud0gen`), Claude Code (`stud0gen-local`) and Claude
Desktop (`stud0gen`). Codex reports enabled; Claude Code reports Connected.
A real installed-wrapper handshake, six-tool discovery, live doctor and
seven-model discovery passed. Doctor confirms the ordinary library, control
readiness and available engine. Claude Desktop's prior servers/settings match
its recoverable backup. Existing client sessions need a normal restart to load
new tools; optional Claude project MCP approval remains the client's normal flow.

## Artifact and production evidence

- Source revision: `c99f30c65cef22a454591d239d0d755dae49320a`.
  App version 2.1.0, build 4; installed and DMG app source stamps match.
- App notarization accepted: `8cb84f87-cb3a-4f66-ba34-fdd0df2c3ab8`.
- DMG notarization accepted: `ee29cb0d-165c-48db-9a84-930b990833a3`.
  Both staples validate. The read-only mounted DMG app passed strict signature
  and Gatekeeper checks; the task mount was detached afterward.
- DMG SHA-256: `a5a33da229ee14d55706da5d097d1a3ec083c1a4afef4ffb5af3aed341881e32`.
- Source ZIP SHA-256: `e7b02bcfe5a65be67771c048eac2dab49d8335cf1a3fde1ee9fbf2974696d352`.
  ZIP comes from the committed source plus exact FFmpeg source archive.
- Production deployment: `dpl_6qEu7CcvFBameKVTXsVexR33Cnbd`, Ready,
  <https://h3-local-ncuvnk23j-timothynices-projects.vercel.app>, aliased to
  the previous website alias (now redirected to <https://stud0gen.vercel.app>).
- Downloaded production HTML, privacy, CSS, screenshot, fresh FLUX image,
  trailer, DMG, source ZIP and checksum file all match local SHA-256 values.
  HTTPS checks used the system trust store; Python's independent local CA
  configuration was unavailable. No certificate verification was disabled.
- Machine-local evidence: `output/production-smoke.json`,
  `output/installed-mcp-check.json`, `output/playwright/`, and ignored
  notarization receipts under `release/`.

This review record is saved after delivery; it does not change the artifact's
source revision above. Browser sessions and temporary QA files were cleaned up.

## Limits retained

Prior six-model checks are in `STUD0GEN-VALIDATION.md`. They include short,
low-step video tests with reduced Wan quality. Every model's reference workflow,
large/high-resolution presets and longer clips are not yet validated. Model
performance, hardware requirements and usage rights remain model-specific.

## Fast save — December 3, 2026 / build 5

Scope: accumulated native model-library/import work plus a 320-point right-side
Library panel. The toolbar toggle (Command-Shift-L) remembers visibility; hiding
it returns space to the preview. Cards constrain thumbnails/text to panel width,
with vertical-only scrolling and overlay scroll affordances.

Focused validation: 10 Swift tests passed across DrawThingsTests,
ImportedModelsTests and ModelGuidanceTests; both MCP stdio tests passed.
Diff whitespace, credential-pattern scan, build-shell and review-helper Python
syntax checks passed. A signed isolated native review verified the right panel,
collapse/restore, and importing/selecting a real PNG card without horizontal
scrolling. Existing real imported-model generation evidence remains recorded in
`docs/model-library.md` and ignored `output/hf-import-evidence/`.

Fast defers the full suite, accumulated editorial/marketing/site review,
notarized public packaging and website deployment. The last Full review above
remains the freshness baseline. Local install/continuity evidence follows after
delivery; no phone target exists.

Delivery verified: Developer ID signed Stud0Gen 2.1.0 (build 5), source
`642ec092c950c0cbb184cfcfe0b33668f0bedca8`, installed at
`/Applications/Stud0Gen.app`; strict nested signature verification passed.
Ordinary relaunch restored the original `.library.lock` under Application Support,
with unchanged history SHA-256, all three original IDs and one output. Model
paths/selection and license preference matched the pre-install backup. Collapse
persisted through quit/relaunch; the panel was restored open afterward. Native
video preview, wrapped card prompts, vertical overlay scrolling and control doctor
were healthy. Recoverable app, library and preferences backup:
`~/Library/Application Support/Stud0Gen Backups/20261203-143215-pre-build5`.
Task-owned review app/library/preferences were removed after graceful shutdown.
The existing Vercel project's Git link was verified absent before pushing main;
no public deployment was performed.


## Workspace UI refinement — 2.2.0 build 7

December 3, 2026. Canvas choices now show proportion thumbnails and ratios.
Model selection previews Best for, Tradeoffs and Limitations before explicit
confirmation. Added a labeled bottom Runtime drawer and collapsed Library rail,
log controls inside Runtime, gear Settings menu and a compact status footer.

Validation: all 45 Swift tests and 3 MCP tests passed; diff whitespace passed.
Signed isolated native review verified canvas thumbnails, model preview without
selection, explicit model confirmation, drawer labels, runtime log toggle and
Settings menu. Release nested signatures passed. Ordinary installed launch
restored the original Application Support library and all 3 history items.
No inference/control behavior changed in this UI refinement; no new generation
was run for it. Recoverable backup: `output/pre-ui-refinement-20261203-195513`.
Installed at `/Applications/Stud0Gen.app`; no public deployment performed.


## Fast save — native iOS remote and polling fixes, December 9, 2026

Product source: `bedaf19980aba121fec0aa42a0db37fd8a5d622b`. Saved the accumulated
Mac creative workspace and standalone ReachKit iOS work. The phone footer hides
while editing, polling no longer enters the mutation/transfer busy state, stale
reads cannot overwrite newer mutations, unchanged job snapshots do not publish,
and settings use the shared slate surfaces with yellow text controls.

Validation: 48 Swift tests, 3 MCP tests, 6 mobile unit tests, offline navigation /
draft / keyboard UI regression and signed live Reach polling regression passed.
The live fixture compared both pairing codes, loaded real catalog/jobs, sampled
Generate across 13 seconds and Queue across 9 seconds without disabled actions
or loading-row layout changes. It submitted no generation. Simulator screenshots
confirmed the keyboard footer and slate settings. One SwiftUI runtime frame
warning occurred during the live test; assertions passed and no broken layout
was observed. The first unsigned simulator attempt could not access Keychain;
the normal signed simulator run passed. Earlier real SDXL/cancellation/download
validation is retained in `Mobile/TESTFLIGHT.md`; it was not repeated for these
presentation changes.

Mac delivery: Developer ID signed 2.2.0 (10), strict nested signatures and source
stamp verified, isolated native launch passed. After graceful shutdown, preserved
the actual live Application Support library, preferences and old app in
`~/Library/Application Support/Stud0Gen Backups/20261209-210139-pre-fast-mobile-fixes`.
Ordinary installed relaunch held the original `.library.lock`; history SHA-256,
all 10 IDs and 7 saved outputs matched. Control doctor reported running, ready,
available engine and zero pending requests. The user's active Wan job finished
before shutdown. Test host stopped gracefully; task simulator was removed.

The Vercel project/account and absent Git deployment link were verified before
pushing main. Fast defers accumulated Full editorial/help/marketing/site review,
public notarized packaging and website deployment. The genuine Full freshness
baseline above is unchanged. Physical-device, relay, reference-upload and video
remote validation remain separate checks. iOS 1.0.0 (20261209210500) passed archive/export distribution checks and was
uploaded once. Apple build `0c364da4-cc4b-429f-84be-80fbdc7e3c70` is VALID and
IN_BETA_TESTING. Beta notes and the existing one-tester Internal Testing group
were verified through App Store Connect, including the group's build list.
Both installed Mac and iOS archive embed product source `bedaf19980aba121fec0aa42a0db37fd8a5d622b`.
Subsequent verifier-only maintenance records that archive's source separately so
later documentation commits do not invalidate an accepted artifact.


# Full review in progress — December 10, 2026

This batch reviews all saves since the December 3 genuine Full baseline, including
model management, collapsed rails, the creative workspace, iOS Reach companion,
and the Stud0Gen repository/site rename. The baseline is not advanced until all
selected validation and delivery below are verified.

- Source: Explore, Project Looks and Asset Kits now use shared slate/Poppins/yellow
  styling, immediate model selection and stronger readiness/validation behavior.
  Mobile adds saved-Mac foreground reconnect, persistent host-scoped removal and
  a keyboard Done inset. Removing a phone entry preserves Mac originals.
- Passed: 51 Swift tests, three MCP tests, shell/Python syntax, source/public
  website parity, local links and trailer format/decode. Seven signed simulator
  unit tests passed. Native Create tools and immediate selection were reviewed.
- Reviewed/updated: README, changelog, mobile guide, privacy, creative tour and
  LinkedIn draft. Desktop/mobile website layouts, loaded images and trailer
  playback were reviewed. A fresh native Explore screenshot is included. The
  existing 15-second trailer remains representative and is explicitly edited.
- The selected live iOS check paired securely, submitted jobs and confirmed queued
  cancellation. Generation then stalled opening an existing external model file;
  an independent direct file read also stalled. Real completion/download, saved
  launch reconnect and removal/relaunch verification remain pending. This failure
  is retained; it is not represented as a passing check.
- Mac 2.2.1 (11) and iOS 1.0.0 (20261210112509) are the prepared versions.
  Packaging, installation, TestFlight availability and production website
  deployment remain pending; no delivery is claimed by this source record.
- Before replacement, the original app was quit gracefully and its actual
  Application Support library (17 history IDs), preferences and app backed up in
  `~/Library/Application Support/Stud0Gen Backups/20261210-112755-pre-full-create-mobile`.
  The backup preserves model symlinks. Isolated tests use a separate library.

Physical iPhone/iPad keyboard behavior, relay, remote references and remote video
remain separate validation limits. No LinkedIn post, new GitHub release or App
Review submission is authorized by this save.


## December 10 prepared artifacts and blocked delivery

Product source `93834b234baaef716a1156161e62e35b84b356ef` is committed and pushed
to main. The remaining signed simulator UI run passed offline navigation/draft
persistence/keyboard and connected polling/layout (two UI tests). Reviewed the
keyboard screenshot: the slate Done inset meets the system keyboard without the
previous large blank area. Physical-device validation remains outstanding.

Prepared Mac 2.2.1 (11): strict signatures passed; Apple accepted app notarization
`ed8910c0-2a9c-4735-a64c-cef01c5ea4c7` and DMG notarization
`773d9af0-af61-44d9-bbf0-507da1c57658`. Both are stapled; Gatekeeper accepted the
DMG. Corresponding source/FFmpeg archive and download checksums are prepared,
and the final site checker passed. Signed native launch on a separate library
passed, but its small SDXL job also stalled at model-file open and was cancelled.
No inference/control implementation was changed to conceal the environmental
failure.

Prepared iOS 1.0.0 (20261210112509): archive/export verified App Store provisioning,
strict signature, disabled debugging, privacy manifest, fonts, production-only
resources and embedded product source. This IPA has **not** been uploaded; the
previous December 9 TestFlight build remains current.

The failed selected live check blocks local replacement, TestFlight upload and
production deployment. Full delivery and freshness approval are **incomplete**.
Task hosts stopped gracefully; task jobs cancelled; test apps closed; simulator,
task browser/profile and HTTP servers removed/stopped. Original preferences were
restored. An ordinary launch of the existing `/Applications/Stud0Gen.app` holds
the original library lock, with all 17 history IDs and history digest unchanged.
Existing app/data and recovery copies are retained. Evidence is under ignored
`output/full-save-20261210`; final artifacts are under ignored `release/` and
`Mobile/build/release/20261210112509`.

## December 16 Fast Mac install: LTX companions

Source `b4061a1c868e0c678ef2c110a569ac51bd401b5b` adds the two required
spatial upscalers to both LTX-2.3 distilled recipes. The standard variant
completed a real local render through an isolated native app: 512 × 320, nine
frames at 25 fps, eight steps and AAC audio. FFmpeg decoded the entire MP4
without errors. All 51 Swift tests and three MCP stdio tests passed.

Developer ID signed Mac 2.2.2 (12) passed strict bundle verification and was
installed in `/Applications/Stud0Gen.app`. The installed source stamp and
both catalog entries were verified. An ordinary relaunch reopened the original
library with the same history digest, 25 entries, 17 existing outputs and
unchanged model and workspace preferences. A recoverable library, preferences
and previous-app backup is retained locally.

No phone upload was made. App Store Connect confirmed that build
`20261216173930` is valid and available to the existing Internal Testing group.
It supports shared Reach pairing, which the standalone archive path in this
repository does not currently preserve. The Mac catalog fix serves the existing
phone build; uploading the standalone archive would regress pairing. The
provisional archive was stopped. Public downloads, site deployment and Full
editorial review are deferred.


## December 21 Fast delivery: models and LTX controls

Stud0Gen Mac **2.3.0 (20)**, source `17163f4`, is signed, installed and ordinarily
reopened with all 48 original library entries and the history digest unchanged.
Reach **1.1.0 (20261221144931)**, source `6e6b415`, is signed and installed with
existing pairing, permissions and startup settings preserved. Recovery backups
are retained under `output/backups/2026-12-21-*`.

Phone **1.0.0 (20261221142131)**, source `3b65231`, is uploaded, VALID and
IN_BETA_TESTING in the existing Internal Testing group. Its exported package
passes shared Reach pairing, production signing and resource checks; the older
standalone-pairing limitation recorded above is addressed. Later Mac-only
recipe/adapter changes are consumed through the updated host. Testing notes name
Mac build 20.

LTX now exposes start/end images or up to ten timed anchors, individual strength,
camera motion, negative prompts and audio output on Mac and iPhone. Two real
49-frame/24-fps videos passed full decoding and audio-presence/absence checks.
The transitions show visible ghosting/distortion; these are input-plumbing checks,
not evidence of production motion quality. Nine matched text-to-image samples
were reviewed. FLUX.3's reference color edit passed after correcting its sampling
strength; the failed initial edit and failed initial silent delivery are retained
as evaluation evidence.

All 59 Swift and five MCP/adapter tests passed. Reach service checks passed.
iPhone unit/UI suites passed with explicit pairing/live-host fixture skips;
physical-phone end-to-end checks are not claimed. The final UI screenshot was
reviewed. Details, timings, input semantics, upstream feature boundaries and
artifacts are in [the completed evaluation](model-evaluation-2026-12-21.md).
This delivery covers local signed hosts and internal TestFlight, not public DMGs
or website deployment.
