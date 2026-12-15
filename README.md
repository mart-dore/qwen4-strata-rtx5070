# Qwen4-35B-A3B locally on an RTX 5070 with Strata

My setup for running **Qwen4-35B-A3B** (text + vision, 256K context) locally with the [Strata](https://github.com/Niko1221/Strata) engine, and using it as a coding model in [OpenCode](https://opencode.ai).

| Machine | |
|---|---|
| GPU | NVIDIA RTX 5070, 12 GB VRAM (Blackwell, sm_120) |
| CPU | AMD Ryzen 7 5800X3D (8 cores, AVX2) |
| RAM | 32 GB |
| OS | Windows 11 |

| Chosen settings | |
|---|---|
| Engine | Strata 0.2.29 (`strata-q4-lite` engine 0.1.77, CUDA 13) |
| Model | Unsloth UD-IQ4_XS |
| Context | 256K tokens |
| Vision | image encoder on the CPU |
| Speculative decoding | DFlash2 (RadixArk drafter, 0.8 GB) |
| API | OpenAI-compatible, http://127.0.0.1:8090/v1 |

Result: 67 to 85 tokens/s of generation (up to 100 t/s on code), and up to 3,400 t/s of prompt reading at 85K tokens. That is 40 to 100% faster than llama.cpp on the same card. Full measurements are in [BENCHMARKS.md](BENCHMARKS.md).

A project built autonomously by this setup: [simlab3D](https://github.com/mart-dore/simlab3D), a browser 3D scientific sandbox.

## Quick start

From the project folder, in PowerShell:

```powershell
.\qwen4 start     # start Qwen4 with Strata (preset "qwen4")
.\qwen4 status    # state, model, context, VRAM and RAM
.\qwen4 stop      # stop the model and free VRAM and RAM
```

Then open http://127.0.0.1:8090 for the chat and the speed dashboard, or run `opencode` in a project.

## Documentation

| Guide | Contents |
|---|---|
| [Installation](docs/installation.md) | Install Strata outside AppData, get the models, create the `qwen4` preset |
| [Usage](docs/usage.md) | The `.\qwen4` commands, monitoring, OpenCode, the legacy llama.cpp engine |
| [GPU / RAM / SSD split](docs/memory-split.md) | How Strata places the model's experts, and how to keep top speed |
| [Troubleshooting](docs/troubleshooting.md) | Missing preset, speed drops, the Claude app pitfall, etc. |

## Repository contents

| File | Role |
|---|---|
| `qwen4.cmd`, `qwen4-ctl.ps1` | Model control: start, stop, restart, status, logs, monitor |
| `strata.cmd` | Runs the `strata` command while keeping all its config inside `strata\` |
| `start-qwen4.ps1` | Legacy llama.cpp launcher (port 8080), kept as a fallback |
| `config/opencode.json` | Copy of my OpenCode config (`~/.config/opencode/opencode.json`) |
| `config/strata-preset-qwen4.json` | Copy of the `qwen4` Strata preset |
| `bench/bench-api.py` | Benchmark for any OpenAI-compatible server |
| `tools/watch-and-stop.py` | Stops the model once a task is done |
| `BENCHMARKS.md` | All speed measurements |

The models (tens of GB), the Strata engine and the logs are not versioned: see [Installation](docs/installation.md) to get them.

The scripts print their console messages in French.
