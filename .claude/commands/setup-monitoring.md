---
description: Definir e implementar observabilidade (logs, métricas, traces, SLOs) para um serviço/fluxo do Bifrost
argument-hint: [servico-ou-fluxo]
---

# /setup-monitoring — Configurar observabilidade (Bifrost)

Use este comando quando for necessário criar ou revisar monitoramento e observabilidade de um serviço ou fluxo específico.

Se `$ARGUMENTS` não estiver vazio, trate-o como nome do serviço/fluxo (ex.: `payments-authorization`, `ledger-writer`).
Peça detalhes de criticidade, tráfego esperado e requisitos de latência/disponibilidade.

## Objetivo

1. Definir SLIs/SLOs relevantes para o serviço/fluxo.
2. Sugerir métricas, logs e spans OTel necessários.
3. Propor dashboards e alertas mínimos.
4. Indicar ajustes em código Go e manifests K8s para expor telemetria corretamente.

## Orquestração sugerida

- `observability-bifrost`: liderar SLIs/SLOs, métricas, traces e dashboards.
- `backend-go-bifrost`: aplicar instrumentação em código Go (OTel, logs estruturados).
- `devops-bifrost`: configurar OTel Collector, ServiceMonitor, endpoints de métricas, alertas.
- `security-bifrost`: revisar se telemetria não vaza dados sensíveis.

Estruture a saída em:

- **SLIs/SLOs sugeridos**
- **Métricas e spans**
- **Padrão de logs estruturados**
- **Dashboards e alertas**
- **Mudanças necessárias em código/infra**
