---
id: SPEC-001
title: Ambiente de Desenvolvimento Local (Stamp-in-a-Box)
phase: 0
services: [transversal]
depends_on: []
status: ready
sources:
  - v1/.dev-environment/DEV_ENV_PLAN.md
  - v1/.dev-environment/overview.md
  - v1/.dev-environment/local-dev.md
  - v1/.dev-environment/dev-env.sh
  - v1/.dev-environment/nuke-infra.sh
  - v1/.dev-environment/local/docker-compose.yml
v2_refs:
  - v2/README.md
  - v2/01-visao-geral.md
  - v2/02-padroes-globais.md
---

# SPEC-001 — Ambiente de Desenvolvimento Local (Stamp-in-a-Box)

## 1. Objetivo

Entregar um ambiente de desenvolvimento local reprodutível ("Stamp-in-a-Box") que simula a topologia v2 do Bifrost em uma única workstation: cluster K3D `bifrost-stamp-dev` para workloads Kubernetes e containers auxiliares (dados, mensageria, segurança, mocks de nuvem) via docker-compose. É a adaptação do legado `v1/.dev-environment` à stack-alvo v2: **PostgreSQL 16 (CloudNativePG) no lugar do YugabyteDB, Kafka 3.7 KRaft no lugar do RabbitMQ e remoção do MinIO** (Heimdall v2 serve mapas de topologia via API assinada, sem object storage).

## 2. Valor de Negócio

- **Problema:** sem um ambiente local padronizado, cada desenvolvedor monta sua stack manualmente, com drift em versões e configurações. O ambiente legado provisionava YugabyteDB, RabbitMQ e MinIO — tecnologias removidas do SAD v6.0.0 — e portanto validava um sistema que não existe mais.
- **Beneficiários:** desenvolvedores dos 7 serviços (Muninn, Heimdall, Svalinn, Vanir, Sindri, Brokkr, Huginn), SRE (mesmo layout de infra em todos os ambientes) e agentes de IA (ambiente determinístico para gerar/testar código).
- **Métrica de sucesso:** `dev-env.sh up` deixa a stack completa saudável em < 10 minutos em uma máquina de 16 GB; fluxo de autorização mockado ponta-a-ponta executa com sucesso (ver §12).

## 3. Escopo

1. **Cluster K3D `bifrost-stamp-dev`** com API server na porta 6550, load balancer em 80/443, Traefik desabilitado (ingress-nginx instalado via Helm) e rede Docker compartilhada `bifrost-dev-net` (herdado do `dev-env.sh` legado).
2. **CloudNativePG Operator** instalado no cluster, com 3 instâncias PostgreSQL 16 declaradas via CRD `Cluster`:
   - `pg-cell-001` — banco por Cell (tabela `payment_events`, `kafka_fallback`);
   - `pg-global` — banco Global do Stamp-MGMT (master data Vanir, topologia);
   - `pg-reporting` — Reporting DB alimentado pelo consumer Kafka.
3. **Containers docker-compose** (`infra/local/docker-compose.yml` reescrito) — lista exata, versões pinadas (proibido `latest`):

   | Container | Imagem (pinada) | Portas host | Healthcheck | Substitui/Remove |
   | :-- | :-- | :-- | :-- | :-- |
   | `bifrost-kafka` | `apache/kafka:3.7.2` (KRaft single-node, `node.id=1`, combined mode) | 9092 (clients), 9093 (controller, só rede interna) | `kafka-broker-api-versions --bootstrap-server localhost:9092` | RabbitMQ (removido) |
   | `bifrost-dragonfly` | `docker.dragonflydb.io/dragonflydb/dragonfly:v1.21.1` | 6379 | `redis-cli PING == PONG` | mantido (versão pinada) |
   | `bifrost-vault` | `hashicorp/vault:1.17.6` (`server -dev`) | 8200 | `vault status` (exit 0) | novo |
   | `bifrost-keycloak` | `quay.io/keycloak/keycloak:24.0.5` (`start-dev`) | 8080 | `GET /health/ready == 200` | mantido |
   | `bifrost-localstack` | `localstack/localstack:3.7` | 4566 | `GET /_localstack/health == 200` | mantido |
   | — | — | — | — | YugabyteDB, MinIO (removidos) |

   Todos na rede `bifrost-dev-net`, com `restart: unless-stopped`, volumes nomeados (`kafka-data`, `dragonfly-data`, `keycloak-data`, `localstack-data`) e limites de memória declarados no compose (Kafka 1 GB, demais 512 MB).

