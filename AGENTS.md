# Stud0Gen project guidance

Stud0Gen is a native SwiftUI Mac workspace for local image and video generation.
The app is `Sources/Stud0GenApp`; shared model/history/control types are `Sources/H3Core`;
the JSON helper is `Sources/Stud0GenControl`. Read `docs/agent-control.md` for
Codex/Claude generation workflows and `docs/save-workflow.md` for delivery.

## Product naming

Use **Stud0Gen** in UI, prose, documentation and AI prompts.
The repository is `timothynice/Stud0Gen` and the website is
`https://stud0gen.vercel.app`. Keep redirects from the previous addresses;
never recreate the old repository name or remove the old website alias.
The existing local checkout path is an infrastructure detail, not a product name.
Preserve previous settings/library lookup keys only for migration compatibility.

## Generate through the app

Use the installed `stud0gen` CLI or `scripts/stud0gen-mcp.py` MCP adapter. Start
with `models`, `doctor` and `schema`. Submit a JSON request once, retain its UUID,
then use `status` or bounded `wait`. A timeout does not cancel the generation.
Do not resubmit merely because a wait timed out. Queue jobs through the native
app and keep one GPU inference process active at a time.

The six downloaded Draw Things entries are the two LTX-2.3 distilled 1.1
quantizations, ERNIE Image Turbo, Wan 2.2 TI2V, SDXL and FLUX.2 klein KV. MiniMax
H3 remains available through its original backend. Use model IDs from the
catalog. Draw Things checkpoint stores are not interchangeable with arbitrary
GGUF or safetensors files. Reuse installed weights and keep their companion
encoders/VAEs available. Preserve original checkpoint bytes and model metadata.

Image models produce PNG; video models produce MP4 previews. LTX is 25 fps and
may include stereo audio; Wan is silent; H3 is 24 fps. Use dimensions divisible
by 64 for Draw Things models and valid temporal frame counts. Keep the prompt,
model, seed and settings with generated artifacts. Reference images should come
from a known local path and are saved with each job.

## Preserve state and privacy

Only the native app writes `generations.json`. Control requests/statuses live in
the library's private `control/` directories; prefer the CLI rather than hand
editing them. Generation must stay local/offline. Keep credentials outside git.
The separately installed Draw Things CLI is not bundled into the app; read
`LOCAL-ENGINE.md` before changing that distribution boundary.

Identify the actual live library from the process's `.library.lock` before
replacing an installed app. Quit gracefully and create a consistent recoverable
backup of that library and preferences. Use separate libraries for smoke tests,
and verify an ordinary relaunch restores the user's original library. Do not
replace or close unrelated user applications.

## UI and checks

Keep the Studi0 typography, dark slate palette, yellow accent and app icon family
consistent. Use overlay scroll affordances that do not resize content as overflow
appears. Relevant checks are `swift test`, the MCP stdio test under `Tests/MCP`,
and a representative real generation through the native app when changing the
control or inference path. Tiny or low-step video smoke tests establish plumbing,
not production visual quality. Record those limits accurately.
