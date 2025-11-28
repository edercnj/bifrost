---
id: ADR-BIFROST-06
title: Modelagem do Payment Journal Otimizada para LSM (Append-Only)
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

O banco escolhido (YugabyteDB) utiliza **LSM Trees** como estrutura interna de armazenamento. LSMs favorecem **escritas sequenciais (append)** e compactações periódicas, penalizando _random updates_ frequentes.

No domínio de Event Sourcing, o Journal é naturalmente um log de eventos imutáveis, o que combina bem com a estrutura de LSM.

## Decisão

Modelar o **Payment Journal** como uma tabela **otimizada para Time‑Series/Sequential Writes**, privilegiando operações APPEND‑ONLY:

- Usar chaves de partição e clustering que favoreçam escrita sequencial.
- Evitar UPDATE/DELETE no Journal, tratando correções como novos eventos.

fileciteturn3file0L170-L181

## Consequências

### Positivas

- Explora o ponto forte de performance do motor de armazenamento (LSM).
- Reduz a fragmentação e o custo de compactação em alto volume de escrita.
- Alinha o modelo físico (LSM, append) ao modelo lógico (Event Sourcing).

### Negativas

- Corrigir dados exige eventos compensatórios, não mutações destrutivas.
- Consultas de leitura precisam considerar a semântica de eventos (último estado é derivado).

## Alternativas Consideradas

- **Modelo com UPDATE frequentes em linhas de saldo:** incompatível com LSM, diminuindo throughput e aumentando latência de escrita.
- **Lógica de negócios sem Event Sourcing:** perderia os benefícios de alinhamento com LSM e de trilha de auditoria completa.

## Referências

- Documentação do YugabyteDB sobre LSM trees e tuning para workloads de escrita intensiva.
- Papers clássicos de LSM Trees (Patrick O'Neil et al.).
