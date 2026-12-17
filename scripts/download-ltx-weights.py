#!/usr/bin/env python3
"""Fetch the approved LTX 2.5 files into the external model folder."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import os
from pathlib import Path
import shutil

REPO = "Lightricks/LTX-2.5"
REVISION = "69ecadd4932572caf956135d41cbcdbd697aa442"
FILES = (
    "diffusion_models/ltx-2.5-22b-distilled-transformer-bf16.safetensors",
    "latent_upscale_models/ltx-2.5-latent-spatial-upscaler-x2-bf16-1.0.safetensors",
    "vae/ltx-2.5-video-vae-bf16.safetensors",
    "vae/ltx-2.5-video-vae-conv-bf16.safetensors",
    "vae/ltx-2.5-audio-vae-bf16.safetensors",
    "text_encoders/gemma4-12b-with-proj-ltx-2.5-bf16.safetensors",
)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("models", type=Path, help="existing model folder passed to setup-ltx-engine.sh")
    models = parser.parse_args().models.resolve(strict=True)
    folder = models / "ltx-2.5"
    folder.mkdir(exist_ok=True)
    stage = folder / ".download"
    stage.mkdir(exist_ok=True)
    os.environ["HF_XET_CACHE"] = str(stage / "xet")
    os.environ.setdefault("HF_HUB_DOWNLOAD_TIMEOUT", "60")
    # A local-dir download keeps partial and completed files on this drive.
    from huggingface_hub import get_hf_file_metadata, get_token, hf_hub_download, hf_hub_url

    token = get_token()
    if not token:
        parser.error("Sign in via hf auth login after accepting the model terms on Hugging Face.")
    entries = []
    for filename in FILES:
        url = hf_hub_url(REPO, filename, revision=REVISION)
        size = get_hf_file_metadata(url, token=token).size
        if not size:
            raise RuntimeError(f"No expected file size for {filename}")
        destination = folder / Path(filename).name
        if destination.exists() and destination.stat().st_size != size:
            raise RuntimeError(f"Existing file has the wrong size: {destination}")
        if not destination.exists():
            entries.append((filename, size))
    size_left = sum(size for _, size in entries)
    if shutil.disk_usage(folder).free < size_left + 1_000_000_000:
        raise RuntimeError(f"The model drive needs up to {size_left / 1e9:.1f} GB free for the remaining files.")
    print(f"{len(entries)} model files to download ({size_left / 1e9:.1f} GB).", flush=True)

    def fetch(entry):
        name, size = entry
        print(f"Downloading {Path(name).name} ({size / 1e9:.2f} GB)", flush=True)
        staged = Path(hf_hub_download(REPO, name, revision=REVISION, local_dir=stage, token=token))
        if staged.stat().st_size != size:
            raise RuntimeError(f"Unexpected file size: {name}")
        staged.replace(folder / Path(name).name)
        print(f"Ready: {Path(name).name}", flush=True)

    with ThreadPoolExecutor(max_workers=2) as pool:
        list(pool.map(fetch, entries))
    print(f"LTX 2.5 weights are ready in {folder}", flush=True)


if __name__ == "__main__":
    main()
