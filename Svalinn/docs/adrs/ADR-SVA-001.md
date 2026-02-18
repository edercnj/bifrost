---
id: ADR-SVA-001
title: CAs Intermediárias por Região vs CA Única Global
status: Accepted
date: 2026-02-17
author: Eder
---

# ADR-SVA-001: CAs Intermediárias por Região vs CA Única Global

## Contexto

O Svalinn atua como a Autoridade Certificadora Global do Bifrost, emitindo certificados X.509 para identidades de máquina (mTLS) em uma topologia multi-região e multi-stamp.

**Questão Central:** A arquitetura deve utilizar uma **CA Intermediária única e global** para assinar certificados em todas as regiões, ou deve haver **CAs Intermediárias regionais**, cada uma emitida por uma Root CA offline?

### Implicações da Decisão

Impactos considerados:

1. **Conformidade (Data Residency):** Regulamentações como LGPD e BCB exigem que certas operações e dados residam em jurisdições específicas.
2. **Latência de Revogação:** Tempo necessário para propagar a revogação de um certificado comprometido até todos os pontos da rede.
3. **Raio de Comprometimento (Blast Radius):** Se uma CA Intermediária for comprometida, quantos certificados em quantas regiões seriam afetados?
4. **Operacionalidade:** Complexidade de gerenciar múltiplas CAs intermediárias vs. simplicidade de uma única.
5. **Performance:** Latência de assinatura de certificados sob alta concorrência.

---

## Alternativas Consideradas

### Alternativa A: CA Única Global (Rejected)

**Descrição:** Uma única CA Intermediária assina certificados para todos os stamps em todas as regiões.

**Arquitetura:**
```
Root CA (Air-gapped)
    ↓
CA Intermediária Global (Vault)
    ├→ Stamp-BR-01 (São Paulo)
    ├→ Stamp-US-East-01 (Virgínia)
    ├→ Stamp-EU-West-01 (Dublin)
    └→ Stamp-SG-01 (Singapura)
```

**Vantagens:**
- Operação centralizada e simples
- Uma única CRL para validar todos os certificados
- Menor complexidade na rotação de CAs

**Desvantagens:**
- **Blast Radius Crítico:** Comprometimento da CA global afeta 100% da rede
- **Data Residency Violado:** Chave privada de CA única em uma região violaria LGPD/BCB
- **Revogação Lenta:** Uma única CRL cobre todas as regiões; atualização centralizada
- **Licença FIPS:** Impossível ter CA em múltiplas jurisdições simultaneamente

**Decisão:** ❌ REJEITADA — Violaria conformidade regulatória e concentraria risco inaceitável.

---

### Alternativa B: CA por Stamp (Rejected)

**Descrição:** Cada Stamp teria sua própria CA Intermediária, assinada pela Root.

**Arquitetura:**
```
Root CA (Air-gapped)
    ├→ CA-Intermediária-Stamp-BR-01
    ├→ CA-Intermediária-Stamp-US-01
    ├→ CA-Intermediária-Stamp-EU-01
    └→ CA-Intermediária-Stamp-SG-01
```

**Vantagens:**
- Isolamento total por Stamp
- Revogação granular

**Desvantagens:**
- **Operacionalidade Impossível:** N CAs = N Unseal Ceremonies (N=número de Stamps)
- **Overhead Operacional:** Rotações frequentes de CA por stamp
- **Validação Complexa:** Clients precisam conhecer múltiplas trust anchors
- **Escalabilidade Ruim:** A cada novo stamp, nova cerimônia de rotação

**Decisão:** ❌ REJEITADA — Overhead operacional insustentável em escala.

---

### Alternativa C: CA por Região (External, Rejected)

**Descrição:** Usar um provedor externo como Let's Encrypt ou Digicert para emitir CAs regionais.

