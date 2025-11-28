# 👁️ Mimir — Mapa de Serviços, Operadores e Componentes

## 1. Visão Geral

O **Mimir** é o sistema de **Operational Intelligence** do Bifrost. Ele é responsável por ingerir eventos transacionais, indexá-los para busca e servir dados para os portais de Lojista e Backoffice.

Este mapa detalha os componentes de leitura (Read-Side), ingestão e visualização.

---

## 2. Serviços e Sidecars a serem criados

| Nome Técnico Sugerido   | Tipo              | Stack        | Responsabilidade                                                                                     | Origem     | Observações                                          |
| :---------------------- | :---------------- | :----------- | :--------------------------------------------------------------------------------------------------- | :--------- | :--------------------------------------------------- |
| `mimir-ingestor`        | **Worker**        | Go 1.21+     | Consome eventos do NATS (`payment.authorized`, etc.), enriquece e indexa no Elasticsearch e MongoDB. | `Mimir.md` | Deve ser escalável horizontalmente (Consumer Group). |
| `mimir-bff`             | **Service** (API) | Go / GraphQL | API Gateway para os Portais. Agrega dados de busca (Elastic) e detalhes (Mongo).                     | `Mimir.md` | Implementa Rate Limiting e Mascaramento de dados.    |
| `mimir-merchant-portal` | **Frontend**      | Next.js      | Portal Web para Lojistas (Extrato, Vendas, Configuração).                                            | `Mimir.md` | SPA/SSR.                                             |
| `mimir-admin-console`   | **Frontend**      | React        | Console Administrativa para Suporte e Operações.                                                     | `Mimir.md` | Acesso restrito via VPN/Zero Trust.                  |

---

## 3. Operadores, CRDs e Infra Declarativa

| Nome do Operador   | CRDs Gerenciados          | Escopo    | Origem  | Descrição                                                                    |
| :----------------- | :------------------------ | :-------- | :------ | :--------------------------------------------------------------------------- |
| `eck-operator`     | `Elasticsearch`, `Kibana` | Namespace | Elastic | Operador oficial (ECK) para gerenciar o cluster Elasticsearch no Kubernetes. |
| `mongodb-operator` | `MongoDBCommunity`        | Namespace | MongoDB | Operador para gerenciar Replica Sets do MongoDB.                             |

---

## 4. Databases, Schemas e Storage

| Nome Lógico          | Tipo               | Engine             | Papel                                                                           | Origem     | Observações                            |
| :------------------- | :----------------- | :----------------- | :------------------------------------------------------------------------------ | :--------- | :------------------------------------- |
| `mimir-search-index` | **Search Engine**  | Elasticsearch 8.13 | Armazena projeções desnormalizadas para busca textual e agregações.             | `Mimir.md` | Índices rotacionados por tempo (ILM).  |
| `mimir-read-store`   | **Document Store** | MongoDB 7.0        | Armazena o "Recibo Completo" da transação (JSON) para visualização de detalhes. | `Mimir.md` | TTL opcional para dados muito antigos. |

---

## 5. Tópicos, Filas e Event Streams

| Tópico / Subject | Tipo      | Sistema      | Produtores | Consumidores     | Origem                                          |
| :--------------- | :-------- | :----------- | :--------- | :--------------- | :---------------------------------------------- |
| `payment.*`      | **Event** | NATS / Kafka | `huginn`   | `mimir-ingestor` | Eventos de domínio para indexação.              |
| `merchant.*`     | **Event** | NATS / Kafka | `huginn`   | `mimir-ingestor` | Alterações cadastrais para atualizar projeções. |

---

## 6. SDKs e Bibliotecas Internas

| Nome da Lib           | Linguagem | Propósito                                                                                     | Origem     |
| :-------------------- | :-------- | :-------------------------------------------------------------------------------------------- | :--------- |
| `mimir-query-builder` | Go        | Lib compartilhada para construir queries complexas do Elasticsearch de forma segura e tipada. | `Mimir.md` |

---

## 7. Infraestrutura de Suporte (Dependencies)

| Componente | Tipo              | Papel    | Origem                                                   | Observações |
| :--------- | :---------------- | :------- | :------------------------------------------------------- | :---------- | ---------------- |
| `kibana`   | **Visualization** | Kibana   | Dashboards internos para SREs e análise de dados ad-hoc. | `Mimir.md`  | Acesso restrito. |
| `keycloak` | **IdP**           | Keycloak | Autenticação OIDC para os Portais (Merchant e Admin).    | `Mimir.md`  |                  |

---

## 8. Diagramas Necessários

1.  **Pipeline de Ingestão:** Huginn -> NATS -> Ingestor -> Elastic/Mongo.
2.  **Fluxo de Leitura (BFF):** Portal -> BFF -> Elastic (Search) + Mongo (Detail).

---

## 9. Alterações necessárias no arquivo de arquitetura

- [ ] **Definir Mapping do Elastic:** Especificar quais campos são `keyword` (filtro exato) e quais são `text` (busca full-text).
- [ ] **Política de Retenção:** Definir por quanto tempo os dados ficam "quentes" no Elastic vs "frios" no S3 (Snapshot).
