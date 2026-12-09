# Utilisation

Toutes les commandes se lancent depuis le dossier du projet, dans PowerShell.

## Piloter le modèle

| Commande | Effet |
|---|---|
| `.\qwen4 start` | Lance Strata avec le preset `qwen4`. Prêt en 1 à 2 minutes. |
| `.\qwen4 stop` | Arrête le modèle, quel que soit le moteur, et libère la VRAM et la RAM. |
| `.\qwen4 restart` | Arrête puis relance. Utile pour récupérer de la vitesse après avoir libéré de la RAM. |
| `.\qwen4 status` | État, modèle, contexte maximal, VRAM et RAM utilisées. |
| `.\qwen4 logs` | Suit le journal du moteur en direct (Ctrl+C pour sortir). |
| `.\qwen4 monitor` | Tableau de bord Strata dans le terminal (`q` pour quitter). |

Un seul moteur tourne à la fois : la carte n'a que 12 Go. `start` arrête l'autre moteur s'il tourne.

Strata ne traite **qu'une requête à la fois** sur une carte de 12 Go. Une deuxième requête attend son tour. En pratique, deux requêtes finissent quand même plus vite qu'avec les deux slots parallèles de llama.cpp (15 s contre 31 s dans mes mesures).

## Surveiller les vitesses

**Dans le navigateur :** http://127.0.0.1:8090. La carte « Speed » montre deux vitesses :

| | Ce que c'est |
|---|---|
| **Prefill** | La lecture du prompt (ton message, le code envoyé par OpenCode, l'historique). Traité en bloc : des centaines à des milliers de tokens/s. |
| **Decode** | La génération de la réponse, token par token. C'est la vitesse ressentie. |

Le gros chiffre est la vitesse instantanée pendant une génération. Les « min · max » en dessous sont les moyennes de la requête la plus lente et de la plus rapide parmi les 500 dernières. Après un `restart`, recharge la page (F5).

**Dans le terminal :** `.\qwen4 monitor`.

**Par l'API :** `http://127.0.0.1:8090/metrics?requests=all` (en-tête `Authorization: Bearer strata-local`) donne pour chaque requête la vitesse, le taux de brouillons DFlash2 acceptés et le volume lu sur le SSD.

## Utiliser avec OpenCode

Lance le modèle, puis `opencode` dans ton projet. Le modèle par défaut est `strata/qwen4-35b-a3b-ud-iq4_xs`.

Vitesses à attendre en génération :
- 80 à 100 t/s sur des réponses longues (du code), où DFlash2 devine bien la suite ;
- 45 à 60 t/s sur les petits appels d'outils de 60 à 300 tokens, où le temps de démarrage pèse plus lourd.

## Couper le modèle à la fin d'une tâche

[`tools/watch-and-stop.py`](../tools/watch-and-stop.py) surveille Strata et arrête le modèle quand une tâche est finie :

```powershell
python -I -u tools\watch-and-stop.py 300
```

1. Il attend que le modèle reçoive une première requête.
2. Il affiche chaque requête terminée, avec ses tokens et sa vitesse.
3. Quand le modèle est resté inactif pendant le délai donné (ici 300 s), il lance `.\qwen4 stop` et affiche un résumé.

Le délai sert à ne pas couper pendant qu'OpenCode exécute un outil (tests, compilation) entre deux requêtes.

Attention, Windows peut se mettre en veille pendant une longue tâche : un modèle qui calcule ne l'en empêche pas. Désactive la veille le temps de la tâche si tu t'absentes.

## Revenir à llama.cpp

L'ancien moteur reste disponible sur le port 8080 :

```powershell
.\qwen4 start -Engine llamacpp                 # IQ3_XXS, 256K, 2 requêtes simultanées
.\qwen4 start -Engine llamacpp -Model iq4      # UD-IQ4_XS
.\qwen4 start -Engine llamacpp -Ctx 128k       # contexte réduit, plus rapide
```

Il est plus lent en génération (38 à 56 t/s), mais sert deux requêtes en vrai parallèle. Dans OpenCode, choisis alors le fournisseur `qwen-local`.

## Benchmarker

```powershell
python -I bench\bench-api.py strata-iq4 8090 1000 7000 27000 85000
```

Le script envoie le même prompt de code avec un remplissage de la profondeur voulue, mesure la lecture de prompt et la génération (300 tokens), puis teste deux requêtes simultanées et une image. Les résultats s'ajoutent à `bench\results-api.csv`.
