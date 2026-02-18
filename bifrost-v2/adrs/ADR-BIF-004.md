# ADR-BIF-004: Yggdrasil Sidecar como Único Ponto de Acesso a Dados

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Equipe de Arquitetura Bifrost
**Deciders:** Equipe de Arquitetura Bifrost, Lideranças Técnicas

---

## Contexto

No Bifrost, a separação entre domínio de negócio e infraestrutura de dados é crítica. A arquitetura celular (ADR-BIF-001) distribui tenants entre múltiplas Cells independentes, cada uma com seu próprio isolamento de falhas e escalabilidade. No entanto, sem uma camada de abstração consistente, as aplicações (Huginn) estariam espalhadas em acesso direto ao banco de dados (YugabyteDB), violando princípios de segurança, verificabilidade e conformidade.

### Drivers Arquiteturais

1. **Zero Trust em Dados:** Toda comunicação de dados deve ser verificável e auditável. Confiar cegamente em replicações de banco de dados não é suficiente para um sistema de pagamentos global.

2. **Topologia Dinâmica:** A localização física dos dados (qual Shard, qual Tablet) muda constantemente. Hardcoding conexões diretas ao banco criaria sistemas frágeis e impossíveis de escalar.

3. **Conformidade Regulatória:** Dados de clientes precisam ficar em regiões específicas (LGPD para Brasil, GDPR para Europa). Um sidecar centralizado permite implementar verificações de residência de dados de forma consistente.

4. **Resiliência e Offline-First:** Quando o banco de dados central (Yggdrasil Global Ledger ou Topology Store) fica indisponível, as operações regionais devem continuar. Isso requer um buffer local (Stand-in Processing) que apenas um sidecar pode gerenciar.

5. **Segurança de Rede (Defense in Depth):** Aplicações em Cells diferentes não devem ter acesso direto umas às outras. Um sidecar como mediador força roteamento controlado e permite isolamento via rede.

6. **Merkle Verification:** A integridade dos dados é garantida por provas criptográficas. Um Light Client (Sidecar) deve validar essas provas antes de entregar dados à aplicação.

---

## Decisão

O **Bifrost adota o Yggdrasil Sidecar como único ponto de acesso a dados** para todas as aplicações em execução. Especificamente:

### 1. Injeção Automática de Sidecar

Cada Pod (Cell) que roda uma aplicação (ex: Huginn) recebe automaticamente um container Sidecar injected pelo Brokkr:

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: huginn-cell-001
spec:
  template:
    spec:
      containers:
      - name: huginn
        image: bifrost/huginn:v1.0.0
        env:
        - name: YGGDRASIL_SIDECAR_ADDR
          value: "localhost:50051"  # gRPC loopback

      - name: yggdrasil-sidecar     # Injected by Brokkr
        image: bifrost/yggdrasil-sidecar:v3.0.0
        ports:
        - containerPort: 50051       # gRPC server
        resources:
          requests:
            memory: "256Mi"
            cpu: "250m"
          limits:
            memory: "512Mi"
            cpu: "500m"
```

**Regra de Ouro:** Nenhuma aplicação no Bifrost deve chamar `DriverManager.getConnection()` diretamente ao banco. Todos os acessos fluem através do Sidecar via gRPC.

### 2. Responsabilidades do Sidecar

O Sidecar fornece uma camada unificada com as seguintes responsabilidades:

#### 2.1 Smart Routing (Tablet-Aware)

- **Descoberta Dinâmica:** Consulta o Topology Service para saber em qual Shard (YugabyteDB Tablet) os dados residem.
- **Otimização de Rota:** Roteia queries direto para o Tablet Leader, evitando hops internos no cluster.
- **Resiliência:** Se um Tablet fica indisponível, tenta failover para Tablet seguinte na lista, sem interromper a aplicação.

```
[Huginn] --gRPC--> [Sidecar]
                     |
                     +-- (1) Lookup Topology: "Merchant X está no Shard A"
                     |
                     +-- (2) Route Query direto ao Shard A (TCP 5433)
                     |
                     +-- (3) Return resultado
                     |
                   [YugabyteDB]
