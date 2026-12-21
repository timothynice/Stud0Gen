# Stud0Gen local inference engine

Stud0Gen keeps the original bundled H3 runtime and supports eight curated
Draw Things recipes, including FLUX.3 klein and MOSS Image SFT, through the official `draw-things-cli` executable.
These Draw Things `.ckpt` files are engine-specific stores, not interchangeable
with arbitrary Stable Diffusion / GGUF checkpoint files.

Run `scripts/setup-draw-things.sh` to install the pinned official macOS release
`v26.1128.0` in `~/Library/Application Support/Stud0Gen/Engines/`.
The script checks the release SHA-256 before making it executable. An existing
Homebrew CLI is also detected. `STUD0GEN_DRAWTHINGS_CLI` may select another
compatible installation.

Every invocation uses `--local --offline --no-download-missing`. There are no
cloud or remote-server flags and no account is needed. Missing weights fail
with a log rather than starting an unexpected download. Generation runs in an
independent process, so Draw Things does not have to be open.

Each job saves a lightweight `engine-models/` view containing symlinks to the
selected model drive, local custom model specifications and cached model
catalog/configuration data copied from Draw Things. This is needed for the
installed FLUX.2 KV variant and newly added community model definitions. The
original checkpoints and Draw Things settings are not modified. Keep the model
drive mounted. This setup currently expects Draw Things' local custom/catalog
metadata to remain available for community models; it does not bundle a complete
redistributable model catalog.

Images save directly to PNG. Videos save H.264 MP4 via the engine. The existing
H3 runtime continues to save WebM and convert to MP4. Sampling settings start
from the engine's model recommendations with the UI's explicit dimensions,
steps, guidance, seed and frame count layered on top.

## Distribution boundary

The official Draw Things engine is GPLv3. It is installed separately and is not
included in Stud0Gen's signed application bundle. Its repository includes
[specific licensing guidance](https://github.com/drawthingsai/draw-things-community#license) for standalone applications, client/server packages
and deep integration. Review that guidance before distributing an integrated
engine edition or changing this packaging arrangement. The app's MIT license
does not grant rights to engine code or model weights.

Official sources:
- https://github.com/drawthingsai/draw-things-community
- https://github.com/drawthingsai/draw-things-community/releases/tag/v26.1128.0

## Hugging Face checkpoint imports

Model setup can download pinned, SHA-256-verified public single-file safetensors
checkpoints and invoke the installed CLI's `models import --dry-run`, followed by
an offline conversion. The current import profiles accept standard SD 1.x and
SDXL Base only. Missing companions are installed through an explicit `models
ensure` action. This does not change the separately installed engine boundary.

Each imported checkpoint has its own library `Models/hf-…` folder. Persistent
recipes in `imported-models.json` include source provenance and an engine-spec
snapshot. Imported generation builds its local model view from that snapshot,
without reading the user's Draw Things container or community cache. See
[model-library.md](docs/model-library.md) for import limits and storage behavior.

## LTX 2.5 Fast and Extend

LTX 2.5 uses the separately installed, pinned Lightricks runtime on Apple
Silicon, with no HTTP listener. The engine and model weights are never bundled.
The setup and download tools can point at an external model drive; generation
uses a private temporary runtime configuration and only the local text encoder.
See [LTX 2.5 setup](docs/ltx-video.md).
