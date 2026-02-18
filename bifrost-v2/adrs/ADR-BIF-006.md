# ADR-BIF-006: Stand-in Processing (SiP) como Modo de Sobrevivência — Semântica Única

**Status:** Proposed
**Data:** 2026-02-17
**Autor:** Equipe de Arquitetura Bifrost
**Deciders:** Equipe de Arquitetura Bifrost, Lideranças Técnicas

---

## Contexto

O conceito de **Stand-in Processing (SiP)** — processamento de transações quando componentes críticos estão indisponíveis — é fundamental para a resiliência do Bifrost. Porém, o termo **SiP é usado com 3 significados diferentes** em partes distintas do ecosistema:

### Conflito Identificado

#### 1. **SiP-Edge** (Muninn SDK — Offline Mode)
**Documentação:** Muninn/docs/ARCHITECTURE-OVERVIEW.md, Seção 5.2

Quando o Muninn perde conectividade com a Home Cell:
- Ativa modo offline (Store & Forward)
- Bufferiza transações em SQLite local encriptado
- Reenvía ao backend quando conectividade é restaurada
- **Escopo:** Dispositivo → Backend (camada de transporte)

#### 2. **SiP-Sidecar** (Yggdrasil Sidecar — Ledger Unavailable)
**Documentação:** Yggdrasil/docs/ARCHITECTURE-OVERVIEW.md, Seção 5.1

Quando o Yggdrasil Sidecar perde conectividade com o Global Ledger (immuDB):
- Ativa modo SiP, persistindo eventos em disco local (WAL)
- Huginn continua processando transações normalmente
- Blocos são sincronizados com Ledger quando conectividade é restaurada
- **Escopo:** Cell → Global Ledger (camada de consistência)

#### 3. **SiP-Cell** (Bifrost Cell — DB Regional Unavailable)
**Documentação:** Bifrost/docs/ARCHITECTURE-OVERVIEW.md, Seção 5.2

Quando o Yggdrasil Sidecar perde conectividade com o YugabyteDB regional:
- Ativa modo SiP, bufferizando eventos em PVC local criptografado
- Responde ao SDK conforme política (aprovar/recusar conservadoramente)
- Drena buffer local quando DB retorna
- **Escopo:** Cell → Regional Data Plane (camada de dados)

### O Problema

- **Ambiguidade Terminológica:** Quando um arquiteto menciona "SiP", não fica claro qual nível está sendo discutido
- **Documentação Desincronizada:** Cada componente define SiP de forma diferente, sem referência cruzada
- **Implementação Incerta:** Desenvolvedor que implementa Sidecar não sabe se SiP é "salvar tudo em disco" ou "rejeitar tudo até voltar online"
- **Testing Ambíguo:** Testes de SiP podem estar validando a camada errada sem perceber
- **Operação Confusa:** SRE não sabe se ativar SiP no Sidecar afeta apenas o Ledger ou também o DB regional

---

## Decisão

O Bifrost adota **3 níveis explícitos de Stand-in Processing (SiP)**, cada um com semântica clara, gatilhos distintos e estratégias de reconciliação diferenciadas.

### Modelo Unificado de SiP em 3 Camadas