**Vantagens:**
- Delegação de responsabilidade operacional
- Conformidade automática (Let's Encrypt cuida de FIPS/segurança)

**Desvantagens:**
- **Vendor Lock-in:** Dependência de provedor terceirizado
- **Latência de Assinatura:** I/O externo em caminho crítico
- **Custo:** Múltiplas CAs = múltiplas taxas de licença
- **Controle Perdido:** Não há acesso direto às chaves; rotação não-trivial
- **Compatibilidade:** Requer suporte SPIFFE/SPIRE customizado

**Decisão:** ❌ REJEITADA — Incompatível com visão cloud-agnostic do Bifrost.

---

## Solução Selecionada: CAs Intermediárias por Região

**Decisão:** ✅ ACEITA

Implementar uma hierarquia de confiança com:

1. **Root CA (Air-gapped, Offline):**
   - Uma única chave privada (ECDSA P-384)
   - Mantida em Vault, protegida por Shamir's Secret Sharing (3 de 5 shares)
   - Usado APENAS para assinar CAs Intermediárias (cerimônias planejadas)
   - TTL: 20 anos
   - Localização: Stamp-MGMT (Global Control Plane)

2. **CAs Intermediárias Regionais:**
   - Uma CA por região geográfica (BR, US-East, EU, SG, APAC, etc.)
   - Cada uma assinada pela Root CA
   - TTL: 5 anos (rotação planejada a cada 2-3 anos)
   - Chaves armazenadas no Vault Transit Engine (online, mas com acesso restrito)
   - Exemplo de SPIFFEs:
     ```
     spiffe://bifrost.io/region/sa-east-1/ca-intermediate
     spiffe://bifrost.io/region/us-east-1/ca-intermediate
     spiffe://bifrost.io/region/eu-west-1/ca-intermediate
     ```

3. **Certificados de Dispositivo/Serviço:**
   - Emitidos pelas CAs Intermediárias regionais
   - TTL: Configurável (90 dias, 24h, ou dinâmico conforme política)
   - Contêm atributo de região no SPIFFE ID:
     ```
     spiffe://bifrost.io/region/sa-east-1/merchant/M-123/device/PoA-01
     spiffe://bifrost.io/region/us-east-1/service/huginn
     ```

### Arquitetura Resultante

```
┌──────────────────────────────────────────┐
│  Root CA (Offline, Stamp-MGMT)           │
│  ↓ Signs (Cerimônia Anual)               │
├──────────────────────────────────────────┤
│  CA Intermediária SA-East-1              │ ← Vault (Online)
│  (São Paulo)                             │
│  ├→ Device Certs (M-123/PoA-01)          │
│  ├→ Service Certs (Huginn)               │
│  └→ Validator Certs (Yggdrasil)          │
│                                          │
│  CA Intermediária US-East-1              │ ← Vault (Online)
│  (Virgínia)                              │
│  ├→ Device Certs                         │
│  ├→ Service Certs                        │
│  └→ Validator Certs                      │
│                                          │
│  CA Intermediária EU-West-1              │ ← Vault (Online)
│  (Dublin)                                │
│  └→ ...                                  │
└──────────────────────────────────────────┘
```

---

## Justificativa Técnica

### 1. Conformidade Regulatória

- **LGPD/BCB:** Chaves intermediárias residem na região específica (via Vault em Stamp regional)
- **Data Residency:** Certificados regionais não transitam por jurisdições não-autorizadas
- **Auditoria:** CRL e audit logs regionalizados

### 2. Blast Radius Controlado

- Comprometimento de CA-SA-East-1 afeta **apenas** certificados de merchants brasileiros
- Comprometimento da Root CA (offline) requer acesso físico + quórum Shamir (3/5 operadores)
- Impacto: Isolamento regional reduz raio de comprometimento de 100% → ~10-20% (por região)

### 3. Latência de Revogação

- CRL por região: Cada Distributor publica CRL regional a cada 15 min
- Propagação: Sidecars buscam CRL regional (menor payload, mais rápido)
- SLA: < 15 min de revogação global (vs. 1-2h com CA única)

### 4. Operacionalidade

- **Unseal Ceremony:** Uma cerimônia Shamir por região (não por Stamp)
- **Rotação Planejada:** Cada CA intermediária rotaciona independentemente
- **Escalabilidade:** Novo Stamp/região = associação a CA existente (sem nova cerimônia)

### 5. Performance

- Assinatura: Local ao Stamp (Vault em Stamp-MGMT, mas cache em cada Sidecar)
- Latência P99: < 500ms (vs. > 1s com CA global centralizada)
- Throughput: Escalável horizontalmente por região

---

## Implementação

### Fases

1. **Fase 1 (Imediato):** Publicar Root CA em Vault (Shamir protect)
2. **Fase 2 (Sprint 2):** Gerar e assinar CAs Intermediárias para 3 regiões (BR, US, EU)
3. **Fase 3 (Sprint 3):** Integrar Svalinn Core para emissão regional
4. **Fase 4 (Sprint 4):** Testar rotação planejada (break-glass scenario)

### Configuração

```properties
# application.properties (Svalinn Core)
svalinn.ca.regional-intermediate.br-sa-east.issuer-name=CA-SA-East-1
svalinn.ca.regional-intermediate.us-east.issuer-name=CA-US-East-1
svalinn.ca.regional-intermediate.eu-west.issuer-name=CA-EU-West-1

# Cada região aponta à sua CA intermediária
svalinn.ca.default-region=br-sa-east
svalinn.ca.certificate-ttl-days=90
svalinn.ca.rotation-window-percent=75
```

### Runbook: Rotação Planejada de CA Intermediária Regional

1. **Trigger:** Alert 30 dias antes de expiração de CA-SA-East-1
2. **Geração:** `vault write pki_sa_east_1/intermediate/generate...`
3. **Cross-Signing:** Root CA assina nova intermediária (overlapping)
4. **Distribuição:** Nova CA publicada em ConfigMap/Secret K8s
5. **Validação:** Sidecars detectam e passam a confiar em ambas (old + new)
6. **Cutover:** Após 7 dias, CA antiga é removida (fora do trust bundle)

---

## Riscos e Mitigações

| Risco | Probabilidade | Impacto | Mitigação |
|-------|--------------|--------|-----------|
| Root CA comprometida (físico) | **Baixa** | **Crítico** | Air-gapped, Shamir 3/5, Segurança Física |
| CA Intermediária comprometida (online) | **Média** | **Alto** | Revogação rápida, Monitoramento 24/7 |
| Desincronização de CRLs regionais | **Média** | **Médio** | Redundância, Cache TTL curto |
| Falha em cerimônia Shamir | **Baixa** | **Crítico** | Runbook testado, Ensaios mensais |

---

## Consequências

### Positivas

✅ Conformidade regulatória garantida (LGPD/BCB)
✅ Blast radius controlado por região
✅ Latência de revogação < 15 min global
✅ Escalabilidade horizontal
✅ Operacionalidade sustentável

### Negativas

❌ Complexidade operacional aumenta (3+ CAs para gerenciar)
❌ Trust bundle maior (mais de 1 CA raiz para validar)
❌ Sincronização de rotações em múltiplas regiões

---

## Referências

- ARCHITECTURE-OVERVIEW.md (Seção 4.4: Topologia de Infraestrutura)
- svalinn-core.md (Seção 2.1: Padrão RA)
- LGPD Lei 13.709/2018 (Data Residency, Art. 6º)
- Banco Central: Resolução CMN 4.658/2018 (Infraestrutura de Chaves Públicas)
- ISO/IEC 27001:2022 (A.10.1.2: Certificate Management)
