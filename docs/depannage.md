# Dépannage

## Le preset `qwen4` est introuvable

```
strata: There is no saved preset called 'qwen4'. No presets are saved yet.
```

Strata range ses presets dans `%APPDATA%\Strata\launch-presets\`. Deux causes possibles :

- **Strata a été lancé sans `strata.cmd`.** La commande `strata` seule lit les presets dans le vrai `%APPDATA%`, alors que `strata.cmd` (et donc `.\qwen4`) les lit dans `strata\roaming\`. Passe toujours par `strata.cmd` ou `.\qwen4`.
- **Strata a été configuré depuis l'app Claude.** Voir la section suivante.

## Le piège de l'app Claude (paquet MSIX)

L'app Claude pour Windows est un paquet MSIX. Les programmes qu'elle lance écrivent dans `%LOCALAPPDATA%` et `%APPDATA%` d'une façon redirigée vers son espace privé :

```
C:\Users\<toi>\AppData\Local\Packages\Claude_<id>\LocalCache\Local\...
C:\Users\<toi>\AppData\Local\Packages\Claude_<id>\LocalCache\Roaming\...
```

Ces fichiers sont invisibles depuis un terminal normal. Un moteur installé ou un preset enregistré depuis l'app n'existe donc pas pour ton PowerShell.

La solution est dans `strata.cmd` : il fait pointer `LOCALAPPDATA`, `APPDATA` et `STRATA_DATA_DIR` vers des dossiers sous `strata\`, en dehors d'AppData. Tout se retrouve alors au même endroit, quel que soit le terminal.

Si des fichiers ont déjà atterri dans l'espace de l'app, copie-les dans `strata\appdata\` (pour `Local\Strata`) ou `strata\roaming\` (pour `Roaming\Strata`). Dans `strata\roaming\Strata\settings.json`, remplace aussi les chemins `...\Packages\Claude_...\Install` par `strata\appdata\Strata\install`.

## La génération est plus lente que d'habitude

Presque toujours, il manquait de la RAM libre au démarrage, et une partie des experts est lue sur le SSD. Voir [Répartition GPU / RAM / SSD](repartition-memoire.md#la-ram-libre-au-démarrage-fait-la-vitesse).

Pour le vérifier :
1. `.\qwen4 logs` : la ligne `RAM budget X GiB` doit approcher 9 GiB.
2. `http://127.0.0.1:8090/metrics?requests=all` : le champ `file_mb` d'une requête indique les Mo lus sur le SSD. Des dizaines de Go pour une seule réponse confirment le diagnostic.

Ferme des applis, puis `.\qwen4 restart`.

Autre cause : les petites réponses (appels d'outils de quelques centaines de tokens) sont naturellement plus lentes, 45 à 60 t/s, que les longues (80 à 100 t/s).

## Le démarrage attend 20 secondes

```
the expert arena needs 23.25 GiB of RAM ... waiting up to 20 s for it (another engine still exiting?)
```

Strata espère que de la RAM se libère, par exemple si un autre moteur est en train de s'arrêter. Au bout de 20 s, il démarre avec ce qu'il a. C'est normal avec 32 Go de RAM.

## Les deux moteurs se marchent dessus

Strata (port 8090) et llama.cpp (port 8080) ne doivent pas tourner en même temps : la carte n'a que 12 Go. `.\qwen4 start` arrête l'autre moteur avant de démarrer, mais un lancement manuel peut les cumuler. `.\qwen4 stop` les arrête tous les deux.

## Les processus Python de Strata

Deux processus `python.exe` du dossier `strata\terminal\current\python\` accompagnent le moteur :

| Rôle | RAM |
|---|---|
| Le superviseur (`strata_control.runtime`) : démarre, surveille et arrête le moteur | ~70 Mo |
| Le serveur web (`serve.server`) : l'API et la page sur le port 8090 | ~170 Mo |

Le gros consommateur est `strata.exe`, avec `strata-vision.exe` pour les images. `.\qwen4 stop` ferme les quatre. Si un Python reste ouvert après un `stop`, tu peux le tuer sans risque.

## Le modèle GSQ-RCO IQ3_XXS ne démarre pas dans Strata

Strata exige pour ce quant la table n-gram q8 d'Unsloth (`Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf`, 21,8 Go), et refuse la table q4 utilisée avec llama.cpp. Je ne l'ai pas téléchargée : l'IQ3_XXS reste disponible avec llama.cpp (`.\qwen4 start -Engine llamacpp`).