```
┌────────────────────────────────────────────────────────┐
│  Device (Muninn)                                       │
│                                                        │
│  ┌──────────────────────────────────────────────────┐ │
│  │ SiP-Edge: Device ↔ Home Cell (Transport Layer)   │ │
│  │ - Trigger: Network unavailable (3G/WiFi lost)    │ │
│  │ - Storage: SQLite local (encrypted)              │ │
│  │ - Duration: Hours/Days                           │ │
│  │ - Reconciliation: Replay all cached txns         │ │
│  └──────────────────────────────────────────────────┘ │
└────────────────────────────────────────────────────────┘
                            ↓
┌────────────────────────────────────────────────────────┐
│  Yggdrasil Sidecar (Cell-scoped)                       │
│                                                        │
│  ┌──────────────────────────────────────────────────┐ │
│  │ SiP-Sidecar: Cell ↔ Global Ledger (Consensus)   │ │
│  │ - Trigger: Ledger (immuDB) unavailable          │ │
│  │ - Storage: WAL on PVC (Write-Ahead Log)          │ │
│  │ - Duration: Minutes/Hours                       │ │
│  │ - Reconciliation: Replay WAL blocks to Ledger    │ │
│  └──────────────────────────────────────────────────┘ │
│                                                        │
│  ┌──────────────────────────────────────────────────┐ │
│  │ SiP-Cell: Cell ↔ Regional DB (Data Plane)        │ │
│  │ - Trigger: YugabyteDB regional unavailable       │ │
│  │ - Storage: PVC local (encrypted queue)           │ │
│  │ - Duration: Seconds/Minutes                     │ │
│  │ - Reconciliation: Drain queue when DB returns    │ │
│  └──────────────────────────────────────────────────┘ │
└────────────────────────────────────────────────────────┘
```

---

### SiP-Edge: Modo Offline do Dispositivo

**Nível:** Edge (Muninn SDK)
**Domínio:** Device-to-Backend transport

#### Trigger Condition

- Dispositivo perde conectividade com todos os Cell endpoints (home + spares)
- Network timeout (3G/4G indisponível, WiFi desconectado, ou falha de DNS)
- Tentativas de conexão esgotadas (max retries com exponential backoff)

#### Modo de Operação

| Aspecto | Comportamento |
|---------|----------------|
| **Storage** | SQLite encriptado local (app-scoped) — máx 1000 transações buffer |
| **Decision** | Aprova transações conservadoramente (local rules) — sem consulta ao backend |
| **Buffer** | Lê última configuração merchantcacheada; aplica regras offline (ex: limite de valor) |
| **Response** | Stamps response localmente + assina com dispositivo ID |
| **Merkle Proof** | Se backend estava online, armazena Proof para later; caso contrário, computa localmente |

#### Máxima Duração

- **Recomendado:** Até 48 horas (política configurável por merchant)
- **Hard Limit:** Clearsa buffer automaticamente após 7 dias (compliance)

#### Reconciliação

1. Dispositivo detecta connectividade restaurada (DNS resolve, TCP handshake sucede)
2. Envia todas transações em buffer ao backend com **`offline_mode=true`** header
3. Backend:
   - Valida cada transação (possivelmente rejeitando algumas que não cabem mais)
   - Retorna lista de aceitas/rejeitadas
   - Persiste em ledger com tag `source=sip_edge` para auditoria
4. Dispositivo:
   - Remove das buffer todas as transações confirmadas
   - Preserva rejeitadas para retry manual (user-initiated)
   - Limpa Merkle Proofs antigos

#### Escalation Path

- **Threshold:** Se buffer atinge 100 transações em SiP-Edge, alerta ao lojista
- **Hard Failure:** Se Reconciliation falha após 3 tentativas, marcar transações como **"Pending Confirmation"** — lojista deve verificar com banco

---

### SiP-Sidecar: Modo Buffer do Sidecar (Global Ledger Unavailable)

**Nível:** Cell (Yggdrasil Sidecar)
**Domínio:** Cell-to-Global-Ledger consistency (PoA consensus)

#### Trigger Condition

- Global Ledger (immuDB no Stamp‑MGMT) responde com timeout (> 10s)
- Sidecar falha em PublishBlock() por connection refused
- Ledger retorna 503 Service Unavailable persistentemente
- Quórum de Ledger replicas não alcançável (replication lag > 30s)

#### Modo de Operação

