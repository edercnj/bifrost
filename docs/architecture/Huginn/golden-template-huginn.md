# 🐦 Bifrost — Golden Template Huginn (v1.0)  
**Tipo:** Application-Orchestrator-Spec (Golden Template)  
**Domínio:** Payment Orchestration & Transaction Brain  
**Responsável:** Bifrost Platform Team — Core Payments  
**Status:** Draft (Baseado em Huginn 2.2.0 — Audit Remediation)

---

## 0. Propósito deste Golden Template

Este documento define o **padrão canônico do Huginn**, o orquestrador de pagamentos do Bifrost.

Ele serve como:

- Blueprint para **evoluções** do Huginn como cérebro de pagamentos;  
- Referência para **interação com Yggdrasil Sidecar, Conectores ISO8583, Svalinn e Muninn**;  
- Base unificada para **deploy Kubernetes, observabilidade e resiliência**;  
- Padrão de governança para **latência, consistência, contingência (SiP) e idempotência**.

Em termos práticos:  
- Quando você estiver **criando ou evoluindo o Huginn**, é este template que define a estrutura de arquitetura e governança.  
- Quando você estiver **auditando o caminho crítico de pagamento**, é aqui que você valida se o comportamento do Huginn está aderente ao modelo.

---

## 1. Sumário Executivo

O **Huginn** é o **orquestrador de pagamentos** do Bifrost — o componente responsável por **processar regras de negócio, validar transações, aplicar políticas de risco** e **decidir o roteamento para adquirentes**.

Ele é projetado como:

- **Stateless puro:** nenhuma dependência de estado local;  
- **Acoplado ao Yggdrasil Sidecar:** toda leitura/escrita de dados passa pelo Sidecar via gRPC localhost;  
- **Extremamente performático:** otimizado para latência baixa com resposta ao cliente antes da conclusão total de escrita (write-behind);  
- **Resiliente a falhas externas:** conectores instáveis isolados em pods próprios (Bulkhead), suporte a Ghost Transactions e Blind Reversals;  
- **Preparado para contingência:** modo Stand-in Processing (SiP) quando o banco global está indisponível.

### 1.1 Visão de alto nível

Na sua versão de referência (2.2.x), o Huginn é composto por:

- **huginn-core**: serviço Go responsável pela lógica de negócio (autorização, estorno, regras, roteamento);  
- **yggdrasil-sidecar**: sidecar local de dados, com cache L1 em RAM, escrita no Journal (YugabyteDB) e modo offline via PVC;  
- **connectors-iso8583-***: serviços externos que falam ISO8583/TCP com adquirentes;  
- **integração com Svalinn/Keycloak**: mTLS e tokens para identidade e segurança;  
- **observabilidade completa** via OpenTelemetry (traces, métricas, logs).

---

## 2. Glossário Ubíquo (Mini Versão)

| Termo                 | Definição |
|-----------------------|-----------|
| **Huginn**            | Orquestrador stateless de pagamentos. Aplica regras, validações e decide roteamento. |
| **Yggdrasil Sidecar** | Proxy de dados local injetado no Pod do Huginn. Garante cache, persistência e SiP. |
| **Blind Reversal**    | Estorno enviado à adquirente com base em prova criptográfica, mesmo sem acesso ao banco original. |
| **Ghost Transaction** | Transação aprovada tardiamente após o timeout lógico do cliente. Exige estorno automático. |
| **Context Deadline**  | Tempo máximo de negócio para processamento de uma transação (ex.: 15 segundos). |
| **Bulkhead**          | Isolamento de conectores em pods/processos separados para evitar falhas em cascata. |
| **SiP (Stand-in Processing)** | Modo de contingência onde o Sidecar grava localmente e sincroniza depois com o banco. |
| **UBC**               | Unified Business Cell. Unidade lógica/física de computação isolada (ex.: Blue/Green, Active/Active). |
| **Journal**           | Tabela de eventos imutáveis (append-only) que registra o histórico transacional. |
| **L1 Cache**          | Cache em memória no Sidecar para dados quentes de alta frequência (ex.: Merchant, taxas). |

---

