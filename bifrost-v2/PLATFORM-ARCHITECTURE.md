# Bifrost Platform — Architecture Overview v2

> Documento global consolidado. Cada módulo referencia este documento em vez de repetir conteúdo.

---

## 1. Visão Geral

**Bifrost** é uma plataforma global de **Payments-as-Infrastructure** desenhada sob uma **Arquitetura Celular Bio-Inspirada**.

Na mitologia nórdica, Bifrost é a ponte arco-íris que conecta Midgard (Terra) a Asgard (Reino dos Deuses). Analogamente, esta plataforma é a ponte segura e resiliente que conecta o mundo físico dos pagamentos (Lojistas / Portadores) ao mundo digital do processamento financeiro (Bancos / Adquirentes).

**Diferenciais arquiteturais:**
- Inteligência de roteamento empurrada para a borda (Muninn + Heimdall)
- Memória de dados imutável e verificável (Yggdrasil Chain)
- Infraestrutura física auto-organizada em Stamps (Sindri + Brokkr)
- Segurança garantida por consenso e identidade (Svalinn PoA)

Entrega infraestrutura lógica dedicada (Single-Tenant Logic) sobre substrato físico compartilhado (Multi-Tenant Physical), alicerçada em quatro pilares:

1. **Edge-First:** Roteamento CSLB no SDK, eliminando Load Balancers centralizados
2. **Locality-Aware:** Processamento na região do Home Stamp garantindo latência sub-200ms
3. **Survival Units:** Cada Cell processa vendas offline quando desconectada da backbone
4. **Infraestrutura Orgânica:** Escala via mitose em dois níveis (Cells e Stamps)

---

## 2. Arquitetura Celular

O sistema implementa dois níveis de isolamento:

### Nível Macro: Stamps
- **Stamp:** Unidade física padrão = 1 Cluster Kubernetes + 1 Instância YugabyteDB + 1 VPC
- **Stamp-MGMT:** Stamp especial para Control Plane Global (Vanir, Sindri, Heimdall, Svalinn)
- **Region:** Fronteira geográfica contendo múltiplos Stamps

### Nível Micro: Células
- **Cell (Célula):** Unidade lógica atômica dentro de um Stamp, processa um ou mais Tenants
- **Home Stamp:** Stamp designado como residência principal do Merchant
- **Spare Cells:** Células alternativas em outros Stamps para failover

**Implicações no Código:**
- Serviços não compartilham banco de dados entre Stamps
- Comunicação inter-domínios via **gRPC** (síncrono) ou **RabbitMQ** (assíncrono)
- Todo request carrega `Tenant-ID` para roteamento determinístico

---

## 3. Stack Tecnológico Global

| Domínio | Componente | Tecnologia | Justificativa |
|---------|-----------|-----------|--------------|
| **Client & Edge** | Muninn SDK | Kotlin, Swift, C++, Node.js, Go | Cobertura multi-plataforma com CSLB |
| | Discovery | Heimdall + MinIO + CDN | Mapas JSON assinados, distribuição global |
| **Compute** | Runtime | Java 21 + Quarkus 3.17.x | Core services (Huginn, Yggdrasil, Vanir, Forseti) |
| | Orquestração | Kubernetes 1.29+ | Padrão universal, Stamps e StatefulSets |
| | Protocolos | gRPC + Protobuf | Eficiência, contratos fortes, streaming |
| | Compatibilidade | ISO 8583 / TCP | Adquirentes tradicionais |
| **Data Plane** | Banco | YugabyteDB 2.20.x | Geo-scale, SQL distribuído |
| | Ledger | Yggdrasil Core | Blockchain privada (Proof-of-Authority) |
| | Master Data | Vanir (Quarkus) | Fonte de verdade para Merchants/Devices |
| | Cache L2 | Dragonfly 1.21.x | Proteção de DB, projeções de leitura |
| | Eventos | RabbitMQ 3.13.x | Mensageria assíncrona cross-Stamp |
| **Infra & Ops** | Automation Global | Sindri + Crossplane + CAPI | IaC multi-cloud |
| | Automation Local | Brokkr (Operator) | Gestão de Cells via reconciliation loops |
| **Security** | PKI & mTLS | Svalinn + Vault + cert-manager | Identidade criptográfica (SPIFFE/SPIRE) |
| | Auth Humana | Keycloak | Gestão backoffice via OIDC |
| | Object Storage | MinIO (Stamp-MGMT) | S3-compatível, mapas, CRLs, artefatos |
| **Observability** | Stack Global | Prometheus + Thanos + Loki + Tempo | Telemetria centralizada, retenção global |