| Aspecto | Comportamento |
|---------|----------------|
| **Storage** | WAL (Write-Ahead Log) em PVC local — máx 10GB buffer |
| **Decision** | Huginn continua processando txns **normalmente** (sem degradação) |
| **Cache L1** | Sidecar atualiza cache L1 (RAM) imediatamente após receber tx de Huginn |
| **Block Sealing** | Sidecar acumula transações em MemPool; sela blocos localmente (não assina sem Ledger) |
| **Response to Huginn** | ACK imediatamente (não espera Ledger), com `ledger_status=buffered` tag |
| **World State** | Sidecar **NÃO** busca queries no Ledger; usa cache L2 (Dragonfly) se disponível |

#### Máxima Duração

- **Recomendado:** Até 30 minutos (além disso, circuit breaker para modo read-only)
- **Hard Limit:** 1 hora — cell muda para read-only mode (queries only, sem novas txns)

#### Reconciliação

1. Sidecar detecta Ledger online novamente (3 handshakes sucessivos)
2. Transição para "Syncing" — para aceitar novas transações Huginn (backpressure)
3. Lê WAL sequencialmente; para cada batch:
   - Reconstrói Merkle Tree (offline)
   - Envia PublishBlock() ao Ledger
   - Ledger valida cadeia de hashes; se válido, appenda
   - Se inválido, para e escalates para operador (corruption)
4. Após WAL completamente sincronizado:
   - Verifica se Global Ledger root hash coincide com Sidecar local root hash
   - Se sim, transição para "Online" (normal operation)
   - Se não, ativa **"Merkle Mismatch Alarm"** — modo somente-leitura até debug manual

#### Escalation Path

- **Warning:** Se WAL atinge 5GB, alerta aos SREs (Prometheus metric `yggdrasil_sip_buffer_size`)
- **Critical:** Se WAL atingir limite (10GB), **rejeita novas transações** — Huginn recebe 503
- **Recovery Failure:** Se Merkle Mismatch ocorre, cell é **drenado** (tenants realocados) enquanto SRE investiga

---

### SiP-Cell: Modo Buffer da Cell (Regional DB Unavailable)

**Nível:** Cell (Yggdrasil Sidecar)
**Domínio:** Cell-to-Regional-Data-Plane (data layer)

#### Trigger Condition

- YugabyteDB regional (YSQL read/write path) responde com timeout (> 5s)
- Connection pool exausto (todas as conexões em erro)
- Sidecar falha em query (SELECT, INSERT, UPDATE) por connection refused
- YugabyteDB retorna "Replica not in consensus" (network partition)

#### Modo de Operação

| Aspecto | Comportamento |
|---------|----------------|
| **Storage** | Encrypted queue no PVC local — máx 10k transações buffer |
| **Decision** | Sidecar **rejeita novas transações** (conservador: "Service Unavailable") |
| **Cache L1/L2** | Lê APENAS do cache (não consulta DB); se cache miss, rejeita (retry client) |
| **Response to Huginn** | Huginn retorna 503 ao SDK; SDK reconecta em backup cell (failover) |
| **Master Data** | Sidecar **NÃO** recarrega Master Data do DB — usa última versão em cache (hard limit: 1h old) |

#### Máxima Duração

- **Recomendado:** 30 segundos (muito curto, pois SiP-Cell é degraded mode)
- **Hard Limit:** 5 minutos — tenants auto-realocados para cell com DB disponível

#### Reconciliação

1. Sidecar detecta YugabyteDB online novamente (health check 3x sucessivo)
2. Transição para "Draining" — reduz velocidade de aceitação de queries (rate limiting)
3. Drena buffer local:
   - Para cada transação em queue:
     - Re-submete INSERT/UPDATE ao YugabyteDB
     - Valida se sucesso (200) ou falha (duplicate key → skip, outra erro → retry)
     - Marca como "confirmed" se sucesso
4. Atualiza World State (Dragonfly cache) com transações drenadas
5. Se houver discrepância entre local queue timestamp e DB last_write timestamp:
   - Realiza **"Data Drift Check"** (query max(created_at) from DB)
   - Se drift > 5min, ativa alarm "Data Consistency Issue"

#### Escalation Path

