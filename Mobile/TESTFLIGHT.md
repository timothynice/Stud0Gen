# Studi0Gen TestFlight

## Reuse reference images

Build `1.0.0 (20261220100640)` uses product commit `5229dff` and ReachKit
commit `4906337`. **Use these settings** restores the original reference
when it is saved on the phone. The draft keeps the image across relaunches.
References from the browsed Mac library are not transferred to the phone.

All nine signed iPhone simulator tests passed. The pairing fixture verified
that reusing a completed job sends the same reference bytes under a new
request ID. The signed IPA passed distribution verification. App Store Connect
build `15b2184f-0961-493d-aa1b-c19c7c2f0243` is `VALID` and
`IN_BETA_TESTING` in the existing Internal Testing group with beta notes.

Stud0Gen for Mac `2.2.3 (15)` shows the attached reference in the composer and
recovers archived references after a library move. The focused regression and
isolated launch passed. The signed local install reopened the original library
with 47 entries, 43 available outputs and the original model settings.

## Draft canvas, Queue details, and Library badge

Build `1.0.0 (20261218190328)` uses product commit `0f5e938` and ReachKit
commit `4906337`. Studio shows a blank canvas sized to the draft with the
current settings. Queue shows the submitted parameters and any saved reference
thumbnail, with job actions grouped below the details. Library badges newly
finished jobs until the tab is opened.

Nine signed iPhone simulator unit tests and three UI regressions passed. The
signed IPA passed provisioning, pairing entitlement, signature, privacy and
production resource checks. This phone-only build was uploaded after the
active Mac generation finished. App Store Connect build
`60366e6c-31b1-4e12-a092-73e92ae33403` is `VALID` and `IN_BETA_TESTING` in the
existing Internal Testing group, with beta notes and one tester.

## Reference support by model

Build `1.0.0 (20261218164544)` uses product commit `ca7794a`. Reference remains
visible when the selected model does not support reference images. The button
is disabled and a short explanation identifies the model limitation.

Nine signed iPhone simulator unit tests and two Reference UI regressions passed.
The simulator verified that the button is disabled with ERNIE Image Turbo,
reopens Photos and Files after switching to SDXL, and remains usable before the
model catalog has loaded. The signed IPA passed the App Store export checks.
This was a phone-only update. App Store Connect build
`d4feadf9-3b78-4741-8e89-16b79311a84e` is `VALID` and `IN_BETA_TESTING` in the
existing Internal Testing group with beta notes and one tester.

## Reference picker

Build `1.0.0 (20261218163656)` uses product commit `6f69ebe`. Reference opens a
Photos or Files menu before the phone connects to a Mac. The draft keeps the
reference when switching models, and generation waits for a compatible model
or removal of the reference.

Nine signed iPhone simulator unit tests and the Reference menu UI regression
passed. The App Store export passed provisioning, pairing entitlement,
signature, source stamp and privacy checks. This was a phone-only update. App Store Connect build
`50e89704-6b0a-4724-8e2d-e0bd79812a0c` is `VALID` and `IN_BETA_TESTING` in the
existing Internal Testing group with beta notes and one tester.

## Phone media and downloads

Build `1.0.0 (20261217205131)` uses product commit `e0476db` and ReachKit
commit `4906337`. App Store Connect build
`5b7bacfd-4d75-424c-bf95-4e965b4ae9c5` is `VALID` and
`IN_BETA_TESTING` in the existing Internal Testing group. The tester count,
beta notes, and existing encryption declaration were verified. The standalone
IPA passed the shared pairing entitlement, provisioning, strict signature,
source stamp, privacy manifest and production resource checks.

Nine signed iPhone simulator unit tests passed, including an encrypted pairing
fixture with automatic PNG and MP4 downloads, manual Mac downloads, and the
Queue-to-Library transition. The tall-preview UI regression verified the Video
tab, PNG rendering, Library filters and the item-specific removal alert.
Offline navigation and draft persistence also passed. The Reach tests passed
with both the existing owned-job transfer and the new library sharing consent,
path and revocation checks. Transfer tests used fixture files. A new inference run and physical iPhone
installation were not verified.

Stud0Gen for Mac `2.2.3 (14)` was signed and installed. An ordinary launch
reopened the original library with its 23 history entries and all 19 previously
available outputs.

Reach for Mac build `20261217205025` was signed, notarized and installed.
Reach relaunched with its original settings, pairing records, HTTP profile
and Stud0Gen job receipts. To browse desktop results, open Reach Settings →
General → App services and enable **Share Stud0Gen library with paired
phones**, then tap **Browse Mac library** in the phone app.

