# Fluxo de Evacuação de Stamp (ReHome)

**Status:** Draft
**Data:** 2025-12-12
**Estratégia Escolhida:** Soft Rehome (Bandeira de Indisponibilidade +
Redirecionamento Dinâmico)

---

## 1. Visão Geral

O processo de **Evacuação de Stamp** (também conhecido como "ReHome" em cenários
de DR) é o mecanismo de emergência utilizado quando uma unidade física inteira
(Stamp) falha ou precisa ser drenada para manutenção crítica.

O objetivo é redirecionar todo o tráfego de entrada dos dispositivos
(**Muninn**) que originalmente "moram" naquele Stamp para outros Stamps
saudáveis (Spare), **sem** a necessidade de reescrever imediatamente o registro
mestre de todos os merchants no banco de dados (o que seria lento e arriscado).

## 2. Participantes

| Componente   | Papel          | Responsabilidade no Fluxo                                              |
| :----------- | :------------- | :--------------------------------------------------------------------- |
| **Sindri**   | Orquestrador   | Recebe o comando de evacuação e propaga o estado.                      |
| **Heimdall** | Discovery      | Remove o Stamp dos mapas de topologia publicados para o Edge.          |
| **Vanir**    | Consistency    | Marca o Stamp como `UNAVAILABLE` e redireciona consultas de placement. |
| **Muninn**   | Cliente (Edge) | Detecta mudança de topologia e migra tráfego para Spare Cell.          |

## 3. Diagramas de Sequência (Ponta a Ponta)

### 3.1 Fluxo Manual (SRE / Manutenção)

```mermaid
sequenceDiagram
    autonumber
    actor SRE as 👷 SRE / Operator
    participant Sindri as 🔥 Sindri (Controller)
    participant Heimdall as 🦅 Heimdall (Publisher)
    participant Vanir as 👁 Vanir (Placement)
    participant Muninn as 📱 Muninn SDK (Clients)
    participant GlobalDB as 🐘 Yugabyte Global

    title Fluxo de Evacuação Manual

    Note over SRE, Sindri: 1. Trigger Manual
    SRE->>Sindri: CLI: evacuate stamp "us-east-1a"
    Sindri->>Sindri: Valida Two-Person Rule
    Sindri->>GlobalDB: UPDATE stamps SET status='DRAINING' WHERE id='us-east-1a'

    par Notificação Rápida (Discovery)
        Sindri->>Heimdall: Event: StampStatusChanged(DOWN)
        Heimdall->>GlobalDB: Lê lista de Cells afetadas
        Heimdall->>Heimdall: Regenera Topology Maps (remove Stamp)
        Heimdall-->>Muninn: Publica novo JSON (MinIO/CDN)
    and Notificação de Consistência (Master Data)
        Sindri->>Vanir: Event: StampEvacuated(us-east-1a)
        Vanir->>GlobalDB: UPDATE infra_registry SET operational_status='UNAVAILABLE'
    end

    Note over Muninn: 2. Reação do Cliente (Edge)
    Muninn->>Heimdall: Poll Periodic / Erro de Conexão
    Muninn->>Muninn: Detecta: Home Cell sumiu ou Stamp Unreachable
    Muninn->>Muninn: Switch to SPARE CELL (ex: us-east-1b)
    Muninn->>SpareStamp: Transaciona com header `x-failover-origin: us-east-1a`

    Note over Vanir: 3. Tratamento de Novos Placements
    Vanir->>Vanir: Request: GetHomeStamp(MerchantX)
    Vanir->>Vanir: Verifica: HomeStamp=us-east-1a (UNAVAILABLE?)
    Vanir->>Vanir: Dinamicamente seleciona SpareStamp
    Vanir-->>Client: Retorna SpareStamp (us-east-1b)
```

### 3.2 Fluxo Automático (Sindri Watchdog / Health Check)

```mermaid
sequenceDiagram
    autonumber
    participant Thanos as 📈 Thanos (Metrics)
    participant Watchdog as 🐕 Sindri Watchdog
    participant Sindri as 🔥 Sindri (Core)
    participant Heimdall as 🦅 Heimdall
    participant Vanir as 👁 Vanir

    title Fluxo de Evacuação Automática

    loop Every 30s
        Watchdog->>Thanos: Query(Heartbeat, ErrorRate, Latency)
        Thanos-->>Watchdog: Stamp="us-east-1a", Errors=15%
    end

    Note over Watchdog: 1. Detecção de Anomalia
    Watchdog->>Watchdog: Check Thresholds (Err > 5%)
    Watchdog->>Watchdog: State Transition: HEALTHY -> SUSPECT

    Note over Watchdog: 2. Confirmação (Grace Period)
    Watchdog->>Watchdog: Wait 5min... Errors still high?
    Watchdog->>Watchdog: State Transition: SUSPECT -> EVACUATING

    Note over Watchdog: 3. Circuit Breaker Check
    Watchdog->>Watchdog: Check GlobalCapacity > 50%?
    Watchdog->>Watchdog: Check LastEvacuation > 1h?

    alt Safety Checks OK
        Note over Watchdog, Sindri: 4. Disparo Automático
        Watchdog->>Sindri: TriggerEvacuation("us-east-1a", reason="HighErrorRate")

        par Propagação (Igual ao Manual)
            Sindri->>Heimdall: Event: StampStatusChanged(DOWN)
            Sindri->>Vanir: Event: StampEvacuated("us-east-1a")
        end
    else Safety Violation
        Watchdog->>Watchdog: BLOCK Evacuation
        Watchdog->>SRE: 🚨 ALARM: Thundering Herd Risk!
    end
```

