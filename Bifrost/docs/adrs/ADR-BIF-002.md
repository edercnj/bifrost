# ADR-BIF-002: Edge-First com CSLB no SDK (Muninn)

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Eder
**Deciders:** Equipe de Arquitetura Bifrost, Lideranças Técnicas

---

## Contexto

O Bifrost arquitetura celular (ADR-BIF-001) define que cada Merchant é atribuído a uma **Home Cell** em uma região específica. Entretanto, como o cliente (SDK) descobre o endereço da Home Cell e roteia requisições para ela?

Historicamente, sistemas de pagamento utilizavam **Load Balancers centralizados** (F5, AWS ALB, Envoy) como intermediários entre cliente e servidor. Esses LBs:

1. Introduzem um **Ponto Único de Falha (SPOF):** falha do LB centralizado desconecta todos os clientes
2. Adicionam latência: cliente → LB → Cell (extra hop na primeira milha)
3. Custam operações: hardware dedicado, gerenciamento, scaling
4. Impedem mobilidade: cliente preso ao LB que deve conhecer toda topologia

A decisão fundamental é: **quem decide para qual Cell enviar a transação?**

### Drivers Arquiteturais

- **Eliminar SPOF de LB central:** Cliente deve conhecer múltiplas rotas
- **Reduzir latência na borda:** Cliente conecta diretamente à Cell sem intermediário
- **Escalabilidade massiva:** Eliminar gargalo de LB permite bilhões de requisições simultâneas
- **Resiliência offline:** SDK em modo offline deve conseguir tomar decisões de roteamento
- **Inteligência na borda:** Aplicar lógica de placement (escolher Cell ideal) no cliente, não no servidor

---

## Decisão

O **Bifrost adota Client-Side Load Balancing (CSLB) no SDK Muninn**, onde:

### 1. Topologia Distribuída via Heimdall (Discovery)

O **Heimdall** (descrito em ARCHITECTURE-OVERVIEW.md) publica um **Mapa de Topologia** em JSON assinado:

```json
{
  "meta": {
    "version": "v56",
    "ttl_seconds": 3600,
    "strategy": "sticky_primary"
  },
  "home_cell": {
    "id": "UBC-01",
    "region": "sa-east-1",
    "endpoint": "https://br-south.bifrost.io",
    "weight": 100
  },
  "spare_cells": [
    {
      "id": "UBC-02",
      "region": "sa-east-1",
      "endpoint": "https://br-north.bifrost.io",
      "priority": 1
    }
  ],
  "integrity": {
    "alg": "ES256",
    "kid": "key-br-v1",
    "signature": "MEUCIQ...",
    "issued_at": "2026-02-17T10:00:00Z",
    "expires_at": "2026-02-17T11:00:00Z"
  }
}
```

**Propósito:** Cliente obtém lista de Cells autorizadas, assinada criptograficamente.

### 2. CSLB Algorithm (Router no Muninn SDK)

O **Muninn Router** implementa inteligência de roteamento:

```
┌────────────────────────────────────────┐
│  Transação ISO 8583 chega no SDK      │
│  (Merchant ID = M-001)                 │
└────────────────┬───────────────────────┘
                 │
    ┌────────────▼────────────┐
    │ Load Topology Map       │
    │ (de cache local)        │
    └────────────┬────────────┘
                 │
    ┌────────────▼────────────────────────┐
    │ Select Home Cell (Sticky Primary)    │
    │ Priority: Home > Spare1 > Spare2     │
    └────────────┬───────────────────────┘
                 │
    ┌────────────▼────────────────────────┐
    │ Apply Health Check                   │
    │ (cached, TTL 30s)                   │
    └────────────┬───────────────────────┘
                 │
    ┌────────────▼────────────────────────┐
    │ Failover Logic (if Home unhealthy)   │
    │ Try Spare1 → Spare2 → Panic Mode    │
    └────────────┬───────────────────────┘
                 │
    ┌────────────▼──────────────────────────┐
    │ Add Jitter (0-100ms) for Backoff      │
    │ Prevent Thundering Herd              │
    └────────────┬──────────────────────────┘
                 │
    ┌────────────▼────────────────────────┐
    │ Send to Cell (mTLS authenticated)   │
    │ Attach idempotency_key               │
    └────────────┬───────────────────────┘
                 │
        ┌────────▼────────┐
        │ Esperando Resp  │
        └────────┬────────┘
                 │
    ┌────────────▼──────────────────────────┐
    │ Success: Return Response              │
    │ Store Merkle Proof in Journal         │
    └──────────────────────────────────────┘
```

