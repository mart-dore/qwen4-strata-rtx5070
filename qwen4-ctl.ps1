# Pilotage du serveur Qwen4 : Strata (par defaut, le plus rapide) ou llama.cpp
#   .\qwen4 start                         Strata, IQ4_XS, 256K, vision, DFlash2 (preset "qwen4") -> http://127.0.0.1:8090/v1
#   .\qwen4 start -Engine llamacpp [-Model iq3|iq4] [-Ctx 128k|200k|256k] [-VisionGpu] [-Mtp]
#                                         llama.cpp dans une fenetre a part -> http://127.0.0.1:8080/v1
#   .\qwen4 stop                          arrete le modele, quel que soit le moteur (libere VRAM et RAM)
#   .\qwen4 restart [...]                 redemarre (pour appliquer une nouvelle config)
#   .\qwen4 status                        etat, contexte, VRAM, RAM, vitesses recentes
#   .\qwen4 logs                          suit le journal en direct (Ctrl+C pour sortir)
#   .\qwen4 monitor                       tableau de bord Strata en direct (q pour quitter)
# Un seul moteur a la fois : la carte n'a que 12 Go, demarrer l'un arrete l'autre.
param(
    [Parameter(Position = 0)] [ValidateSet("start", "stop", "restart", "status", "logs", "monitor")] [string]$Action = "status",
    [ValidatePattern("^(strata|llamacpp|)$")] [string]$Engine = "",
    [ValidateSet("iq3", "iq4")] [string]$Model = "iq3",
    [ValidateSet("128k", "200k", "256k")] [string]$Ctx = "256k",
    [switch]$VisionGpu,
    [switch]$Mtp,
    [int]$Port = 0
)
$root   = $PSScriptRoot
$strata = "$root\strata.cmd"
$llLog  = "$root\logs\server.log"
$stLog  = "$root\strata\appdata\Strata\launch\qwen4.engine.log"

function Get-Running {
    if (Get-Process strata -ErrorAction SilentlyContinue) { return "strata" }
    if (Get-Process llama-server -ErrorAction SilentlyContinue) { return "llamacpp" }
    return ""
}
# moteur vise : celui demande, sinon celui qui tourne, sinon Strata
if (-not $Engine) { $Engine = Get-Running; if (-not $Engine) { $Engine = "strata" } }
if (-not $Port) { $Port = if ($Engine -eq "strata") { 8090 } else { 8080 } }
$url = "http://127.0.0.1:$Port"

function Test-Up { try { (Invoke-RestMethod "$url/health" -TimeoutSec 2).status -eq "ok" } catch { $false } }

function Stop-Qwen {
    $any = $false
    if (Get-Process strata -ErrorAction SilentlyContinue) {
        & $strata launch --stop --preset qwen4 | Out-Null
        Get-Process strata, strata-vision -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        $any = $true
    }
    $p = Get-Process llama-server -ErrorAction SilentlyContinue
    if ($p) { $p | Stop-Process -Force; $p | Wait-Process -Timeout 30 -ErrorAction SilentlyContinue; $any = $true }
    if ($any) { Write-Host "Modele arrete (VRAM et RAM liberees)." -ForegroundColor Yellow } else { Write-Host "Le modele n'est pas lance." }
}

