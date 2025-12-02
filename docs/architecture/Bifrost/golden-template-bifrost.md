# 🌈 Bifrost — Golden Template (v1.0)

**Tipo:** Holistic System-Spec (Golden Template)  
**Domínio:** Payments-as-Infrastructure — Global Multi-Stamp Payment Cloud  
**Responsável:** Bifrost Architecture Board  
**Status:** Reference Blueprint / Living Spec  
**Compatibilidade:** Huginn, Muninn, Yggdrasil, Vanir, Svalinn, Heimdall, Sindri, Brokkr  
**Fontes:** Golden Templates filhos + SAD Bifrost 2.2.x

---

## 0. Propósito deste Golden Template

Este documento é o **padrão arquétipo** que define o que é o **Bifrost** — não um microserviço isolado, mas um **organismo distribuído** composto por oito subsistemas principais.

Ele serve como:

- Origem de verdade arquitetural para todos os Golden Templates filhos (Huginn, Muninn, Yggdrasil, Vanir, Svalinn, Heimdall, Sindri e Brokkr);
- Base para **revisões arquiteturais, auditorias, ADRs globais e decisões de evolução**;
- Referência para **IaC (Terraform), Kubernetes (Helm), observabilidade e segurança** em nível de plataforma;
- Guia para implantação do Bifrost em qualquer **região, nuvem ou ambiente on-premise**.

Em termos práticos:

- Quando você estiver **evoluindo qualquer subsistema**, este Golden Template é a primeira peça a ser atualizada;
- Quando você estiver **dando bootstrap em uma nova região/stamp**, este documento define o conjunto mínimo de componentes que precisam existir e como eles se relacionam;
- Quando você estiver **auditando coerência entre templates**, é aqui que ficam os princípios que não podem ser violados.

---

## 1. Sumário Executivo — Modelo Celular Bio-Inspirado

O **Bifrost** é uma plataforma global de _Payments-as-Infrastructure_ desenhada como um **organismo vivo**, não como um monólito ou um cluster centralizado.

Ele se sustenta em quatro pilares fundamentais:

1. **Edge Intelligence (Muninn + Heimdall)**  
   O cliente não fala com um Load Balancer central.  
   O **Muninn SDK** faz _Client-Side Load Balancing_ guiado por mapas de topologia assinados pelo **Heimdall**, entregues via CDN.

2. **Gravidade de Dados (Yggdrasil)**  
   O processamento vai até os dados, não o contrário.  
   O **Yggdrasil** garante:

   - Data Mesh global;
   - Transparência de localização;
   - Stand-in Processing (SiP) quando o banco está indisponível;
   - Read-your-own-writes através do Sidecar, junto ao Huginn.

3. **Compute Celular (Huginn + Brokkr)**  
   Cada Merchant roda dentro de uma **UBC (Unified Business Cell)** — uma unidade isolada de compute + data plane.  
   O **Huginn** é o cérebro transacional, e o **Brokkr** é o ferreiro que **forja, cura e replica** essas células dentro de cada Stamp.

4. **Infraestrutura Autodirigida (Sindri + Vanir + Svalinn)**
   - **Sindri**: provisiona e rotaciona Stamps completos (clusters físicos).
   - **Vanir**: decide onde cada Merchant vive (placement, Home Stamp, Replica Stamps).
   - **Svalinn**: provê identidade criptográfica, certificados e mTLS em tudo.

O resultado é uma plataforma que:

- escala por mitose de Células (UBCs) e Stamps;
- respeita a gravidade dos dados;
- sobrevive a partições de rede e falhas regionais;
- mantém segurança Zero Trust de ponta a ponta;
- funciona multi-cloud por design.

---

## 2. Glossário Ubíquo (Visão Sistêmica)

Consolidação dos glossários dos Golden Templates filhos.

