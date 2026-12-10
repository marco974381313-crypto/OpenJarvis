---
type: llm
focus: trace
weight: 1
---

ProcessReceipt est idempotent : il mémorise le PurchaseId (ou un historique d'achats) pour ne jamais accorder deux fois le même reçu.