## 3. Papel do Huginn no Ecossistema Bifrost

### 3.1 Bounded Context

Huginn pertence ao domínio:

**Payments Core — Orchestrator & Rules Engine**

Responsabilidades principais:

- Orquestrar o fluxo de **autorização, captura, estorno e reversão**;  
- Aplicar **políticas de risco, regras de negócio e idempotência**;  
- Orquestrar **chamadas a conectores ISO8583** de forma resiliente;  
- Delegar acesso a dados ao **Yggdrasil Sidecar**;  
- Garantir que a experiência do cliente respeite **timeouts de UX**, mesmo com sistemas legados lentos;  
- Trabalhar de forma transparente em ambientes **multi-UBC** (Blue/Green, Active/Active).

### 3.2 Interações principais

- **Yggdrasil Sidecar**: contexto agregado, journal, cache L1, modo SiP.  
- **Connectors ISO8583**: integração com adquirentes (Cielo, Rede, etc.).  
- **Svalinn / Keycloak**: identidade, certificados mTLS, tokens e CRL.  
- **Muninn**: monitora saúde, incidentes e comportamento de fluxos de pagamento.  
- **Brokkr**: provê configuração de UBCs, rotas internas e topologia.  
- **Yggdrasil (Data Mesh)**: visão global de dados e projeções derivadas do Journal.

---

## 4. Drivers Arquiteturais

1. **Statelessness puro:** Huginn não armazena estado; toda persistência é delegada ao Sidecar.  
2. **Baixa latência:** respostas rápidas para o cliente, com escrita assíncrona (write-behind) fora do caminho crítico.  
3. **Resiliência a legados lentos:** timeouts rígidos de negócio e tratamento de Ghost Transactions.  
4. **Integridade financeira:** uso de Event Sourcing, idempotência estrita e mecanismos de Blind Reversal.  
5. **Isolamento de falhas:** conectores em Bulkheads, modo SiP para queda de banco, proteção contra cascatas.  
6. **Observabilidade granula:** métricas de negócio e técnicas, tracing end-to-end e logs com correlação.  
7. **Operação multi-UBC:** suporte nativo a cenários Blue/Green, Active/Active e failover transparente.

---

## 5. Arquitetura Lógica (Golden Template)

### 5.1 Componentes

| Componente                     | Tipo         | Tecnologia       | Papel |
|--------------------------------|--------------|------------------|-------|
| `huginn-core`                  | Service      | Go 1.22          | Orquestra regras de negócio, validações e decisões de roteamento. |
| `yggdrasil-sidecar`           | Sidecar      | Go 1.22          | Proxy de dados local: cache L1, Journal, SiP, acesso a YugabyteDB. |
| `connector-iso8583-<acquirer>` | Service      | Go / ISO8583/TCP | Conectores específicos para adquirentes, mantendo túneis TCP persistentes. |
| `sip-buffer-pvc`              | Storage      | PVC (K8s)        | Buffer criptografado para modo offline (Stand-in Processing). |
| `keycloak/svalinn`            | Security     | mTLS + JWT       | Emissão e validação de identidade, rotação de chaves e certificados. |
| `otel-collector`              | Observability| OpenTelemetry    | Coleta e exporta métricas, logs e traces para o stack central. |

### 5.2 Container Model (Pod do Huginn)

- Pod do Huginn contém:
  - **Container principal:** `huginn-core` (lógica de negócios);  
  - **Sidecar:** `yggdrasil-sidecar` com:
    - API gRPC localhost,  
    - L1 Cache em memória,  
    - Mecanismo de SiP (buffer local em PVC),  
    - Escrita no banco (YugabyteDB).  
- Conectores ISO8583 rodam em **pods separados**, comunicando-se via gRPC com o Huginn.

Principais características:

- Comunicação **huginn-core → sidecar** sempre via gRPC localhost;  
- Falha do Sidecar implica **falha do Pod** (não sobe sem o sidecar);  
- Conectores possuem **circuit breaker** e mecanismos próprios de gestão de latência;  
- Toda configuração sensível é lida via **ConfigMap + Secret / ExternalSecret**.