**Stepwise:**

1. **Validação do Mapa (Integrity):** Verificar assinatura ECDSA P-256 do mapa com Chave Pública embarcada no binário. Se inválida → **Panic Mode**

2. **Seleção de Cell (Sticky Primary):**
   - Sempre tentar `home_cell` primeiro (maximizar cache L1 no servidor)
   - Se Home falhar (timeout ou 5xx) → iterar `spare_cells` em ordem de prioridade
   - Marcar qual Cell foi usado (para logging e telemetria)

3. **Header de Failover:** Se failover para Spare Cell, adicionar:
   ```
   X-Failover-Origin: UBC-01
   X-Failover-Reason: home-timeout
   ```
   Backend usa isso para ativar **Blind Reversal** (verificar estado da transação via Merkle Proof)

4. **Caching de Topologia (TTL-based):**
   - Cache Local (24h): último mapa válido
   - CDN (60s): Heimdall distribuído globalmente
   - Seed Nodes (300s): fallback offline em crise

5. **Jitter & Exponential Backoff:** Em failover massivo (CDN + Seed Nodes caídos):
   - Jitter: `sleep(Random.next(0, 5000))`
   - Backoff: `Delay = min(Base * (2 ^ Attempt), Max) + Jitter`
   - Prevenir **Thundering Herd** (todos os clientes reconectando simultaneamente)

### 3. Key Rotation sem Update (Chain of Trust)

O Heimdall rotaciona chaves de assinatura regularmente. Muninn deve aceitar novas chaves:

1. SDK encontra `kid` (Key ID) desconhecido no mapa → sinaliza error
2. SDK busca nova chave pública em URL conhecida (Key Distribution Center)
3. Verifica assinatura da nova chave com chave antiga (Chain of Trust)
4. Atualiza keyring local com nova chave
5. Valida mapa com nova chave

**Vantagem:** Rotação de chaves sem atualizar App (OTA update no Heimdall)

### 4. Map Refresh Interval (Staleness Tolerance)

| Fonte | TTL | Descrição |
|-------|-----|-----------|
| Local Cache | 24h | Último mapa válido (garante operação offline) |
| CDN Cache | 60s | Cache na borda global (propagação rápida) |
| Seed Node Cache | 300s | Fallback de emergência |

- Se cache expirou: SDK busca no CDN/Seed assincronamente (em background)
- Transações não são bloqueadas esperando refresh
- **Fail-safe:** usar mapa velho se refresh falhar

### 5. Validação de Integridade do Mapa

Muninn valida:

1. **Assinatura Digital (ES256):** hash SHA-256 + ECDSA P-256
2. **Freshness:** `issued_at ≤ now ≤ expires_at`
3. **Semantic Validation:**
   - Múltiplas Cells com mesmo `id`? → Rejeitar
   - Home Cell presente? → Rejeitar se ausente
   - Endpoints são URLs válidas? → Rejeitar se malformado

Se alguma validação falhar → **Panic Mode** (bloquear transações)

### 6. Topologia Map Refresh Triggers

SDK atualiza mapa quando:

