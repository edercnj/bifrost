---
id: ADR-HUGINN-08
title: Stand-in Processing (SiP) Gerenciado pelo Sidecar com Buffer em Disco e Draining Controlado
status: Accepted
date: 2025-11-25
deciders: ["Bifrost Platform Team"]
---

## Contexto

O Bifrost precisa continuar processando transações mesmo em:

- Falhas temporárias do banco distribuído.
- Degradação de rede entre Cell e data plane global. fileciteturn6file0

Se o Huginn simplesmente falhar nesses cenários, a disponibilidade de pagamentos cai, o que é inaceitável para ambientes de varejo.

## Decisão

Adotar o modo **Stand-in Processing (SiP)**, gerenciado pelo Sidecar Yggdrasil, com:

- **Máquina de Estados SiP:**

  - `HEALTHY`: operação normal.
  - `DEGRADED`: após um limiar de erros de banco, abre-se o Circuit Breaker; novas transações são gravações no buffer local (PVC) e retornam 202.
  - `DRAINING`: quando a conectividade retorna, um worker lê do buffer e insere gradualmente no banco.

- **Buffer em disco (PVC):**

  - Conteúdo criptografado.
  - Estrutura de fila para reprocessamento posterior.

- **Tuning de Drenagem:**
  - Variáveis como `DRAIN_RATE_LIMIT_RPS`, `DRAIN_BATCH_SIZE` e `MAX_CPU_THRESHOLD` regulam a agressividade do reenvio para não derrubar o banco nem afetar tráfego vivo.

O Huginn apenas observa os códigos de resposta do Sidecar; quem decide entrar/sair de SiP é o Sidecar.

## Consequências

### Positivas

- Mantém a capacidade de aceitar transações mesmo em falhas temporárias de banco.
- Permite recuperação controlada, evitando _thundering herd_ na volta do data plane.
- Centraliza a lógica de sobrevivência no Sidecar, mantendo o Huginn simples.

### Negativas

- Existe uma janela em que o cliente recebeu aceite, mas o evento ainda não foi drenado; precisa de regras claras de SLA de drenagem e conciliação.
- Requer monitoramento forte dos estados HEALTY/DEGRADED/DRAINING e do tamanho do buffer.

## Alternativas Consideradas

- **Falhar imediatamente em qualquer erro de banco:** simples, porém inaceitável em termos de disponibilidade.
- **Implementar SiP diretamente no Huginn:** duplicaria responsabilidades de data plane no serviço de orquestração.

## Referências

- Conceito de Stand-in Processing em adquirentes e redes de cartão.
- Padrões de Circuit Breaker e Bulkhead (Michael Nygard, _Release It!_).