**Princípio:** Cloud-Agnostic + Everything on Kubernetes + Polyglot Controlado

---

## 4. Módulos v2 (Catálogo)

| Módulo | Domínio | Descrição | Stack |
|--------|---------|-----------|-------|
| 🐦 **Huginn** | Payments Core | Orquestrador de transações e executor de Smart Contracts | Java 21 + Quarkus |
| 🌳 **Yggdrasil** | Data Plane | Plataforma de dados unificada com Merkle proofs e blockchain privada | Java 21 + Quarkus |
| 📱 **Muninn** | Client SDK | SDK para terminais, dispositivos móveis e PoA com CSLB | Kotlin/Swift/C++/Node.js/Go |
| 👁 **Vanir** | Control Plane | Oracle de Master Data e Motor de Placement | Java 21 + Quarkus |
| 🛡️ **Svalinn** | Security | PKI, mTLS e Autoridade de Consenso (PoA) | Java 21 + Quarkus |
| 👁‍🗨 **Heimdall** | Discovery | Serviço de descoberta e distribuição de topologia assinada | Java 21 + Quarkus |
| 🔥 **Sindri** | Infrastructure | Provisionador global de Stamps (IaC) | Go 1.22+ |
| ⚒️ **Brokkr** | Infrastructure | Kubernetes Operator para gestão de Cells | Go 1.22+ |
| ⚗️ **Mimir** | Control Plane | Protocol Center (EMV, BIN, CAPK) | Java 21 + Quarkus |
| ⚖️ **Forseti** | Data Plane | Financial Settlement Engine (liquidação e reconciliação) | Java 21 + Quarkus |

---

## 5. Padrões de Comunicação

### Síncrono (gRPC)
- **Intra-Stamp:** Huginn → Yggdrasil Sidecar (localhost, < 5ms)
- **Inter-Stamp:** Muninn → Gateway Cell (mTLS, < 150ms)
- **Control:** Sindri ↔ Brokkr (reconciliation)

### Assíncrono (RabbitMQ)
- **Master Data:** Vanir → Stamps (replicação de catálogo)
- **Eventos:** Transações → Settlement (Forseti)
- **Observabilidade:** Sidecars → Central Collector

### REST
- **APIs Públicas:** Clientes → Bifrost (backoffice, admin)
- **Discovery:** SDK → Heimdall (mapas de topologia)

---

## 6. Observabilidade (Padrão Global)

### Distribuído
- **Traces:** OpenTelemetry SDK → OTLP gRPC → Jaeger/Tempo
- **Métrica:** Prometheus no Stamp + Thanos (Stamp-MGMT) para agregação global
- **Logs:** Structured JSON → Loki/Elasticsearch

### Spans Obrigatórios (Transação)
```
transaction.process (ROOT)
├── message.parse
├── message.validate
├── rule.decision
├── transaction.persist
├── message.pack
└── message.send
```

**Atributos:** `iso.mti`, `iso.stan`, `iso.response_code`, `merchant_id`, `transaction_type`

### Métricas Douradas (RED)
- **Rate:** TPS por Cell, Stamp, Região
- **Errors:** Taxa de erros 4xx/5xx por rota
- **Duration:** p50/p95/p99 de latência

### SLOs Alvo
- 99.95% disponibilidade mensal no `/authorize`
- p99 latência < 200ms por região
- 99.99% integridade de assinatura de mapas

---

## 7. Segurança Baseline

