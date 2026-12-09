# Strata 0.2.29 contre llama.cpp : benchmark du 8 décembre 2026 (config par défaut désormais)

Strata (github.com/Niko1221/Strata), moteur `strata-q4-lite` 0.1.77 en CUDA 13 (natif sm_120).
- Installé dans `strata\`, piloté par `.\strata.cmd` ou `.\qwen4`.
- Il réutilise les fichiers UD-IQ4_XS déjà présents, sans rien retélécharger.

Même script pour tout le monde : `bench\bench-api.py`, mesure en streaming côté client.
- Prompt de code, 300 tokens générés, pas de réflexion.
- Contexte serveur 256K, vision activée (encodeur sur CPU).

| Config | pp @1K | pp @7K | pp @27K | pp @85K | tg @1K | tg @7K | tg @27K | tg @85K | 2 requêtes (mur) | Vision 800×500 |
|---|---|---|---|---|---|---|---|---|---|---|
| llama.cpp IQ3_XXS (ancien défaut) | 525-894 | 1 416 | 1 756 | 1 864 | 52-56 | 49 | 45 | 38 | 30,6 s (vrai parallèle) | 6,5 s |
| Strata IQ4_XS, MTP (défaut Strata) | 393-461 | 1 538 | 1 836 | 2 783 | 43-56 | 61 | 55 | 63 | 20,0 s (en file) | 4,7 s |
| **Strata IQ4_XS, DFlash2** | 490-520 | 1 575 | 2 370 | **3 405** | **67-81** | **85** | **74** | **76** | **15,3 s** (en file) | **4,0 s** |

**Choix retenu : Strata, IQ4_XS, 256K, vision sur CPU, DFlash2.**
- C'est le preset `qwen4` : `.\qwen4 start`, sur http://127.0.0.1:8090/v1.
- C'est aussi le modèle par défaut d'OpenCode (fournisseur `strata`).
- llama.cpp reste disponible : `.\qwen4 start -Engine llamacpp`, sur le port 8080.

Points notables :
- **Génération +40 à +100 %** par rapport à llama.cpp IQ3, et l'écart grandit avec la longueur du contexte.
  - C'est en IQ4_XS, un quant plus précis que l'IQ3_XXS.
  - DFlash2 (drafter RadixArk, 0,8 Go) bat le MTP de 20 à 50 % sur ce prompt de code.
  - Strata prévient pourtant que, sur une carte de 12 Go, le MTP l'emporte « dans la plupart des mesures ».
  - Le gain dépend de la prévisibilité du texte : il est plus fort sur le code et le JSON.
- **Une seule requête à la fois** sur une carte de 12 Go : Strata ne fait pas de vrai parallèle, la seconde requête attend son tour.
  - Les deux réponses finissent quand même plus vite au total qu'avec les 2 slots de llama.cpp : 15 s contre 31 s.
- **Cache KV « streamé »** : seules 16K cellules restent en VRAM, le reste est en RAM épinglée (2,6 Go à 256K). Le contexte ne coûte donc presque plus de VRAM.
- **La RAM est le facteur limitant.** L'« expert arena » demande 23 Go de RAM libre.
  - Avec 32 Go et les applis ouvertes, Strata garde 7,5 à 9,2 Go d'experts en RAM et lit le reste depuis le SSD.
  - Fermer des applis (navigateur, etc.) avant de lancer le modèle peut donc encore accélérer.
- **GSQ-RCO IQ3_XXS dans Strata** : Strata exige la table n-gram q8 d'Unsloth (`UD-Q6_K_XL-00002`, 21,8 Go à télécharger) et refuse la table q4 qu'on utilise avec llama.cpp. Pas testé.
- **Piège de l'app Claude (paquet MSIX)** : les écritures dans `%LOCALAPPDATA%` y sont redirigées.
  - `strata.cmd` force donc `LOCALAPPDATA=strata\appdata` et `STRATA_DATA_DIR=strata`.
  - Moteur, presets et journaux restent ainsi dans le dossier QWEN4, visibles depuis n'importe quel terminal.

# Qwen4-35B-A3B GSQ-RCO IQ3_XXS (texte + vision) : benchmark du 7 décembre 2026

Modèle : ISTA-DASLab IQ3_XXS (15,5 Go, 100 % de la qualité du modèle de base selon ses auteurs).
- Table n-gram : celle d'Unsloth en IQ4_NL, chargée avec `--ple`.
- Encodeur vision : `mmproj-BF16`.
- llama.cpp b13046 : `-lm auto` épingle les experts en RAM, ce qui double la lecture de prompt.

Toutes les configs sont à 256K de contexte, KV q8_0, ub 2048.

| Config | pp @1K | pp @14K | pp @54K | tg @1K | tg @14K | tg @54K |
|---|---|---|---|---|---|---|
| Vision GPU, cache 1,5 Go, share 0,75 | 371-680 | 2 114-2 143 | 2 253 | 44-49 | 46-48 | 43 |
| idem, share 0,5 | 750 | 2 146 | 2 005 | 49 | 44 | 42 |
| idem, share 1,0 | 710 | 2 101 | 2 149 | 32 | 32 | 28 |
| **Vision CPU, cache 2,6 Go, share 0,75** | 685 | 1 991 | 2 093 | **53** | **54** | **46** |
| **idem, 2 slots (`-np 2 -kvu`), cache 2,5 Go** (retenu) | 720 | 1 904 | – | 54 | 51 | – |
| ub 4096, cache 1,1 Go | 764 | **2 671** | **2 853** | 45 | 46 | 41 |
| MTP n-max 2 (nouvelle couche, 73-79 % d'acceptation) | 573 | 215 | 224 | **65** | 56 | 53 |
| MTP + couche MTP sur GPU | 182 | 220 | – | 61 | 45 | – |

Deux requêtes simultanées (~7K tokens chacune, KV partagé de 256K) : 33 + 26 t/s, soit **~59 t/s au total**.

Vision, image 800×500 :
- encodeur sur GPU : 2,4 s ;
- encodeur sur CPU : 6,3 s.

Le texte et les formes ont été lus correctement dans les deux cas.

Comparaison llama.cpp sur IQ4_XS, mesurée pendant un téléchargement (conditions dégradées, mêmes conditions pour les trois) :

| Version | pp @14K | tg @14K |
|---|---|---|
| b12994 | 894 | 35 |
| b13046 en mmap | 807 | 35 |
| b13046 en `-lm auto` | **1 727** | **42** |

**Attention : l'enregistrement vidéo de l'Outil Capture d'écran prend ~4,7 Go de VRAM.** Pendant une capture, tout s'effondre : ~170 t/s en lecture de prompt, 8 à 36 t/s en génération.

---

# Qwen4-35B-A3B UD-IQ4_XS sur llama.cpp : benchmark

Machine : RTX 5070 12 Go, Ryzen 7 5800X3D, 32 Go RAM. llama.cpp b12994 (CUDA 13.5).
Modèle : 32 Go, dont 11,5 Go d'engram lu à la demande depuis le SSD (`--lazy-mode on`).

- pp = lecture du prompt (tokens/s)
- tg = génération (tokens/s)
- Profondeur = taille réelle du prompt
- Écart d'un run à l'autre en tg : environ ±3 t/s

## 1. Taille de contexte (meilleurs réglages, VRAM remplie à chaque fois)

| Contexte max | Cache MoE GPU | pp @14K | pp @54K | tg @1K | tg @14K | tg @54K |
|---|---|---|---|---|---|---|
| **128K** | 5,4 Go | 1 543 | 1 619 | 46,7 | **52,6** | **46,8** |
| **200K** | 3,7 Go | 1 467 | 1 538 | 46,0 | 47,9 | 42,2 |
| **256K** (défaut) | 2,5 Go | 1 453 | 1 525 | 42,4 | 46,2 | 37,7 |
| 384K | 0,8 Go | 823 | 654 | 32,7 | 33,7 | 29,2 |
| 512K (ub 1024) | 0,3 Go | 764 | 864 | 25,8 | 25,6 | 26,2 |

Contexte 256K réellement rempli :

| Profondeur | pp | tg |
|---|---|---|
| 108K tokens | 1 405 | 30,4 |
| 199K tokens | 1 387 | 27,3 |

## 2. Réglages testés (à 256K)

| Config | pp @1K | pp @14K | pp @54K | tg @14K | Verdict |
|---|---|---|---|---|---|
| Tout sur GPU (fit désactivé par `-ot`) | 31 | 98 | – | 8 | débordement en mémoire partagée Windows |
| Fit auto, KV f16 | 175 | 541 | 546 | 31,4 | KV de 6,4 Go |
| Fit auto, KV q8_0 | 241 | 690 | 709 | 38,9 | KV de 3,4 Go |
| `--cpu-moe` + cache MoE 3,5 Go, ub 512 | 179 | 635 | 672 | 41,0 | |
| cache 2,5 Go, ub 2048 | 188 | 1 295 | 1 401 | 37,2 | pp ×2 |
| cache 1,5 Go, ub 4096 | 211 | 903 | 933 | 31,1 | cache trop petit |
| cache 3 Go, ub 1024 | 224 | 974 | 1 050 | 40,6 | |
| cache 2,5 Go, ub 2048, CPU share 0,5 | 226 | 1 424 | 1 538 | 39,8 | |
| **cache 2,5 Go, ub 2048, CPU share 0,75** | 233 | 1 453 | 1 525 | **46,2** | **retenu** |
| cache 2,5 Go, ub 2048, CPU share 1,0 | 235 | 1 506 | 1 565 | 34,1 | |
| + MTP n-max 2 (acceptation 71 %) | 155 | 684 | 436 | 47,3 | pp divisé par 2 : non |
| + MTP n-max 1 (acceptation 85 %) | 184 | 534 | – | 34,3 | non |
| KV q4_0 (cache 4,2 Go) | 218 | 1 158 | 1 191 | 46,5 | pas mieux que q8_0 |
| 16 threads | 219 | 1 368 | – | 39,0 | 8 threads = optimal |

## Lancement

```powershell
.\start-qwen4.ps1            # 256K
.\start-qwen4.ps1 -Ctx 128k  # plus rapide
```

- Interface web : http://127.0.0.1:8080
- API OpenAI : http://127.0.0.1:8080/v1 (modèle `qwen4-35b-a3b`)

Benchmarks bruts : `bench\results.csv`. Relancer un test : `bench\bench.ps1`.