---

## 6. Topologia Multi-UBC e Operação em Stamps

### 6.1 Regra Geral de Operação em UBCs

Cada Stamp físico (provisionado por Sindri/Brokkr) abriga uma ou mais **UBCs**. Dentro de cada UBC:

- Há um conjunto de réplicas `huginn-core` + `yggdrasil-sidecar`;  
- Há um conjunto de `connectors-iso8583-*`;  
- Há configuração específica de **latência, thresholds e timeouts**.

Regras gerais:

1. **Cliente sempre fala com a UBC ativa mais próxima** (via Heimdall / Vanir).  
2. **Failover de UBC** respeita:

   - Continuidade de identidade (certificados + tokens);  
   - Capacidade da UBC de destino;  
   - Mecanismos de Blind Reversal quando não há visibilidade do estado anterior.

3. O Huginn não conhece a topologia global (isso é papel do Vanir/Yggdrasil);  
4. O Huginn apenas respeita **contratos locais**: Sidecar, Conectores, Svalinn.

### 6.2 Composição de uma UBC para Huginn

| Camada       | Descrição |
|--------------|-----------|
| **Network**  | Ingress mTLS, rotas de SDKs, políticas de NetworkPolicy estritas. |
| **Compute**  | Réplicas de `huginn-core` com auto-scaling baseado em CPU/QPS e latência p95. |
| **Data Plane** | `yggdrasil-sidecar` por Pod, conectado ao cluster YugabyteDB local do Stamp. |
| **Conectores** | Deployments de `connector-iso8583-*` isolados em Bulkheads. |
| **Resiliência** | PVC para SiP, liveness/readiness probes, circuit breakers. |

---

## 7. Fluxos Essenciais (Golden Template)

### 7.1 Autorização de Pagamento (Happy Path)

Fluxo canônico:

