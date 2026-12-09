# Qwen4-35B-A3B en local sur RTX 5070 avec Strata

Ma configuration pour faire tourner **Qwen4-35B-A3B** (texte + vision, 256K de contexte) en local avec le moteur [Strata](https://github.com/Niko1221/Strata), et l'utiliser comme modèle de code dans [OpenCode](https://opencode.ai).

| Machine | |
|---|---|
| GPU | NVIDIA RTX 5070, 12 Go de VRAM (Blackwell, sm_120) |
| CPU | AMD Ryzen 7 5800X3D (8 cœurs, AVX2) |
| RAM | 32 Go |
| OS | Windows 11 |

| Réglage retenu | |
|---|---|
| Moteur | Strata 0.2.29 (moteur `strata-q4-lite` 0.1.77, CUDA 13) |
| Modèle | Unsloth UD-IQ4_XS |
| Contexte | 256K tokens |
| Vision | encodeur d'images sur le CPU |
| Décodage spéculatif | DFlash2 (drafter RadixArk, 0,8 Go) |
| API | compatible OpenAI, http://127.0.0.1:8090/v1 |

Résultat : 67 à 85 tokens/s en génération (jusqu'à 100 t/s sur du code), et jusqu'à 3 400 t/s en lecture de prompt à 85K tokens. C'est 40 à 100 % plus rapide que llama.cpp sur la même carte. Les mesures complètes sont dans [RESULTATS.md](RESULTATS.md).

## Démarrage rapide

Depuis le dossier du projet, dans PowerShell :

```powershell
.\qwen4 start     # lance Qwen4 avec Strata (preset "qwen4")
.\qwen4 status    # état, modèle, contexte, VRAM et RAM
.\qwen4 stop      # arrête le modèle et libère la VRAM et la RAM
```

Puis ouvre http://127.0.0.1:8090 pour le chat et le tableau de bord des vitesses, ou lance `opencode` dans un projet.

## Documentation

| Guide | Contenu |
|---|---|
| [Installation](docs/installation.md) | Installer Strata hors d'AppData, récupérer les modèles, créer le preset `qwen4` |
| [Utilisation](docs/utilisation.md) | Les commandes `.\qwen4`, le monitoring, OpenCode, l'ancien moteur llama.cpp |
| [Répartition GPU / RAM / SSD](docs/repartition-memoire.md) | Comment Strata place les experts du modèle, et comment garder la vitesse maximale |
| [Dépannage](docs/depannage.md) | Preset introuvable, vitesse qui chute, piège de l'app Claude, etc. |

## Contenu du dépôt

| Fichier | Rôle |
|---|---|
| `qwen4.cmd`, `qwen4-ctl.ps1` | Pilotage du modèle : start, stop, restart, status, logs, monitor |
| `strata.cmd` | Lance la commande `strata` en gardant toute sa config dans `strata\` |
| `start-qwen4.ps1` | Ancien lanceur llama.cpp (port 8080), gardé en secours |
| `config/opencode.json` | Copie de ma config OpenCode (`~/.config/opencode/opencode.json`) |
| `config/strata-preset-qwen4.json` | Copie du preset Strata `qwen4` |
| `bench/bench-api.py` | Benchmark de n'importe quel serveur compatible OpenAI |
| `tools/watch-and-stop.py` | Coupe le modèle quand une tâche est finie |
| `RESULTATS.md` | Toutes les mesures de vitesse |

Les modèles (plusieurs dizaines de Go), le moteur Strata et les journaux ne sont pas versionnés : voir [Installation](docs/installation.md) pour les récupérer.
