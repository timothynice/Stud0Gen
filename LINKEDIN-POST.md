# LinkedIn launch post — Stud0Gen draft

Local AI generation is getting powerful. The workspace around it can still feel like work.

I started with a native Mac app for MiniMax H3 video. Then I looked at the image and video models already sitting on my drive and wanted one calmer place to use them.

That became Stud0Gen, part of my Studi0 family of apps.

It brings FLUX.2 klein, SDXL, ERNIE Image Turbo, Wan 2.2, and both downloaded LTX-2.3 distilled variants into the same workspace as H3. It reuses existing Draw Things model files through the official, separately installed local CLI.

Pick a model. Write a prompt. Set the canvas and generation controls. Save the result with its prompt, seed and settings. Images and video live together in a searchable library, with playback, reuse, import and export.

The Create menu now brings together Explore & compare, Project Looks and Asset Kits: compare draft directions, keep a project’s visual guidance close, and turn a brief into three coordinated compositions. Model selection applies with one click.

An iPhone/iPad companion is in private TestFlight, using Reach to connect to an awake Mac. Saved Macs reconnect automatically when possible, and downloaded mobile copies can be removed independently of Mac originals.

A local CLI and MCP adapter let my tools submit generations, follow jobs and collect results. The native app stays the place to inspect and refine the work.

The six new model entries all produced real outputs in integration checks on my M4 Max with 64 GB of memory. Video checks used very short clips at reduced settings; this isn’t a claim that every workflow or high-resolution video preset is validated. I also checked one complete image-to-video workflow: FLUX.2 klein generated the amber glass sculpture through MCP, then the local CLI sent that image to LTX-2.3 8-bit S for a 49-frame clip. Both jobs are retained in the native app library. Other reference-image workflows still need more testing, and generation speed varies considerably by model.

The attached 15-second trailer is a quick tour, edited for presentation rather than real-time generation speed.

Huge credit to the Draw Things team, Black Forest Labs, Stability AI, Baidu, the Wan team, Lightricks, MiniMax, nihui, the pi-H3 collaborators, and the many inference and media-library contributors. They built the models and engines; I built the native Mac workspace and integration.

Download, setup, examples and source: https://stud0gen.vercel.app/

Apple silicon, macOS 26+. Memory and storage needs depend on the model. H3 specifically requires 48 GB+ unified memory, about 128 GB of weights and additional scratch space.

#LocalAI #macOS #SwiftUI #AIImages #AIVideo #CreativeTools

---
Suggested attachment: the 15-second Stud0Gen trailer, with the current native workspace screenshot as a supporting image.
Prepared draft only; not posted to LinkedIn.
