# Bifrost Platform — Glossário Unificado

> Fonte única de verdade para termos técnicos. Módulos referenciam este documento.
>
> Este glossário consolida a **Linguagem Ubíqua** (Ubiquitous Language) utilizada em toda a plataforma, alinhando engenharia, produto e negócio.

---

## A

| Termo | Definição |
|-------|-----------|
| **AID** | Application Identifier (EMV). Identifica aplicação no chip do cartão (ex: Visa Electron). |
| **Agenda de Recebíveis** | Cronograma de pagamentos futuros devidos ao lojista baseado em transações liquidadas. |
| **Anycast** | Metodologia de rede onde um único IP global roteia tráfego automaticamente para o datacenter mais próximo. |

---

## B

| Termo | Definição |
|-------|-----------|
| **Bifrost** | Plataforma global de Payments-as-Infrastructure. O "sistema como um todo". Na mitologia nórdica, a ponte arco-íris que conecta Midgard (Terra) a Asgard (Deuses). |
| **BIN / IIN** | Bank Identification Number / Issuer Identification Number. Primeiros 6-8 dígitos do cartão que identificam o banco emissor e produto. |
| **Bifrost Chain** | Blockchain privada baseada em Proof-of-Authority mantida pelo Yggdrasil. Garante imutabilidade de transações. |
| **Blind Reversal** | Estorno "às cegas" enviado para Célula de Failover quando a Célula original está offline. Validado por prova criptográfica. |
| **Brokkr** | Operador Local Kubernetes (Cell Lifecycle Manager). Gerencia Células dentro de um Stamp. Ferreiro irmão de Sindri. |
| **Bulkhead** | Padrão de isolamento de falhas. Exemplo: separar processos de conectores diferentes para limitar blast radius. |

---

## C

| Termo | Definição |
|-------|-----------|
| **Captura** | Efetivação de uma autorização previamente concedida, gerando movimento de fundos. |
| **Clearing** | Processo de compensação e confirmação de transação entre bandeiras (Visa, Mastercard) e emissores (Bancos). |
| **Cell / Célula** | Unidade lógica atômica de escala e falha dentro de um Stamp. Contém instâncias do Huginn e recursos associados. Processa um ou mais Tenants. |
| **CNAB** | Padrão brasileiro para arquivos de remessa/retorno bancário (compensação eletrônica). |
| **CQRS** | Command Query Responsibility Segregation. Padrão de separação entre modelos de escrita (Command) e leitura (Query). |
| **CSLB** | Client-Side Load Balancing. Padrão onde o cliente (Muninn SDK) escolhe para qual Célula enviar requisição, eliminando Load Balancers centrais. |
| **CVV / CVC** | Card Verification Value / Card Verification Code. Código de segurança no cartão. PROIBIDO logar, persistir ou retornar em APIs. |

---

## D

| Termo | Definição |
|-------|-----------|
| **D+N** | Prazo de liquidação (ex: D+1 = amanhã, D+30 = 30 dias). Define quando fundos são transferidos ao lojista. |
| **Dead Letter Queue (DLQ)** | Fila para mensagens que falharam após N tentativas de processamento. |
| **Device Identity** | Certificado X.509 emitido pelo Svalinn que identifica de forma criptográfica um dispositivo (Muninn SDK). |
| **Double-Entry Bookkeeping** | Sistema contábil de partidas dobradas: toda transação tem crédito e débito. |

---

## E

| Termo | Definição |
|-------|-----------|
| **EMV** | Europay, Mastercard, Visa. Padrão de segurança para cartões com chip. |
| **Epoch** | Janela de tempo determinística (ex: 1 hora) onde um conjunto fixo de Validadores é autorizado a assinar blocos. |
| **Event Sourcing** | Paradigma onde o estado é derivado de um histórico imutável de eventos. Evento = fato que ocorreu no passado. |

---

## F

| Termo | Definição |
|-------|-----------|
| **Forseti** | Módulo de Settlement e Reconciliação Financeira. Deus nórdico da Justiça. Garante integridade contábil. |
| **Failover** | Processo de comutação automática para recurso redundante quando o principal falha. |

---

## G