1. **Periodic:** A cada 1 hora (background job)
2. **On Error:** Ao receber HTTP 404 do endpoint (Cell não existe) ou 410 (Cell gone)
3. **On Startup:** Primeira inicialização sempre busca mapa fresco (senão usa cache local)
4. **Manual:** Aplicativo pode forçar refresh via API `refreshTopology()`

---

## Consequências

### Positivas

1. **Eliminação de SPOF de Load Balancer**
   - Sem intermediário central: cliente fala direto com Cell
   - LB pode falhar; clientes continuam operando (fallback para Spare Cell)
   - Escala ilimitada: não há gargalo de LB

2. **Latência Reduzida na Primeira Milha**
   - Sem hop extra (cliente → LB → Cell)
   - Conexão direta com Home Cell: P99 reduz ~50ms
   - TTL de mapa curta: mudanças propagam em segundos

3. **Resiliência Nativa no Cliente**
   - SDK conhece topologia → toma decisões de failover localmente
   - Timeout na Home Cell? SDK falha automaticamente para Spare
   - Operação offline possível (usa última topologia em cache)

4. **Inteligência Distribuída de Placement**
   - Cliente escolhe Cell ideal baseado em saúde, latência, localização
   - Backend não precisa fazer roteamento global (apenas processa)
   - Habilita **Sticky Session** (cliente sempre tenta Home Cell primeiro)

5. **Suporte a Rotação de Chaves sem Update**
   - Novas chaves públicas distribuídas via Heimdall
   - Muninn atualiza keyring automaticamente (Chain of Trust)
   - Não requer update de app para rotar chaves criptográficas

6. **Cloud-Agnostic**
   - Topologia em JSON puro, assinado criptograficamente
   - Funciona com qualquer provider de edge (CDN)
   - Fallback via DNS puro (Seed Nodes)

### Negativas

1. **Complexidade no SDK**
   - Muninn Router deve implementar health checks, failover, jitter
   - Código de roteamento deve ser testado rigorosamente
   - Bug no SDK afeta todos os clientes (vs. LB é centralizado, fácil de corrigir)

2. **Stale Topology (Race Condition)**
   - Cliente usa mapa velho; Cell mudou de endereço/saúde
   - HTTP 404/410 dispara refresh, mas pode perder uma transação
   - **Mitigação:** Idempotency Keys garantem Exactly-Once Delivery

3. **Thundering Herd durante Crises**
   - Falha massiva de CDN = milhões de clientes tentando Seed Nodes
   - Jitter obrigatório, mas pode não ser suficiente
   - **Mitigação:** Rate limiting em Seed Nodes, roteamento geográfico (GeoDNS)

4. **Segurança (Confiar no Mapa)**
   - Cliente confia em mapa baixado do Heimdall
   - Se Heimdall é comprometido → todos os clientes são routed para Cell maliciosa
   - **Mitigação:** Assinatura ECDSA + isolamento regional de chaves (chave BR diferente de chave EU)

5. **Cache Map Divergence**
   - Cliente A usa mapa v55; Cliente B usa mapa v56
   - Topologia muda durante transação em voo
   - **Mitigação:** Failover automático cobre maioria dos casos

### Trade-offs Aceitáveis

| Problema | Aceitável? | Por quê |
|----------|-----------|---------|
| Stale topology | ✅ Sim | Idempotency + Failover cobrem 99.9% dos casos |
| Thundering herd | ✅ Sim | Jitter + GeoDNS mitigam; Seed Nodes separados por região |
| Komplexidade SDK | ✅ Sim | Justificada por eliminação de SPOF |
| Key rotation overhead | ✅ Sim | Chain of Trust permite OTA sem app update |

---

## Riscos Residuais

### 1. Compromisso de Heimdall

Se Heimdall é comprometido (DNS hijacking, certificate theft), atacante pode redirecionar clientes para Cell falsa.

**Mitigação:**
- Assinatura ECDSA P-256 obrigatória (non-repudiation)
- Chaves regionais isoladas (compromisso de EU não afeta BR)
- Seed Nodes em infraestrutura separada (fallback confiável)
- Monitoramento de distribuição de mapa (alertas de mudanças anômalas)

