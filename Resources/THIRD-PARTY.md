# Stud0Gen — acknowledgments and third-party software

Native application and integration by Timothy Nice. This independent project is
not affiliated with or endorsed by MiniMax, Tencent, Khronos, Apple, or the
authors of pi-H3.

- MiniMax H3 by MiniMax — https://huggingface.co/MiniMaxAI/MiniMax-H3 — MiniMax H3 Community License. No weights are bundled. Read MiniMax-H3-License.txt and MiniMax-H3-NOTICE.txt. The US, EU, UK, and Republic of Korea require separate MiniMax authorization. Other conditions, including acceptable use and commercial thresholds, apply.
- pi-H3 by Hansheng Chen, Shengqu Cai, Jiaming Song, Gordon Wetzstein, Xinchen Yan, Leonidas Guibas — https://huggingface.co/Lakonik/pi-H3 — Model derivative under the same Community License; downloaded separately.
- h3-ncnn-vulkan by nihui and contributors — https://github.com/nihui/h3-ncnn-vulkan — Apache 2.0. Source commit 999ff0f103dcb24936e283babb376a697807be1f. Modified locally for ExFAT temporary paging initialization and optional diagnostics/cache. Patch and source instructions accompany this release.
- ncnn by Tencent, nihui, and contributors — https://github.com/Tencent/ncnn — BSD 3-Clause. Source commit e8a008917ed6e477b14abf48ccb3a95fe6a778f6. Modified temporary file initialization. Includes glslang, SPIRV-Tools, SPIRV-Headers and Vulkan-Headers under their respective notices.
- MoltenVK by Khronos and contributors — https://github.com/KhronosGroup/MoltenVK — Apache 2.0, including third-party notices.
- LLVM OpenMP — https://openmp.llvm.org — Apache 2.0 with LLVM exceptions and additional upstream notices.
- libvpx, libwebm (Google), Opus (Xiph.Org contributors), libpng, libjpeg-turbo, libwebp and zlib-ng — full copyright, patent and license notices in Licenses/.
- Qwen3-VL by the Qwen team — https://github.com/QwenLM/Qwen3-VL — Apache 2.0; used in the separately downloaded text encoder.
- FFmpeg 8.0.1 — https://ffmpeg.org — LGPL v2.1 or later. This software uses FFmpeg under LGPL v2.1 or later, invoked as a separate executable, without GPL or nonfree components. The exact unmodified source archive and configure/build script are included in this app's Resources and in the source download. You may modify or replace this helper under its license. Stud0Gen imposes no restriction on reverse engineering for debugging modifications to LGPL components. No FFmpeg code is linked into the Swift app. MP4 encoding uses Apple's VideoToolbox and FFmpeg's AAC encoder.

Stud0Gen's app code is MIT licensed. Third-party code and model authors retain
ownership of their work. See each complete notice in Licenses/. Models are
downloaded directly from their upstream publishers, with pinned revisions and
SHA-256 checks for LFS weight files.

Privacy: no telemetry, analytics, login, or hosted inference. Prompts and videos
stay on your Mac. Model setup connects to Hugging Face/CDN servers; opening a
website or credit link uses your browser and normal network connection.

- Poppins by the Indian Type Foundry / Google Fonts contributors — SIL Open Font License 1.1. Font files and OFL.txt are bundled in Fonts/.

## Stud0Gen external Draw Things engine

The six additional image/video recipes run through the independently installed
`draw-things-cli` from https://github.com/drawthingsai/draw-things-community.
That engine is GPLv3 and is not included in Stud0Gen's application bundle.
See `LOCAL-ENGINE.md` for the installation and distribution boundary. Existing
model weights and custom model metadata retain their upstream licenses.
