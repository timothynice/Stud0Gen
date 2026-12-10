# Standalone Studi0Gen iOS app

## Ownership and scope

The native iPhone/iPad product belongs in the Stud0Gen repository. Reach owns ReachKit and the
Mac host's connection, approval, service and transfer implementation. Another
agent is actively documenting that contract in the Reach repository; consult
`../Reach/Docs/Services/` before implementing against it. Do not modify Reach's
working tree or copy its temporary GenerationView into the product.

Generation runs on the awake, reachable Mac. No iCloud, Folio dependency, cloud
library synchronization, mobile inference, or second GPU queue is in scope.
Transfers create explicit phone copies. Disconnection does not cancel Mac work.

## Existing integration (inspection, December 9, 2026)

- ReachKit is a local Swift package with iOS 17/macOS 14 support. It exposes
  ReachPeer, SavedMacStore, ReachAutoConnector, ReachServiceConnection and the
  higher-level ReachServiceClient. Read the incoming handoff docs for the final
  recommended client surface and lifecycle responsibilities.
- Reach's temporary Stud0GenPhone target uses the bundle identifier
  `design.timothynice.stud0gen.ios`. Preserve that product identity when moving
  ownership here; coordinate retirement of the temporary target with Reach.
- Service-only sessions must not start screen capture or send desktop input.
  They have separate Mac-side service approval. Do not share desktop credentials.
- Current host supports one transport at a time. Switching from Reach mobile
  requires disconnecting it before connecting this app. Do not advertise
  simultaneous clients or shared cross-app pairing as shipped features.
- Service history is the latest 20 owned jobs, not the full Mac library. The
  current transfer API exposes completed originals, not gallery thumbnails or
  live frame previews. Never fabricate generation previews or progress.
- Service generation uses durable IDs, existing receipt recovery and checksum
  verified chunked transfer. Preserve the same ID after uncertain submission.

## Product interface

Use the desktop Poppins fonts, canonical Studi0Theme slate/lemon colors and
existing app icon family. Native SwiftUI content, Dynamic Type, VoiceOver labels,
44-point touch targets, reduced motion support, and overlay scroll indicators.

Screens:

1. Create/Studio: installed Mac model catalog, image/video mode, draft prompt,
   reference photo/file, model-default canvas and settings, explicit Generate.
2. Queue: authoritative remote state, cancellation, same-job recovery and
   visible request/transfer errors. No estimated percentage without real data.
3. Library: clearly labelled app-owned recent jobs and downloaded copies,
   image/video viewer, verified download, reuse settings, system Share.
4. Connection: discovery, saved Macs, relay invitation import, six-digit pairing,
   scope approval, reconnect/disconnect and explicit forget/error handling.

Downloads remain deliberate, particularly for large videos. Show placeholders
for undownloaded results until a supported thumbnail API exists. Access to a
result never implies it has been saved to Photos.

## Implementation and verification

- Add a separate iOS project under `Mobile/`, depending on ReachKit without
  altering the Mac Swift package or existing desktop work.
- Keep app-owned presentation/drafts/cache behind an adapter around the public
  ReachKit contract; do not create another cryptographic or networking protocol.
- Preserve pending-job state across disconnection, process termination and
  foreground transitions. Retrying submission must keep the durable job ID.
- Build and inspect isolated iPhone and iPad simulator instances. Clearly label
  any fixture screenshots. Do not touch the user's installed Mac app or library.
- Verify encrypted real-host pairing, one real generation, disconnect/reconnect,
  cancellation and verified file download using an isolated library when host
  changes are required. Compilation or visual fixtures do not establish that.
- The standalone target owns TestFlight distribution for the preserved bundle ID.
  Reach’s temporary Stud0GenPhone target remains a harness and must not be uploaded.

## Design checkpoint

The gen-ui skill was selected for visual direction. It requires two generated
concepts and user selection before code changes. Current concepts are in ignored
`output/mobile-design/concept-1.png` and `concept-2.png`. They are proposals with
illustrative media and states, not screenshots of implemented or live phone UI.

- Concept 1: focused Create form and two-column results gallery.
- Concept 2: canvas-led Studio and focused Queue.

Both were generated with the built-in image generation tool in the skill's
default high-quality workflow. Prompts specify the existing Mac screenshot as
brand/content reference, the former mobile home as a shell to replace, Poppins,
slate/lemon colors, native controls, real safe areas, and no invented operational
metrics. Only the selected concept is an implementation target. Running-job
previews and determinate bars in generated concepts must be corrected to match
actual API capabilities.

## Approved direction and implementation

Timothy selected Concept 2 with Concept 1’s Library, then authorized the complete
standalone app and TestFlight publication. The app is implemented under `Mobile/`:
canvas-led Studio, Queue, local gallery, original-media viewer, pairing and access.
The product name is **Studi0Gen**. Poppins and the existing Mac icon are bundled;
concept illustrations are not shipped. ReachKit remains a sibling package.

The native interface uses the real catalog, job states and checked original-file
transfers. Blank seeds become an explicit random UInt32 before durable submission,
so resuming a request preserves its seed as well as its ID. Unconfirmed intent can
be resumed or explicitly abandoned with a warning that Mac work may still exist.

Live validation used a disposable native Mac library and a service-only Reach
fixture that compares both pairing codes. A real SDXL 1024×1024, 25-step image
completed in 114 seconds. A second intentional queued request was cancelled before
inference. Foreground reconnect and verified phone download passed; the native
library contains one completed image, not duplicate inference from reconnecting.
The ordinary installed Mac application and library were left untouched.

Actual screenshots are in ignored `output/mobile-live-attachments-3/`; generated
concepts remain proposals only. Offline UI and unit checks are separate from live
integration. Physical-device, relay and video generation validation are still
separate checks; a successful image run does not establish those paths.

## TestFlight delivery

Version 1.0.0, build 20261209181407 was signed, exported, verified and uploaded
on December 9, 2026. App Store Connect app 6845322017 is named Studi0Gen and
preserves design.timothynice.stud0gen.ios. Apple reports VALID processing and
IN_BETA_TESTING for the internal group with Timothy’s account-holder tester.
The build includes setup/testing notes. No external beta or public App Store
submission was made. See `Mobile/TESTFLIGHT.md` for the delivery record.