### 2. DoS via Map Distribution

Atacante distribui mapa gigante (Billion bytes) para consumir banda do SDK.

**Mitigação:**
- Size limit: máximo 1 MB por mapa (enforced no parser)
- Signature validation ANTES de desserialização (evita billion-byte attack)
- Timeout em download do mapa (3s para CDN, 5s para Seed)

### 3. Poisoned Seed Nodes

Seed Nodes em espelho falso respondendo com mapa malicioso.

**Mitigação:**
- GeoDNS em infraestrutura confiável (ex: Route53, NS1)
- Assinatura ECDSA validada antes de confiar em resposta
- Múltiplos Seed Nodes por região (redundância)
- Health checks regulares em Seed Nodes

### 4. Jitter Insuficiente em Thundering Herd

Mesmo com jitter, possibilidade de sobrecarga em Seed Nodes durante falha global.

**Mitigação:**
- Jitter exponencial: não é apenas linear
- Rate limiting adaptativo no SDK (se Seed responde 503 → aumentar jitter)
- Previsão e pré-aquecimento de Seed Nodes (antes de crise conhecido)

---

## Alternativas Consideradas

### Alternativa 1: Load Balancer Centralizado (Traditional)

**Proposta:** Usar F5, AWS ALB, ou Envoy como LB central global.

**Prós:**
- Simpleza: LB esconde complexidade de topologia
- Decisão centralizada: fácil de monitorar e debugar
- Backward compatible com clientes burros

**Contras:**
- **SPOF crítico:** falha de LB desconecta todos os clientes
- Latência extra na primeira milha (~50ms)
- Custo operacional alto (HW dedicado, scaling manual)
- Escala limitada a throughput do LB (terabit de LB custa $$)
- Não permite failover automático (cliente não sabe alternativas)

**Decisão:** ❌ Rejeitado. Incompatível com requisito de "sem SPOF" e escala global.

### Alternativa 2: DNS-Based Routing (Passivo)

**Proposta:** Cliente resolve MerchantID.bifrost.io → retorna IP da Cell via GeoDNS.

**Prós:**
- Simplicidade: cliente não precisa de lógica de failover
- Padrão industria (amplamente suportado)
- Sem overhead de topologia JSON

**Contras:**
- **TTL de DNS muito longo** (3600s = 1 hora): cliente usa Cell velho após mudança
- Sem health checks no cliente: conecta a Cell morta, aguarda timeout
- Sem suporte a múltiplos destinos (Spare Cells)
- DNS spoofing risk (sem DNSSEC em toda cadeia)
- Não resolve problema de "qual Cell é Home?"

**Decisão:** ❌ Rejeitado. TTL muito longo quebra failover rápido.

### Alternativa 3: Service Mesh Ingress (Envoy Sidecar)

**Proposta:** Cada cliente roda Envoy sidecar que faz roteamento local (Istio-style).

**Prós:**
- Roteamento sofisticado: circuit breaker, retry, weighted routing
- Decoupling: aplicação cliente não precisa saber de topologia
- Observabilidade centralizadora no sidecar

**Contras:**
- **Overhead gigantesco:** cada cliente roda JVM + Envoy + app
- Complexity multiplied: debugging é pesadelo (qual componente falhou?)
- Incompatível com mobile (não há espaço para sidecar)
- Gerenciamento de certificados: cada sidecar precisa de cert mTLS
- Ainda precisa de topologia distribuída (quem alimenta Envoy?)

**Decisão:** ❌ Rejeitado. Overhead inaceitável para mobile e dispositivos de borda.

### Alternativa 4: Gossip Protocol (P2P Topology Discovery)

**Proposta:** SDK descobre Cells perguntando a outros SDKs (P2P gossip).