| Termo                                 | Definição                                                                                                                                 |
| ------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| **Bifrost**                           | Plataforma global de _Payments-as-Infrastructure_. O sistema como um todo.                                                                |
| **Stamp**                             | Unidade física de infraestrutura: 1 cluster Kubernetes + 1 cluster de dados + 1 VPC em uma região específica.                             |
| **UBC (Unified Business Cell)**       | Unidade lógica/física de computação dedicada a um grupo de Merchants/tenants. Contém Huginn + Yggdrasil Sidecar + conectores necessários. |
| **Huginn**                            | Orquestrador de pagamentos (compute stateless). Executa regras de negócio, risco e roteamento para adquirentes.                           |
| **Muninn**                            | SDK cliente inteligente. Implementa mTLS, CSLB, failover, cache de topologia e envio seguro de payloads.                                  |
| **Yggdrasil**                         | Data Mesh global. Inclui Sidecar local, clusters distribuídos (YugabyteDB), cache, SiP e, futuramente, Core Node de consenso.             |
| **Vanir**                             | Hub de Master Data e Placement. Decide Home Stamp e Replica Stamps de Merchants, Terminais e Devices.                                     |
| **Svalinn**                           | PKI global e plano de identidade. Emite certificados de devices e workloads, publica CRLs, fundamenta Zero Trust.                         |
| **Heimdall**                          | Serviço de Edge Discovery. Gera e assina Topology Maps usados pelo Muninn para roteamento.                                                |
| **Sindri**                            | Orquestrador Global de Infraestrutura. Provisiona e rotaciona Stamps via Crossplane + Cluster API.                                        |
| **Brokkr**                            | Operador local em cada Stamp. Cria, escala e cura UBCs através de CRDs declarativas.                                                      |
| **Topology Map**                      | JSON assinado descrevendo Home Cell e Spare Cells para um Merchant, utilizado pelo Muninn.                                                |
| **Home Stamp / Home Cell**            | Stamp / UBC primário ao qual um Merchant está associado.                                                                                  |
| **Replica Stamp / Spare Cell**        | Stamp / UBC alternativo utilizado em cenários de failover ou leitura.                                                                     |
| **SiP (Stand-in Processing)**         | Modo de contingência onde o Sidecar bufferiza comandos localmente quando o banco está indisponível.                                       |
| **Event Sourcing**                    | Padrão em que o estado é derivado de um Journal imutável de eventos, não de updates destrutivos.                                          |
| **CQRS**                              | Separação entre caminho de escrita (Journal) e caminho de leitura (projeções e caches).                                                   |
| **Mitose de UBC**                     | Processo pelo qual o Brokkr cria novas células completas (compute + dados + rede) em resposta a saturação.                                |
| **Stamp Expansion**                   | Criação de um novo Stamp (cluster físico completo) pelo Sindri, baseada em capacidade regional.                                           |
| **CSLB (Client-Side Load Balancing)** | Modelo em que o próprio cliente decide a UBC a ser utilizada, com base em topologia assinada.                                             |

---

### 2.1 Regra Universal de Fonte de Verdade Única (SSOT)

O ecossistema Bifrost adota o modelo de **Fonte de Verdade Única (Single Source of Truth – SSOT)** para todos os Golden Templates e documentos derivados.

- **Golden Template Bifrost (este arquivo)**  
  É a fonte de verdade para princípios arquiteturais globais, glossário ubíquo, modelo celular, topologia multi-stamp, padrões globais de segurança, observabilidade, IaC e ADRs globais.

- **Golden Templates filhos (Huginn, Yggdrasil, Vanir, Svalinn, Heimdall, Muninn, Sindri, Brokkr)**  
  São fontes de verdade apenas para responsabilidades, contratos, regras e decisões **locais** de cada subsistema. Eles **herdam** princípios e glossário globais deste documento e **não devem redefini-los**.

- **SADs e documentos de solução (ex.: Bifrost.md)**  
  São fontes de verdade para **implementação concreta**, versões, parâmetros, configurações, métricas e diagramas operacionais. Eles **referenciam** este Golden Template, em vez de duplicar conteúdo conceitual.

