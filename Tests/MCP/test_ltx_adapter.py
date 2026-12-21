import importlib.util
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch

RUNTIME = Path.home() / ".local/share/stud0gen/engines/ltx/source/backend/.venv/bin/python"

def load_adapter():
    source = Path(__file__).resolve().parents[2] / "Resources/ltx-job.py"
    spec = importlib.util.spec_from_file_location("ltx_adapter", source)
    adapter = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(adapter)
    return adapter

class LTXRecoveryTests(unittest.TestCase):
    def test_postprocessing_failure_preserves_render_outside_runtime(self):
        adapter = load_adapter()
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder); runtime = root / "runtime"; runtime.mkdir()
            rendered = runtime / "render.mp4"; rendered.write_bytes(b"expensive-render")
            with patch.object(adapter, "deliver_video", side_effect=RuntimeError("delivery failed")):
                with self.assertRaises(RuntimeError):
                    adapter.finish_video(rendered, root / "video.mp4", False)
            shutil.rmtree(runtime)
            self.assertEqual((root / "rendered-source.mp4").read_bytes(), b"expensive-render")


@unittest.skipUnless(RUNTIME.is_file() and shutil.which("ffmpeg") and shutil.which("ffprobe"), "Requires installed LTX runtime and FFmpeg test tools")
class LTXOutputTests(unittest.TestCase):
    def test_audio_off_removes_audio_and_preserves_video_packets(self):
        source = Path(__file__).resolve().parents[2] / "Resources/ltx-job.py"
        def deliver(original, output, audio):
            code = "import importlib.util,sys; from pathlib import Path; s=importlib.util.spec_from_file_location('adapter',sys.argv[1]); m=importlib.util.module_from_spec(s); s.loader.exec_module(m); m.deliver_video(Path(sys.argv[2]),Path(sys.argv[3]),sys.argv[4]=='true')"
            subprocess.run([str(RUNTIME), "-I", "-c", code, str(source), str(original), str(output), str(audio).lower()], check=True)
        with tempfile.TemporaryDirectory() as folder:
            original = Path(folder) / "original.mp4"
            output = Path(folder) / "silent.mp4"
            subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error",
                            "-f", "lavfi", "-i", "color=yellow:size=64x64:rate=24",
                            "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000",
                            "-t", "0.5", "-c:v", "libx264", "-c:a", "aac", str(original)], check=True)
            def probe(path):
                return json.loads(subprocess.check_output([
                    "ffprobe", "-v", "error", "-show_streams", "-of", "json", str(path)]))
            def video_hash(path):
                return subprocess.check_output(["ffmpeg", "-v", "error", "-i", str(path),
                                                "-map", "0:v:0", "-c", "copy", "-f", "hash", "-"])
            self.assertIn("audio", [s["codec_type"] for s in probe(original)["streams"]])
            deliver(original, output, False)
            self.assertEqual([s["codec_type"] for s in probe(output)["streams"]], ["video"])
            self.assertEqual(video_hash(original), video_hash(output))
            with_audio = Path(folder) / "with-audio.mp4"
            deliver(original, with_audio, True)
            self.assertIn("audio", [s["codec_type"] for s in probe(with_audio)["streams"]])
            self.assertFalse(original.exists())