## LTX 2.5 and Extend

Build `1.0.0 (20261217111100)` uses product commit `1823753` and ReachKit
commit `257f649`. App Store Connect build
`e640d995-2273-4257-9b57-869b263938bd` is `VALID` and `IN_BETA_TESTING`
in the existing Internal Testing group.

On this Mac, the local 540p test exported a **20.042-second** clip and a
**30.042-second** continuation, both at 24 fps with audio. The original clip
was preserved. The base render took about 64 minutes and the extension took
about 4 hours 11 minutes. The updated Stud0Gen and Reach Mac apps were installed,
and Stud0Gen reopened the original library with all 23 history entries.
Installation on a physical iPhone has not been verified.

## Redesigned companion with shared pairing

Build `1.0.0 (20261216204306)` comes from product commit `e8c3524` and
ReachKit commit `2020c10`. It replaces the integration harness shipped as
`20261216173930` under the same bundle identifier.

The iPhone simulator paired with a Reach host first, then Stud0Gen reused that
identity over Bonjour without a second code. The test verified the companion
could not control the desktop, respected explicit disconnect, and removed a Mac
from the list after the pairing was cleared. Eight iPhone tests and one UI
navigation check on each of iPhone and iPad passed. Two opt-in tests requiring
the live generation fixture were skipped.

The App Store export passed signing and provisioning verification, including the
shared Reach keychain group and a check that the integration harness was absent.
App Store Connect build `4bd8a265-56da-43a6-9063-fe18385ff14a` is `VALID` and
`IN_BETA_TESTING`. Membership in the existing Internal Testing group and its one
tester were verified. Physical-device installation and reconnect have not yet
been verified.

## December 9 release

- App Store Connect app: `6845322017` (Studi0Gen).
- Bundle: `design.timothynice.stud0gen.ios`.
- Version: `1.0.0`; build: `20261209210500`.
- Distribution: private Internal Testing group, one account-holder tester.
- The signed, verified IPA was accepted by Apple on December 9, 2026.
- Apple processing is `VALID`; internal build state is `IN_BETA_TESTING`.
- Verified membership in the Internal Testing group with the account-holder tester.
- Manage: https://appstoreconnect.apple.com/apps/6845322017/testflight
- External/public beta testing and App Store review have not been submitted.

## First use with shared pairing

Keep your Mac awake with Stud0Gen and Reach running. If your Mac isn’t listed in
Stud0Gen, open Reach on the phone to publish its existing pairing or pair there
for the first time. Disconnect Reach’s remote desktop session on the phone, then
open Stud0Gen and select your Mac. If generation access is disabled, turn on
Stud0Gen access for paired phones in Reach on the Mac.

Create in Studio and follow progress in Queue. Completed results appear in
Library; results started on this device download automatically while connected
in the foreground. Share or Save to Photos explicitly. Generation continues
while the phone app is backgrounded; reopen and reconnect to pick up downloads.

## Validation

Six mobile unit tests and native offline navigation/draft UI tests passed.
Live Reach pairing, owned catalog/jobs, real SDXL inference, queued cancellation,
foreground reconnect, and checksum-matching PNG download passed against an
isolated Mac library. One image completed, and the second deliberate request was
cancelled before inference. Desktop Swift tests passed (21 tests).

The UI was visually checked on iPhone, compact iPhone and iPad, including the
largest accessibility text setting. Physical-device, relay, reference upload and
video-generation validation remain separate checks. The Library shows this
client’s owned recent jobs and downloaded copies; it does not sync the full Mac
library. Reach currently permits one connected client at a time.


## December 9 UI fixes

Build `20261209210500`, source `bedaf19980aba121fec0aa42a0db37fd8a5d622b`,
ReachKit `c47a851a48babe51db4903ba3067f7d14c653378`. Apple build
`0c364da4-cc4b-429f-84be-80fbdc7e3c70` is VALID and IN_BETA_TESTING in the
existing Internal Testing group (one tester). Beta notes were saved and group
membership verified in both directions. Exported IPA source stamp, App Store
profile, strict signature, privacy manifest and production-only resources passed.

The Generate footer and tagline hide while typing; Done dismisses the keyboard.
Background polling no longer disables actions or inserts a Queue loading row;
job updates publish only when changed and cannot overwrite newer mutations.
Settings rows and shape buttons match the shared slate/yellow palette. Six unit
tests and offline UI regression passed; a signed live Reach test sampled several
polls with Generate enabled and Queue layout steady. One SwiftUI frame warning
was logged during the passing live test without a visible layout failure.