4. **LocalStack Free** com `SERVICES=s3,dynamodb,sqs,sns,lambda,apigateway,sts,iam,cloudformation` e credenciais dummy (`AWS_ACCESS_KEY_ID=test`, `AWS_SECRET_ACCESS_KEY=test`, `AWS_REGION=us-east-1`, `AWS_ENDPOINT=http://localstack:4566`) — usado apenas para validar Terraform e mocks de APIs AWS, conforme `v2/02-padroes-globais.md` §2.5.
5. **Scripts de ciclo de vida** — interface única `dev-env.sh up|down|status|nuke` (evolução dos legados `dev-env.sh up|stop|destroy` e `nuke-infra.sh`, absorvido como subcomando `nuke`). Estrutura de diretórios entregue:

   ```text
   infra/local/
   ├── dev-env.sh               # entrypoint único (bash, set -euo pipefail, sem sudo)
   ├── docker-compose.yml       # 5 containers da tabela do §3.3
   ├── .env.example             # portas e credenciais locais (copiado para .env no primeiro up)
   ├── k8s/
   │   ├── cnpg/                # CRDs Cluster: pg-cell-001.yaml, pg-global.yaml, pg-reporting.yaml
   │   ├── ingress-nginx/       # values.yaml do Helm install
   │   └── observability/       # values do kube-prometheus-stack + OTel (flag --with-observability)
   ├── seeds/
   │   ├── topics.txt           # tópicos Kafka canônicos + .dlt (§3.6)
   │   └── migrations/          # SQL seed do §8 (aplicado via job no cluster)
   └── smoke/
       └── smoke-authorize.sh   # fluxo mockado ponta-a-ponta (§3.8 / §12)
   ```

   Interface dos subcomandos (todos idempotentes; exit code `0` sucesso, `1` falha de execução, `2` pré-requisito ausente):

   | Subcomando | O que faz | Tempo alvo |
   | :-- | :-- | :-- |
   | `up` | Pré-check de ferramentas (docker, k3d, kubectl, helm — falha com exit 2 e mensagem indicando o binário ausente); cria rede `bifrost-dev-net` se não existir; `docker compose up -d` + espera healthchecks; cria cluster K3D se não existir; instala CloudNativePG e ingress-nginx via Helm (`--wait`); aplica CRDs dos 3 bancos; aplica migrations seed; cria tópicos de `seeds/topics.txt`. Flags: `--with-mtls`, `--with-observability` | < 10 min |
   | `down` | Para containers compose e cluster K3D **preservando volumes e dados** (equivale ao legado `stop`) | < 60 s |
   | `status` | Reporta em tabela: containers compose (healthy/unhealthy), nodes K3D, CRDs `Cluster` CNPG (`Ready`), tópicos Kafka existentes vs esperados; exit 0 só se tudo saudável, exit 1 se algo degradado | < 10 s |
   | `nuke` | Destruição completa (cluster, containers, volumes, rede) com confirmação interativa `y/N`; flag `--yes` para CI (porta o legado `nuke-infra.sh`) | < 2 min |

6. **Tópicos Kafka seed** criados no bootstrap — exclusivamente os tópicos canônicos da plataforma (glossário v2/SPEC-002) mais os respectivos `.dlt`; `replication-factor=1` (single-broker local):

   | Tópico | Partições | Chave de partição | Retenção local |
   | :-- | :-- | :-- | :-- |
   | `bifrost.masterdata.changes` | 3 | `merchant_id` | 7 dias |
   | `bifrost.security.certs` | 3 | `device_id` | 7 dias |
   | `bifrost.security.crl` | 1 | `ca_id` | 24 h |
   | `bifrost.security.artifacts` | 1 | `artifact_type` | 7 dias |
   | `bifrost.infra.stamps` | 1 | `stamp_id` | 7 dias |
   | `bifrost.infra.cells` | 3 | `cell_id` | 7 dias |
   | `bifrost.payments.transactions` | 3 | `merchant_id` | 7 dias |
   | `bifrost.reconciliation` | 3 | `merchant_id` | 7 dias |

   É proibido criar variantes fora dessa lista (ex.: `bifrost.topology.*`, `bifrost.payments.transaction.authorized`); o `status` compara os tópicos existentes com essa tabela.
