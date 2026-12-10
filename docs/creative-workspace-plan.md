# Creative workspace implementation plan

Build three native features on the existing offline engines and private library.

1. Explore: two/four sequential drafts, comparison, measured timing, reuse/refine/animate actions and saved session lineage.
2. Project Looks: persistent named style guidance, palette, avoid text and approved local references; explicit apply to composer.
3. Asset Kits: website, app-launch and game briefs expanded into coordinated image jobs, persistent kit tracking, individual retry and folder export with manifest.
4. Integrate all panels into the existing slate/yellow interface. Reuse the private control queue so only one inference process runs. Preserve existing user changes and original library.
5. Validate Swift and MCP tests, signed isolated review build, real generation through native queue, inspect UI and create a short feature/testing guide.

Initial scope uses installed models and existing engine capabilities. Exact identity, arbitrary natural-language image edits, LoRA training and new inference engines remain future work. Draft/final changes are explicit settings; reference guidance is not an identity guarantee. No cloud inference.

Delivery: signed local review app for testing, implementation source and feature guide. Production website/public release packaging is outside this feature build.

## Delivery review

Implemented all three native panels and MCP asset_kit requests. Swift checks: 45
passing tests. MCP checks: 3 passing tests. Signed 2.2.0 (6) local app. Ordinary
launch restored the user's original three-item library. Native panel navigation,
queued draft placeholders and cancellation were exercised. Kit recipes,
reference retention, corruption guards and portable exports have automated tests.

A complete new real image render was NOT validated: isolated attempts stalled
opening external model weights/Draw Things container metadata. The final attempt
was cancelled cleanly; no automatic retries remain queued. Process samples and
receipts are retained under ignored output/. This is a local testing release,
not a claim of completed production visual-quality or performance validation.
A known working metadata-only snapshot was retained privately under the user's
library EngineMetadata, without changing checkpoint bytes. No public deployment.

Scope limits: timing estimates require matching samples, there is no automatic
time-budget optimizer or identity guarantee; Refine/Finish/Animate stage the
composer. Agent asset kits return manifests rather than native panel kit groups.
