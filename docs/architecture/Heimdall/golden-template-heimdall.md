# 🦅 Bifrost — Golden Template Heimdall (v1.0)
**Tipo:** Edge-Discovery-Spec (Golden Template)  
**Domínio:** Edge Networking & Client-Side Load Balancing  
**Responsável:** Bifrost Platform Team — Edge & SDK  
**Status:** Draft (Baseado em Huginn v1.0 e CAD Heimdall 2.2.0)**  
**Fontes:** huginn-template.md, heimdall.md

---

## 0. Propósito deste Golden Template

Este documento estabelece o **padrão canônico do Heimdall**, o serviço de *Network Discovery* responsável pela **entrega global dos Topology Maps** usados pelo **Muninn SDK** para roteamento inteligente de clientes entre UBCs.

Serve como:

- Blueprint central para evolução do Heimdall;  
- Referência para integração com Brokkr, Vanir, Muninn e Publisher;  
- Modelo autorizado para governança, segurança e operação de topologia;  
- Base para auditorias de confiabilidade, resiliência e fallback na borda.

Assim como o Huginn define governança do processamento crítico de pagamentos, o Heimdall define governança do **roteamento crítico do cliente**. Cada app no mundo depende dele para descobrir a célula correta.

---

## 1. Sumário Executivo

O **Heimdall** é o *Guardião da Bifrost*: o serviço que **vê toda a topologia**, assina os mapas e distribui pela CDN. Ele garante:

- Descoberta rápida (<10ms via CDN);
- Roteamento sempre atualizado (TTL de segundos);
- Resiliência planetária com fallback via Seed Nodes;
- Segurança forte com **ECDSA P‑256** e verificação no SDK;
- Baixo custo (conteúdo estático em CDN).

Heimdall não participa da transação.  
Ele **não** é um load balancer.  
É um **distribuidor seguro de infraestrutura**, habilitando:

- Client-Side Load Balancing (CSLB);  
- Stickiness por Merchant;  
- Failover controlado entre UBCs.

---

## 2. Glossário Ubíquo

| Termo | Definição |
|------|-----------|
| **Topology Map** | JSON assinado contendo a rota do Merchant (Home Cell + Spares). |
| **Publisher** | Worker que recalcula e assina mapas quando infra muda. |
| **Seed Node** | Servidor DNS/HTTP mínimo usado quando CDN falha. |
| **Keyring** | Conjunto de chaves públicas embarcadas no SDK. |
| **CSLB** | Client-Side Load Balancing, o cliente decide a rota. |
| **Heimdall API** | Interface administrativa para regenerar e depurar mapas. |
| **Muninn SDK** | Cliente inteligente que baixa, valida e cacheia o Topology Map. |
| **UBC** | Unified Business Cell: unidade atômica de computação por Merchant. |

---

## 3. Papel do Heimdall no Ecossistema

### 3.1 Bounded Context

**Edge Networking — Topology Orchestration**

Responsável por:

- Distribuir mapas de rotas para Merchants globalmente;
- Reagir a eventos de infra (Brokkr) e placement (Vanir);
- Garantir assinatura e integridade dos documentos;
- Publicar conteúdo estático de baixa latência na CDN;
- Orquestrar fallback global via Seed Nodes.

### 3.2 Interações principais

- **Brokkr → Heimdall**: eventos `CellUp`/`CellDown`;
- **Vanir → Heimdall**: `HomeAssigned` por Merchant;
- **Vault → Heimdall**: assinatura do mapa;
- **CDN → Clients**: entrega dos Topology Maps;
- **Seed Nodes**: fallback para falha de CDN;
- **Muninn SDK**: leitura, verificação e cache.

---

## 4. Drivers Arquiteturais

1. **Integridade sobre confidencialidade** — o mapa não é secreto, mas deve ser imutável.  
2. **Disponibilidade sobre consistência** — melhor servir mapa antigo do que falhar.  
3. **CDN-first** — mapas são tratados como *conteúdo estático*.  
4. **Autonomia do cliente** — roteamento acontece no SDK.  
5. **Menor latência possível** — distribuição global em microssegundos.  
6. **Blast radius reduzido** — chaves regionais limitam impacto.  
7. **Fallback robusto** — cadeias de fallback garantem cold boot mesmo em falha total da CDN.

---

## 5. Arquitetura Lógica (Golden Template)

### 5.1 Componentes

| Componente | Tipo | Papel |
|-----------|------|-------|
| `heimdall-publisher` | Worker | Assina e publica mapas em S3/CDN. |
| `heimdall-api` | Service | API de controle, rebuild, purge e rotação. |
| `seed-server` | Service | Servidor minimalista para fallback. |
| `MinIO/S3` | Storage | Origem oficial dos mapas. |
| `Vault Transit` | Segurança | Assinatura ECDSA P‑256. |
| `Cloudflare CDN` | Edge | Distribuição estática global. |
| `Muninn SDK` | Cliente | Verifica assinatura e seleciona célula. |

### 5.2 Modelo de Operação