**Regra de ouro:**  
Cada conceito, definição, princípio, fluxo canônico global ou ADR deve existir **em um único documento** do conjunto.  
Os demais arquivos apenas **referenciam** a sua fonte de verdade, sem reescrever o conteúdo.

## 3. Papel do Bifrost no Ecossistema e Bounded Contexts

### 3.1 Visão Macro (Sistema vs. Mundo Externo)

O Bifrost se posiciona como uma camada de **infraestrutura de pagamentos** entre:

- Lojistas (Merchants);
- Gateways legados ou integrações de plataformas;
- Redes bancárias e adquirentes (ISO8583, APIs, etc.).

Ele expõe um **SDK oficial (Muninn)** e/ou APIs gRPC/HTTP que encapsulam:

- Roteamento inteligente por topologia;
- Segurança mTLS e identidade forte;
- Processamento orquestrado de transações;
- Consistência financeira com event sourcing.

### 3.2 Bounded Contexts principais

O Bifrost é dividido em contextos delimitados, cada um com seu próprio Golden Template:

- **Edge Integration & Client-Side Load Balancing** → Muninn & Heimdall
- **Payments Core & Orchestration** → Huginn (+ Yggdrasil Sidecar)
- **Global Data Plane / Data Mesh** → Yggdrasil
- **Master Data & Placement Plane** → Vanir
- **Security & PKI Plane** → Svalinn
- **Infrastructure Orchestration Global** → Sindri
- **Infrastructure Orchestration Local (por Stamp)** → Brokkr

O papel deste Golden Template é **harmonizar** decisões entre esses contextos.

---

## 4. Arquitetura Sistêmica (Golden View)

### 4.1 Mapa de Subsistemas

| Subsistema    | Tipo                             | Macro-Papel                                                                                         |
| ------------- | -------------------------------- | --------------------------------------------------------------------------------------------------- |
| **Muninn**    | Client-SDK-Spec                  | Implementa roteamento, mTLS, failover, idempotência na borda.                                       |
| **Heimdall**  | Edge-Discovery-Spec              | Gera e assina Topology Maps, distribui via CDN, coordena Seed Nodes.                                |
| **Huginn**    | Application-Orchestrator-Spec    | Orquestra o fluxo de autorização, estorno, captura e reversão; aplica risco e regras.               |
| **Yggdrasil** | Data-Platform-Spec               | Provê Data Plane global, Sidecar local, SiP, cache, replicação e futuro Core Node de consenso.      |
| **Vanir**     | Control-Plane-Spec               | Mantém Master Data, decide placement (Home/Replica Stamp), publica eventos de catálogo e topologia. |
| **Svalinn**   | Security-Control-Plane-Spec      | Emite e revoga certificados, distribui CRLs, ancora a identidade criptográfica.                     |
| **Sindri**    | Control-Plane-Spec               | Provisiona e rotaciona Stamps físicos com Kubernetes + bancos distribuídos.                         |
| **Brokkr**    | Infrastructure-Orchestrator-Spec | Gerencia ciclo de vida de UBCs dentro de cada Stamp, baseado em métricas e políticas.               |

### 4.2 Princípios Arquiteturais Universais

Princípios herdados e consolidados de todos os templates:

1. **Zero Trust extremo**

   - Nenhum componente confia no perímetro de rede;
   - mTLS obrigatório em todos os fluxos internos e externos.

2. **Statelessness no Compute Crítico (Huginn, Heimdall, Vanir API)**

   - Estado persistente é responsabilidade do Yggdrasil (via Sidecar) e bancos distribuídos.

3. **Sidecar como fronteira de dados**

   - Aplicações (como Huginn) **nunca** conversam direto com o banco;
   - O Sidecar controla pooling, roteamento, cache, SiP e consistência.

4. **CDN-First no Edge (Heimdall + Muninn)**

   - Topologia é tratada como conteúdo estático assinado;
   - Evita SPOFs de control plane no caminho crítico do cliente.

