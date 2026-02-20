---
id: muninn-controller
title: Muninn Controller (Daemon)
type: Component-Architecture
version: 3.0.0
compatibility: ["muninn-v3.0"]
tech_stack: ["WorkManager (Android)", "BackgroundTasks (iOS)"]
domain: Edge-Controller
owners: ["Bifrost Mobile Team"]
status: Final
---

## 1. Visão Geral

**Muninn Controller** refere-se aos **Jobs em Background** que o SDK agenda no
sistema operacional. Eles garantem que tarefas de manutenção ocorram mesmo que o
usuário não abra o App por dias.

## 1. Arquitetura Interna

Usa as APIs nativas de agendamento de tarefas eficientes em bateria.

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph OS_Scheduler ["OS Scheduler"]
        Job[Periodic Job]
    end

    subgraph Muninn_Daemon ["Muninn Daemon"]
        MapRefresher[Map Refresher]
        LogUploader[Log Uploader]
        QueueDrainer[Queue Drainer]
    end

    Job -- "Acorda" --> MapRefresher
    Job -- "WiFi Apenas" --> LogUploader
    Job -- "Rede Disponível" --> QueueDrainer
```

---

## 2. Jobs Agendados

### 2.1 Map Refresher (Crítico)

- **Frequência**: A cada 6 horas.
- **Objetivo**: Garantir que o `topology.json` não esteja obsoleto. Se o mapa
  expirar, o terminal não consegue transacionar.
- **Lógica**: Baixa novo mapa, verifica assinatura, substitui atômico arquivo
  local.

### 2.2 Offline Queue Drainer (Prioridade Alta)

- **Gatilho**: Conectividade restabelecida.
- **Objetivo**: Enviar transações acumuladas no "store-and-forward".
- **Lógica**: Lê transações pendentes sequencialmente, envia para Huginn, deleta
  localmente após ACK.

### 2.3 Cert Rotator (Manutenção)

- **Frequência**: Diária.
- **Objetivo**: Checar se certificado mTLS está próximo da expiração (< 7 dias).
- **Ação**: Se sim, gera novo par de chaves, cria CSR, envia para Svalinn,
  instala novo certificado.

### 2.4 Ciclo de Vida do Job

```mermaid
stateDiagram-v2
    [*] --> Scheduled
    Scheduled --> Running : OS Trigger
    Running --> Success : Task Complete
    Running --> Retry : Network Error
    Running --> Preempted : OS Kill (Battery/Timeout)
    Preempted --> Scheduled : Reschedule
    Retry --> Scheduled : Backoff
    Success --> [*]
```

---

## 3. Restrições de Sistema Operacional (OS Constraints)

Mobile OS mata processos agressivamente. O Controller deve ser defensivo.

### 3.1 iOS (BGTaskScheduler)

No iOS, não há garantia de execução exata. O `BGProcessingTask` pode demorar
horas para rodar.

- **Estratégia**: Se o job crítico (Upload) não rodar em 6h, o SDK tenta enviar
  no próximo **App Launch** (Foreground).

### 3.2 Android (WorkManager / Foreground Service)

- **Uploads Longos**: Se o upload demorar > 10s, o SDK promove o Job para um
  **Foreground Service** (com Notificação fixa) para evitar que o Android mate o
  processo (Wake Lock).

---

## 4. Configuração

As restrições de SO impedem configuração exata, mas hints podem ser dados.

| Variável            | Tipo | Padrão | Descrição                 |
| :------------------ | :--- | :----- | :------------------------ |
| `MIN_BATTERY_LEVEL` | Int  | `15%`  | Não roda se bateria baixa |
| `REQUIRE_UNMETERED` | Bool | `true` | Prefere WiFi para Logs    |

---

## 5. Observabilidade

Monitora sucesso/falha dos jobs background.

| Nome da Métrica              | Tipo    | Descrição                   |
| :--------------------------- | :------ | :-------------------------- |
| `daemon_job_execution_total` | Counter | Execuções iniciadas pelo SO |
| `daemon_drain_count`         | Gauge   | Itens enviados em lote      |
