---
id: ADR-BROKKR-05
title: Processo Atômico de Provisionamento de UBC (Namespace, DB, StatefulSets e Publicação)
status: Accepted
date: 2025-11-25
deciders: [ "Platform Engineering Team" ]
---

## Contexto

Na criação de uma nova célula (UBC), diversos recursos precisam ser provisionados de forma coordenada:

- Namespace, Deployments/StatefulSets, Services, Ingresses.
- Usuário/schema de banco de dados (YugabyteDB).
- Secrets com credenciais e configuração.
- Registro da nova célula no Heimdall para descoberta pelo SDK. fileciteturn4file0L81-L134

Se esse processo for parcial ou não for transacional, há risco de expor células incompletas ao tráfego.

## Decisão

Tratar o **provisionamento da UBC como um processo atômico**, com as seguintes etapas:

1. **Geração de Identidade:**
   - Cálculo de um novo ID de UBC.
   - Criação do namespace (`bifrost-ubc-XX`).

2. **Provisionamento de Dados (Yugabyte):**
   - Criação de usuário/schema dedicados.
   - Execução de _bootstrap_ de tabelas (`payment_journal`, `si_buffer`).
   - Armazenamento de credenciais em `Secret` do K8s.

3. **Deploy Computacional (Stateful):**
   - Criação de **StatefulSet** para Huginn + Sidecar.
   - Injeção de parâmetros via `Secret` e `ConfigMap`.

4. **Configuração de Rede:**
   - Criação de Services/Ingress.
   - Espera ativa pelo sucesso do Readiness Probe (`/livez`).

5. **Publicação:** somente após estar saudável, a UBC é registrada no Heimdall como `Available`. fileciteturn4file0L81-L134

## Consequências

### Positivas

- Evita exposição de células parcialmente provisionadas ao tráfego.
- Torna o processo idempotente e auditável, facilitando replays em caso de falhas intermediárias.
- Separa claramente fases de infra, dados e publicação.

### Negativas

- Aumenta a complexidade do código do Brokkr (múltiplas fases e checagens).
- Tempo de criação de uma UBC pode ser maior, pois espera prontidão completa antes da publicação.

## Alternativas Consideradas

- **Provisionamento incremental com publicação antecipada:** mais rápido, mas arriscado (clientes podem atingir células ainda “meio prontas”).
- **Provisionamento manual de parte dos recursos:** quebraria o objetivo de auto-gestão da plataforma.

## Referências

- Padrões de _cluster operator_ e _atomic rollout_ em Kubernetes.
- YugabyteDB — práticas de criação de usuários/schemas e multi-tenancy.