5. **Mitose como mecanismo de escala**

   - **Brokkr** escala horizontalmente via criação de novas UBCs;
   - **Sindri** escala fisicamente via criação de novos Stamps.

6. **Event Sourcing como base de integridade financeira**

   - Nenhum update destrutivo em estado crítico;
   - Eventos imutáveis no Journal, projeções para leitura.

7. **Read-Your-Own-Writes garantido pelo Sidecar**

   - Escrita no Journal seguida de atualização imediata do cache local;
   - Garante consistência observada pelo usuário logo após o comando.

8. **Failover determinístico sem load balancer central**

   - Roteamento é decidido no cliente (CSLB) com base em topologia assinada;
   - Fallbacks bem definidos (Home → Spare → Seed → Panic).

9. **Multi-Stamp com isolamento de Blast Radius**

   - Falhas de um Stamp não se propagam automaticamente para outros;
   - Capacidade agregada por região é composta por múltiplos Stamps.

10. **Infraestrutura declarativa**
    - Sindri, Brokkr, Yggdrasil, Vanir e afins se apoiam em CRDs, Crossplane, CAPI, Helm e GitOps.

---

## 5. Fluxos Canônicos do Bifrost

### 5.1 Fluxo de Pagamento (Happy Path)

1. **Discovery**

   - O Muninn obtém o Topology Map para o Merchant (via CDN/Heimdall).
   - Valida a assinatura (ES256) usando o keyring embarcado.

2. **Roteamento (CSLB)**

   - Escolhe a Home Cell (UBC primária) com base na topologia e estratégia (sticky, geo-aware, etc.).

3. **Conexão mTLS**

   - Estabelece conexão mTLS com o Gateway/Ingress da UBC.

4. **Orquestração (Huginn)**

   - Huginn recebe a requisição de autorização;
   - Pede contexto agregado ao Yggdrasil Sidecar (Merchant, Device, limites, etc.);
   - Aplica regras de negócio e risco local;
   - Escolhe o conector ISO8583.

5. **I/O de Dados (Yggdrasil Sidecar)**

   - Sidecar faz append do evento `AUTHORIZED` no Journal (YugabyteDB);
   - Atualiza caches L1/L2;
   - Triggers de projeção atualizam leituras.

6. **Integração com Adquirente**

   - Conector ISO8583 fala com o banco/adquirente;
   - Resposta é enviada ao Huginn, que responde ao SDK.

7. **Observabilidade**
   - Métricas de latência, aprovação, falhas, etc., são exportadas via OTel;
   - Traces conectam SDK → Heimdall → Huginn → Sidecar → YugabyteDB → Conector.

### 5.2 Fluxo de Criação de Merchant (Onboarding)

1. Merchant é criado no **Vanir** (Master Data).
2. Vanir executa o **Placement Engine** e decide um Home Stamp.
3. Vanir publica **Catalog Events** + **Topology Events**.
4. **Sindri** e **Brokkr** garantem que exista capacidade (Stamp + UBC) para acomodar o Merchant.
5. **Heimdall** inclui o Merchant no Topology Map global e assina o documento.
6. **Muninn** passa a conseguir descobrir e usar a nova rota.

### 5.3 Fluxo de Expansão de Infra (Scale Out Global)

1. Prometheus/Thanos indicam saturação regional de Stamps (via métricas consolidadas dos Brokkrs).
2. **Sindri** decide criar um novo Stamp na região.
3. Crossplane cria rede (VPC, Subnets, NAT, etc.); CAPI cria o cluster Kubernetes.
4. Yugabyte Operator e stack base são instalados; Brokkr é deployado no novo Stamp.
5. O Stamp é registrado no Vanir (capacidade) e no Heimdall (topologia física).
6. **Vanir** passa a considerar o novo Stamp nas próximas decisões de placement.

### 5.4 Fluxo de Mitose de UBC (Scale Out Local)