7. **Matriz de ambientes** Local/Dev/Staging/Prod (herdada do `overview.md`) como documento normativo do repositório:

   | Ambiente | Propósito | Tráfego real | Dados sensíveis | Backend do state | CI |
   | :-- | :-- | :-- | :-- | :-- | :-- |
   | Local | Desenvolvimento individual com mocks (LocalStack) | Não | Não | State local | N/A |
   | Dev | Integração entre times; validação funcional | Não | Baixo (sintéticos) | S3/remote com locking | GitHub Actions (`ci-*`) |
   | Staging | Pré-produção; ensaios operacionais | Parcial (shadow/mascarado) | Médio | S3/remote com locking | GitHub Actions (`ci-*`) |
   | Prod | Tráfego de clientes | Sim | Alto | S3/remote com locking | GitHub Actions (`ci-*`) |

8. **Fluxo de autorização mockado** ponta-a-ponta: cliente simulado → ingress → serviço-esqueleto (SPEC-002) → INSERT em `payment_events` no `pg-cell-001` → publish no Kafka → consumer grava no `pg-reporting`.

## 4. Fora de Escopo

- Golden templates dos serviços que rodam sobre o ambiente → **SPEC-002**.
- Provisionamento de ambientes Dev/Staging/Prod em nuvem real → **SPEC-003**.
- Simulação de HA, latência multi-AZ, EKS/RDS/MSK reais (limitação herdada do plano legado; ensaios de resiliência acontecem em Staging).
- Parser ISO 8583 e simulador de adquirente → Fases 1 e 2 (`v3/fase-1-nucleo-iso8583/`, `v3/fase-2-simulador/`).

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Ferramentas | Docker + Docker Compose, k3d, kubectl, Helm, Terraform 1.6+ | Runtime do ambiente |
| Serviço/Infra v2 | CloudNativePG Operator, Kafka 3.7 KRaft, Dragonfly 1.21.1, Vault, Keycloak | Paridade com a stack-alvo do SAD v6.0.0 |
| Spec | Nenhuma | SPEC-001 é raiz da Fase 0 |

## 6. Arquitetura e Design

O ambiente replica em miniatura os Níveis 2 e 3 da topologia v2: o cluster K3D representa simultaneamente o Stamp-MGMT e um Stamp regional (namespaces `bifrost-mgmt` e `bifrost-stamp`); os containers compose fazem o papel das dependências stateful compartilhadas.

```mermaid
graph TB
    subgraph Workstation
        subgraph K3D ["k3d: bifrost-stamp-dev"]
            ING["ingress-nginx :80/:443"]
            NS1["ns bifrost-mgmt<br/>(Vanir, Heimdall, Svalinn, Sindri)"]
            NS2["ns bifrost-stamp<br/>(Huginn, Brokkr, Cells)"]
            CNPG["CloudNativePG Operator"]
            PGC[("pg-cell-001")]
            PGG[("pg-global")]
            PGR[("pg-reporting")]
        end
        subgraph Compose ["docker-compose (rede bifrost-dev-net)"]
            KAFKA["Kafka 3.7 KRaft :9092"]
            DF["Dragonfly :6379"]
            VAULT["Vault dev :8200"]
            KC["Keycloak :8080"]
            LS["LocalStack :4566"]
        end
    end
    ING --> NS2
    NS2 --> PGC
    NS2 -->|publish| KAFKA
    KAFKA -->|consumer| PGR
    NS1 --> PGG
    NS2 --> DF
    NS1 --> VAULT
    NS1 --> KC
    CNPG --> PGC & PGG & PGR
```

Decisões de design:

- **Rede única `bifrost-dev-net`**: o cluster K3D é criado com `--network bifrost-dev-net`, permitindo que pods resolvam os containers compose pelo nome (`kafka:9092`, `vault:8200`) — padrão herdado do `dev-env.sh` legado.
- **PostgreSQL dentro do cluster, não no compose**: bancos são gerenciados pelo CloudNativePG via CRD, exatamente como em Dev/Staging/Prod. Isso valida migrations e manifests reais desde o Local.
- **Kafka fora do cluster (compose)**: 1 broker KRaft single-node é suficiente para dev; roda no compose para sobreviver a recriações do cluster e simplificar o acesso de ferramentas locais (kcat, IDE).
- **Vault em dev mode** (`-dev`, root token fixo `bifrost-dev`): sem unseal, aceitável apenas em Local (proibido em Staging/Prod — ver SPEC-004).