- **Info:** Se buffer atinge 1000 transações, log de monitoramento (não alerta)
- **Warning:** Se buffer atingir 5000 txns, alerta aos SREs + cell começa rejeição acelerada
- **Critical:** Se buffer atingir hard limit (10k), **fecha cell para novas transações** — força tenant failover

---

## Matriz Comparativa

| Característica | SiP-Edge | SiP-Sidecar | SiP-Cell |
|---|---|---|---|
| **Trigger** | Network unavailable (device) | Global Ledger offline | Regional DB offline |
| **Iniciador** | Muninn SDK | Yggdrasil Sidecar | Yggdrasil Sidecar |
| **Storage** | SQLite local (1GB) | WAL on PVC (10GB) | Queue on PVC (10GB) |
| **Decision Making** | Local rules (offline) | Huginn continua (online) | Rejeita (degraded) |
| **Duration Typical** | Hours/Days | Minutes | Seconds |
| **Duration Max** | 7 dias | 1 hora | 5 minutos |
| **Reconciliation** | Replay all txns | Replay WAL blocks | Drain queue |
| **Failure Mode** | Transações "Pending Confirmation" | Cell → read-only | Cell failover automático |
| **SLA Impact** | 99.5% → 95% (offline) | 99.99% → 99.9% (eventual) | 99.95% → 99.5% (degraded) |

---

## Cascata de SiP (Múltiplos Níveis Simultâneos)

### Cenário: Device offline + Sidecar buffering Global Ledger

```
Timeline:
T=00  Muninn perde rede (ativa SiP-Edge)
T=01  Muninn continua offline...
T=05  Global Ledger falha (Sidecar ativa SiP-Sidecar)
T=06  Sidecar WAL começa crescer

Comportamento:
- Muninn: Bufferiza em SQLite (SiP-Edge)
- Huginn: Continua processando, responde com "ledger_status=buffering"
- Sidecar: Acumula blocos em WAL, **sem assinar** (não pode sem Ledger root hash)

Reconciliação:
T=30  Network volta (Muninn reconecta)
T=31  Ledger volta (Sidecar reconecta)
T=32  Sidecar replaya WAL para Ledger
T=33  Muninn replaya SQLite para Sidecar
T=34  Ledger valida tudo (cadeia de hashes verificada)
T=35  System volta a normal
```

**Impacto Cascata:**
- Se 2+ níveis ativam simultaneamente, duração total = MAX(todas as SiP durations)
- Se SiP-Cell + SiP-Sidecar ativas: Cell está degraded; transações pendentes até ambas resolverem
- **Mitigação:** Alertas de cascata — se SiP atingir 2+ níveis por > 10min, escala para on-call engineer

---

## Nomenclatura Oficial

### Uso Permitido

| Termo | Definição Correta | Exemplo |
|---|---|---|
| **SiP** (genérico) | Qualquer dos 3 modos | "Sistema em SiP" (sem especificar nível) |
| **SiP-Edge** | SiP no Muninn (device) | "Muninn ativou SiP-Edge após perder WiFi" |
| **SiP-Sidecar** | SiP no Ledger (consensus) | "Sidecar em SiP-Sidecar, aguardando Global Ledger" |
| **SiP-Cell** | SiP no Data Plane (data) | "Cell em SiP-Cell, rejeitando transações" |

### Uso Proibido

| ❌ Evitar | ✅ Usar em seu lugar |
|---|---|
| "SiP offline mode" | "SiP-Edge" |
| "SiP buffering mode" | "SiP-Sidecar" ou "SiP-Cell" (confira contexto) |
| "SiP failover" | "Failover after SiP-Cell timeout" |
| Simplesmente "SiP" (sem contexto) | "SiP-[Edge\|Sidecar\|Cell]" |

---

## Consequências

### Positivas

1. **Clareza Operacional**
   - SREs sabem exatamente qual nível está afetado
   - Alerts podem especificar "SiP-Sidecar ativo" vs. "SiP-Edge ativo"
   - Troubleshooting é determinístico

