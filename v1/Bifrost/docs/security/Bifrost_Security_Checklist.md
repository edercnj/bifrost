# Bifrost Security Checklist – Technical Hardening  

Generated: 2025-11-25

## 1. Zero Trust

- [ ] mTLS obrigatório end-to-end  
- [ ] Certificados leaf com TTL < 48h  
- [ ] Pinning no Muninn  
- [ ] Mutual auth Huginn ↔ Sidecar  

## 2. PKI / Svalinn

- [ ] Root CA offline  
- [ ] Rotation automática de intermediates  
- [ ] Logging WORM  
- [ ] Auditoria assinada do Vault  

## 3. Huginn

- [ ] Harden gRPC schemas  
- [ ] Bulkhead para conectores  
- [ ] Rate limiting por Merchant  

## 4. Sidecar (Yggdrasil)

- [ ] Seccomp / AppArmor  
- [ ] PVC criptografado  
- [ ] Hashing Merkle no Journal  
- [ ] Monitoramento eBPF  

## 5. Infraestrutura (Brokkr/Sindri)

- [ ] RBAC mínimo  
- [ ] OPA Gatekeeper ativo  
- [ ] Multi-party approval (Stamp creation)  

## 6. Heimdall

- [ ] Key rotation mensal  
- [ ] CDN redundante  
- [ ] Hash + assinatura dupla no manifest  
