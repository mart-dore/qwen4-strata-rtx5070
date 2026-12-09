# Lance Qwen4-35B-A3B (texte + vision) avec llama-server, regle pour RTX 5070 12 Go + 32 Go RAM
# Interface web : http://127.0.0.1:8080   |   API OpenAI : http://127.0.0.1:8080/v1
#
#   .\start-qwen4.ps1                      -> IQ3_XXS (GSQ-RCO), 256K, 2 requetes simultanees, vision
#   .\start-qwen4.ps1 -Model iq4           -> UD-IQ4_XS (Unsloth)
#   .\start-qwen4.ps1 -Ctx 128k            -> 128K : plus de cache d'experts, plus rapide
#   .\start-qwen4.ps1 -VisionGpu           -> encodeur d'images sur GPU : image ~3x plus rapide, texte ~10 % plus lent
#   .\start-qwen4.ps1 -Mtp                 -> decodage speculatif MTP : generation +15-20 %, mais lecture des longs
#                                             prompts tres lente (~220 t/s) : pour du chat court, pas pour OpenCode
param(
    [ValidateSet("iq3", "iq4")] [string]$Model = "iq3",
    [ValidateSet("128k", "200k", "256k")] [string]$Ctx = "256k",
    [switch]$VisionGpu,
    [switch]$Mtp,
    [int]$Port = 8080
)

$root   = $PSScriptRoot
$models = "$root\models"
$engram = "$models\UD-IQ4_XS\Qwen4-35B-A3B-UD-IQ4_XS-00002-of-00002.gguf"   # table n-gram IQ4_NL, partagee
$mmproj = "$models\GSQ-RCO-IQ3_XXS\mmproj-Qwen4-35B-A3B-BF16.gguf"         # encodeur vision, partage

$files = @{
    "iq3" = "$models\GSQ-RCO-IQ3_XXS\Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf"
    "iq4" = "$models\UD-IQ4_XS\Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf"
}
# cache GPU des experts MoE (Mo) : toute la VRAM qui reste apres poids denses + KV + buffers.
# Un contexte plus petit libere de la VRAM pour le cache ; l'encodeur vision sur GPU en reprend ~1,1 Go.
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
    # 2 requetes simultanees qui partagent un seul cache KV : chacune peut aller jusqu'au contexte max
    "-c", "$($ctxTokens[$Ctx])", "-np", "2", "-kvu",
    # KV cache en q8_0 : moitie de la VRAM du f16
    "-ctk", "q8_0", "-ctv", "q8_0",
    # poids denses sur GPU, experts MoE en RAM epinglee (-lm auto) + cache GPU des experts chauds
    "-fit", "off", "-ngl", "99", "--cpu-moe", "-lm", "auto", "--lazy-mode", "on",
    "--moe-cache-mib", "$moeCache", "--moe-cache-cpu-share", "0.75",
    # gros micro-batch : lecture de prompt rapide (moins d'aller-retours PCIe)
    "-b", "2048", "-ub", "2048", "-t", "8",
    "--cache-ram", "4096",
    "--metrics", "--log-file", "$root\logs\server.log",
    # echantillonnage recommande par Qwen (mode thinking)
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
