---
type: llm
focus: trace
weight: 1
---

Les données sont sauvegardées côté serveur avec une clé basée sur l'UserId, via UpdateAsync avec un verrou de session, ou via une bibliothèque à verrou (ProfileStore ou ProfileService). Un UpdateAsync qui écrase sans aucun contrôle de session ne suffit pas.