## 4. Detalhamento dos Componentes

### 4.1 Sindri (Infrastructure Operator)

**Responsabilidade:** Ser a fonte da verdade sobre o estado _desejado_ da
infraestrutura.

- **Novo Comando:** `sindri evacuate --stamp <id> --reason <string>`
- **Ação:**
  1. Atualizar CRD/Registro do Stamp para `Phase: Evacuating`.
  2. Disparar Webhooks/Eventos para Heimdall e Vanir.
  3. (Opcional) Tocar taint nos Nodes do Kubernetes do Stamp (se ainda
     acessível) para impedir novos pods.

### 4.2 Heimdall (Map Publisher)

**Responsabilidade:** Cortar o tráfego na fonte (Edge) o mais rápido possível.

- **Lógica:**
  - Ao gerar o `merchant_map.json`, o Heimdall verifica a lista de Stamps
    Saudáveis.
  - Se o `HomeStamp` de um merchant está na lista de `EvacuatedStamps`, o
    Heimdall **não** o coloca como primeira opção.
  - Ele promove automaticamente uma das `SpareCells` para a posição de primária
    no JSON entregue ao SDK.

### 4.3 Vanir (Master Data & Placement)

**Responsabilidade:** Garantir que o "cérebro" saiba que o corpo perdeu um
membro.

- **Estratégia Soft Rehome:**
  - Não dar UPDATE na tabela `merchants` (coluna `home_stamp_id`).
  - Manter uma tabela auxiliar ou cache de `stamp_health`.
  - No fluxo de leitura (`GetMerchantTopology` ou `Onboarding`), cruzar o
    `home_stamp_id` com a tabela de saúde.
  - Se `health == DOWN`, calcular determinísticamente o fallback e retornar
    _como se fosse_ o novo home.

## 5. Plano de Failback (Retorno)

1. **Restaurar:** SRE conserta o Stamp e roda `sindri restore --stamp <id>`.
2. **Propagar:**
   - Sindri muda status para `HEALTHY`.
   - Heimdall volta a incluir o Stamp nos mapas.
   - Vanir limpa a flag de indisponibilidade.
3. **Normalizar:**
   - Muninn detecta que sua "Home" original voltou (via mapa).
   - Muninn faz _failback_ suave (espera transações pendentes terminarem e
     troca).

## 6. Onde Implementar

### A. Sindri API

- **Arquivo:** `Sindri/pkg/api/handlers/stamp_ops.go`
- **Função:** `EvacuateStampHandler`
- **Todo:** Adicionar lógica de publicação de evento no RabbitMQ Global
  (`bifrost.infra.events`).

### B. Heimdall Worker

- **Arquivo:** `Heimdall/internal/worker/map_generator.go`
- **Função:** `GenerateMapForMerchant`
- **Todo:** Adicionar verificação `if stamp.IsEvacuated { promoteSpare() }`.

### C. Vanir Core

- **Arquivo:** `Vanir/internal/placement/resolver.go`
- **Função:** `ResolvePlacement`
- **Todo:** Decorar a leitura do banco com um middleware de verificação de saúde
  de Stamp.

## 7. Automação e Health Check (Sindri Watchdog)

Para remover a dependência de intervenção humana (SRE), o Sindri deve
implementar um loop de controle de saúde (`HealthController`).

### 7.1 Fontes de Sinal

O Sindri consome métricas agregadas do **Thanos Global** para decidir a saúde de
um Stamp:

1. **Conectividade:** Falha de Heartbeat do Brokkr > 3 minutos.
2. **Taxa de Erro:** `rate(http_requests_total{status=5xx})` > 5% por 5 minutos.
3. **Latência:** `p99` > 1s por 10 minutos.

### 7.2 Máquina de Estados de Automação

```mermaid
stateDiagram-v2
    [*] --> HEALTHY

    HEALTHY --> SUSPECT : Alert Fired (Prometheus)
    SUSPECT --> HEALTHY : Alert Resolved

    SUSPECT --> EVACUATING : Grace Period Exceeded (10min)
    EVACUATING --> DRAINING : Trigger Evacuate()

    DRAINING --> [*] : Manual Restore required
```

### 7.3 Guardrails de Segurança (Circuit Breakers)

Para evitar "evacuações em cascata" (Thundering Herd) causadas por falhas
sistêmicas (ex: erro no Metrics Provider), o Sindri deve respeitar:

- **Max Evacuation Rate:** Máximo de 1 Stamp evacuado automaticamente a cada 60
  minutos.
- **Min Global Capacity:** Nunca evacuar automaticamente se a capacidade global
  restante for < 50%.
- **Blackout:** Se > 3 Stamps entrarem em alerta simultaneamente, pausar
  automação e escalar para humano (PagerDuty).
