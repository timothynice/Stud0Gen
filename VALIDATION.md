# Stud0Gen validation — December 2, 2026

Test machine: Apple M4 Max, 64 GB unified memory, macOS 26. Native arm64 release,
Developer ID signed with hardened runtime. Models and scratch on an external
ExFAT SSD. Model files remain unmodified.

## Runtime correctness

An instrumented comparison traced green-noise output to zeroed file-backed
packed weights when loading the full video decoder with paging on ExFAT. The
same weights on internal APFS were correct. Initializing the final byte of each
extended temporary range before mapping fixed the measured corruption. This is
a demonstrated storage-path failure; the precise kernel cause is not proven.

The patched full decoder matches CPU output over 5,505,024 float values with
relative RMS error 9.25e-7 and maximum absolute error 3.40e-6. The unpatched
ExFAT path had relative RMS error 1.366. First denoising-block CPU/Vulkan
comparisons were finite, with roughly 0.2–0.5% BF16 rounding differences.
Twenty-four standalone GEMM cases and upstream normalization/storage checks pass.

A complete four-step test produced 56 frames at 384 × 256 and 24 fps, plus
stereo audio, in 680.87 seconds with cached conditioning. All 56 frames were
reviewed: a coherent red teapot, consistent illumination, no green corruption.
Decoded audio contained no nonfinite samples (peak 0.632, RMS 0.0147).
A fresh-prompt generation through the packaged app completed in 1106.39 seconds
(18m26s). All 56 frames were reviewed again: coherent red teapot, no green
corruption. The saved result is H.264/AAC, 384 × 256, 24 fps, 2.333 seconds,
with two audio channels. History persisted its Completed state after relaunch. The installed repaired
app played the fresh result (timeline advanced), reused its settings, and
exported an identical MP4 to the Desktop.
The original 49-forward base route and larger presets remain experimental.

## Application checks

Ten Swift tests pass. Coverage includes literal subprocess arguments, invalid
parameters, corruption preservation, exclusive library locking, interrupted-job
recovery, failure persistence, cancellation and child reaping, and a real
Range-resumed small upstream download followed by SHA-256 verification.

An observed crash occurred when SwiftUI VideoPlayer instantiated its generic
AVPlayerView subclass. The crash report showed unresolved superclass metadata.
Replacing that overlay with a native AVPlayerView via NSViewRepresentable fixes
the tested path. The repaired signed app loads and plays an imported real H3
video; the playback timeline advances. Setup uses branded yellow focus and
accent colors, with a single compact model-license link and no acceptance gate.

The FFmpeg helper decodes real VP9/Opus output into H.264/AAC MP4. It has no
network, GPL, or nonfree components and links only system libraries. Runtime
OpenMP is bundled and relocated; installed users do not need Homebrew or Python.

## Website checks

Local desktop (1440 px) and mobile (390 px) checks passed: no horizontal overflow,
Poppins loaded locally, screenshot assets loaded, demo video decoded with a
2.333-second duration, navigation anchors worked, and console errors were absent.
Automation used Chrome for Testing and the task-owned browser session was closed.

## Limits

Tested on one Mac configuration. No claim of validation across all Apple silicon
GPUs, macOS versions, filesystems, larger presets, or full base-mode rendering.
macOS 26 and 48 GB unified memory are deliberate release requirements. Fresh
conditioning and model loading add several minutes; generation is not instant.

## Signed release

The repaired app and DMG were accepted by Apple notarization and stapled.
Gatekeeper accepts the installed app and disk image; strict nested signature
verification passes. The app was installed from the mounted release DMG.
App submission: a1364936-6762-4abd-ae97-f6461719cc44.
DMG submission: 0990ce8f-9340-4cad-b47f-e21136e7b457.