```

#### 2.2 Caching em Camadas (L1/L2)

- **L1 (Caffeine):** Cache em memória no pod, TTL 5 minutos. Latência < 1ms.
- **L2 (DragonflyDB):** Cache distribuído regional, TTL 1 hora. Latência < 5ms. Persiste reboot do pod.
- **Eviction Inteligente:** Remove dados baseado em padrões de acesso, protegendo a memória.

**Impacto:** Reduz carga no banco de dados central em 90% para dados quentes (Merchants, Terminais, Regras).

#### 2.3 Merkle Verification (Trustless Data)

- **Validação de Integridade:** Toda topologia e dados críticos incluem uma Merkle Proof assinada.
- **Detecção de Tampering:** Se a prova não valida contra o Global Root Hash, o Sidecar entra em Panic Mode.
- **Panic Mode Behavior:**
  - Recusa usar o novo mapa até que uma nova prova válida seja apresentada.
  - Continua operando com o último mapa confiável (fail-safe).
  - Gera alertas para que a operação investigue.

```java
// Exemplo: Verificação de Topologia no Sidecar
if (!merkleVerifier.verify(topologyData, proof, trustedRootHash)) {
    logger.error("INTEGRITY_VIOLATION: Topology proof failed. Entering Panic Mode.");
    metrics.incrementCounter("sidecar.integrity.failures");
    return lastTrustedTopology;  // Fallback controlado
}
```

#### 2.4 Stand-in Processing (SiP) — Modo Offline

Quando o banco de dados (especialmente Global Ledger ou Topology Service) fica indisponível:

- **Buffer Local (WAL):** Transações são escutadas em disco local (Write-Ahead Log).
- **Operação Continua:** Huginn segue processando sem interrupção.
- **Sincronização Posterior:** Quando conectividade é restaurada, blocos são enviados ao Ledger.
- **Validação:** Novos blocos são aceitos apenas se a cadeia de hashes for válida.

**Impacto:** Permite que uma Cell continue operando **30 minutos** sem acesso ao Global Ledger.

#### 2.5 Circuit Breaker

- **Detecção de Falhas:** Se latência ao banco > SLA (50ms), o Sidecar alerta o Huginn.
- **Graceful Degradation:** Pode servir dados ligeiramente "stale" (cache de 1 hora) para manter SLA.
- **Automatic Recovery:** Monitora health e retorna ao modo normal quando conectividade se recupera.

### 3. Protocolos e Contratos

#### 3.1 Comunicação: gRPC + HTTP/2

```protobuf
service DataAccessGateway {
  rpc ExecuteQuery(QueryRequest) returns (QueryResponse);
  rpc ExecuteTransaction(TransactionRequest) returns (TransactionResponse);
  rpc GetTopology(TopologyRequest) returns (TopologyResponse);
  rpc HealthCheck(HealthRequest) returns (HealthResponse);
}

message QueryRequest {
  string tenant_id = 1;
  string sql = 2;
  repeated bytes parameters = 3;
}

message QueryResponse {
  repeated bytes rows = 1;
  int64 row_count = 2;
  string topology_epoch = 3;  // Verificabilidade
}
```

**Benefícios:**
- **Multiplicação de Conexões:** Uma conexão gRPC (HTTP/2) do Pod para Sidecar suporta múltiplas streams.
- **Zero Serialização:** Dados viajam em Protobuf (binário), não em strings JSON.
- **Timeouts Explícitos:** Cada RPC pode ter seu próprio deadline.

#### 3.2 Configuração via Environment Variables

```bash
# Pod de Huginn recebe automaticamente:
YGGDRASIL_SIDECAR_ADDR=localhost:50051
YGGDRASIL_CACHE_L1_TTL_SECONDS=300
YGGDRASIL_CACHE_L2_ENDPOINT=dragonfly.default:6379
YGGDRASIL_TOPOLOGY_REFRESH_INTERVAL_SECONDS=30
YGGDRASIL_PANIC_MODE_ENABLED=true
YGGDRASIL_MERKLE_VERIFY_CRITICAL_KEYS=true
```

### 4. Consequências para Cells e Stamps

#### 4.1 Execução em Cells Regionais

- **Cell-Local Sidecar:** Cada Cell hospeda seu próprio Sidecar (co-located no Pod).
- **Regional YugabyteDB:** Acesso a dados regionais passa pelo Sidecar regional.
- **Global Topology Service:** Consultas a dados globais (Topology) vão para Topology Service via gRPC.

```
┌───────────────────────────────────────┐
│ Cell (Namespace bifrost-cell-01)      │
│                                       │
│ ┌─────────────┐     ┌──────────────┐ │
│ │  Huginn     │────▶│  Sidecar     │ │
│ │ (App)       │     │ (L1+L2 cache)│ │
│ └─────────────┘     └──────────────┘ │
│                            │          │
└───────────────────────────┼──────────┘
                             │
                             ├──▶ Regional YugabyteDB (Shard)
                             │
                             └──▶ Global Topology Service