2. **Testes Confiáveis**
   - Cada teste de SiP valida um nível específico
   - Cobertura completa: device + consensus + data
   - Cenários de cascata mapeados e testáveis

3. **Comportamento Previsível**
   - Desenvolvedores sabem que SiP-Edge = replay tudo; SiP-Sidecar = offline ok; SiP-Cell = rejeita
   - Sem ambiguidade sobre "quando SiP ativa, o que acontece?"

4. **Documentação Autônoma**
   - Cada nível tem sua própria seção em docs
   - ADR-BIF-006 é fonte única de verdade para SiP

### Negativas

1. **Complexidade Nomenclatural**
   - Três termos em vez de um; mais para lembrar
   - Possibilidade de confusão na conversação oral ("qual SiP você está falando?")

2. **Configuração Distribuída**
   - Timeout de SiP-Edge configurável em Muninn
   - Timeout de SiP-Sidecar configurável em Yggdrasil
   - Timeout de SiP-Cell configurável em Sidecar
   - → 3 locais diferentes para ajustar

3. **Overhead de Instrumentação**
   - Alertas = 3x (um por nível)
   - Métricas Prometheus = 3x
   - Dashboard deve mostrar status de todos os 3

---

## Alternativas Consideradas

### Alternativa 1: Single Unified SiP Concept

**Proposta:** Usar "SiP" genericamente para **qualquer situação offline**, sem especificar nível.

**Prós:**
- Simplifica terminologia
- Menos para documentar

**Contras:**
- Ambiguidade permanece ("qual SiP está ativo?")
- Impossível saber ações necessárias sem contexto
- Testes ambíguos (testa o quê exatamente?)
- SRE não sabe se reinicar device, cell, ou ledger
- **Rejeitado:** Traz problemas que ADR-BIF-006 resolve

### Alternativa 2: Per-Component Names Without "SiP" Prefix

**Proposta:** Usar nomes específicos do componente:
- Muninn: "Offline Mode" ou "Sync Mode"
- Sidecar+Ledger: "Ledger Buffer Mode" ou "Consensus Buffering"
- Sidecar+DB: "DB Failure Mode" ou "Data Plane Degradation"

**Prós:**
- Nomes auto-explicativos
- Menos confusão entre os 3

**Contras:**
- Perde unidade conceitual (são todos "tolerar falha de upstream")
- ADRs e docs referem-se a "três modos diferentes" sem nome unificador
- Operacionalmente, SRE não sabe que todos os 3 existem
- **Rejeitado:** Perde a abstração que une os 3 conceitos

### Alternativa 3: Single SiP with Levels (SiP-1, SiP-2, SiP-3)

**Proposta:** "SiP level 1" = edge, "level 2" = sidecar, "level 3" = cell.

**Prós:**
- Mantém nome unificado "SiP"
- Ordem implícita (edge é mais "surface", cell é mais "deep")

**Contras:**
- Números sem significado mnemônico
- SRE não sabe "é SiP-2 a consensus ou a data?"
- Documentação complexa ("ativar SiP-2 significa...")
- **Rejeitado:** Menos intuitivo que nomes descritivos

---

## Referências e Impacto em Outros ADRs

Este ADR fundamenta/refina:

| ADR | Título | Impacto |
|-----|--------|---------|
| ADR-BIF-001 | Arquitetura Celular | Define Cell como "Survival Unit" → herda SiP-Cell |
| ADR-BIF-005 | Arquitetura Hexagonal | Ports de persistência devem suportar SiP-Cell |
| ADR-DATA-011 | Stand-in Processing (histórico) | **Substituído/Refinado por ADR-BIF-006** |
| ADR-OPS-001 | Brokkr Operator | Define health checks → triggera SiP-Cell failover |
| --- | Muninn SDK Docs | SiP-Edge é seção 5.2 (já existe) |
| --- | Yggdrasil Docs | SiP-Sidecar é seção 5.1 (já existe) |
| --- | Bifrost Docs | SiP-Cell é seção 5.2 (já existe) |

