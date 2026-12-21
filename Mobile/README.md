# Studi0Gen for iPhone and iPad

A standalone native SwiftUI workspace. Your awake Mac runs the models; ReachKit
provides encrypted pairing, LAN/relay routing, scoped service RPC and checked file
transfer. No iCloud, cloud library or mobile model downloads.

The first internal TestFlight release and validation notes are recorded in
[TESTFLIGHT.md](TESTFLIGHT.md).

## Build

Keep sibling checkouts of Stud0Gen and Reach (`../../Reach` from this directory).
The Reach handoff is `Reach/Docs/Services/Integration.md`. Install Xcode 27.2 and
XcodeGen, then:

```sh
xcodegen generate --spec Mobile/project.yml
open Mobile/Studi0Gen.xcodeproj
```

Build the Studi0Gen scheme. Baseline: iOS/iPadOS 17. Bundle identity:
`design.timothynice.stud0gen.ios`, team `B7VLZJMQAL`. The old Stud0GenPhone target
in Reach is a test harness and must not be uploaded as the product.

Use a Reach build that supports shared phone pairing on both devices. Pair your
Mac in Reach on the phone; if it’s already paired, open Reach once to publish the
saved pairing. Disconnect the remote desktop session before opening Studi0Gen.
It uses Reach’s verified Mac identity and saved LAN or relay routes, with
generation and file access handled by Reach on the Mac. Manage pairing and relay
settings in Reach.

## Workspace

- Studio: canvas-led composer, image/video model catalog, reference photos/files,
  canvas, steps, guidance, seed and negative prompt. Drafts persist on the phone.
  With an updated Reach/Stud0Gen Mac host, LTX 2.5 Fast offers a start/end image
  pair or up to ten timed keyframes with individual strengths, camera motion and
  generated-audio control. These are timeline anchors, not separate subject/style
  references. Image bytes persist in draft files and remain available for retry
  and reuse; older hosts do not advertise the advanced controls.
- Queue: pending and running Mac jobs, explicit cancellation and recovery of
  uncertain submission using the original immutable request UUID. Remove cancels active
  requests first, then removes the entry and any downloaded copy from this device;
  the Mac's originals are retained. Removed entries stay hidden across refreshes.
- Library: completed jobs and downloaded local copies, image
  zoom, video playback, reuse settings, system sharing and explicit Save to Photos.
  Jobs started on this device download automatically while connected in the
  foreground. To browse and download Mac creations on demand, enable **Share
  Stud0Gen library with paired phones** in Reach’s Mac App services settings,
  then tap **Browse Mac library**. Earlier phone jobs without saved origin
  information are available for manual download. Undownloaded originals show a
  placeholder; the current protocol does not offer remote thumbnails.
- Connection: shared Reach pairing, Mac-side access, automatic reconnect and
  explicit disconnect. The last
  saved Mac reconnects at launch and on return to the foreground, with capped
  backoff while unavailable. Explicit disconnect stays respected across launches.
  iOS suspension closes the transport; jobs continue on the Mac.

Files and pending intent are isolated by authenticated Mac fingerprint. Downloads
are limited to 512 MiB by ReachKit and verified before becoming visible. References
are converted to PNG, capped at 20 MiB and downscaled to at most 2048 pixels on the
longest edge. Cancellation of a local task/connection never cancels inference.

## Validation and delivery

Use a task-owned simulator for `xcodebuild test`. Unit checks cover durable intent,
reference identity, cross-host isolation, explicit random seeds, bounds and temporal frame
rules. UI tests cover navigation, draft persistence and settings. Live integration
is explicitly selected with `STUDIO_REVIEW_PORT` and the task-only host harness in
`Integration/`; its launch hooks compile only in Debug and are checked absent from
exports. It uses an isolated native library, never the user's ordinary library.

`Mobile/scripts/build-testflight.sh` creates a fresh signed archive/export and
verifies it. `Mobile/scripts/upload-testflight.sh BUILD_NUMBER` verifies again and
uploads that exact artifact. Credentials stay at the existing external key path;
never copy the .p8 file into the repository. App Store Connect processing and
internal group assignment must be verified separately from upload acceptance.

Poppins is distributed under the included SIL Open Font License. ReachKit is MIT
licensed; the app's acknowledgments include its notice. The separately installed
Mac inference engine is not included in this iOS app.