## 7. Contratos

- **REST:** o ambiente não define APIs de produção próprias; o único contrato REST desta spec é o do **fluxo de autorização mockado** (§3.8), exposto pelo serviço-esqueleto da SPEC-002 e exercitado pelo `smoke/smoke-authorize.sh`:

  `POST /api/v1/authorize` — headers `Content-Type: application/json`, `Idempotency-Key: <uuid>` (obrigatório).

  Request:

  ```json
  {
    "merchant_id": "mer_0001",
    "device_id": "dev_0001",
    "amount": 1000,
    "currency": "BRL",
    "pan_token": "tok_sint_9f2c"
  }
  ```

  Response `201 Created` (envelope SPEC-002):

  ```json
  {
    "data": {
      "payment_id": "pay_01J8ZK3D9T",
      "status": "authorized",
      "authorized_at": "2026-08-20T12:34:56Z"
    },
    "error": null,
    "meta": { "correlation_id": "corr-123" }
  }
  ```

  Códigos de status: `201` autorizado; `400` payload inválido (campo ausente/tipo errado, `error.code = VALIDATION_ERROR`); `409` mesma `Idempotency-Key` ainda em processamento (`error.code = IDEMPOTENCY_CONFLICT`); `503` PostgreSQL da Cell indisponível (`error.code = DEPENDENCY_UNAVAILABLE`). Kafka indisponível **não** gera `503` — ativa o fallback (§8).

- **Eventos Kafka:** os tópicos seed são exclusivamente os canônicos do §3.6 (com `.dlt`), `replication-factor=1` local. Evento publicado pelo fluxo mockado — tópico `bifrost.payments.transactions`, chave de partição `merchant_id`, envelope da SPEC-002:

  ```json
  {
    "event_id": "e7a1c2d4-9b0f-4c3a-8d2e-5f6a7b8c9d0e",
    "event_type": "TransactionAuthorized",
    "version": 1,
    "occurred_at": "2026-08-20T12:34:56Z",
    "data": { "payment_id": "pay_01J8ZK3D9T", "merchant_id": "mer_0001", "amount": 1000, "currency": "BRL", "status": "authorized" },
    "metadata": { "tenant_id": "tenant-1", "stamp_id": "local-dev", "correlation_id": "corr-123", "causation_id": null }
  }
  ```

- **ISO 8583:** N/A nesta spec — parser e conectores ISO só entram na Fase 1 (`v3/fase-1-nucleo-iso8583/`); o fluxo local é 100% REST/JSON mockado.

## 8. Modelo de Dados

Migrations seed aplicadas no `pg-cell-001` para viabilizar o fluxo mockado (esquema mínimo herdado de `v2/02-padroes-globais.md` §2.2):

```sql
-- pg-cell-001 (banco da Cell)
CREATE TABLE payment_events (
    id              UUID PRIMARY KEY,
    idempotency_key TEXT UNIQUE NOT NULL,
    event_type      TEXT NOT NULL,
    payload         JSONB NOT NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_payment_events_created_at ON payment_events (created_at);
CREATE INDEX idx_payment_events_event_type ON payment_events (event_type, created_at);
-- append-only via RBAC:
REVOKE UPDATE, DELETE ON payment_events FROM app_rw;

CREATE TABLE kafka_fallback (
    id          BIGSERIAL PRIMARY KEY,
    topic       TEXT NOT NULL,
    key         TEXT,
    payload     JSONB NOT NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    drained_at  TIMESTAMPTZ
);
-- índice parcial para o drainer varrer só o backlog pendente:
CREATE INDEX idx_kafka_fallback_pending ON kafka_fallback (created_at) WHERE drained_at IS NULL;

-- pg-reporting (projeção do consumer Kafka do fluxo mockado)
CREATE TABLE reporting_transactions (
    payment_id   TEXT PRIMARY KEY,
    merchant_id  TEXT NOT NULL,
    stamp_id     TEXT NOT NULL,
    amount       BIGINT NOT NULL,
    currency     CHAR(3) NOT NULL,
    status       TEXT NOT NULL,
    event_id     UUID UNIQUE NOT NULL,   -- dedup do consumer (idempotência)
    occurred_at  TIMESTAMPTZ NOT NULL,
    ingested_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_reporting_tx_merchant ON reporting_transactions (merchant_id, occurred_at);
```

