# Local model and LTX input evaluation — December 21, 2026

Evaluation uses an isolated native Stud0Gen library on Timothy Nice's Mac,
with offline Draw Things inference and one GPU job at a time. Original model
bytes and the ordinary library remain separate from these tests.

## Method

Three prompts compare product photography, exact text/layout and a person in a
scene at 1024 × 1024, seed 214. FLUX.2 klein uses four steps/guidance 1;
FLUX.3 klein uses the installed catalog's 16-step/guidance-1 recipe; MOSS Image
SFT uses 30 steps/guidance 3. Timings include loading and saving and are not a
controlled hardware benchmark: other applications were open and memory pressure
varied. Prompts, UUID receipts, runtime logs and outputs are retained under
`output/model-evaluation` and its isolated review library.

## Input semantics

LTX Fast's `imagePath` / `lastImagePath` are start/end conditioning. Its
`keyframes` array is a distinct, mutually exclusive timeline input with up to ten
anchors and per-image strength. These are not independent subject/style
references. The installed local offering also advertises camera motion; negative
prompts use local negative guidance. The app preserves these inputs in generation
history and the phone uploads owner-scoped PNGs, with capability gating for older
hosts. Draft image bytes live in separate files, not UserDefaults.

Two 2-second 540p LTX checks are queued: start/end conditioning with negative
prompt, dolly-in and audio off; two timed anchors with generated audio on.
These establish input plumbing and media validity, not long-form video quality.

Final output review and release receipts will be appended after completion.