```

#### 4.2 Data Residency (LGPD/GDPR)

- O Sidecar valida se o tenant está autorizado a acessar aquele Shard.
- Se um merchant BR tentar acessar dados de outro merchant em outro país (sem autorização), o Sidecar bloqueia.
- **Implementação:** Via verificação de Token de Identidade (mTLS) + políticas de escopo por tenant.

---

## Consequências

### Positivas

1. **Zero Trust em Dados (Compliant)**
   - Toda leitura é verificável via Merkle Proof contra um Global Root Hash confiável.
   - Impossível aceitar dados "fake" sem perceber (detecção automática em Panic Mode).
   - **Impacto:** Reduz risco de ataques man-in-the-middle, violações de conformidade.

2. **Escalabilidade Transparente**
   - Aplicação não precisa conhecer topologia física. O Sidecar cuida de smart routing.
   - Quando um novo Stamp é provisionado, Topology Service é atualizado automaticamente.
   - Aplicação continua funcionando sem mudanças de código.
   - **Impacto:** Onboarding de novo Stamp < 5 minutos.

3. **Resiliência Regional (Offline-First)**
   - Mesmo se Global Ledger falha, Cells regionais continuam operando com SiP.
   - Até 30 minutos de operação sem conectividade global.
   - **Impacto:** SLA de 99.95% atingível mesmo com falhas frequentes no Control Plane.

4. **Conformidade Automática (LGPD/GDPR)**
   - Data residency é enforcement no nível de infraestrutura (Sidecar), não em código.
   - Não há risco de acesso cross-regional não autorizado.
   - **Impacto:** Auditorias e compliance reports simplificadas.

5. **Observabilidade Centralizada**
   - Todos os acessos a dados passam pelo Sidecar, que pode coletar telemetria completa.
   - Rastreamento de quem acessou qual dado, quando, de qual Cell.
   - Integração nativa com OpenTelemetry (Traces, Metrics, Logs).
   - **Impacto:** Investigação de incidentes muito mais rápida.

6. **Isolamento de Falhas (Blast Radius)**
   - Um bug na aplicação que leva a queries ruins afeta apenas aquele Pod.
   - O Sidecar pode rate-limit ou rejeitar queries anômalas.
   - Não há risco de query lenta no Pod A afetando Pod B.
   - **Impacto:** Isolamento de falhas ao nível esperado pela arquitetura celular.

### Negativas

1. **Latência Adicional (Overhead)**
   - Comunicação intra-pod adiciona ~5ms mesmo com gRPC otimizado.
   - Para queries muito críticas (< 1ms), isso pode ser perceptível.
   - **Mitigação:** Cache L1 reduz latência a < 1ms para 90% das leituras. SLA de 50ms para queries não-cacheadas é aceitável.

2. **Consumo de Recursos (Sidecar Pod)**
   - Cada Pod precisa de 256-512 MB de memória (L1 cache) + CPU 250m.
   - 100 Cells × 512MB = 51GB apenas em Sidecars.
   - **Mitigação:** Compilação nativa (GraalVM) reduz footprint. Shared L2 cache (Dragonfly) reutiliza dados entre Sidecars.

3. **Complexidade Operacional**
   - Sidecar é novo componente a monitorar, operar, fazer upgrade.
   - Bugs no Sidecar afetam **toda** a comunicação com dados (SPOF).
   - **Mitigação:** Testes rigorosos, health checks, failover automático para modo SiP.

4. **Curva de Aprendizado**
   - Developers acostumados com SQL direto precisam aprender gRPC + Sidecar API.
   - Debugging de problemas de rede é mais complexo (não é `SELECT` direto).
   - **Mitigação:** SDKs de cliente abstraem gRPC. Documentação clara com exemplos.

5. **Performance para Bulk Operations**
   - Transferência de dados grande (export de 1M linhas) é mais lenta via gRPC + cache.
   - **Mitigação:** Batch API permite múltiplas rows em um único RPC. Streaming gRPC para grandes volumes.

### Riscos Residuais

1. **Sidecar Crash = Data Access Loss**
   - Se o Sidecar processa e crasheia antes de enviar resposta, a aplicação não sabe se a transação foi persistida.
   - **Mitigação:** SiP (WAL local) garante que nenhuma transação se perde. Idempotência obrigatória para operações críticas (Deduplication Key).

2. **Cache Poisoning (Segurança)**
   - Se L2 (Dragonfly) é comprometido, dados fake poderiam ser retornados.
   - **Mitigação:** Merkle Verification valida todos os dados críticos. Dados venenosos são detectados no Panic Mode.

3. **Topology Service Indisponível (Cascata)**
   - Se Topology Service falha e todos os Sidecars tentam reconectar, cria storm.
   - **Mitigação:** Topology Service é altamente disponível (3+ réplicas). Backoff exponencial com jitter no Sidecar reduz cascata.

4. **Degradação Silenciosa (SiP Mode Indefinido)**
   - Se SiP buffer cresce indefinidamente (dados acumulam), pode ficar sem espaço em disco.
   - **Mitigação:** Limite de buffer (ex: 100k transações ou 1GB). Alertas quando buffer > 50%. Limpeza automática após N horas.

---

## Alternativas Consideradas

### Alternativa 1: Acesso Direto ao Banco (No Sidecar)

**Proposta:** Cada aplicação conecta direto ao YugabyteDB via JDBC/PostgreSQL driver. Topologia é descoberta via DNS ou Kubernetes Service.

**Prós:**
- Simplicidade: não há proxy, latência mínima (apenas I/O de rede).
- Escalabilidade: cada aplicação gerencia sua própria connection pool.
- Família SQL: drivers nativos, ferramentas conhecidas (DataGrip, etc).

**Contras:**
- **Zero Trust Quebrado:** Sem Merkle Verification, impossível validar integridade dos dados.
- **Topologia Hardcoded:** Mudança de shard exige redeploy da aplicação.
- **Data Residency Complexa:** Lógica de conformidade espalhada em múltiplas aplicações.
- **SiP Impossível:** Sem buffer centralizado, operação offline é impossível.
- **Conformidade LGPD Violada:** Risco de acesso cross-regional acidental.
- **Rejected:** Inviável para requisitos de segurança e conformidade do Bifrost.

### Alternativa 2: SDK Compartilhado (Library Pattern)

**Proposta:** Distribuir uma biblioteca Java (`bifrost-data-sdk`) que cada aplicação importa. SDK cuida de smart routing, cache, Merkle verification. Sem sidecar separado.

**Prós:**
- Sem overhead de container adicional (poupança de 256MB × 100 Cells = 25GB).
- Latência potencialmente menor (cache in-process, sem I/O de gRPC).
- Mais flexível (SDK pode ser customizado por aplicação).

**Contras:**
- **Isolamento Quebrado:** Cada aplicação tem seu próprio cache L1, duplicando dados. 100 Cells × 512MB = 51GB de todo jeito.
- **Gerenciamento de Versão:** Atualizar SDK requer redeploy de **todas** as aplicações. Uma versão compatível com bug é impossível (breaking changes).
- **Vulnerabilidades de Segurança:** Bug em um Sidecar = 1 fix, 1 deploy. Bug em SDK = 100+ redeploys coordenados.
- **Testing Complexo:** Cada combinação de versão (App A v1 + SDK v2) precisa ser testada.
- **Rejeitado:** Complexidade operacional inaceitável em escala.

### Alternativa 3: Serviço Compartilhado (Microservice Pattern)

**Proposta:** Um serviço Yggdrasil Data Access centralizado (3+ replicas) que serve **todas** as aplicações de uma Cell via HTTP/REST.

**Prós:**
- Gerenciamento centralizado de uma única cópia do serviço.
- Fácil de monitorar e fazer upgrade.
- Cache compartilhado entre múltiplas aplicações.

**Contras:**
- **Latência Adicional:** Acesso remoto via HTTP é mais lento que gRPC loopback.
- **SPOF em Serviço:** Se serviço centralizado falha, **todas** as aplicações perdem acesso.
- **Estrangulamento de Recurso:** 100 aplicações · 100 requests/s = 10k requests/s em **um** serviço. Fácil de saturar.
- **Network Hops:** 100 Pod → Serviço → Banco = 2 network hops (intra-Pod é loopback, mais rápido).
- **Rejeitado:** Latência e resiliência inadequadas.

---

## Decisões Relacionadas

Este ADR habilita (depende de) as seguintes decisões:

| ADR | Título | Impacto Neste ADR |
|-----|--------|-------------------|
| ADR-BIF-001 | Arquitetura Celular | Sidecar executa isolamento de Cells |
| ADR-BIF-003 | Everything on Kubernetes | Sidecar injection via Mutating Webhook |
| ADR-DATA-001 | Yggdrasil Ledger + Merkle Trees | Sidecar valida provas contra Global Root |
| ADR-DATA-004 | Stand-in Processing (SiP) | Sidecar gerencia WAL local |
| ADR-DATA-020 | Tiered Caching (L1/L2) | Implementação no Sidecar |
| ADR-OPS-002 | Brokkr Operator | Injeção automática de Sidecar |

---

## Validação e Métricas de Sucesso

### Métricas Técnicas

- **Latência P99:** Query cacheada < 1ms (L1), uncacheada < 50ms (L3).
- **Hit Rate de Cache:** L1 ≥ 70%, L2 ≥ 90%.
- **Integridade de Dados:** 0 falhas de Merkle Verification em produção por mês.
- **SiP Buffer:** Nunca > 1% de capacidade. Sync lag < 30 segundos.
- **Availability:** Sidecar uptime ≥ 99.95% (alinhado com SLA de Cell).

### Validação Arquitetural

1. ✅ **Acesso Único:** Nenhuma aplicação conecta direto ao YugabyteDB. Todas via Sidecar.
2. ✅ **Merkle Verification:** 100% dos dados críticos validados antes de servir à aplicação.
3. ✅ **Data Residency:** Aplicação não consegue violar restrições de região (enforcement no Sidecar).
4. ✅ **Offline Resiliência:** Cell continua operando sem Global Ledger por ≥ 30 minutos.
5. ✅ **Escalabilidade Transparente:** Novo Shard pode ser adicionado sem mudança na aplicação.

### Observabilidade

- **Traces:** Cada gRPC call traceia origem (tenant, Cell, App), destino (Shard), resultado.
- **Métricas:** Contadores de cache hits/misses, latência histogramas, integridade checks.
- **Logs:** Todos os acessos a dados (query, parametros, resultado, latência) em estrutura JSON.

---

## Referências

- **Yggdrasil ARCHITECTURE-OVERVIEW.md** — Visão geral de Ledger, World State, Sidecar.
- **yggdrasil-sidecar.md** — Implementação técnica detalhada do Sidecar (Routing, Cache, Merkle Verifier, SiP).
- **yggdrasil-cache.md** — Estratégia de Caching L1 (Caffeine) e L2 (Dragonfly).
- **yggdrasil-topology.md** — Topology Service como Trust Anchor Distribution e Discovery.
- **ADR-BIF-001** — Arquitetura Celular (Cells como unidades de isolamento).
- **ADR-BIF-003** — Everything on Kubernetes (Deployment, Sidecar Injection).
- **Bifrost Chain Consensus** — Visão de Merkle Trees, Micro-Blocks, Verifiable State.
