# Installation

This guide rebuilds my setup from scratch on Windows 11 with an NVIDIA RTX 50-series card (12 GB).

## 1. Requirements

- A recent NVIDIA driver. The Strata engine uses CUDA 13, which the driver provides: no need to install the CUDA Toolkit.
- About 60 GB free on an SSD: 33 GB of model, plus the copy Strata prepares.
- At least 32 GB of RAM. The more free RAM, the faster the model (see [GPU / RAM / SSD split](memory-split.md)).
- Python 3, only for the benchmark and the watch script.

## 2. Install Strata inside the project folder

By default, the Strata installer goes into `%LOCALAPPDATA%\Strata` and adds `strata` to the PATH. I install it in the project folder instead, so everything stays in one place.

```powershell
$env:STRATA_DATA_DIR = "$PWD\strata"   # all of Strata goes into the strata\ subfolder
$env:STRATA_NO_PATH = "1"              # leave the PATH alone: we go through strata.cmd
irm -TimeoutSec 120 https://github.com/Niko1221/Strata/releases/latest/download/install.ps1 | iex
```

The installer checks the SHA-256 sums of what it downloads. It installs Strata Terminal in `strata\terminal\`; the engine matching the card (`strata-q4-lite`, CUDA 13 build) is downloaded on first launch.

From then on, always go through **`strata.cmd`**, never through `strata` alone. This small script redirects the three folders Strata writes to:

```bat
set "STRATA_DATA_DIR=%~dp0strata"           & rem prepared models, packs
set "LOCALAPPDATA=%~dp0strata\appdata"      & rem engine, logs, launch state
set "APPDATA=%~dp0strata\roaming"           & rem presets, profiles, settings
```

Without it, Strata writes to `%LOCALAPPDATA%` and `%APPDATA%`. That works in a normal terminal, but not from the Claude app: see [Troubleshooting](troubleshooting.md#the-qwen4-preset-cannot-be-found).

## 3. Get the models

In `models\UD-IQ4_XS\`:

| File | Size | Role |
|---|---|---|
| `Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf` | 20.5 GB | The model (weights and experts) |
| `Qwen4-35B-A3B-UD-IQ4_XS-00002-of-00002.gguf` | 11.5 GB | The n-gram table (PLE), read directly from the file |
| `mmproj-BF16.gguf` | ~0.9 GB | The image encoder |

They come from Unsloth's Hugging Face repository for Qwen4-35B-A3B (UD-IQ4_XS quant).

Strata then prepares on its own, on first launch:
- `models\qwen4-35b-a3b\prepared\UD-IQ4_XS\`: a reorganized copy of the model and the expert ranking (`expert-profile-40x256.bin`);
- `packs\qwen4-35b-a3b-ud-iq4_xs\`: the experts in the engine's format;
- `dflash2\`: the DFlash2 drafter (0.8 GB, downloaded automatically).

## 4. Create the `qwen4` preset

Once, launch Strata with all the choices and save them under the name `qwen4`:

```powershell
.\strata.cmd launch --family qwen4-35b-a3b --model ud-iq4_xs `
  --model-path "$PWD\models\UD-IQ4_XS\Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf" `
  --context 256k --vision cpu --drafting dflash2 --port 8090 `
  --save-preset qwen4 --no-tui --yes
```

| Option | Why |
|---|---|
| `--context 256k` | Maximum context. The KV cache is "streamed": only 16K cells stay in VRAM, the rest in RAM. Context therefore costs almost no VRAM. |
| `--vision cpu` | The image encoder runs on the CPU (4 s per image). That leaves about 1 GB more VRAM for experts. |
| `--drafting dflash2` | DFlash2 speculative decoding: 20 to 50% faster than the default MTP on code. |
| `--port 8090` | Leaves port 8080 to llama.cpp. |

If a preset with the same name already exists with other choices, add `--restart` so it gets replaced.

My version of the preset is in [`config/strata-preset-qwen4.json`](../config/strata-preset-qwen4.json), with `<repo>` standing for the project folder. Strata stores it in `strata\roaming\Strata\launch-presets\qwen4.json`.

## 5. Check

```powershell
.\qwen4 start
.\qwen4 status
.\strata.cmd connect opencode --check   # checks that OpenCode can talk to it (prompt and tool call)
```

`status` must show `EN LIGNE (strata)`, the model `qwen4-35b-a3b-ud-iq4_xs`, a context of 262,144 tokens and `images : True`.

## 6. Configure OpenCode

Copy [`config/opencode.json`](../config/opencode.json) to `%USERPROFILE%\.config\opencode\opencode.json`. It declares two providers:

- `strata` (default): Strata on port 8090. The `strata-local` key is a dummy value: the server only listens locally.
- `qwen-local`: the legacy llama.cpp on port 8080.

Automatic compaction kicks in at about 135K tokens (`buffer` of 123,048 tokens), to keep headroom within the 256K.
