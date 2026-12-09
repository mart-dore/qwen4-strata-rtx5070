# Installation

Ce guide reconstruit ma configuration de zéro sur Windows 11, avec une carte NVIDIA RTX série 50 (12 Go).

## 1. Prérequis

- Un pilote NVIDIA récent. Le moteur Strata utilise CUDA 13, que le pilote fournit : pas besoin d'installer le CUDA Toolkit.
- Environ 60 Go libres sur un SSD : 33 Go de modèle, plus la copie que Strata prépare.
- 32 Go de RAM au minimum. Plus il y a de RAM libre, plus le modèle va vite (voir [Répartition GPU / RAM / SSD](repartition-memoire.md)).
- Python 3, seulement pour le benchmark et le script de surveillance.

## 2. Installer Strata dans le dossier du projet

Par défaut, l'installeur de Strata s'installe dans `%LOCALAPPDATA%\Strata` et ajoute `strata` au PATH. Je l'installe plutôt dans le dossier du projet, pour que tout reste au même endroit.

```powershell
$env:STRATA_DATA_DIR = "$PWD\strata"   # tout Strata va dans le sous-dossier strata\
$env:STRATA_NO_PATH = "1"              # ne modifie pas le PATH : on passe par strata.cmd
irm -TimeoutSec 120 https://github.com/Niko1221/Strata/releases/latest/download/install.ps1 | iex
```

L'installeur vérifie lui-même les sommes SHA-256 de ce qu'il télécharge. Il installe Strata Terminal dans `strata\terminal\` ; le moteur adapté à la carte (`strata-q4-lite`, variante CUDA 13) est téléchargé au premier lancement.

Ensuite, on passe toujours par **`strata.cmd`**, jamais par `strata` seul. Ce petit script redirige les trois dossiers où Strata écrit :

```bat
set "STRATA_DATA_DIR=%~dp0strata"           & rem modèles préparés, packs
set "LOCALAPPDATA=%~dp0strata\appdata"      & rem moteur, journaux, état des lancements
set "APPDATA=%~dp0strata\roaming"           & rem presets, profils, réglages
```

Sans lui, Strata écrit dans `%LOCALAPPDATA%` et `%APPDATA%`. Ça marche dans un terminal normal, mais pas depuis l'app Claude : voir [Dépannage](depannage.md#le-preset-qwen4-est-introuvable).

## 3. Récupérer les modèles

Dans `models\UD-IQ4_XS\` :

| Fichier | Taille | Rôle |
|---|---|---|
| `Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf` | 20,5 Go | Le modèle (poids et experts) |
| `Qwen4-35B-A3B-UD-IQ4_XS-00002-of-00002.gguf` | 11,5 Go | La table n-gram (PLE), lue directement dans le fichier |
| `mmproj-BF16.gguf` | ~0,9 Go | L'encodeur d'images |

Ils viennent du dépôt Hugging Face d'Unsloth pour Qwen4-35B-A3B (quant UD-IQ4_XS).

Strata prépare ensuite lui-même, au premier lancement :
- `models\qwen4-35b-a3b\prepared\UD-IQ4_XS\` : une copie réorganisée du modèle et le classement des experts (`expert-profile-40x256.bin`) ;
- `packs\qwen4-35b-a3b-ud-iq4_xs\` : les experts dans le format du moteur ;
- `dflash2\` : le drafter DFlash2 (0,8 Go, téléchargé automatiquement).

## 4. Créer le preset `qwen4`

Une seule fois, on lance Strata avec tous les choix et on les enregistre sous le nom `qwen4` :

```powershell
.\strata.cmd launch --family qwen4-35b-a3b --model ud-iq4_xs `
  --model-path "$PWD\models\UD-IQ4_XS\Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf" `
  --context 256k --vision cpu --drafting dflash2 --port 8090 `
  --save-preset qwen4 --no-tui --yes
```

| Option | Pourquoi |
|---|---|
| `--context 256k` | Contexte maximal. Le cache KV est « streamé » : seules 16K cellules restent en VRAM, le reste en RAM. Le contexte ne coûte donc presque pas de VRAM. |
| `--vision cpu` | L'encodeur d'images tourne sur le CPU (4 s par image). Ça laisse environ 1 Go de VRAM de plus pour les experts. |
| `--drafting dflash2` | Décodage spéculatif DFlash2 : 20 à 50 % plus rapide que le MTP par défaut sur du code. |
| `--port 8090` | Laisse le port 8080 à llama.cpp. |

Si un preset du même nom existe déjà avec d'autres choix, ajoute `--restart` pour qu'il soit remplacé.

Ma version du preset est dans [`config/strata-preset-qwen4.json`](../config/strata-preset-qwen4.json). Strata le range dans `strata\roaming\Strata\launch-presets\qwen4.json`.

## 5. Vérifier

```powershell
.\qwen4 start
.\qwen4 status
.\strata.cmd connect opencode --check   # vérifie qu'OpenCode peut lui parler (prompt et appel d'outil)
```

`status` doit afficher `EN LIGNE (strata)`, le modèle `qwen4-35b-a3b-ud-iq4_xs`, un contexte de 262 144 tokens et `images : True`.

## 6. Configurer OpenCode

Copie [`config/opencode.json`](../config/opencode.json) dans `%USERPROFILE%\.config\opencode\opencode.json`. Il déclare deux fournisseurs :

- `strata` (par défaut) : Strata sur le port 8090. La clé `strata-local` est une valeur factice : le serveur n'écoute qu'en local.
- `qwen-local` : l'ancien llama.cpp sur le port 8080.

La compaction automatique se déclenche à environ 135K tokens (`buffer` de 123 048 tokens), pour garder de la marge dans les 256K.