| Termo | Definição |
|-------|-----------|
| **Geo-Partitioning** | Estratégia de fixar dados fisicamente em regiões geográficas específicas (Data Residency) para conformidade e latência. |
| **Ghost Transaction** | Transação que deu timeout lógico para o cliente, mas foi aprovada tardiamente pela adquirente. Exige estorno automático. |
| **Global Root Hash** | Hash que representa assinatura criptográfica única do estado global do sistema em dado momento. |
| **Grace Period** | Período de tolerância durante qual operações antigas ainda são aceitas antes de descontinuação. |

---

## H

| Termo | Definição |
|-------|-----------|
| **Heimdall** | Serviço de Discovery que entrega mapas de topologia assinados para clientes. Vigia mitológico das bifrost. |
| **Home Stamp** | Stamp designado como residência principal de um Merchant, onde dados quentes são armazenados. |
| **Huginn** | Orquestrador de transações (Compute Shard stateless). Executa lógica de domínio e regras de negócio. Corvo mitológico do "Pensamento". |

---

## I

| Termo | Definição |
|-------|-----------|
| **Idempotente** | Operação cuja execução múltipla produz mesmo resultado que execução única. Essencial para retries. |
| **Idempotency Key** | Token único por requisição que garante processamento exato uma vez mesmo se enviado múltiplas vezes. |
| **ISA (Interoperability Specification)** | Especificação de interoperabilidade entre bandeiras para garantir compatibilidade. |

---

## J

| Termo | Definição |
|-------|-----------|
| **Jitter** | Atraso aleatório introduzido em retries para evitar Thundering Herd (problema da manada). |
| **Journal / Event Journal** | Histórico imutável de eventos armazenado no banco que alimenta projeções. |

---

## K

| Termo | Definição |
|-------|-----------|
| **KYB / KYC** | Know Your Business / Know Your Customer. Processo de validação e verificação de identidade. |

---

## L

| Termo | Definição |
|-------|-----------|
| **Ledger (Global Ledger)** | "Coração Imutável". Banco criptográfico (immuDB) armazenando histórico auditável de BlockHeaders. Fonte de verdade do sistema. |
| **Locality-Aware** | Capacidade do sistema reconhecer origem da chamada e rotear para infraestrutura física mais próxima dos dados. |

---

## M

| Termo | Definição |
|-------|-----------|
| **Master Data** | Dados cadastrais imutáveis: Merchants, Devices, Products. Gerenciados pelo Vanir. |
| **MDR** | Merchant Discount Rate. Taxa percentual cobrada do lojista sobre cada transação. |
| **Merkle Root** | Hash raiz de Merkle Tree que resume criptograficamente lote de transações (Bloco), permitindo verificação leve. |
| **Merkle Tree** | Estrutura de dados onde cada nó é hash de seus filhos. Permite verificação eficiente e segura de grandes volumes. |
| **Merkle Proof** | Prova criptográfica que permite verificar se dado faz parte do Ledger sem baixar banco inteiro. |
| **Mimir** | Módulo de Protocolo e EMV. Protocol Center (BIN, CAPK, regras de roteamento). |
| **Muninn** | SDK inteligente que roda no dispositivo cliente. Responsável por coleta de dados, CSLB e verificação de provas. Corvo mitológico da "Memória". |
| **mTLS** | Mutual TLS. Autenticação criptográfica bidirecional entre cliente e servidor. |

---

## N

| Termo | Definição |
|-------|-----------|
| **Namespace (K8s)** | Isolamento lógico dentro de cluster Kubernetes. Cada Cell roda em namespace próprio. |
| **Network Policy** | Policy de Kubernetes para controlar tráfego entre Pods (Firewall nativo K8s). |

---

## O

| Termo | Definição |
|-------|-----------|
| **Oracle Pattern** | Padrão onde serviço centralizado (Vanir) fornece "verdade" sobre estado do sistema. |
| **OTLP** | OpenTelemetry Line Protocol. Protocolo gRPC para enviar traces, métricas e logs. |

---

## P

