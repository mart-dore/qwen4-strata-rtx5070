# GPU / RAM / SSD split

Qwen4-35B-A3B is a "mixture of experts" model: 40 layers of 256 experts, i.e. **10,240 experts** (about 16 GB in IQ4_XS). For each token, only 8 experts per layer do any work. Everything therefore does not need to fit in the card's 12 GB, but the useful experts must be as close to the GPU as possible.

## Strata decides on its own

Nothing is fixed in the preset. At every start, Strata looks at the free VRAM and RAM and fills three tiers, in order:

1. **The ranking.** `expert-profile-40x256.bin` ranks the 10,240 experts from most to least used. Strata measures it while preparing the model.
2. **The GPU.** With `--expert-cache auto`, the free VRAM, minus a 960 MB reserve, the drafter and the context, receives the most used experts: about 3,300 experts, 5.2 GB.
3. **The RAM.** The next experts are copied into locked RAM (which Windows cannot page out to disk). Strata always keeps 7 to 8 GB of RAM free for Windows.
4. **The SSD.** The remaining experts are read from the `.gguf` file when a token needs them.

If 23 GB of RAM are free at start, all the experts outside the GPU fit in RAM: this is what Strata calls the "expert arena". With 32 GB and apps open, that is not the case.

During generation, the split moves: every 2 tokens, up to 192 experts are swapped between RAM and GPU, to bring onto the card the ones the conversation uses.

## Who computes what

| | Role |
|---|---|
| **GPU** | About 93% of the experts used at each token (those in the cache), attention, recent context. |
| **CPU** | The missing experts: 7 cores in AVX2, the 8th drives the GPU. Part of the prefill for chunks of up to 3,072 tokens. The image encoder. |
| **RAM** | The "warm" experts, and the KV cache beyond 16K tokens (2.6 GB at 256K). |
| **SSD** | The cold experts, read on demand. This is what slows things down. |

## Free RAM at start sets the speed

Same preset, same arguments, but different free RAM at launch:

| Free RAM at start | Experts in RAM | Experts read from the SSD | Generation |
|---|---|---|---|
| 16.5 GB | 5,568 (8.8 GB) | ~1,300 | 80 to 100 t/s |
| 13.4 GB | 3,561 (5.7 GB) | ~3,300 | 45 to 80 t/s |
| 11.3 GB | 2,092 (3.3 GB) | ~4,900 | 30 to 45 t/s (up to 118 GB read from the SSD for a single answer) |

Each GB of RAM less moves about 630 experts from RAM to SSD.

To go fast:
1. Close what uses RAM before starting: a loaded browser, Discord, Spotify, games, another model.
2. `.\qwen4 restart`. The split is only computed at start: freeing RAM afterwards does nothing without a restart.
3. Check the `RAM budget X GiB` line with `.\qwen4 logs`: aim for 9 GiB or more.

## The settings that exist

`strata launch --help` lists options such as `--ram-budget-gib`, `--expert-vram` or `--turbo-ssd`. They only apply to other model families (Ling, hy4-flash), not to Qwen4.

For Qwen4, the levers are engine environment variables, to use only knowingly. For example, `STRATA_RESIDENT_HEADROOM_GIB` sets the RAM Strata leaves free for Windows (8 GB by default): lowering it puts more experts in RAM, but Windows gets more cramped.
