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

# Muninn Controller (Daemon)

**Muninn Controller** refere-se aos **Jobs em Background** que o SDK agenda no sistema operacional. Eles garantem que tarefas de manutenção ocorram mesmo que o usuário não abra o App por dias.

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
- **Objetivo**: Garantir que o `topology.json` não esteja obsoleto. Se o mapa expirar, o terminal não consegue transacionar.
- **Lógica**: Baixa novo mapa, verifica assinatura, substitui atômico arquivo local.

### 2.2 Offline Queue Drainer (Prioridade Alta)

- **Gatilho**: Conectividade restabelecida.
- **Objetivo**: Enviar transações acumuladas no "store-and-forward".
- **Lógica**: Lê transações pendentes sequencialmente, envia para Huginn, deleta localmente após ACK.

### 2.3 Cert Rotator (Manutenção)

- **Frequência**: Diária.
- **Objetivo**: Checar se certificado mTLS está próximo da expiração (< 7 dias).
- **Ação**: Se sim, gera novo par de chaves, cria CSR, envia para Svalinn, instala novo certificado.

---

## 3. Configuração

As restrições de SO impedem configuração exata, mas hints podem ser dados.

| Variável            | Tipo | Padrão | Descrição                 |
| :------------------ | :--- | :----- | :------------------------ |
| `MIN_BATTERY_LEVEL` | Int  | `15%`  | Não roda se bateria baixa |
| `REQUIRE_UNMETERED` | Bool | `true` | Prefere WiFi para Logs    |

---

## 4. Observabilidade

Monitora sucesso/falha dos jobs background.

| Nome da Métrica              | Tipo    | Descrição                   |
| :--------------------------- | :------ | :-------------------------- |
| `daemon_job_execution_total` | Counter | Execuções iniciadas pelo SO |
| `daemon_drain_count`         | Gauge   | Itens enviados em lote      |