1. SDK envia requisição `Authorize` para o endpoint exposto pela UBC (mTLS).  
2. Huginn valida identidade (via headers/certificados) e integridade do payload.  
3. Huginn chama o **Yggdrasil Sidecar** para `GetPaymentContext` (Merchant, Device, Taxas, Flags).  
4. Huginn aplica regras de negócio (limites, risco, antifraude local quando aplicável).  
5. Huginn aciona o **connector-iso8583-<acquirer>`** correspondente.  
6. Conector envia mensagem ISO8583 para a adquirente e aguarda resposta.  
7. Em caso de aprovação:

   - Huginn manda Sidecar **append de evento** `AUTHORIZED` no Journal;  
   - Sidecar grava no banco, atualiza L1 e projeta para L2;  
   - Cliente recebe resposta final (200/APROVADO).

### 7.2 Gestão de Latência e Ghost Transactions

Regras canônicas:

- **`CONTEXT_DEADLINE` de negócio é rígido** (ex.: 15s).  
- Se a adquirente demora além desse limite:

  - Huginn devolve erro/timeout ao cliente;  
  - Conector continua aguardando resposta;  
  - Se a adquirente aprovar tardiamente → gera-se **Ghost Transaction**;  
  - Conector aplica **estorno automático (Void)** via protocolo ISO8583;  
  - Eventos relacionados são gravados no Journal para manter consistência.

### 7.3 Blind Reversal no Failover de UBC

Fluxo canônico em caso de crash da UBC primária:

1. Cliente tenta autorizar na UBC-01 → ocorre falha/crash;  
2. SDK tenta nova chamada na UBC-02 com **token de prova criptográfica** (failover token);  
3. UBC-02 valida a assinatura do token (Svalinn/Keycloak);  
4. Não havendo acesso imediato ao estado prévio, Huginn na UBC-02 envia um **Blind Reversal** para a adquirente;  
5. Quando a UBC-01 voltar e sincronizar seu estado, a combinação **Compra + Estorno = 0** garante consistência eventual.

### 7.4 Modo Stand-in Processing (SiP)

Regras gerais de operação em SiP:

- Erros recorrentes de banco acionam **modo DEGRADED** no Sidecar;  
- No modo DEGRADED:

  - Sidecar grava eventos no **PVC criptografado**;  
  - Huginn vê apenas sucesso lógico (`202 Accepted` / `202 Buffered`) e responde ao cliente;  

- Quando o banco volta:

  - Sidecar entra em modo DRAINING, lendo gradualmente do PVC;  
  - Respeita **rate limit** configurado (RPS/BATCH);  
  - Ao esgotar a fila local, volta ao estado HEALTHY.

---

## 8. Padrões de Deployment

### 8.1 Kubernetes / Helm (Aplicação)

Padrões mínimos:

- Deploy de `huginn-core` como **Deployment** com:

  - `PodDisruptionBudget` para evitar quedas simultâneas;  
  - `HorizontalPodAutoscaler` baseado em `grpc_latency_p95` e CPU;  
  - `PodSecurityContext` com PSA nível `restricted`.

- Injeção obrigatória do **Yggdrasil Sidecar** via:

  - MutatingWebhook ou configuração explícita de PodTemplate;  
  - PVC associado para SiP quando aplicável.

- Conectores ISO8583 em Deployments separados com:

  - `resources.requests/limits` isolados;  
  - Circuit breaker habilitado;  
  - Readiness que valida túnel com adquirente.

### 8.2 Integração com Infraestrutura (Sindri / Brokkr)

- UBCs que hospedam Huginn **sempre** devem possuir:

  - Latência de rede otimizada com a região do banco YugabyteDB;  
  - Observabilidade integrada com a stack global (Thanos/Prometheus);  
  - Políticas de NetworkPolicy que permitam apenas:

    - Tráfego do SDK → Ingress Huginn;  
    - Tráfego Huginn ↔ Sidecar (localhost);  
    - Tráfego Huginn ↔ Conectores;  
    - Tráfego Sidecar ↔ Banco YugabyteDB.

---

## 9. Observabilidade

### 9.1 Métricas obrigatórias de Negócio

- `payment_approval_rate`  
  - Gauge — taxa de aprovação por adquirente/bandeira.  
- `payment_volume_total`  
  - Counter — volume financeiro por status e moeda.  
- `ghost_transactions_total`  
  - Counter — quantidade de Ghost Transactions tratadas.  
- `blind_reversal_total`  
  - Counter — número de Blind Reversals executados.

### 9.2 Métricas Técnicas

- `grpc_latency_seconds`  
  - Histogram — latência interna (p50, p95, p99) por método.  
- `sip_trigger_count`  
  - Counter — quantas vezes o SiP foi acionado.  
- `connector_circuit_state`  
  - Gauge — estado do circuit breaker por conector.  
- `huginn_context_deadline_exceeded_total`  
  - Counter — número de timeouts de negócio.

### 9.3 Logs

Campos mínimos:

- `component=huginn-core|yggdrasil-sidecar|connector-iso8583-*`  
- `event=authorize|reverse|ghost_detected|blind_reversal|sip_state_change`  
- `merchant_id` (quando aplicável, tokenizado/de-identificado)  
- `acquirer`  
- `ubc_id`  
- `trace_id` / `span_id`

### 9.4 Tracing

- `span` principal: `Huginn.Authorize` ligado ao trace de ponta a ponta;  
- Atributos mínimos:

  - `merchant_id` (tokenizado),  
  - `transaction_amount`,  
  - `payment_method`,  
  - `acquirer`,  
  - `ubc_id`,  
  - `sip_state` (quando em DEGRADED/DRAINING).

---

## 10. Contratos (Simplificados)

### 10.1 Contrato Huginn ↔ Yggdrasil Sidecar

**Operações mínimas:**

- `GetPaymentContext(merchant_id, device_id, ...)`  
  - Retorna contexto agregado para tomada de decisão em uma única chamada.  
- `AppendEvent(event_type, payload)`  
  - Registra evento imutável no Journal (autorização, estorno, ghost, blind, etc.).  
- `GetSipState()`  
  - Indica se o Sidecar está em modo HEALTHY / DEGRADED / DRAINING.

### 10.2 Contrato Huginn ↔ Connectors ISO8583

**Operações mínimas:**

- `Authorize(request)`  
  - Envia transação para adquirente com deadline definido pelo Huginn.  
- `Reverse(request)`  
  - Estorno explícito de uma transação.  
- `BlindReverse(request)`  
  - Operação de Blind Reversal, parametrizada com token de prova criptográfica.

### 10.3 Contrato de Idempotência

Regras canônicas:

- Toda requisição de autorização deve carregar uma **chave de idempotência única**;  
- Huginn + Sidecar devem garantir:

  - `idempotency_key` mapeada para `transaction_id` único;  
  - Requisições repetidas com mesma chave retornam o mesmo resultado lógico;  
  - Eventos duplicados não são gravados no Journal.

---

## 11. Matriz de Dependências

| De       | Para                    | Tipo       | Observação |
|----------|-------------------------|------------|------------|
| Huginn   | Yggdrasil Sidecar       | Crítica    | Sem Sidecar, o Pod não deve operar. |
| Huginn   | Connectors ISO8583      | Alta       | Falha degrada autorizações para aquele adquirente. |
| Huginn   | Svalinn/Keycloak        | Média      | Impacta rotação de chaves e validação de tokens. |
| Sidecar  | YugabyteDB (Journal)    | Crítica    | Falha aciona SiP ou interrompe gravações. |
| Sidecar  | Storage (PVC para SiP)  | Alta       | Sem PVC, não há modo offline. |
| Connectors | Adquirentes (Bancos)  | Alta       | Falha em legado impacta aprovação de transações. |

Impactos e mitigação (resumo):

- Falha do **Sidecar** → Pod do Huginn entra em CrashLoop até o Sidecar voltar.  
- Falha de **YugabyteDB** → Sidecar entra em SiP (modo DEGRADED).  
- Falha de **Conectores** → circuit breaker aberto, evitando represamento; Huginn pode tentar fallback para outro conector quando válido.  
- Falha de **Svalinn/Keycloak** → chaves previamente cacheadas são usadas durante período de graça.

---

## 12. ADRs Relevantes (Huginn)

Sugestão de conjunto mínimo de ADRs para o componente:

- **ADR-HUGINN-01**: Statelessness Puro para Orquestração de Pagamentos  
- **ADR-HUGINN-02**: Go + gRPC + ISO8583 como Stack de Comunicação  
- **ADR-HUGINN-03**: Aggregated Context Fetch via Yggdrasil Sidecar  
- **ADR-HUGINN-04**: Event Sourcing no Journal de Pagamentos  
- **ADR-HUGINN-05**: Zero-Latency com Write-Behind no Sidecar  
- **ADR-HUGINN-06**: Tratamento de Ghost Transactions com Estorno Automático  
- **ADR-HUGINN-07**: Blind Reversal em Cenários de Failover de UBC  
- **ADR-HUGINN-08**: Stand-in Processing (SiP) com Buffer Local em PVC  
- **ADR-HUGINN-09**: Bulkhead para Conectores ISO8583  
- **ADR-HUGINN-10**: Idempotência Estrita no Caminho Crítico de Pagamento  

Cada ADR deve registrar:

- Contexto do problema;  
- Opções consideradas;  
- Decisão tomada;  
- Consequências técnicas e de negócio;  
- Impactos em outros componentes (Yggdrasil, Vanir, Sindri, Muninn).

---

## 13. Uso do Template

Este Golden Template do Huginn é a referência para:

- Criar documentação de novas versões do Huginn (ex.: v3.0, vEnterprise);  
- Desenhar e validar fluxos de autorização, estorno, Ghost e Blind Reversal;  
- Construir e revisar manifests Kubernetes, Helm Charts e configuração de UBCs;  
- Elaborar prompts de IA que precisem entender o papel do Huginn no caminho crítico do pagamento;  
- Garantir consistência entre Huginn, Yggdrasil, Vanir, Sindri, Muninn, Svalinn e Brokkr em qualquer novo Stamp ou região.

Qualquer evolução futura do Huginn deve **começar** atualizando este Golden Template e, a partir dele, derivar CADs específicos de versão ou de contexto (ex.: “Huginn 3.0 — PIX-First”).