### Zero Trust
- **Dispositivos:** mTLS com certificados emitidos por Svalinn (Device Identity)
- **Workloads:** mTLS via SPIFFE/SPIRE + cert-manager
- **Usuários:** OIDC via Keycloak (admin apenas)

### Classificação de Dados Sensíveis
| Dado | Nível | Logar? | Persistir? | API? |
|------|-------|--------|-----------|------|
| PAN | RESTRITO | Mascarado 6+4 | Mascarado 6+4 | Mascarado 6+4 |
| PIN Block | PROIBIDO | ❌ | ❌ | ❌ |
| CVV/CVC | PROIBIDO | ❌ | ❌ | ❌ |
| Track Data | PROIBIDO | ❌ | ❌ | ❌ |

**Regra de Ouro:** Se tem dúvida, trate como PROIBIDO.

### Container Security
- **Non-root:** USER 1001
- **Read-only:** filesystem read-only, emptyDir para /tmp
- **Capabilities:** DROP ALL
- **Secrets:** Kubernetes Secrets, nunca hardcoded

---

## 8. Fluxos Críticos da Plataforma

### Fluxo de Autorização (Happy Path)
1. **Discovery (SDK):** Muninn baixa mapa do Heimdall, valida assinatura ES256
2. **CSLB (SDK):** Cliente escolhe Home Cell com fallback para Spare Cells
3. **Transação (Huginn):** Recebe request mTLS, valida campos, aplica regras
4. **Data (Sidecar):** Lê master data (cache L1 → L2 → YugabyteDB), escreve evento
5. **Resposta:** Retorna approval/denial, atualiza projeções
6. **Consenso (Background):** Sidecar agrupa transações em bloco, assina com Validator ID, publica no Ledger

### Ciclo de Selagem de Bloco (PoA)
1. **Acumulação:** Proposer agrupa N transações em micro-batch
2. **Merkle:** Calcula root hash
3. **Assinatura:** Sign(BlockHeader) com chave privada (Validator ID)
4. **Publicação:** Publica em Yggdrasil Ledger
5. **Validação:** Svalinn verifica assinatura, Yggdrasil appenda ao chain

### Fluxo de Onboarding
1. **Cadastro Lógico:** Backoffice → Vanir (Master Data)
2. **Placement:** Vanir consulta capacidade via Sindri, designa Home Stamp
3. **Provisionamento:** Brokkr cria/reutiliza Cell, aplica Cell Template
4. **Topologia:** Eventos CellUp → Heimdall Publisher → Mapas no MinIO Global
5. **Ativação:** Terminal gera CSR, envia para Svalinn, recebe X.509
6. **Primeira Transação:** Muninn baixa mapa, conecta mTLS, inicia operação

---

## 9. Referências

### Decisões Arquiteturais
- **ADR-BIF-001:** Arquitetura Celular como modelo de isolamento
- **ADR-BIF-002:** Edge-First com CSLB no SDK (Muninn)
- **ADR-BIF-003:** mTLS Universal via Svalinn
- **ADR-BIF-004:** Yggdrasil Sidecar como único ponto de acesso a dados
- **ADR-BIF-005:** Event Sourcing + immuDB para auditoria imutável

### Documentação Detalhada
- `/Bifrost/docs/Bifrost.md` — Visão geral completa
- `/Huginn/docs/Huginn.md` — Orquestrador de transações
- `/Yggdrasil/docs/Yggdrasil.md` — Data Mesh + Ledger
- `/Muninn/docs/Muninn.md` — SDK do cliente
- `/Vanir/docs/Vanir.md` — Master Data Hub
- `/Svalinn/docs/Svalinn.md` — PKI e Consenso
- `/Heimdall/docs/Heimdall.md` — Discovery Service

### Segurança
- `docs/security/` — Matriz de autenticação, classificação de dados sensíveis
- `docs/iso8583/` — Especificação de mensagens, multi-versão, validação

### Glossário
- `bifrost-v2/docs/glossary.md` — Linguagem ubíqua consolidada
