# LTX 2.5 on your Mac

Stud0Gen runs LTX 2.5 Fast locally. The iPhone sends the prompt, settings and
selected images to your Mac over its existing Reach pairing. The Mac runs the job
and saves its MP4 to the library. Keep your Mac awake and your model drive mounted.

## Set up on the Mac

1. Install [uv](https://docs.astral.sh/uv/getting-started/installation/) and choose
   an existing writable model folder with at least 75 GB free, preferably on an
   external SSD. Use the same folder in both commands below.
2. In Terminal, run these commands from the checkout, or from the installed
   app's `Contents/Resources/automation` folder (omit the `scripts/` prefixes there):

   ```sh
   scripts/setup-ltx-engine.sh '/Volumes/Fast HD/AIModels/LTX-Desktop'
   ```

3. Review the [model terms on Hugging Face](https://huggingface.co/Lightricks/LTX-2.5)
   and grant your own account access. Sign in locally and download the six pinned files:

   ```sh
   ltx="$HOME/.local/share/stud0gen/engines/ltx/source/backend/.venv/bin"
   "$ltx/hf" auth login
   "$ltx/python" scripts/download-ltx-weights.py '/Volumes/Fast HD/AIModels/LTX-Desktop'
   ```

   Progress and partial downloads stay on the selected drive. Run the same
   download command to resume. The separately installed engine does not need
   a Hugging Face token or a cloud API key to generate.

4. Open Stud0Gen on your Mac. In the phone app, reconnect to the Mac or refresh
   its model list by pulling down in Choose a model. The model is advertised only when its local files are present.
   The phone also needs a Reach host that advertises the Extend capability.

## Make a longer clip

- Choose **LTX 2.5 Fast → Duration → 20 s**. The starting presets are
  540p and 720p in landscape and portrait, at 24 fps. Try 540p first.
- After the job completes, open it in Library and choose **Extend video**.
  Add 4, 6, 8, 10 or 12 seconds and update the prompt to describe what happens next.
  A 20-second clip with a 10-second extension targets about 30 seconds.
- The source stays in your library. Extend writes a separate combined video.
  The duration can vary slightly when the engine rounds to a valid frame count.
  Longer clips use more memory and take more time.

The supported combinations above are a subset of the
[LTX Desktop hardware and model options](https://github.com/Lightricks/LTX-Desktop/blob/main/docs/hardware-compatibility.md).
The separate backend and weights each have their own upstream terms.

## Frame and motion controls

Mac and iPhone expose start/end images, or up to ten timed keyframes with
individual strengths. Choose frames within the duration; clear start/end images
before switching to timed keyframes. Audio can be enabled or disabled, camera
motion selected, and a negative prompt supplied. The iPhone requires an updated
Reach host and Stud0Gen helper advertising `supportsVideoInputs`; older hosts
keep their existing single-image UI. Uploads remain scoped to the paired phone
and are retained while a job is unfinished.

Frame positions start at zero; the final position is one less than the clip's
frame count. Positions must be distinct. Strength ranges from zero to one.
Start/end conditioning guides the result but does not promise pixel-identical
output frames. Silent output removes the audio stream without re-encoding video.
Reach reserves up to 64 staged images and 512 MiB per paired owner, including
unfinished uploads; each image is limited to 20 MiB.

These controls target the installed local Fast pipeline. Independent subject or
style reference sheets, IC-LoRA editing, audio-source conditioning and other
pipeline families are not represented as interchangeable image slots.