- Toda alteração na topologia dispara **rebuild automático** do mapa;
- Publisher gera JSON, calcula hash e solicita assinatura ao Vault;
- JSON assinado é versionado e enviado ao bucket de origem;
- CDN recebe purge e atualiza conteúdo;
- SDK baixa, valida e cacheia o mapa com fallback em camadas.

---

## 6. Topologia Multi‑UBC

Heimdall não processa transações, mas define o caminho por onde elas começarão.

Regras:

- Merchant sempre inicia na **Home Cell** (Sticky Strategy);  
- Spare Cells são usadas em failover;  
- SDK mantém cache válido por 24h;  
- CDN TTL curto (60s) acelera propagação de mudanças.

---

## 7. Fluxos Essenciais

### 7.1 Publicação de Topologia (Happy Path)

1. Brokkr envia `CellUp`;  
2. Vanir envia `HomeAssigned`;  
3. Publisher recalcula topologia completa;  
4. Assina JSON com ECDSA P‑256;  
5. Publica no MinIO;  
6. Purge no CDN;  
7. CDN distribui globalmente.

### 7.2 Bootstrapping (Cold Boot)

- SDK tenta usar o cache local;  
- Se falhar, consulta CDN;  
- Se CDN falhar, consulta Seed Node;  
- Se Seed Node falhar, entra em Panic Mode.

### 7.3 Rotação de Chaves (Chain of Trust)

- Nova chave é assinada pela chave anterior;  
- SDK valida cadeia antes de aceitar;  
- Permite rotação sem atualizar o app.

---

## 8. Padrões de Deployment

### 8.1 Kubernetes / Helm

Padrões mínimos:

- `heimdall-publisher` com HPA por latência;  
- `heimdall-api` com mTLS, RBAC e OTel;  
- `seed-server` isolado em Namespace dedicado;  
- `PodSecurityContext` nível restricted;  
- Uso obrigatório de `ExternalSecret` para chaves.

### 8.2 Infraestrutura

- Bucket exclusivo: `topology-bucket`;  
- CDN configurado com TTL 60s e `stale-while-revalidate`;  
- Vault Transit para assinatura;  
- Seed Nodes com GeoDNS.

---

## 9. Observabilidade

### Métricas do Publisher

- `topology_generation_seconds`  
- `topology_cdn_purge_latency`  
- `signing_errors_total`  

### Métricas do SDK

- `topology_fetch_latency`  
- `fallback_trigger_count`  

### Logs

Campos mínimos:

- `component=publisher|api|seed`  
- `merchant_id`  
- `cell_id`  
- `region`  
- `signature_kid`  
- `version`  

---

## 10. Contratos

### 10.1 Estrutura do Topology Map

```json
{
  "meta": { "version": "v57", "ttl": 3600, "strategy": "sticky_primary" },
  "home_cell": {
    "id": "UBC-01",
    "endpoint": "https://ubc01.bifrost.io"
  },
  "spare_cells": [
    { "id": "UBC-02", "role": "failover" }
  ],
  "integrity": {
    "alg": "ES256",
    "kid": "key-us-v1",
    "signature": "MEYCIQ..."
  }
}
```

### 10.2 Endpoints

- `GET /topology/{region}/{merchant}.json` (CDN)  
- `GET /topology?merchant=id&hint=geo` (Seed)  
- `POST /publisher/rebuild`  
- `POST /publisher/purge`

---

## 11. Matriz de Dependências

| De | Para | Criticidade | Observação |
|----|------|-------------|------------|
| Heimdall | Brokkr | Alta | Sem eventos, topologia fica velha. |
| Heimdall | Vanir | Alta | Merchants novos ficam sem rota. |
| Heimdall | MinIO | Alta | Origem indisponível trava rebuild. |
| Heimdall | Vault | Crítica | Sem assinatura não publica mapas. |
| Heimdall | CDN | Crítica | Sem distribuição global. |

---

## 12. ADRs Relevantes

- **ADR-HEIMDALL-01** — Client-Side Load Balancing  
- **ADR-HEIMDALL-02** — Integridade > Confidencialidade  
- **ADR-HEIMDALL-03** — Automated Publishing  
- **ADR-HEIMDALL-04** — JSON Assinado via HTTP  
- **ADR-HEIMDALL-05** — Fallback com Seed Nodes  
- **ADR-HEIMDALL-06** — Cache State Machine  
- **ADR-HEIMDALL-09** — Chaves Regionais  
- **ADR-HEIMDALL-10** — Chain of Trust para Rotação de Chaves  

---

## 13. Uso do Template

Este Golden Template define como Heimdall deve operar em qualquer Stamp, região ou ambiente cloud. É base obrigatória para:

- desenhar novas versões (ex.: Heimdall 3.0);  
- validar rotinas de segurança e assinatura;  
- auditar comportamento de CDN/Seed Nodes;  
- construir prompts de IA para análise de topologia;  
- gerar documentação derivada (CAD, ADR, arquitetura).  

Toda evolução do Heimdall deve iniciar pela atualização deste Golden Template.