1. **Brokkr** observa métricas de uma UBC (CPU/TPS/latência) via Prometheus.
2. Política (`CellAutoscaler`) indica necessidade de **Mitose**.
3. Brokkr executa `The Forge`:
   - Cria namespace;
   - Cria schemas/roles no YugabyteDB;
   - Gera segredos;
   - Deploy de Huginn + Sidecar + conectores.
4. Nova UBC entra em `Active`.
5. Heimdall recebe evento `CellUp` e passa a incluir a célula em Topology Maps (como Spare ou, futuramente, Home).

---

## 6. Padrões Globais de Observabilidade

Consolidações dos templates de Huginn, Yggdrasil, Heimdall, Sindri, Brokkr, Vanir, Muninn e Svalinn.

### 6.1 Métricas Essenciais

**Negócio / Domínio:**

- `payment_approval_rate{acquirer,region}`
- `payment_volume_total{status,currency}`
- `ghost_transactions_total`
- `blind_reversal_total`

**Infra / Plataforma:**

- `ubc_active_total{stamp,region}`
- `stamp_capacity_usage_ratio{region}`
- `brokkr_provisioning_errors_total`
- `sindri_provisioning_latency_seconds`
- `yugabytedb_write_latency_p99`
- `sip_trigger_count{stamp,ubc}`
- `topology_generation_seconds`
- `sdk_topology_fetch_success_rate`

### 6.2 Logs

- Formato estruturado (JSON);
- Campos comuns: `trace_id`, `span_id`, `ubc_id`, `stamp_id`, `merchant_id` (tokenizado), `component`, `event`;
- Proibição explícita de dados sensíveis (PAN, CVV, Track2, etc.).

### 6.3 Tracing

- O trace raiz inicia no Muninn (SDK) quando possível;
- Cada componente insere `ubc_id`, `stamp_id`, `placement_info` como atributos;
- Importante para diagnosticar problemas de roteamento e placement.

---

## 7. Padrões Globais de Segurança (Svalinn + Herança)

Princípios herdados do Golden Template Svalinn e aplicados globalmente:

1. **mTLS em tudo**

   - Todos os canais entre componentes Bifrost usam certificados emitidos pelo Svalinn.

2. **Root CA offline**

   - Root nunca é exposta diretamente; operação via CAs intermediárias (Vault).

3. **Certificados de Device e Workload**

   - Muninn: Device Cert;
   - Pods Kubernetes: Workload Cert (cert-manager).

4. **CRLs distribuídas globalmente**

   - Svalinn gera CRL;
   - Heimdall pode participar da distribuição cacheada em CDN.

5. **Rotação automática**

   - SDKs rotateiam certificados periodicamente (ex.: 30/90 dias);
   - Workloads são renovados via cert-manager, sem downtime.

6. **Integração com Vanir e Keycloak**
   - Onboarding de device é amarrado a um Merchant/Device ID no Vanir;
   - Validação de Activation Code via Keycloak/Portal.

---

## 8. Padrões Globais de Deploy

### 8.1 Kubernetes Everywhere

- Todos os workloads críticos rodam em Kubernetes:

  - Huginn, Yggdrasil Sidecar, Heimdall, Vanir, Sindri, Brokkr, Svalinn, conectores, stacks de observabilidade.

- Stacks:
  - **Sindri**: Crossplane + CAPI + operadores de banco;
  - **Brokkr**: CRDs para UBC + Autoscaler;
  - **Yggdrasil**: Operators para DB + Sidecars;
  - **Heimdall**: APIs + Publishers;
  - **Vanir**: API + CDC workers;
  - **Svalinn**: API + CRL distributor.

### 8.2 Namespaces e Domínios

Organização típica:

- `bifrost-control-plane` (Sindri, Vanir, Yggdrasil Controller);
- `bifrost-security` (Svalinn, Vault, cert-manager);
- `bifrost-observability` (Prometheus, Thanos, OTel collector);
- `bifrost-edge` (Heimdall, Seed Servers);
- `bifrost-stamp-<id>-ubc-*` (UBCs geridas pelo Brokkr).

---

