# Starts Qwen4-35B-A3B (text + vision) with llama-server, tuned for an RTX 5070 12 GB + 32 GB RAM
# Web UI: http://127.0.0.1:8080   |   OpenAI API: http://127.0.0.1:8080/v1
#
#   .\start-qwen4.ps1                      -> IQ3_XXS (GSQ-RCO), 256K, 2 concurrent requests, vision
#   .\start-qwen4.ps1 -Model iq4           -> UD-IQ4_XS (Unsloth)
#   .\start-qwen4.ps1 -Ctx 128k            -> 128K: more expert cache, faster
#   .\start-qwen4.ps1 -VisionGpu           -> image encoder on GPU: images ~3x faster, text ~10% slower
#   .\start-qwen4.ps1 -Mtp                 -> MTP speculative decoding: generation +15-20%, but very slow reading of long
#                                             prompts (~220 t/s): for short chat, not for OpenCode
param(
    [ValidateSet("iq3", "iq4")] [string]$Model = "iq3",
    [ValidateSet("128k", "200k", "256k")] [string]$Ctx = "256k",
    [switch]$VisionGpu,
    [switch]$Mtp,
    [int]$Port = 8080
)

$root   = $PSScriptRoot
$models = "$root\models"
$engram = "$models\UD-IQ4_XS\Qwen4-35B-A3B-UD-IQ4_XS-00002-of-00002.gguf"   # IQ4_NL n-gram table, shared
$mmproj = "$models\GSQ-RCO-IQ3_XXS\mmproj-Qwen4-35B-A3B-BF16.gguf"         # vision encoder, shared

$files = @{
    "iq3" = "$models\GSQ-RCO-IQ3_XXS\Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf"
    "iq4" = "$models\UD-IQ4_XS\Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf"
}
# GPU cache of the MoE experts (MB): all the VRAM left after dense weights + KV + buffers.
# A smaller context frees VRAM for the cache; the vision encoder on GPU takes ~1.1 GB back.
$cache = @{
    "iq3" = @{ "128k" = 4200; "200k" = 3200; "256k" = 2500 }
    "iq4" = @{ "128k" = 4900; "200k" = 3300; "256k" = 2100 }
}
$ctxTokens = @{ "128k" = 131072; "200k" = 204800; "256k" = 262144 }

$moeCache = $cache[$Model][$Ctx]
if ($VisionGpu) { $moeCache -= 1100 }
if ($Mtp)       { $moeCache -= 500 }

$args_ = @(
    "-m", $files[$Model], "--ple", $engram, "--alias", "qwen4-35b-a3b",
    "--mmproj", $mmproj,
    "--host", "127.0.0.1", "--port", "$Port",
    # 2 concurrent requests sharing a single KV cache: each can go up to the max context
    "-c", "$($ctxTokens[$Ctx])", "-np", "2", "-kvu",
    # q8_0 KV cache: half the VRAM of f16
    "-ctk", "q8_0", "-ctv", "q8_0",
    # dense weights on GPU, MoE experts in pinned RAM (-lm auto) + GPU cache of the hot experts
    "-fit", "off", "-ngl", "99", "--cpu-moe", "-lm", "auto", "--lazy-mode", "on",
    "--moe-cache-mib", "$moeCache", "--moe-cache-cpu-share", "0.75",
    # large micro-batch: fast prompt reading (fewer PCIe round trips)
    "-b", "2048", "-ub", "2048", "-t", "8",
    "--cache-ram", "4096",
    "--metrics", "--log-file", "$root\logs\server.log",
    # sampling recommended by Qwen (thinking mode)
    "--temp", "1.0", "--top-p", "0.95", "--top-k", "20", "--min-p", "0.0"
)
if (-not $VisionGpu) { $args_ += "--no-mmproj-offload" }
if ($Mtp) { $args_ += @("--spec-type", "draft-mtp", "--spec-draft-n-max", "2") }

New-Item -ItemType Directory -Force "$root\logs" | Out-Null
if (Test-Path "$root\logs\server.log") { Move-Item -Force "$root\logs\server.log" "$root\logs\server.prev.log" }
Get-Process llama-server -ErrorAction SilentlyContinue | Stop-Process -Force
$desc = "Qwen4-35B-A3B $($Model.ToUpper()) : contexte $Ctx x 2 requetes, cache MoE $moeCache Mo, vision " + $(if ($VisionGpu) { "GPU" } else { "CPU" }) + $(if ($Mtp) { ", MTP" } else { "" })
Write-Host "$desc -> http://127.0.0.1:$Port" -ForegroundColor Cyan
& "$root\llama.cpp-b13046\llama-server.exe" @args_
