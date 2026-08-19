---
id: SPEC-NNN
title: <Título da Feature>
phase: <0..4>
services: [huginn | muninn | vanir | svalinn | heimdall | sindri | brokkr | b8583 | simulador | tools | transversal]
depends_on: [SPEC-XXX]
status: proposed # proposed | ready | in-progress | done | future
sources:
  - <caminho de origem em v1/ ou v3/referencias/>
v2_refs:
  - <caminho de documento v2 relacionado>
---

# SPEC-NNN — <Título>

> **Como usar este template:** cada spec descreve **uma feature entregável e testável isoladamente**, alinhada à arquitetura v2 ([SAD v6.0.0](../../v2/README.md)). Preencha todas as seções; se uma seção não se aplica, escreva "N/A" com justificativa. Nenhuma spec pode reintroduzir Yggdrasil, Mimir ou Forseti como serviços, nem tecnologias removidas (YugabyteDB, RabbitMQ, gRPC, MinIO) como stack-alvo.

## 1. Objetivo

O que esta feature faz e qual problema resolve, em 2–4 frases.

## 2. Valor de Negócio

- **Problema:** o que dói hoje sem esta feature.
- **Beneficiários:** quem ganha (desenvolvedores, SRE, merchants, adquirentes...).
- **Métrica de sucesso:** como saberemos que a entrega funcionou.

## 3. Escopo

Lista objetiva do que **está incluso** nesta entrega.

## 4. Fora de Escopo

O que explicitamente **não** faz parte, com apontamento para a spec futura que cobre o item (quando existir).

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-XXX | ... |
| Serviço/Infra v2 | ... | ... |

## 6. Arquitetura e Design

Decisões de design, componentes, diagramas (Mermaid) e como a feature se encaixa na topologia v2 (Stamp / Stamp-MGMT / Cell).

## 7. Contratos

- **REST:** endpoints (estilo OpenAPI 3.0) quando houver.
- **Eventos Kafka:** tópicos, chave, payload (estilo AsyncAPI) quando houver.
- **ISO 8583:** MTIs e Data Elements relevantes, com referência a [`v3/referencias/iso8583/`](../referencias/iso8583/) quando houver.

## 8. Modelo de Dados

Tabelas/migrations (PostgreSQL 16 / CloudNativePG), retenção e particionamento quando houver.

## 9. Requisitos Não-Funcionais

Latência, throughput, disponibilidade e SLOs — herdar os padrões de [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md) e declarar apenas os deltas.

## 10. Segurança

mTLS, segredos, LGPD/PCI-DSS, ameaças relevantes (referenciar SPEC-004) e mitigações específicas desta feature.

## 11. Observabilidade

Métricas, logs, traces, alertas e dashboards obrigatórios.

## 12. Critérios de Aceite

Cenários em Gherkin (Dado/Quando/Então), no formato herdado das stories BIF-000/BIF-001.

```gherkin
Cenário: <nome>
  Dado <contexto>
  Quando <ação>
  Então <resultado esperado>
```

## 13. Plano de Entrega

- Fatias/stories sugeridas (ordem de implementação dentro da spec).
- **DoR:** o que precisa estar pronto para iniciar.
- **DoD:** o que caracteriza a spec como entregue.

## 14. Referências

- Fontes legadas transformadas (v1/raiz) — listar caminhos.
- Documentos v2 relacionados — listar caminhos.
