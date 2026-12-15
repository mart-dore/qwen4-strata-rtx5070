# Troubleshooting

## The `qwen4` preset cannot be found

```
strata: There is no saved preset called 'qwen4'. No presets are saved yet.
```

Strata stores its presets in `%APPDATA%\Strata\launch-presets\`. Two possible causes:

- **Strata was started without `strata.cmd`.** The bare `strata` command reads presets from the real `%APPDATA%`, whereas `strata.cmd` (and therefore `.\qwen4`) reads them from `strata\roaming\`. Always go through `strata.cmd` or `.\qwen4`.
- **Strata was configured from the Claude app.** See the next section.

## The Claude app pitfall (MSIX package)

The Claude app for Windows is an MSIX package. Programs it starts write to `%LOCALAPPDATA%` and `%APPDATA%` in a way that is redirected to its private space:

```
C:\Users\<you>\AppData\Local\Packages\Claude_<id>\LocalCache\Local\...
C:\Users\<you>\AppData\Local\Packages\Claude_<id>\LocalCache\Roaming\...
```

These files are invisible from a normal terminal. An engine installed or a preset saved from the app therefore does not exist for your PowerShell.

The fix is in `strata.cmd`: it points `LOCALAPPDATA`, `APPDATA` and `STRATA_DATA_DIR` to folders under `strata\`, outside AppData. Everything then ends up in the same place, whatever the terminal.

If files already landed in the app's space, copy them to `strata\appdata\` (for `Local\Strata`) or `strata\roaming\` (for `Roaming\Strata`). In `strata\roaming\Strata\settings.json`, also replace the `...\Packages\Claude_...\Install` paths with `strata\appdata\Strata\install`.

## Generation is slower than usual

Almost always, there was not enough free RAM at start, and part of the experts are read from the SSD. See [GPU / RAM / SSD split](memory-split.md#free-ram-at-start-sets-the-speed).

To check:
1. `.\qwen4 logs`: the `RAM budget X GiB` line should be close to 9 GiB.
2. `http://127.0.0.1:8090/metrics?requests=all`: a request's `file_mb` field gives the MB read from the SSD. Tens of GB for a single answer confirm the diagnosis.

Close apps, then `.\qwen4 restart`.

Another cause: short answers (tool calls of a few hundred tokens) are naturally slower, 45 to 60 t/s, than long ones (80 to 100 t/s).

## Start-up waits 20 seconds

```
the expert arena needs 23.25 GiB of RAM ... waiting up to 20 s for it (another engine still exiting?)
```

Strata hopes some RAM gets freed, for example if another engine is shutting down. After 20 s, it starts with what it has. This is normal with 32 GB of RAM.

## The two engines step on each other

Strata (port 8090) and llama.cpp (port 8080) must not run at the same time: the card has only 12 GB. `.\qwen4 start` stops the other engine before starting, but a manual launch can stack them. `.\qwen4 stop` stops both.

## Strata's Python processes

Two `python.exe` processes from the `strata\terminal\current\python\` folder accompany the engine:

| Role | RAM |
|---|---|
| The supervisor (`strata_control.runtime`): starts, watches and stops the engine | ~70 MB |
| The web server (`serve.server`): the API and the page on port 8090 | ~170 MB |

The big consumer is `strata.exe`, with `strata-vision.exe` for images. `.\qwen4 stop` closes all four. If a Python process stays open after a `stop`, you can kill it safely.

## The GSQ-RCO IQ3_XXS model does not start in Strata

For this quant, Strata requires Unsloth's q8 n-gram table (`Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf`, 21.8 GB), and refuses the q4 table used with llama.cpp. I have not downloaded it: the IQ3_XXS remains available with llama.cpp (`.\qwen4 start -Engine llamacpp`).