| Termo | Definição |
|-------|-----------|
| **Panache Repository** | ORM pattern do Quarkus para acesso a dados com DAO automático. |
| **PAN** | Primary Account Number. Número completo do cartão. RESTRITO: mascarar em logs e APIs. |
| **panToken** | Envelope criptografado (E2EE) contendo dados sensíveis do cartão. SDK não tem chave para abri-lo. |
| **PIN Block** | Bloco criptografado contendo PIN. PROIBIDO logar em qualquer situação. |
| **Placement** | Decisão de qual Stamp será Home Stamp de um Merchant. Baseada em regras e capacidade. |
| **PoA / Proof-of-Authority** | Mecanismo de consenso privado onde Validadores pré-aprovados assinam blocos. |
| **Projection / Projeção** | Visão normalizada e otimizada para leitura de entidades, atualizada via eventos. |

---

## Q

| Termo | Definição |
|-------|-----------|
| **QoS (Quality of Service)** | Classe de garantias de CPU/memória no Kubernetes: Guaranteed, Burstable, BestEffort. |

---

## R

| Termo | Definição |
|-------|-----------|
| **Record (Java 21)** | Classe imutável com geração automática de getters, equals, hashCode. Ideal para DTOs. |
| **Reconciliation** | Processo de verificação que dados contábeis combinam entre duas fontes. |
| **Region** | Fronteira geográfica contendo múltiplos Stamps. Exemplo: BR-South, BR-Southeast. |
| **Response Code (RC)** | Código de duas letras ISO 8583 indicando resultado: "00" (aprovado), "51" (saldo insuficiente), etc. |
| **Reversal** | Cancelamento/desfazimento de transação anterior, enviado explicitamente. |

---

## S

| Termo | Definição |
|-------|-----------|
| **Sidecar / Yggdrasil Sidecar** | Proxy de dados acoplado ao Pod do Huginn/Client. Resolve cache L1, mTLS com DB, localização de dados e bufferização (SiP). |
| **Sidecar Pattern** | Padrão onde serviço auxiliar (Sidecar) é deployado junto com aplicação principal no mesmo Pod. |
| **SiP / Stand-in Processing** | Modo de contingência onde transações são aceitas e bufferizadas localmente quando banco distribuído está indisponível. |
| **SLI / Service Level Indicator** | Métrica mensurável de performance (ex: p99 latência < 200ms). |
| **SLO / Service Level Objective** | Meta de business (ex: 99.95% uptime mensal). |
| **SLA / Service Level Agreement** | Contrato de garantia com penalidades. |
| **Spare Cell** | Célula alternativa em outro Stamp para failover automático. |
| **Stamp** | Unidade de deploy física padrão: 1 Cluster Kubernetes + 1 Instância YugabyteDB + 1 VPC em região específica. |
| **Stamp-MGMT** | Stamp especial dedicado ao Control Plane Global: Vanir, Sindri, Heimdall, Svalinn, MinIO, RabbitMQ Global. |
| **StatefulSet (K8s)** | Tipo de workload K8s para aplicações com estado persistente (BD, caches). Mantém identidade de Pod. |
| **Survival Unit** | Conceito arquitetural onde cada Cell pode sobreviver sozinha (modo offline) desconectada do resto do mundo. |
| **Svalinn** | Autoridade de Certificação (CA) e Gestão de Identidade. Emite mTLS certs e Validator IDs. Escudo Solar mitológico. |

---

## T

| Termo | Definição |
|-------|-----------|
| **TID** | Terminal ID. Identificador único de terminal (8 caracteres). |
| **Topology / Topologia** | Mapa de onde dados residem e como rotear requisições (mantido por Heimdall e Yggdrasil). |
| **Track Data** | Dados magnéticos do cartão (Track 1 ou Track 2). PROIBIDO logar e persistir. |
| **Transaction Context** | Contexto por-transação com metadados (mti, stan, merchant_id, etc.). |
| **TPS / Transactions Per Second** | Métrica de throughput. Transações processadas por segundo. |

---

## U

| Termo | Definição |
|-------|-----------|
| **Ubiquitous Language** | Linguagem comum entre domínio (negócio) e código que elimina ambiguidade. |
| **Underwriting** | Processo de análise e aprovação de risco para onboarding de Merchant. |

---

## V

