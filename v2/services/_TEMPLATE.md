---
service: <nome-do-servico>
version: <versao>
runtime: <Java 21 / Quarkus 3.x | Go 1.22 | Kotlin/Swift/C++/Node.js>
location: <Stamp-MGMT | Cell | Stamp | Device>
domain: <Transactional | Control Plane | Infrastructure | Edge>
---

# <Nome> — <Subtítulo>

## Objetivo

<descrição concisa do propósito do serviço>

## Responsabilidades

- <responsabilidade 1>
- <responsabilidade 2>
- <responsabilidade N>

## Stack Tecnológico

| Componente     | Tecnologia    | Detalhes                  |
| :------------- | :------------ | :------------------------ |
| **Runtime**    |               |                           |
| **Banco**      |               |                           |
| **Mensageria** |               |                           |

## Padrões Arquiteturais

> Referência: [Padrões Globais](../02-padroes-globais.md)

- <padrão 1>
- <padrão 2>

## Interfaces

### Expõe (Provides)

| Endpoint | Método | Descrição | SLO Latência | SLO Disponibilidade |
| :------- | :----- | :-------- | :----------- | :------------------ |

### Consome (Requires)

| Origem | Interface | Protocolo | Propósito |
| :----- | :-------- | :-------- | :-------- |

## Modelo de Dados

<tabelas, schemas, diagramas — quando aplicável>

## Métricas e Alertas

| Métrica | Warning | Critical | Ação |
| :------ | :------ | :------- | :--- |

## Dependências

### Hard (Obrigatórias)

- <serviço/recurso sem o qual não funciona>

### Soft (Degradáveis)

- <serviço/recurso cuja ausência degrada mas não impede operação>

## Localização

<onde roda na topologia — Nível 1/2/3, namespace>
