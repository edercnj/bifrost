# 🌈 Bifrost — Mapa de Serviços, Operadores e Componentes Globais

## 1. Visão Geral

O **Bifrost** é a plataforma como um todo. Embora a maioria dos componentes pertença a sistemas específicos (Huginn, Yggdrasil, etc.), existem serviços globais de **Governança, Observabilidade e Backoffice** que amarram tudo.

Este mapa detalha esses componentes transversais e a infraestrutura compartilhada globalmente.

---

## 2. Serviços e Sidecars a serem criados

| Nome Técnico Sugerido | Tipo              | Stack           | Responsabilidade                                                                                                     | Origem           | Observações                                    |
| :-------------------- | :---------------- | :-------------- | :------------------------------------------------------------------------------------------------------------------- | :--------------- | :--------------------------------------------- |
| `bifrost-cli`         | **CLI Tool**      | Go 1.21+        | Ferramenta de linha de comando para SREs e Operadores. Interage com Sindri, Heimdall e Svalinn para gestão de frota. | `ADR-BIFROST-13` | Distribuição via Homebrew/APT.                 |
| `bifrost-console-bff` | **Service** (BFF) | Go / Node.js    | Backend-for-Frontend que agrega APIs do Sindri, Heimdall e Svalinn para o Portal Administrativo.                     | `ADR-SVALINN-09` | Traduz gRPC para REST/GraphQL para o frontend. |
| `bifrost-portal`      | **Frontend**      | React / Next.js | Console Web unificado para gestão da plataforma (visão de Stamps, UBCs, Merchants).                                  | _Implícito_      | Autenticado via Keycloak (OIDC).               |

---

## 3. Operadores, CRDs e Infra Declarativa

_Os operadores específicos estão nos mapas de Sindri e Brokkr. O Bifrost em si define padrões globais._

---

## 4. Databases, Schemas e Storage

| Nome Lógico           | Tipo         | Engine              | Papel                                                                                                           | Origem                             | Observações                                   |
| :-------------------- | :----------- | :------------------ | :-------------------------------------------------------------------------------------------------------------- | :--------------------------------- | :-------------------------------------------- |
| `bifrost-global-meta` | **Database** | YugabyteDB (Global) | Cluster esticado globalmente (Tier 2) que armazena metadados de todos os sistemas (Topologia, Users, Policies). | `ADR-BIFROST-04`, `ADR-BIFROST-12` | A "espinha dorsal" de dados do Control Plane. |

---

## 5. Tópicos, Filas e Event Streams

_O Bifrost utiliza RabbitMQ como barramento global de eventos de controle, mas os tópicos são definidos por cada sistema produtor._

---

## 6. SDKs e Bibliotecas Internas

| Nome da Lib         | Linguagem | Propósito                                                                                    | Origem           |
| :------------------ | :-------- | :------------------------------------------------------------------------------------------- | :--------------- |
| `bifrost-go-common` | Go        | Lib base com logging (Zap), tracing (OTEL), metrics (Prometheus) e interceptors gRPC padrão. | `ADR-BIFROST-14` |
| `bifrost-proto`     | Protobuf  | Repositório central de contratos `.proto` de toda a plataforma.                              | `ADR-BIFROST-13` |

---

## 7. Infraestrutura de Suporte (Dependencies)

| Componente         | Tipo              | Papel    | Origem                                                                                      | Observações      |
| :----------------- | :---------------- | :------- | :------------------------------------------------------------------------------------------ | :--------------- |
| `keycloak`         | **IdP**           | Keycloak | **Identity Provider:** Autenticação de humanos (SREs, Suporte) para acesso ao Portal e CLI. | `ADR-BIFROST-10` |
| `thanos`           | **Observability** | Thanos   | **Global Metrics:** Agrega métricas de múltiplos Prometheus regionais para visão global.    | `ADR-BIFROST-14` |
| `grafana`          | **Observability** | Grafana  | **Visualization:** Dashboards unificados de saúde da plataforma.                            | `ADR-BIFROST-14` |
| `jaeger` / `tempo` | **Observability** | Tempo    | **Distributed Tracing:** Armazena traces coletados via OpenTelemetry.                       | `ADR-BIFROST-14` |

---

## 8. Diagramas Necessários

### Arquitetura Global (Control Plane + Stamps)

```mermaid
flowchart LR
    Portal["bifrost-portal"]
    BFF["bifrost-console-bff"]
    Sindri["Sindri API"]
    Heimdall["Heimdall API"]
    Svalinn["Svalinn API"]
    Stamp["Stamps (UBCs, YB, Brokkr)"]
    Keycloak["Keycloak"]

    Portal -- "OIDC" --> Keycloak
    Portal -- "REST/GraphQL" --> BFF
    BFF -- "gRPC/REST" --> Sindri
    BFF -- "gRPC/REST" --> Heimdall
    BFF -- "gRPC/REST" --> Svalinn
    Sindri -- "Provisiona" --> Stamp
    Heimdall -- "Mapas" --> Stamp
    Svalinn -- "CRL/Certs" --> Stamp
```

### Fluxo de Observabilidade

```mermaid
flowchart LR
    App["Apps/Yggdrasil Sidecars"]
    OTel["OTEL Collector"]
    Prom["Prometheus Regionais"]
    Tempo["Tempo/Jaeger"]
    Thanos["Thanos"]
    Grafana["Grafana"]

    App -- "OTLP" --> OTel
    OTel -- "Scrape/Remote Write" --> Prom
    OTel -- "Traces" --> Tempo
    Prom -- "Remote Write" --> Thanos
    Thanos -- "Dashboards" --> Grafana
```

---

## 9. Alterações necessárias no arquivo de arquitetura

- [ ] **Definir Padrões de Tagging:** Padronizar labels de métricas e recursos (ex.: `bifrost.io/stamp`, `bifrost.io/cell`).
- [ ] **Especificar Pipeline de CI/CD Global:** Como os contratos `bifrost-proto` são versionados e publicados para os outros repositórios.