O `pg-global` é criado vazio (owner `vanir`): seu schema de master data pertence às specs do Vanir (Fase 3); em Local só se valida provisionamento/conexão. Retenção local: volumes Docker/PVCs efêmeros; `nuke` remove tudo. Dados sempre sintéticos (nunca copiar dumps reais — regra herdada do guia legado).

## 9. Requisitos Não-Funcionais

Herdados de [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md); deltas para Local:

- `dev-env.sh up` completo (cold start, imagens já baixadas): **< 10 min**; segundo `up` (idempotente, ambiente já no ar): **< 2 min**, sem recriar nem duplicar recursos.
- `down` **< 60 s**; `nuke` **< 2 min**; `status` **< 10 s**.
- Consumo de memória da stack ociosa: **< 8 GB** (viável em workstation de 16 GB); disco (imagens + volumes): **< 20 GB**.
- Fluxo mockado: projeção visível no `pg-reporting` **< 5 s** após o `201` (lag do consumer local).
- Drenagem do `kafka_fallback` após religar o Kafka: backlog de 1.000 eventos drenado em **< 60 s**, com **0** eventos perdidos.
- SLOs de latência/disponibilidade de produção (v2 §2.8) **não se aplicam** em Local — justificativa: single-node, sem HA; validação de SLO acontece em Staging.

## 10. Segurança

- Credenciais fixas e conhecidas **somente em Local**: Keycloak `admin/admin`, Vault root token `bifrost-dev`, LocalStack `test/test`. Proibido reutilizá-las em qualquer outro ambiente (gate verificado pela SPEC-004).
- mTLS e SPIFFE/SPIRE ficam desabilitados por padrão em Local (flag `--with-mtls` opcional para testar integração com Svalinn).
- Sem dados sensíveis: mascaramento obrigatório antes de copiar dados para Staging (matriz de ambientes §3.7).
- Ameaças relevantes: ambiente local não é superfície de produção, mas os scripts não devem exigir `sudo` nem abrir portas fora de `localhost`.

## 11. Observabilidade

- Flag `--with-observability` instala kube-prometheus-stack + OTel Collector no cluster (perfil reduzido) para depurar métricas RED e traces localmente.
- `dev-env.sh status` reporta: saúde dos containers compose, nodes do K3D, CRDs `Cluster` do CloudNativePG em `Ready`, tópicos Kafka existentes.
- Logs dos serviços seguem o padrão JSON estruturado de `v2/02-padroes-globais.md` §2.4 (validável localmente via `kubectl logs`).

## 12. Critérios de Aceite

```gherkin
Cenário: Subida completa do ambiente
  Dado uma workstation com Docker, k3d, kubectl e Helm instalados
  Quando o desenvolvedor executa "dev-env.sh up"
  Então o cluster "bifrost-stamp-dev" fica com todos os nodes Ready
  E os containers kafka, dragonfly, vault, keycloak e localstack ficam healthy
  E os três clusters PostgreSQL (cell, global, reporting) ficam em estado Ready no CloudNativePG

Cenário: Fluxo de autorização mockado ponta-a-ponta
  Dado o ambiente local no ar com o serviço-esqueleto da SPEC-002 implantado
  Quando o cliente simulado envia POST /api/v1/authorize com uma transação sintética
  Então a resposta é 201 com envelope {data, error, meta}
  E a transação é registrada como INSERT em payment_events no pg-cell-001
  E um evento TransactionAuthorized é publicado no tópico "bifrost.payments.transactions" com chave merchant_id
  E o consumer local grava a projeção em reporting_transactions no pg-reporting em menos de 5 segundos

Cenário: Fallback local quando Kafka está indisponível
  Dado o ambiente local no ar
  Quando o container Kafka é parado e uma nova autorização é enviada
  Então a transação é persistida em payment_events e o evento é bufferizado em kafka_fallback
  E após religar o Kafka o buffer é drenado sem perda de eventos

Cenário: Destruição segura do ambiente
  Dado o ambiente local no ar
  Quando o desenvolvedor executa "dev-env.sh nuke" e confirma com "y"
  Então cluster, containers, volumes e a rede bifrost-dev-net são removidos
  E executar "dev-env.sh up" em seguida recria o ambiente do zero com sucesso

Cenário: Idempotência do bootstrap
  Dado o ambiente local já no ar
  Quando o desenvolvedor executa "dev-env.sh up" novamente
  Então o script termina em menos de 2 minutos com exit code 0
  E nenhum recurso é recriado nem duplicado

Cenário: Pré-requisito ausente falha com mensagem clara
  Dado uma workstation sem o binário k3d no PATH
  Quando o desenvolvedor executa "dev-env.sh up"
  Então o script falha antes de criar qualquer recurso, com exit code 2
  E a mensagem de erro nomeia o binário ausente e o link de instalação

Cenário: Conflito de porta detectado no pré-check
  Dado outro processo ocupando a porta 9092 na workstation
  Quando o desenvolvedor executa "dev-env.sh up"
  Então o script falha com exit code 1 indicando a porta em conflito e o container afetado
  E nenhum container parcial permanece em execução

Cenário: Status reporta ambiente degradado
  Dado o ambiente local no ar com o container bifrost-vault parado manualmente
  Quando o desenvolvedor executa "dev-env.sh status"
  Então a saída marca bifrost-vault como unhealthy e os demais componentes como healthy
  E o comando termina com exit code 1
```