## 9. Matriz Global de Dependências

Visão macro (simplificada):

| De                | Para                     | Tipo    | Observação                                                 |
| ----------------- | ------------------------ | ------- | ---------------------------------------------------------- |
| Muninn            | Heimdall                 | Crítica | Sem topologia, não há roteamento (fallback em Seed Nodes). |
| Muninn            | Svalinn                  | Crítica | Onboarding e rotação de certificados.                      |
| Muninn            | UBC (Huginn)             | Crítica | Caminho de pagamento.                                      |
| Heimdall          | Vanir                    | Alta    | Depende de topologia e placement atualizados.              |
| Heimdall          | Brokkr                   | Alta    | Recebe eventos de `CellUp`/`CellDown`.                     |
| Huginn            | Yggdrasil Sidecar        | Crítica | Sem Sidecar, Pod não deve operar.                          |
| Yggdrasil Sidecar | YugabyteDB               | Crítica | Falha prolongada aciona SiP.                               |
| Brokkr            | Sindri                   | Média   | Depende do Stamp estar pronto e saudável.                  |
| Sindri            | Cloud Provider APIs      | Crítica | Criação de rede e clusters.                                |
| Vanir             | YugabyteDB (Master Data) | Crítica | Sem Master Data, placement fica inconsistente.             |
| Svalinn           | Vault                    | Crítica | Fonte de verdade de chaves e certificados.                 |

---

## 10. ADRs Globais do Bifrost

Conjunto mínimo de ADRs globais que governam o sistema como um todo (exemplos):

- **ADR-BIFROST-01** — Modelo Celular Bio-Inspirado
- **ADR-BIFROST-04** — Adoção de YugabyteDB como DB distribuído transacional
- **ADR-BIFROST-06** — Alinhamento Event Sourcing + LSM Tree
- **ADR-BIFROST-07** — Everything on Kubernetes
- **ADR-BIFROST-08** — Topologia Multi-Stamp e Blast Radius
- **ADR-BIFROST-09** — Edge-First e Client-Side Load Balancing
- **ADR-BIFROST-11** — Event Sourcing no Caminho Crítico de Pagamento
- **ADR-BIFROST-21** — Dragonfly como Cache L2 padrão
- **ADR-BIFROST-23** — Uso de LocalStack em ambientes de desenvolvimento

Cada ADR específico de subsistema (Huginn, Yggdrasil, etc.) deve referenciar estes ADRs globais quando houver dependência direta.

---

## 11. Uso deste Golden Template

Este Golden Template do Bifrost deve ser utilizado quando:

- Criando ou atualizando **Golden Templates filhos** (Huginn, Muninn, etc.);
- Criando novos documentos de Arquitetura de Solução (SAD) por região, cliente ou versão;
- Conduzindo **auditorias de consistência arquitetural** entre subsistemas;
- Definindo **estratégias multi-cloud** ou multi-região;
- Elaborando **prompts de IA** para revisão do ecossistema como um todo.

Qualquer decisão arquitetural relevante em um dos subsistemas **não pode contradizer** este Golden Template.  
Sempre que isso ocorrer, há duas opções:

1. Atualizar este Golden Template, com ADRs globais justificando a mudança;
2. Ajustar o subsistema para voltar à conformidade com este documento.

---

## 12. Próximas Extensões

Este Golden Template pode ser estendido com:

- Versão **Enterprise**, contendo:
  - Diagramas C4 completos (Context, Containers, Components);
  - Diagramas de sequência para fluxos críticos (Autorização, Mitose, Expansão de Stamp);
  - Tabelas detalhadas de SLOs por domínio (Edge, Data, Infra, Segurança);
- Anexos com **árvore de diretórios** para repositórios Git (infra, app, data);
- Especificações complementares para sistemas satélites (ex.: Mimir, Console Admin, Bifrost CLI).

Este documento é a espinha dorsal conceitual. Toda vez que o Bifrost “evoluir de fase”, este Golden Template deve ser revisado e versionado.