function Start-Qwen {
    $run = Get-Running
    if ($run -eq $Engine) { Write-Host "Deja lance ($run). Utilise 'restart' pour changer la config."; return }
    if ($run) { Write-Host "Arret de $run d'abord (un seul moteur a la fois)..."; Stop-Qwen; Start-Sleep 2 }
    if ($Engine -eq "strata") {
        Write-Host "Demarrage Strata (IQ4_XS, 256K, vision, DFlash2)..."
        & $strata launch --preset qwen4 --no-tui --yes | Select-String -Pattern "Ready|serving|strata:" | ForEach-Object { $_.Line }
        if (Test-Up) { Write-Host "pret -> $url/v1" -ForegroundColor Green } else { Write-Host "pas pret, regarde '.\qwen4 logs'." -ForegroundColor Red }
        return
    }
    $a = @("-NoExit", "-ExecutionPolicy", "Bypass", "-File", "`"$root\start-qwen4.ps1`"", "-Model", $Model, "-Ctx", $Ctx, "-Port", $Port)
    if ($VisionGpu) { $a += "-VisionGpu" }
    if ($Mtp) { $a += "-Mtp" }
    Start-Process powershell -ArgumentList $a
    Write-Host "Demarrage llama.cpp ($Model, $Ctx)..." -NoNewline
    $t = Get-Date
    while (((Get-Date) - $t).TotalSeconds -lt 120) {
        if (Test-Up) { Write-Host " pret -> $url/v1" -ForegroundColor Green; return }
        Start-Sleep 2; Write-Host "." -NoNewline
    }
    Write-Host " pas pret apres 2 min, regarde la fenetre du serveur ou '.\qwen4 logs'." -ForegroundColor Red
}

function Show-Status {
    $run = Get-Running
    if (-not $run) { Write-Host "Etat : ARRETE" -ForegroundColor Yellow; return }
    $up = Test-Up
    Write-Host ("Etat : " + $(if ($up) { "EN LIGNE ($run)  $url/v1" } else { "en chargement ($run)..." })) -ForegroundColor $(if ($up) { "Green" } else { "Yellow" })
    $procs = if ($run -eq "strata") { Get-Process strata, strata-vision -ErrorAction SilentlyContinue } else { Get-Process llama-server }
    if ($up) {
        if ($run -eq "strata") {
            $h = Invoke-RestMethod "$url/health"
            Write-Host ("Modele : {0}   |   contexte max : {1:N0} tokens   |   images : {2}" -f $h.model, $h.max_context, $h.images)
        } else {
            $props = Invoke-RestMethod "$url/props"
            $slot  = (Invoke-RestMethod "$url/slots")[0]
            Write-Host ("Contexte max : {0:N0} tokens   |   en cours : {1}" -f $props.default_generation_settings.n_ctx, $(if ($slot.is_processing) { "OUI (generation)" } else { "non" }))
        }
    }
    $ded = 0
    foreach ($p in $procs) { $ded += ((Get-Counter "\GPU Process Memory(pid_$($p.Id)*)\Dedicated Usage" -ErrorAction SilentlyContinue).CounterSamples | Measure-Object CookedValue -Sum).Sum }
    $g = (nvidia-smi --query-gpu=memory.used,memory.total,utilization.gpu,temperature.gpu --format=csv,noheader,nounits) -split ',\s*'
    $os = Get-CimInstance Win32_OperatingSystem
    $ramUsed = ($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / 1MB
    Write-Host ("VRAM  : modele {0:N1} Go, carte {1:N1}/{2:N1} Go, GPU {3}%, {4} C" -f ($ded / 1GB), ($g[0] / 1024), ($g[1] / 1024), $g[2], $g[3])
    Write-Host ("RAM   : modele {0:N1} Go, systeme {1:N1}/{2:N1} Go" -f ((($procs | Measure-Object WorkingSet64 -Sum).Sum) / 1GB), $ramUsed, ($os.TotalVisibleMemorySize / 1MB))
    if ($run -eq "strata") { Write-Host "Vitesses en direct : .\qwen4 monitor"; return }
    if (Test-Path $llLog) {
        $lines = Select-String -Path $llLog -Pattern "prompt eval time|^\S+ I slot print_timing.*\|\s+eval time" | Select-Object -Last 6
        if ($lines) {
            Write-Host "Dernieres requetes :"
            foreach ($l in $lines) {
                if ($l.Line -match "(prompt eval|eval) time =\s+([\d.]+) ms /\s+(\d+) tokens.*?([\d.]+) tokens per second") {
                    $kind = if ($matches[1] -eq "prompt eval") { "  lecture prompt" } else { "  generation    " }
                    Write-Host ("{0} : {1,7} tokens  {2,8} t/s" -f $kind, $matches[3], $matches[4])
                }
            }
        }
    }
}

switch ($Action) {
    "start"   { Start-Qwen }
    "stop"    { Stop-Qwen }
    "restart" { Stop-Qwen; Start-Sleep 2; Start-Qwen }
    "status"  { Show-Status }
    "monitor" { & $strata monitor --url "http://127.0.0.1:8090" }
    "logs"    {
        $f = if ($Engine -eq "strata") { $stLog } else { $llLog }
        if (Test-Path $f) { Get-Content $f -Tail 30 -Wait } else { Write-Host "Pas encore de journal." }
    }
}
