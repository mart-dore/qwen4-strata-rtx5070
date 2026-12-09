# Répartition GPU / RAM / SSD

Qwen4-35B-A3B est un modèle « mixture of experts » : 40 couches de 256 experts, soit **10 240 experts** (environ 16 Go en IQ4_XS). Pour chaque token, seuls 8 experts par couche travaillent. Il n'est donc pas nécessaire que tout tienne dans les 12 Go de la carte, mais il faut que les experts utiles soient au plus près du GPU.

## Strata décide tout seul

Rien n'est figé dans le preset. À chaque démarrage, Strata regarde la VRAM et la RAM libres et remplit trois étages, dans l'ordre :

1. **Le classement.** `expert-profile-40x256.bin` range les 10 240 experts du plus utilisé au moins utilisé. Strata le mesure en préparant le modèle.
2. **Le GPU.** Avec `--expert-cache auto`, la VRAM libre, moins 960 Mo de réserve, le drafter et le contexte, reçoit les experts les plus utilisés : environ 3 300 experts, 5,2 Go.
3. **La RAM.** Les experts suivants sont copiés en RAM verrouillée (que Windows ne peut pas envoyer sur le disque). Strata garde toujours 7 à 8 Go de RAM libre pour Windows.
4. **Le SSD.** Les experts restants sont lus dans le fichier `.gguf` quand un token en a besoin.

Si 23 Go de RAM sont libres au démarrage, tous les experts hors GPU tiennent en RAM : c'est ce que Strata appelle l'« expert arena ». Avec 32 Go et des applis ouvertes, ce n'est pas le cas.

Pendant la génération, la répartition bouge : tous les 2 tokens, jusqu'à 192 experts sont échangés entre la RAM et le GPU, pour faire monter sur la carte ceux que la conversation sollicite.

## Qui calcule quoi

| | Rôle |
|---|---|
| **GPU** | Environ 93 % des experts utilisés à chaque token (ceux du cache), l'attention, le contexte récent. |
| **CPU** | Les experts manquants : 7 cœurs en AVX2, le 8e pilote le GPU. Une partie du prefill pour les blocs jusqu'à 3 072 tokens. L'encodeur d'images. |
| **RAM** | Les experts « tièdes », et le cache KV au-delà de 16K tokens (2,6 Go à 256K). |
| **SSD** | Les experts froids, lus à la demande. C'est ce qui ralentit. |

## La RAM libre au démarrage fait la vitesse

Même preset, mêmes arguments, mais une RAM libre différente au lancement :

| RAM libre au démarrage | Experts en RAM | Experts lus sur le SSD | Génération |
|---|---|---|---|
| 16,5 Go | 5 568 (8,8 Go) | ~1 300 | 80 à 100 t/s |
| 13,4 Go | 3 561 (5,7 Go) | ~3 300 | 45 à 80 t/s |
| 11,3 Go | 2 092 (3,3 Go) | ~4 900 | 30 à 45 t/s (jusqu'à 118 Go lus sur le SSD pour une seule réponse) |

Chaque Go de RAM en moins fait passer environ 630 experts de la RAM au SSD.

Pour aller vite :
1. Ferme ce qui consomme de la RAM avant de lancer : navigateur chargé, Discord, Spotify, jeux, un autre modèle.
2. `.\qwen4 restart`. La répartition n'est calculée qu'au démarrage : libérer de la RAM après coup ne sert à rien sans relancer.
3. Vérifie avec `.\qwen4 logs` la ligne `RAM budget X GiB` : vise 9 GiB ou plus.

## Les réglages qui existent

`strata launch --help` liste des options comme `--ram-budget-gib`, `--expert-vram` ou `--turbo-ssd`. Elles ne concernent que d'autres familles de modèles (Ling, hy4-flash), pas Qwen4.

Pour Qwen4, les leviers sont des variables d'environnement du moteur, à n'utiliser qu'en connaissance de cause. Par exemple, `STRATA_RESIDENT_HEADROOM_GIB` règle la RAM que Strata laisse libre pour Windows (8 Go par défaut) : la baisser met plus d'experts en RAM, mais Windows devient plus à l'étroit.