## 13. Plano de Entrega

| Fatia | Conteúdo | Tamanho | DoR | DoD |
| :-- | :-- | :-- | :-- | :-- |
| **S1** | `docker-compose.yml` com os 5 containers pinados (§3.3) + `.env.example` + healthchecks; remover YugabyteDB/RabbitMQ/MinIO | **P** | Versões da tabela §3.3 congeladas | `docker compose up -d` deixa os 5 containers healthy em < 3 min; `grep -riE 'yugabyte|rabbitmq|minio'` em `infra/local/` retorna vazio |
| **S2** | `dev-env.sh` com subcomandos `up|down|status|nuke` (pré-checks, exit codes, flags, idempotência) | **M** | S1 mesclada | Cenários "Idempotência", "Pré-requisito ausente", "Conflito de porta", "Status degradado" e "Destruição segura" do §12 verdes em máquina limpa |
| **S3** | CloudNativePG via Helm + CRDs `pg-cell-001`/`pg-global`/`pg-reporting` + migrations seed do §8 | **M** | S2 mesclada; chart CNPG pinado | Os 3 clusters `Ready` no `status`; DDL do §8 aplicada; `UPDATE payment_events` negado para `app_rw` |
| **S4** | Bootstrap dos 8 tópicos canônicos + `.dlt` (§3.6) + `smoke/smoke-authorize.sh` com fluxo mockado e teste de fallback | **M** | S3 mesclada; serviço-esqueleto da SPEC-002 disponível (imagem publicada) | Cenários "Subida completa", "Fluxo mockado" e "Fallback local" do §12 verdes; `status` valida a lista de tópicos |
| **S5** | Matriz de ambientes (§3.7) como documento normativo + guia "primeiros passos" (Linux e macOS) | **P** | S4 mesclada | Guia validado por um desenvolvedor que não participou da implementação, do zero ao smoke test verde em < 30 min |

- **DoR global:** template de spec aprovado; versões da stack v2 congeladas (PG 16, Kafka 3.7.2, Dragonfly 1.21.1, Keycloak 24.0.5, Vault 1.17.6).
- **DoD global:** todos os cenários do §12 passando em máquina limpa (Linux e macOS); RNFs do §9 medidos e atendidos; nenhum artefato de YugabyteDB/RabbitMQ/MinIO restante nos scripts.

## 14. Referências

- Fontes legadas transformadas: [`v1/.dev-environment/DEV_ENV_PLAN.md`](../../v1/.dev-environment/DEV_ENV_PLAN.md), [`v1/.dev-environment/overview.md`](../../v1/.dev-environment/overview.md), [`v1/.dev-environment/local-dev.md`](../../v1/.dev-environment/local-dev.md), [`v1/.dev-environment/dev-env.sh`](../../v1/.dev-environment/dev-env.sh), [`v1/.dev-environment/nuke-infra.sh`](../../v1/.dev-environment/nuke-infra.sh), [`v1/.dev-environment/local/docker-compose.yml`](../../v1/.dev-environment/local/docker-compose.yml)
- Documentos v2 relacionados: [`v2/README.md`](../../v2/README.md), [`v2/01-visao-geral.md`](../../v2/01-visao-geral.md), [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md)
