---
id: SPEC-001
title: Ambiente de Desenvolvimento Local (Stamp-in-a-Box)
phase: 0
services: [transversal]
depends_on: []
status: proposed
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
3. **Containers docker-compose** (`infra/local/docker-compose.yml` reescrito):

   | Serviço | Imagem | Portas | Substitui/Remove |
   | :-- | :-- | :-- | :-- |
   | Kafka (KRaft) | `apache/kafka:3.7.x` | 9092 (ext), 9093 (controller) | RabbitMQ (removido) |
   | Dragonfly (L2) | `docker.dragonflydb.io/dragonflydb/dragonfly` | 6379 | mantido |
   | Vault (dev mode) | `hashicorp/vault` | 8200 | novo |
   | Keycloak | `quay.io/keycloak/keycloak:24.0` (`start-dev`) | 8080 | mantido |
   | LocalStack Free | `localstack/localstack:latest` | 4566 | mantido |
   | — | — | — | YugabyteDB, MinIO (removidos) |

4. **LocalStack Free** com `SERVICES=s3,dynamodb,sqs,sns,lambda,apigateway,sts,iam,cloudformation` e credenciais dummy (`AWS_ACCESS_KEY_ID=test`, `AWS_SECRET_ACCESS_KEY=test`, `AWS_REGION=us-east-1`, `AWS_ENDPOINT=http://localstack:4566`) — usado apenas para validar Terraform e mocks de APIs AWS, conforme `v2/02-padroes-globais.md` §2.5.
5. **Scripts de ciclo de vida** (evolução dos legados `dev-env.sh` e `nuke-infra.sh`):
   - `dev-env.sh up | stop | destroy | status` — idempotente, cria rede, sobe compose, cria cluster K3D, instala operators (CloudNativePG, ingress-nginx) e aplica CRDs de bancos;
   - `nuke-infra.sh` — destruição completa com confirmação interativa (cluster, containers, volumes, rede).
6. **Tópicos Kafka seed** criados no bootstrap: `bifrost.payments.transaction.authorized`, `bifrost.topology.cell.up`, e respectivos `.dlt` (nomenclatura da SPEC-002).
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

- **REST:** N/A — o ambiente não define APIs próprias; expõe os endpoints dos serviços implantados.
- **Eventos Kafka:** cria os tópicos seed com a convenção da SPEC-002 (`bifrost.<bounded-context>.<entidade>.<evento>` + `.dlt`), particionamento default `partitions=3`, `replication-factor=1` (single-broker local).
- **ISO 8583:** N/A nesta spec (Fase 1).

## 8. Modelo de Dados

Migrations seed aplicadas no `pg-cell-001` para viabilizar o fluxo mockado (esquema mínimo herdado de `v2/02-padroes-globais.md` §2.2):

```sql
CREATE TABLE payment_events (
    id              UUID PRIMARY KEY,
    idempotency_key TEXT UNIQUE NOT NULL,
    event_type      TEXT NOT NULL,
    payload         JSONB NOT NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
); -- append-only: REVOKE UPDATE, DELETE

CREATE TABLE kafka_fallback (
    id          BIGSERIAL PRIMARY KEY,
    topic       TEXT NOT NULL,
    key         TEXT,
    payload     JSONB NOT NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    drained_at  TIMESTAMPTZ
);
```

Retenção local: volumes Docker/PVCs efêmeros; `destroy` remove tudo. Dados sempre sintéticos (nunca copiar dumps reais — regra herdada do guia legado).

## 9. Requisitos Não-Funcionais

Herdados de [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md); deltas para Local:

- `dev-env.sh up` completo (cold start, imagens já baixadas): **< 10 min**.
- Consumo de memória da stack ociosa: **< 8 GB** (viável em workstation de 16 GB).
- Idempotência: executar `up` duas vezes seguidas não pode falhar nem duplicar recursos.
- SLOs de latência/disponibilidade **não se aplicam** em Local.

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
  Então a transação é registrada como INSERT em payment_events no pg-cell-001
  E um evento é publicado no tópico "bifrost.payments.transaction.authorized"
  E o consumer local grava a projeção correspondente no pg-reporting em menos de 5 segundos

Cenário: Fallback local quando Kafka está indisponível
  Dado o ambiente local no ar
  Quando o container Kafka é parado e uma nova autorização é enviada
  Então a transação é persistida em payment_events e o evento é bufferizado em kafka_fallback
  E após religar o Kafka o buffer é drenado sem perda de eventos

Cenário: Destruição segura do ambiente
  Dado o ambiente local no ar
  Quando o desenvolvedor executa "nuke-infra.sh" e confirma com "y"
  Então cluster, containers, volumes e a rede bifrost-dev-net são removidos
  E executar "dev-env.sh up" em seguida recria o ambiente do zero com sucesso

Cenário: Idempotência do bootstrap
  Dado o ambiente local já no ar
  Quando o desenvolvedor executa "dev-env.sh up" novamente
  Então o script termina com sucesso sem recriar nem duplicar recursos existentes
```

## 13. Plano de Entrega

Fatias sugeridas:

1. Reescrever `docker-compose.yml` (Kafka KRaft, Dragonfly, Vault dev, Keycloak, LocalStack; remover YugabyteDB/RabbitMQ/MinIO).
2. Reescrever `dev-env.sh` (rede, compose, K3D, `status`) e portar `nuke-infra.sh`.
3. Instalar CloudNativePG + CRDs dos 3 bancos + migrations seed.
4. Bootstrap de tópicos Kafka + smoke test automatizado do fluxo mockado.
5. Documentar matriz de ambientes e guia "primeiros passos".

- **DoR:** template de spec aprovado; versões da stack v2 congeladas (PG 16, Kafka 3.7, Dragonfly 1.21.1).
- **DoD:** todos os cenários do §12 passando em máquina limpa (Linux e macOS); guia de onboarding validado por um desenvolvedor que não participou da implementação; nenhum artefato de YugabyteDB/RabbitMQ/MinIO restante nos scripts.

## 14. Referências

- Fontes legadas transformadas: [`v1/.dev-environment/DEV_ENV_PLAN.md`](../../v1/.dev-environment/DEV_ENV_PLAN.md), [`v1/.dev-environment/overview.md`](../../v1/.dev-environment/overview.md), [`v1/.dev-environment/local-dev.md`](../../v1/.dev-environment/local-dev.md), [`v1/.dev-environment/dev-env.sh`](../../v1/.dev-environment/dev-env.sh), [`v1/.dev-environment/nuke-infra.sh`](../../v1/.dev-environment/nuke-infra.sh), [`v1/.dev-environment/local/docker-compose.yml`](../../v1/.dev-environment/local/docker-compose.yml)
- Documentos v2 relacionados: [`v2/README.md`](../../v2/README.md), [`v2/01-visao-geral.md`](../../v2/01-visao-geral.md), [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md)
