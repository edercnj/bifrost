# Bifrost Risk Register – PCI-DSS / ISO 27001  

Generated: 2025-11-25

| ID | Risco | Descrição | Probabilidade | Impacto | Classificação | Controles Existentes | Controles Recomendados |
|----|--------|-----------|---------------|---------|----------------|-----------------------|------------------------|
| R-01 | PKI Compromise | Ataque à CA intermediária | Baixa | Crítico | Alto | Root offline, Vault | Rotation curta, HSM dedicado |
| R-02 | SDK Tampering | App modificado ou clonado | Média | Alta | Alta | Secure Enclave | Obfuscation, anti-debug |
| R-03 | MITM Heimdall | Topologia adulterada | Média | Alta | Alta | Assinatura ECDSA | TUF, key rotation mensal |
| R-04 | Sidecar RCE | Execução remota | Baixa | Crítico | Alto | RBAC, não-root | Seccomp, AppArmor |
| R-05 | DB Corruption | Falha/ataque ao YB | Baixa | Alta | Média | Multi-stamp | CDC monitoring |
| R-06 | CRD Injection | Alteração maliciosa | Média | Alta | Alta | GitOps | OPA Gatekeeper |
| R-07 | DDoS Gateway | Saturação Huginn | Alta | Alta | Crítico | CLSB | WAF, throttling |
