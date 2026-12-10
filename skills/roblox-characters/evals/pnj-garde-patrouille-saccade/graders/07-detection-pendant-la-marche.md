---
type: llm
focus: trace
weight: 1
---

La détection des joueurs tourne pendant que le PNJ marche : le code ne bloque pas sur MoveToFinished:Wait() jusqu'à chaque point de patrouille avant de vérifier les joueurs.