**Prós:**
- Totalmente descentralizado: sem dependência de servidor
- Resiliente: topologia espalhada via boca-a-boca
- Peer-to-peer natural em redes

**Contras:**
- **Convergência lenta:** gossip leva minutos para propagar mudanças
- Dados envenenados: SDK malicioso propaga topologia falsa
- Privacy concern: SDKs trocam informações (fingerprinting)
- Sem garantia de consistência (eventual consistency demais)

**Decisão:** ❌ Rejeitado. Convergência lenta viola SLA de placements rápidos.

---

## Decisões Relacionadas

Este ADR depende de / habilita:

| ADR | Título | Relação |
|-----|--------|---------|
| ADR-BIF-001 | Arquitetura Celular | Define Home Cell + Spare Cells que Muninn roteia |
| ADR-HEIMDALL-001 | Client-Side Load Balancing | Heimdall implementa Discovery de topologia |
| ADR-HEIMDALL-004 | JSON Assinado via HTTP | Define formato do mapa de topologia |
| ADR-SDK-003 | Zero Trust na Borda | SDK valida mapa via ECDSA (confiança criptográfica) |
| ADR-SDK-007 | Jitter & Backoff | SDK implementa jitter em failover (Thundering Herd) |
| ADR-SDK-008 | Idempotency Key | Garante Exactly-Once Delivery com CSLB |

---

## Validação e Métricas de Sucesso

### Métricas Técnicas

| Métrica | Target | Como Medir |
|---------|--------|-----------|
| Latência P99 (primeiro salto) | < 100ms | Tempo cliente → Cell (excluindo processamento) |
| Taxa de sucesso de failover | ≥ 99.95% | Transações routed com sucesso / total |
| Tempo de propagação de topologia | < 5 min | Mudança em Heimdall → SDK detecta |
| Taxa de erro de CSLB | < 0.1% | Erros por roteamento / total transações |
| Jitter efetivo (Thundering Herd) | < 10% de pico | Max concurrent connections / baseline |

### Validação Funcional

1. ✅ Mapa assinado digitalmente (ES256) é validado no SDK
2. ✅ SDK falha automaticamente para Spare Cell se Home indisponível
3. ✅ Topologia é atualizada via CDN (< 60s propagation)
4. ✅ Jitter previne Thundering Herd (spread over 5 segundos)
5. ✅ SDK funciona offline com cache local (24h de TTL)
6. ✅ Key rotation funciona sem update de app (Chain of Trust)

### Testes Obrigatórios

```java
// CSLB Algorithm Test
@Test
void selectCell_homeHealthy_returnsHome() { }

@Test
void selectCell_homeFails_returnsSpare1() { }

@Test
void selectCell_allCellsFail_returnsPanicMode() { }

// Map Validation Test
@Test
void validateMap_validSignature_acceptsMap() { }

@Test
void validateMap_invalidSignature_panics() { }

@Test
void validateMap_expiredTimestamp_refreshesAutomatically() { }

// Failover Test
@Test
void failover_homeTimeout_triesToSpare() { }

@Test
void failover_blindReversal_sendsProofTSpare() { }

// Jitter Test
@Test
void jitter_multipleclients_spreadsConnections() { }
```

---

## Referências

- **Muninn ARCHITECTURE-OVERVIEW.md** § 4.1: "Arquitetura de Roteamento (Via Heimdall)"
- **Heimdall ARCHITECTURE-OVERVIEW.md** § 4.0-4.2: "Visão Geral do Fluxo de Dados" + "Publicação de Topologia"
- **ADR-BIF-001:** Arquitetura Celular (Home Cell, Spare Cells)
- **ADR-HEIMDALL-001:** Client-Side Load Balancing (policy decision em Heimdall)
- **Heimdall Topology Registry API (protobuf):** Contrato de topologia
- RFC 5280 (X.509 Certificates): mTLS validation
- RFC 6090 (ECDSA): Implementação de assinatura digital