**Ação Necessária:** Documentos existentes devem ser atualizados com referências cruzadas a ADR-BIF-006.

---

## Validação e Métricas de Sucesso

### Métricas Qualitativas

- [ ] SRE consegue identificar "qual SiP está ativo?" sem ambiguidade
- [ ] Novo desenvolvedor entende 3 níveis sem chamar arquiteto
- [ ] Testes de SiP são independentes (não há "teste SiP genérico")
- [ ] Documentação de Muninn/Yggdrasil/Bifrost referencia ADR-BIF-006 explicitamente

### Métricas Quantitativas

- [ ] 100% de Prometheus alerts mapeiam a um dos 3 SiP levels
- [ ] SiP-Edge: < 48h mean buffer duration (85º percentile)
- [ ] SiP-Sidecar: < 5min mean buffer duration (95º percentile)
- [ ] SiP-Cell: < 30s mean buffer duration (99º percentile)
- [ ] Zero incidents "SiP ativado, ninguém sabia qual" (post-mortem)

---

## Próximas Etapas

1. **Documentação (Semana 1)**
   - Adicionar seção "ADR-BIF-006 Compliance" em cada docs (Muninn, Yggdrasil, Bifrost, Brokkr)
   - Atualizar glossário ubíquo com 3 termos SiP

2. **Instrumentação (Semana 2-3)**
   - Prometheus metrics para SiP-Edge, SiP-Sidecar, SiP-Cell (status gauge + duration histogram)
   - Grafana dashboard com 3 painéis independentes

3. **Alerting (Semana 3)**
   - PagerDuty alerts: SiP ativo > threshold → escalate
   - Slack notifications: "SiP-Sidecar ativado em BR-South" (específico)

4. **Testing (Semana 4-6)**
   - Chaos engineering: simular cada SiP isoladamente + combinações
   - End-to-end: validar reconciliação de cada nível

5. **Training (Semana 6)**
   - SRE bootcamp: "3 Níveis de SiP"
   - Dev sync: atualizações em SDKs (Muninn) e Sidecars

---

## Perguntas Frequentes

**P: Se SiP-Cell está ativo, Huginn continua processando?**
R: Não. SiP-Cell rejeita **novas transações** (503). Huginn pausa aceitar requisições. Cliente failover automático para Spare Cell.

**P: Se SiP-Sidecar está ativo, qual é o impacto em SiP-Edge (Muninn offline)?**
R: Se ambas ativas: Muninn bufferiza em SQLite; Sidecar bufferiza em WAL; Reconciliação ocorre em cascata quando ambas online.

**P: Quem garante que SiP-Edge não fica em buffer infinitamente?**
R: Hard limit de 7 dias + size limit (1000 txns). Após, transações dropadas com "Unconfirmed" status → lojista verifica.

**P: Como SiP-Cell consegue responder ao SDK se o DB está down?**
R: Usa cache L1/L2 (Dragonfly). Se cache miss (dado não cacheado), rejeita (retry com backoff).

**P: SiP-Sidecar bloqueia Huginn de processar?**
R: Não! Huginn continua normal. Sidecar apenas não publica ao Global Ledger; bufferiza em WAL. Replicação eventual (segundos).

---

## Conclusão

ADR-BIF-006 estabelece semântica única para Stand-in Processing, eliminando ambiguidade e permitindo operação, testes e documentação determinísticos. Os 3 níveis (Edge, Sidecar, Cell) refletem a topologia real do Bifrost (Device → Cell → Global Ledger) e suas dependências de conectividade.

Cada nível tem seu próprio trigger, modo de operação, duração máxima e estratégia de reconciliação. Isso permite que SREs, desenvolvedores e testes trabalhem com precisão cirúrgica, sem interpretação ambígua de qual nível "SiP" está sendo discutido.
