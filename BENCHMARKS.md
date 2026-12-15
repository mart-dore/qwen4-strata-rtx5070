# Strata 0.2.29 vs llama.cpp: benchmark of December 8, 2026 (now the default setup)

Strata (github.com/Niko1221/Strata), `strata-q4-lite` engine 0.1.77 on CUDA 13 (native sm_120).
- Installed in `strata\`, driven by `.\strata.cmd` or `.\qwen4`.
- It reuses the UD-IQ4_XS files already present, without downloading anything again.

Same script for everyone: `bench\bench-api.py`, client-side streaming measurement.
- Coding prompt, 300 generated tokens, no thinking.
- 256K server context, vision enabled (encoder on the CPU).

| Config | pp @1K | pp @7K | pp @27K | pp @85K | tg @1K | tg @7K | tg @27K | tg @85K | 2 requests (wall) | Vision 800×500 |
|---|---|---|---|---|---|---|---|---|---|---|
| llama.cpp IQ3_XXS (former default) | 525-894 | 1,416 | 1,756 | 1,864 | 52-56 | 49 | 45 | 38 | 30.6 s (true parallel) | 6.5 s |
| Strata IQ4_XS, MTP (Strata default) | 393-461 | 1,538 | 1,836 | 2,783 | 43-56 | 61 | 55 | 63 | 20.0 s (queued) | 4.7 s |
| **Strata IQ4_XS, DFlash2** | 490-520 | 1,575 | 2,370 | **3,405** | **67-81** | **85** | **74** | **76** | **15.3 s** (queued) | **4.0 s** |

**Chosen: Strata, IQ4_XS, 256K, vision on the CPU, DFlash2.**
- It is the `qwen4` preset: `.\qwen4 start`, on http://127.0.0.1:8090/v1.
- It is also OpenCode's default model (`strata` provider).
- llama.cpp remains available: `.\qwen4 start -Engine llamacpp`, on port 8080.

Notable points:
- **Generation +40 to +100%** compared with llama.cpp IQ3, and the gap grows with context length.
  - This is with IQ4_XS, a more accurate quant than IQ3_XXS.
  - DFlash2 (RadixArk drafter, 0.8 GB) beats MTP by 20 to 50% on this coding prompt.
  - Strata nevertheless warns that on a 12 GB card, MTP wins "in most measurements".
  - The gain depends on how predictable the text is: it is larger on code and JSON.
- **Only one request at a time** on a 12 GB card: Strata does no true parallelism, the second request waits its turn.
  - Both answers still finish faster overall than with llama.cpp's 2 slots: 15 s vs 31 s.
- **"Streamed" KV cache**: only 16K cells stay in VRAM, the rest is in pinned RAM (2.6 GB at 256K). Context therefore costs almost no VRAM.
- **RAM is the limiting factor.** The "expert arena" needs 23 GB of free RAM.
  - With 32 GB and apps open, Strata keeps 7.5 to 9.2 GB of experts in RAM and reads the rest from the SSD.
  - Closing apps (browser, etc.) before starting the model can therefore speed things up further.
- **GSQ-RCO IQ3_XXS in Strata**: Strata requires Unsloth's q8 n-gram table (`UD-Q6_K_XL-00002`, 21.8 GB to download) and refuses the q4 table used with llama.cpp. Not tested.
- **Claude app pitfall (MSIX package)**: writes to `%LOCALAPPDATA%` are redirected there.
  - `strata.cmd` therefore forces `LOCALAPPDATA=strata\appdata` and `STRATA_DATA_DIR=strata`.
  - The engine, presets and logs thus stay in the project folder, visible from any terminal.

# Qwen4-35B-A3B GSQ-RCO IQ3_XXS (text + vision): benchmark of December 7, 2026

Model: ISTA-DASLab IQ3_XXS (15.5 GB, 100% of the base model's quality according to its authors).
- N-gram table: Unsloth's, in IQ4_NL, loaded with `--ple`.
- Vision encoder: `mmproj-BF16`.
- llama.cpp b13046: `-lm auto` pins the experts in RAM, which doubles prompt reading.

All configs use a 256K context, q8_0 KV, ub 2048.

| Config | pp @1K | pp @14K | pp @54K | tg @1K | tg @14K | tg @54K |
|---|---|---|---|---|---|---|
| Vision GPU, cache 1.5 GB, share 0.75 | 371-680 | 2,114-2,143 | 2,253 | 44-49 | 46-48 | 43 |
| same, share 0.5 | 750 | 2,146 | 2,005 | 49 | 44 | 42 |
| same, share 1.0 | 710 | 2,101 | 2,149 | 32 | 32 | 28 |
| **Vision CPU, cache 2.6 GB, share 0.75** | 685 | 1,991 | 2,093 | **53** | **54** | **46** |
| **same, 2 slots (`-np 2 -kvu`), cache 2.5 GB** (chosen) | 720 | 1,904 | – | 54 | 51 | – |
| ub 4096, cache 1.1 GB | 764 | **2,671** | **2,853** | 45 | 46 | 41 |
| MTP n-max 2 (new layer, 73-79% acceptance) | 573 | 215 | 224 | **65** | 56 | 53 |
| MTP + MTP layer on GPU | 182 | 220 | – | 61 | 45 | – |

Two concurrent requests (~7K tokens each, shared 256K KV): 33 + 26 t/s, i.e. **~59 t/s in total**.

Vision, 800×500 image:
- encoder on GPU: 2.4 s;
- encoder on CPU: 6.3 s.

The text and shapes were read correctly in both cases.

llama.cpp comparison on IQ4_XS, measured during a download (degraded conditions, the same for all three):

| Version | pp @14K | tg @14K |
|---|---|---|
| b12994 | 894 | 35 |
| b13046 with mmap | 807 | 35 |
| b13046 with `-lm auto` | **1,727** | **42** |

**Warning: the Snipping Tool's video recording takes ~4.7 GB of VRAM.** During a recording, everything collapses: ~170 t/s of prompt reading, 8 to 36 t/s of generation.

---

# Qwen4-35B-A3B UD-IQ4_XS on llama.cpp: benchmark

Machine: RTX 5070 12 GB, Ryzen 7 5800X3D, 32 GB RAM. llama.cpp b12994 (CUDA 13.5).
Model: 32 GB, including 11.5 GB of engram read on demand from the SSD (`--lazy-mode on`).

- pp = prompt reading (tokens/s)
- tg = generation (tokens/s)
- Depth = actual prompt size
- Run-to-run variation in tg: about ±3 t/s

## 1. Context size (best settings, VRAM filled each time)

| Max context | GPU MoE cache | pp @14K | pp @54K | tg @1K | tg @14K | tg @54K |
|---|---|---|---|---|---|---|
| **128K** | 5.4 GB | 1,543 | 1,619 | 46.7 | **52.6** | **46.8** |
| **200K** | 3.7 GB | 1,467 | 1,538 | 46.0 | 47.9 | 42.2 |
| **256K** (default) | 2.5 GB | 1,453 | 1,525 | 42.4 | 46.2 | 37.7 |
| 384K | 0.8 GB | 823 | 654 | 32.7 | 33.7 | 29.2 |
| 512K (ub 1024) | 0.3 GB | 764 | 864 | 25.8 | 25.6 | 26.2 |

256K context actually filled:

| Depth | pp | tg |
|---|---|---|
| 108K tokens | 1,405 | 30.4 |
| 199K tokens | 1,387 | 27.3 |

## 2. Settings tested (at 256K)

| Config | pp @1K | pp @14K | pp @54K | tg @14K | Verdict |
|---|---|---|---|---|---|
| Everything on GPU (fit disabled by `-ot`) | 31 | 98 | – | 8 | spills into Windows shared memory |
| Auto fit, f16 KV | 175 | 541 | 546 | 31.4 | 6.4 GB KV |
| Auto fit, q8_0 KV | 241 | 690 | 709 | 38.9 | 3.4 GB KV |
| `--cpu-moe` + 3.5 GB MoE cache, ub 512 | 179 | 635 | 672 | 41.0 | |
| 2.5 GB cache, ub 2048 | 188 | 1,295 | 1,401 | 37.2 | pp ×2 |
| 1.5 GB cache, ub 4096 | 211 | 903 | 933 | 31.1 | cache too small |
| 3 GB cache, ub 1024 | 224 | 974 | 1,050 | 40.6 | |
| 2.5 GB cache, ub 2048, CPU share 0.5 | 226 | 1,424 | 1,538 | 39.8 | |
| **2.5 GB cache, ub 2048, CPU share 0.75** | 233 | 1,453 | 1,525 | **46.2** | **chosen** |
| 2.5 GB cache, ub 2048, CPU share 1.0 | 235 | 1,506 | 1,565 | 34.1 | |
| + MTP n-max 2 (71% acceptance) | 155 | 684 | 436 | 47.3 | pp halved: no |
| + MTP n-max 1 (85% acceptance) | 184 | 534 | – | 34.3 | no |
| q4_0 KV (4.2 GB cache) | 218 | 1,158 | 1,191 | 46.5 | no better than q8_0 |
| 16 threads | 219 | 1,368 | – | 39.0 | 8 threads = optimal |

## Launch

```powershell
.\start-qwen4.ps1            # 256K
.\start-qwen4.ps1 -Ctx 128k  # faster
```

- Web UI: http://127.0.0.1:8080
- OpenAI API: http://127.0.0.1:8080/v1 (model `qwen4-35b-a3b`)

Raw benchmarks: `bench\results.csv` (not versioned). Rerun a test: `bench\bench.ps1` (not versioned).
