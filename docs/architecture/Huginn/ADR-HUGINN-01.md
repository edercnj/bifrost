---
id: ADR-HUGINN-01
title: Huginn como Orquestrador Stateless com Data Plane em Sidecar Local
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

O domínio de pagamentos do Bifrost exige:

- Baixa latência ponta a ponta na autorização.
- Isolamento claro entre lógica de negócio e persistência.
- Possibilidade de evoluir o plano de dados (Yggdrasil) sem reescrever o Huginn.

Modelos tradicionais, onde o serviço de orquestração acessa bancos remotos e implementa caches próprios, tendem a:

- Aumentar a latência (RTT de rede para cada consulta).
- Repetir lógica de cache em múltiplos serviços.
- Dificultar a padronização de consistência em um ambiente multi-tenant e multi-região. fileciteturn6file0

## Decisão

Definir o **Huginn** como um componente estritamente **stateless**, que:

- Não acessa nenhum banco de dados diretamente.
- Não mantém caches internos de domínio.
- Depende exclusivamente do **Yggdrasil Sidecar** para:
  - Leitura de contexto de pagamento.
  - Escrita de eventos no Journal.
  - Projeções e consistência de leitura (_Read-Your-Own-Writes_).

Toda comunicação com dados é feita via **gRPC em localhost** com o Sidecar, adotando o padrão Sidecar Pattern dentro do mesmo Pod Kubernetes.

## Consequências

### Positivas

- Separação forte entre **Business Plane (Huginn)** e **Data Plane (Yggdrasil)**.
- Redução da latência de acesso a dados (chamadas locais, sem hop de rede).
- Simplificação do código de negócio (sem SDKs de banco, sem drivers SQL, sem cache manual).
- Evolução do plano de dados (Yugabyte, estratégias de cache, SiP) sem alterar o Huginn.

### Negativas

- Forte dependência da disponibilidade e correção do Sidecar: se o Sidecar falhar, o Huginn perde acesso a dados.
- Debug local pode exigir o provisionamento do Sidecar em ambientes de desenvolvimento e testes.

## Alternativas Consideradas

- **Huginn acessando banco distribuído diretamente:** maior flexibilidade local, porém quebraria a padronização de data plane e exigiria lógica de cache e consistência por serviço.
- **Biblioteca de dados compartilhada (sem Sidecar):** ajudaria na padronização, mas não traria os benefícios de isolamento de processo, pool de conexões e mTLS dentro do Pod.

## Referências

- Padrão **Sidecar** (Kubernetes, Service Meshes).
- Doze Fatores (12-Factor App) — separação entre configuração, persistência e aplicação.
