import importlib.util
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


@unittest.skipUnless(shutil.which("ffmpeg") and shutil.which("ffprobe"), "Requires FFmpeg tools")
class LTXOutputTests(unittest.TestCase):
    def test_audio_off_removes_audio_and_preserves_video_packets(self):
        source = Path(__file__).resolve().parents[2] / "Resources/ltx-job.py"
        spec = importlib.util.spec_from_file_location("ltx_adapter", source)
        adapter = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(adapter)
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
            adapter.deliver_video(original, output, False)
            self.assertEqual([s["codec_type"] for s in probe(output)["streams"]], ["video"])
            self.assertEqual(video_hash(original), video_hash(output))
            with_audio = Path(folder) / "with-audio.mp4"
            adapter.deliver_video(original, with_audio, True)
            self.assertIn("audio", [s["codec_type"] for s in probe(with_audio)["streams"]])
            self.assertFalse(original.exists())
