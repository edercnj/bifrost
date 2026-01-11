---
id: heimdall-threat-model
title: Heimdall Threat Model – Security Analysis
version: 1.0.0
generated_at: 2026-01-11
status: Complete
---

# 🛡️ Heimdall Threat Model

**Escopo:** Heimdall Discovery Service  
**Metodologia:** STRIDE + MITRE ATT&CK + PCI-DSS

---

## 1. Visão Geral do Componente

O **Heimdall** é o serviço de descoberta de topologia da plataforma Bifrost, responsável por:

- Publicar mapas de topologia (JSON assinados) para os SDKs Muninn
- Gerenciar Seed Servers para bootstrapping
- Distribuir mapas via CDN (MinIO Global + Cloudflare)

### 1.1 Superfície de Ataque

| Superfície         | Exposição               | Criticidade |
| :----------------- | :---------------------- | :---------- |
| **CDN Endpoint**   | Público (Internet)      | Alta        |
| **MinIO Origin**   | Privado (Stamp-MGMT)    | Crítica     |
| **Seed Servers**   | Público (Bootstrap)     | Alta        |
| **gRPC Admin API** | Privado (Control Plane) | Alta        |

---

## 2. Análise STRIDE

### 2.1 S — Spoofing (Falsificação de Identidade)

| Vetor                   | Probabilidade | Impacto | Controle            |
| :---------------------- | :------------ | :------ | :------------------ |
| Mapa de topologia falso | Média         | Crítico | Assinatura ECDSA    |
| Seed Server falso       | Baixa         | Crítico | Certificate Pinning |
| Hijacking de CDN        | Baixa         | Alto    | CAA + DNSSEC        |

### 2.2 T — Tampering (Manipulação)

| Vetor                     | Probabilidade | Impacto | Controle            |
| :------------------------ | :------------ | :------ | :------------------ |
| Alteração de mapas na CDN | Baixa         | Crítico | Assinatura + Hash   |
| Poisoning de cache CDN    | Média         | Alto    | Cache-Control + TTL |
| Modificação de metadados  | Baixa         | Médio   | Imutabilidade MinIO |

### 2.3 R — Repudiation (Negação de Autoria)

| Vetor                   | Probabilidade | Impacto | Controle              |
| :---------------------- | :------------ | :------ | :-------------------- |
| Publicação sem trilha   | Média         | Médio   | Audit Log (Yggdrasil) |
| Admin sem identificação | Baixa         | Médio   | mTLS + SPIFFE ID      |

### 2.4 I — Information Disclosure

| Vetor                          | Probabilidade | Impacto | Controle                     |
| :----------------------------- | :------------ | :------ | :--------------------------- |
| Exposição de topologia interna | Média         | Médio   | Mapas públicos são genéricos |
| Leaking de Merchant IDs        | Baixa         | Baixo   | IDs opacos (UUID)            |

### 2.5 D — Denial of Service

| Vetor              | Probabilidade | Impacto | Controle              |
| :----------------- | :------------ | :------ | :-------------------- |
| DDoS na CDN        | Alta          | Médio   | Cloudflare/AWS Shield |
| Flood no Publisher | Média         | Alto    | Rate Limiting         |
| Thundering Herd    | Média         | Alto    | Jitter + Backoff      |

### 2.6 E — Elevation of Privilege

| Vetor                      | Probabilidade | Impacto | Controle    |
| :------------------------- | :------------ | :------ | :---------- |
| Acesso ao MinIO Global     | Baixa         | Crítico | RBAC + mTLS |
| Manipulação de Signing Key | Muito Baixa   | Crítico | HSM/Vault   |

---

## 3. Controles de Segurança

### 3.1 Controles Existentes

| Controle                | Implementação         | Status   |
| :---------------------- | :-------------------- | :------- |
| **Assinatura de Mapas** | ECDSA P-256 (Svalinn) | ✅ Ativo |
| **mTLS Interno**        | SPIFFE/SPIRE          | ✅ Ativo |
| **CDN Protection**      | Cloudflare WAF        | ✅ Ativo |
| **Cache TTL**           | 5 minutos             | ✅ Ativo |
| **Certificate Pinning** | SDK Muninn            | ✅ Ativo |

### 3.2 Controles Recomendados

| Controle                          | Prioridade | Justificativa                      |
| :-------------------------------- | :--------- | :--------------------------------- |
| **TUF Metadata**                  | Média      | Framework de atualização segura    |
| **Rotação Mensal de Signing Key** | Alta       | Reduz janela de comprometimento    |
| **DNSSEC**                        | Alta       | Previne DNS Spoofing               |
| **SRI (Subresource Integrity)**   | Média      | Validação adicional de integridade |

---

## 4. Cenários de Ataque

### 4.1 Attack Tree: Redirecionar Tráfego

```
[Objetivo: Redirecionar SDK para Cell Maliciosa]
                    |
    ----------------------------------------
    |                                      |
[Comprometer CDN]              [Comprometer Signing Key]
    |                                      |
[Cache Poisoning]                   [Vault Breach]
    |                                      |
[Mapas Falsos]                     [Mapas Assinados Falsos]
```

### 4.2 Mitigações

1. **Defense in Depth:** Assinatura + Hash + TTL curto
2. **Fail Closed:** SDK rejeita mapas sem assinatura válida
3. **Fallback:** Seed Servers alternativos com pinning

---

## 5. Compliance

### 5.1 PCI-DSS Relevante

| Requisito               | Aplicabilidade          | Status               |
| :---------------------- | :---------------------- | :------------------- |
| 6.5.1 - Injection       | Baixa (dados estáticos) | N/A                  |
| 6.5.3 - Insecure Crypto | Alta                    | ✅ ECDSA P-256       |
| 10.1 - Audit Trail      | Alta                    | ✅ Logs em Yggdrasil |

---

## 6. Referências

- [Heimdall.md](../Heimdall.md)
- [Bifrost_Threat_Model.md](../../Bifrost/docs/security/Bifrost_Threat_Model.md)
- [Svalinn.md](../../Svalinn/docs/Svalinn.md)
