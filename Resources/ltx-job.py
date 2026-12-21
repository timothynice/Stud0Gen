"""Stud0Gen adapter for the pinned, separately installed LTX Desktop runtime."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def deliver_video(rendered, output, include_audio):
    # The pinned local Fast pipeline always emits audio, regardless of the API
    # flag. Enforce the requested output without re-encoding its video frames.
    if include_audio:
        shutil.move(rendered, output)
    else:
        subprocess.run(["ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error",
                        "-y", "-i", str(rendered), "-map", "0:v:0", "-c:v", "copy",
                        "-an", "-movflags", "+faststart", str(output)],
                       check=True, timeout=120)


def main():
    backend, models, request_path = [Path(x).resolve(strict=True) for x in sys.argv[1:]]
    request = json.loads(request_path.read_text())
    output = Path(request["output"])
    # Start each job with clean, private settings. In particular, the
    # user's LTX Desktop account/API settings are never read by Stud0Gen.
    with tempfile.TemporaryDirectory(prefix="ltx-work-", dir=output.parent) as directory:
        runtime = Path(directory)
        (runtime / "models").symlink_to(models, target_is_directory=True)
        os.environ.update(LTX_APP_DATA_DIR=str(runtime), HF_HUB_OFFLINE="1",
                          TRANSFORMERS_OFFLINE="1", HF_HUB_DISABLE_TELEMETRY="1",
                          HF_HOME=str(runtime / "hf"), HF_HUB_DISABLE_IMPLICIT_TOKEN="1",
                          LTX_PARALLEL_QUEUE_LANES="0")
        sys.path.insert(0, str(backend))
        import ltx2_server
        from api_types import ExtendRequest, GenerateVideoRequest
        from runtime_config.model_download_specs import resolve_active_ltx_model_id

        handler = ltx2_server.handler
        if ltx2_server.DEVICE.type != "mps" or handler.config.force_api_generations:
            raise RuntimeError("Local Apple Silicon generation is unavailable.")
        settings = handler.state.app_settings
        model_id = "ltx-2.5-22b-distilled"
        if resolve_active_ltx_model_id(models, model_id) != model_id:
            raise RuntimeError("The local LTX 2.5 model bundle is incomplete.")
        settings.active_ltx_model_id = model_id
        settings.use_local_text_encoder = True
        settings.prompt_enhancer_enabled = False
        settings.budget_mode = "cautious"
        settings.seed_locked = True
        settings.locked_seed = request["seed"]
        if request.get("inputVideo"):
            result = handler.extend.run(ExtendRequest(
                video_path=request["inputVideo"], duration=float(request["extendSeconds"]),
                mode="end", prompt=request["prompt"]))
        else:
            result = handler.video_generation.generate(GenerateVideoRequest(
                prompt=request["prompt"], model="fast", duration=request["seconds"],
                resolution=request["resolution"], aspectRatio=request["aspect"],
                fps=24, audio=request.get("audio", True), seed=request["seed"], imagePath=request.get("inputImage"),
                lastImagePath=request.get("lastImagePath"), keyframes=request.get("keyframes", []),
                cameraMotion=request.get("cameraMotion", "none"), negativePrompt=request.get("negativePrompt", "")))
        path = getattr(result, "video_path", None)
        if result.status != "complete" or not path:
            raise RuntimeError("LTX did not finish writing a video.")
        rendered = Path(path).resolve(strict=True)
        if not rendered.is_relative_to(runtime.resolve()) or rendered.suffix.lower() != ".mp4":
            raise RuntimeError("LTX returned an unexpected output path.")
        deliver_video(rendered, output, request.get("audio", True))


if __name__ == "__main__":
    main()
