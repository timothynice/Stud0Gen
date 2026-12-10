# Studi0Gen TestFlight

- App Store Connect app: `6845322017` (Studi0Gen).
- Bundle: `design.timothynice.stud0gen.ios`.
- Version: `1.0.0`; build: `20261209181407`.
- Distribution: private Internal Testing group, one account-holder tester.
- The signed, verified IPA was accepted by Apple on December 9, 2026.
- Apple processing is `VALID`; internal build state is `IN_BETA_TESTING`.
- Verified membership in the Internal Testing group with the account-holder tester.
- Manage: https://appstoreconnect.apple.com/apps/6845322017/testflight
- External/public beta testing and App Store review have not been submitted.

## First use

Keep your Mac awake with Studi0Gen and the services-capable Reach Mac build
running. Disconnect Reach mobile if it already occupies the host connection.
Open Studi0Gen on your phone, connect to your Mac, compare both pairing codes,
and approve generation and transfer access in Reach on the Mac.

Create in Studio, follow progress in Queue, and download completed originals in
Library. Share or Save to Photos explicitly. Generation continues when the phone
app is backgrounded; reopen and reconnect to check progress.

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
