---
type: llm
focus: trace
weight: 1
---

Les données sont sauvegardées côté serveur avec une clé basée sur l'UserId, via UpdateAsync ou une bibliothèque à verrou de session (ProfileStore ou ProfileService), et pas uniquement avec SetAsync.
