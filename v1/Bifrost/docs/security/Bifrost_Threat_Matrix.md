# Bifrost Threat Matrix  

Generated: 2025-11-25

| Ameaça | Probabilidade | Impacto | Severidade (PxI) | Mitigações |
|--------|--------------|---------|------------------|-------------|
| Spoofing do SDK | Média | Alta | Alta | Pinning, Secure Enclave, Cert TTL curto |
| Compromisso da PKI | Baixa | Crítico | Alta | Root offline, rotation, HSM |
| DDoS no Huginn | Alta | Alta | Crítico | Rate limiting, WAF, Shield |
| Manipulação do Journal | Baixa | Alta | Média | Hashing, append-only, Merkle |
| Invasão do Sidecar | Baixa | Crítico | Alta | Seccomp, RBAC restrito, OPA |
| Envenenamento de Topologia | Média | Alta | Alta | Assinatura ECDSA, CDN redundante |
| CRD Injection | Média | Alta | Alta | Gatekeeper, RBAC mínimo |
