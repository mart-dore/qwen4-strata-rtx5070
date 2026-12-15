# Usage

All commands run from the project folder, in PowerShell.

## Control the model

| Command | Effect |
|---|---|
| `.\qwen4 start` | Starts Strata with the `qwen4` preset. Ready in 1 to 2 minutes. |
| `.\qwen4 stop` | Stops the model, whichever engine, and frees VRAM and RAM. |
| `.\qwen4 restart` | Stops then starts again. Useful to regain speed after freeing RAM. |
| `.\qwen4 status` | State, model, maximum context, VRAM and RAM used. |
| `.\qwen4 logs` | Follows the engine log live (Ctrl+C to exit). |
| `.\qwen4 monitor` | Strata dashboard in the terminal (`q` to quit). |

Only one engine runs at a time: the card has only 12 GB. `start` stops the other engine if it is running.

Strata serves **only one request at a time** on a 12 GB card. A second request waits its turn. In practice, two requests still finish faster than with llama.cpp's two parallel slots (15 s vs 31 s in my measurements).

## Watch the speeds

**In the browser:** http://127.0.0.1:8090. The "Speed" card shows two speeds:

| | What it is |
|---|---|
| **Prefill** | Reading the prompt (your message, the code OpenCode sends, the history). Processed in bulk: hundreds to thousands of tokens/s. |
| **Decode** | Generating the answer, token by token. This is the speed you feel. |

The big number is the instantaneous speed during a generation. The "min · max" below are the averages of the slowest and fastest request among the last 500. After a `restart`, reload the page (F5).

**In the terminal:** `.\qwen4 monitor`.

**Through the API:** `http://127.0.0.1:8090/metrics?requests=all` (header `Authorization: Bearer strata-local`) gives, for each request, the speed, the share of accepted DFlash2 drafts and the volume read from the SSD.

## Use with OpenCode

Start the model, then run `opencode` in your project. The default model is `strata/qwen4-35b-a3b-ud-iq4_xs`.

Generation speeds to expect:
- 80 to 100 t/s on long answers (code), where DFlash2 guesses the continuation well;
- 45 to 60 t/s on small tool calls of 60 to 300 tokens, where the start-up time weighs more.

## Stop the model when a task is done

[`tools/watch-and-stop.py`](../tools/watch-and-stop.py) watches Strata and stops the model once a task is done:

```powershell
python -I -u tools\watch-and-stop.py 300
```

1. It waits for the model to receive a first request.
2. It prints each finished request, with its tokens and speed.
3. When the model has been idle for the given delay (here 300 s), it runs `.\qwen4 stop` and prints a summary.

The delay avoids stopping while OpenCode runs a tool (tests, build) between two requests.

Beware: Windows can go to sleep during a long task, since a computing model does not prevent it. Disable sleep for the duration of the task if you step away.

## Go back to llama.cpp

The legacy engine stays available on port 8080:

```powershell
.\qwen4 start -Engine llamacpp                 # IQ3_XXS, 256K, 2 concurrent requests
.\qwen4 start -Engine llamacpp -Model iq4      # UD-IQ4_XS
.\qwen4 start -Engine llamacpp -Ctx 128k       # smaller context, faster
```

It is slower at generation (38 to 56 t/s), but serves two requests truly in parallel. In OpenCode, then pick the `qwen-local` provider.

## Benchmark

```powershell
python -I bench\bench-api.py strata-iq4 8090 1000 7000 27000 85000
```

The script sends the same coding prompt with filler of the requested depth, measures prompt reading and generation (300 tokens), then tests two concurrent requests and one image. Results are appended to `bench\results-api.csv`.