| Termo | Definição |
|-------|-----------|
| **Validator ID** | Identidade criptográfica (X.509 SVID) emitida pelo Svalinn que autoriza Sidecar a assinar blocos. |
| **Vanir** | Hub de Master Data e Placement. Fonte única de verdade para Merchants, Devices, configurações. Deuses nórdicos da Sabedoria. |
| **Version (ISO 8583)** | Versão do padrão: 1987, 1993 (4 dígitos MTI) ou 2021 (3 dígitos MTI). |

---

## W

| Termo | Definição |
|-------|-----------|
| **Webhook** | Callback HTTP quando evento específico ocorre (ex: transação aprovada). |
| **World State** | Representação consultável do estado atual do sistema. Derivado matematicamente do Ledger. |

---

## Y

| Termo | Definição |
|-------|-----------|
| **Yggdrasil** | Plataforma de dados unificada com Merkle proofs e blockchain privada. Árvore da Vida mitológica. Contém Ledger Global e World State. |

---

## Z

| Termo | Definição |
|-------|-----------|
| **Zero Trust** | Modelo de segurança onde nenhuma entidade é confiável por padrão. Requer autenticação mútua (mTLS) constante. |

---

## Acrônimos Comuns

| Acrônimo | Significado |
|----------|-----------|
| **API** | Application Programming Interface |
| **AMQP** | Advanced Message Queuing Protocol |
| **CA** | Certificate Authority |
| **CDC** | Change Data Capture |
| **CDI** | Contexts and Dependency Injection |
| **CQRS** | Command Query Responsibility Segregation |
| **CSLB** | Client-Side Load Balancing |
| **CVV** | Card Verification Value |
| **DB** | Database |
| **DLQ** | Dead Letter Queue |
| **E2EE** | End-to-End Encryption |
| **EMV** | Europay Mastercard Visa |
| **gRPC** | gRPC Remote Procedure Call |
| **HTTPS** | HyperText Transfer Protocol Secure |
| **IaC** | Infrastructure as Code |
| **JSON** | JavaScript Object Notation |
| **JWT** | JSON Web Token |
| **K8s** | Kubernetes |
| **KYB** | Know Your Business |
| **KYC** | Know Your Customer |
| **MDR** | Merchant Discount Rate |
| **mTLS** | Mutual TLS |
| **ORM** | Object-Relational Mapping |
| **OTLP** | OpenTelemetry Line Protocol |
| **PAN** | Primary Account Number |
| **PoA** | Proof-of-Authority |
| **PVC** | PersistentVolumeClaim |
| **QoS** | Quality of Service |
| **RC** | Response Code |
| **RBAC** | Role-Based Access Control |
| **RFC** | Request for Comments |
| **SLA** | Service Level Agreement |
| **SLI** | Service Level Indicator |
| **SLO** | Service Level Objective |
| **SiP** | Stand-in Processing |
| **SQL** | Structured Query Language |
| **SPIFFE** | Secure Production Identity Framework for Everyone |
| **SPIRE** | SPIFFE Runtime Environment |
| **STAN** | Systems Trace Audit Number |
| **SVG** | Scalable Vector Graphics |
| **SVID** | SPIFFE Verifiable Identity Document |
| **TID** | Terminal ID |
| **TLS** | Transport Layer Security |
| **TPS** | Transactions Per Second |
| **URL** | Uniform Resource Locator |
| **VPC** | Virtual Private Cloud |
| **YSQL** | Yugabyte SQL |

---

## Referências Cruzadas

- **Componentes:** Bifrost, Huginn, Yggdrasil, Muninn, Vanir, Svalinn, Heimdall, Forseti, Sindri, Brokkr, Mimir
- **Infra:** Stamp, Stamp-MGMT, Cell, Region, Sidecar, Topology
- **Dados:** Master Data, Ledger, World State, Merkle Root, Event Journal, Projection
- **Segurança:** Zero Trust, mTLS, Device Identity, Validator ID, panToken
- **Resiliência:** Survival Unit, SiP, Blind Reversal, Ghost Transaction, Failover
- **Domínio:** Settlement, Clearing, MDR, CNAB, BIN, EMV, AID
- **Padrões:** CQRS, Event Sourcing, Oracle Pattern, Bulkhead, CSLB, Sidecar Pattern
