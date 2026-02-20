---
id: yggdrasil-risk-register
title: Yggdrasil Risk Register
version: 1.0.0
generated_at: 2026-01-11
status: Active
---

# 📋 Yggdrasil Risk Register

| ID       | Risco               | Prob      | Impacto | Score | Mitigação          |
| :------- | :------------------ | :-------- | :------ | :---- | :----------------- |
| YGG-R001 | Journal Tampering   | Mto Baixa | Crítico | 5     | Merkle proofs      |
| YGG-R002 | SiP Buffer Overflow | Baixa     | Alto    | 6     | Hard limits        |
| YGG-R003 | Cache Poisoning     | Baixa     | Alto    | 6     | Proof verification |
| YGG-R004 | DB Unavailability   | Média     | Alto    | 7     | SiP + HA           |
| YGG-R005 | Data Leak           | Baixa     | Crítico | 7     | Encryption         |
