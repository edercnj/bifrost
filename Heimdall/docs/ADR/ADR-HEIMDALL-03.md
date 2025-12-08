---
id: ADR-HEIMDALL-03
title: Publicação Automatizada de Topologia via Heimdall Publisher Reagindo ao Brokkr
status: Accepted
date: 2025-11-25
deciders: ["Bifrost Platform Team"]
---

## Contexto

O mapa de topologia é altamente dinâmico: novas Cells nascem e morrem conforme o **Brokkr** executa mitose e auto-healing. Manter esse mapa manualmente (arquivo JSON editado por SREs) seria:

- Propenso a erros humanos.
- Lento para refletir mudanças.
- Incompatível com o volume de mutações esperadas em ambiente de produção. fileciteturn5file0L63-L96

## Decisão

Criar o **Heimdall Publisher**, um worker do Control Plane que:

- **Reage a eventos do Brokkr** (ex.: Cell criada, removida, marcada como Drain).
- Consolida o estado de todas as Cells de múltiplos Stamps.
- Gera um **JSON unificado de topologia** (por merchant/região).
- Assina o JSON com chave privada via **HashiCorp Vault**.
- Publica o arquivo em Object Storage e dispara purge na CDN. fileciteturn5file0L63-L96

> Dev/CI: publicar para S3 compatível no **LocalStack** (mock AWS) conforme [ADR-BIFROST-23](../../Bifrost/ADR/ADR-BIFROST-23.md); CDN pode ser mock/noop.

Além disso, o Publisher pode usar **Follower Reads** no cluster global do YugabyteDB para reduzir latência de leitura de metadados de topologia.

## Consequências

### Positivas

- Topologia sempre atualizada, sem intervenção humana direta em arquivos.
- Tempo de propagação global previsível (tempo de publish + invalidação CDN).
- Reduz risco de inconsistência entre estado real das Cells e mapa consumido pelos SDKs.

### Negativas

- Introduz mais um componente crítico (Publisher) no Control Plane.
- Requer cuidados com ordenação de eventos e idempotência na construção do mapa consolidado.

## Alternativas Consideradas

- **Edição manual de JSON ou templates:** inviável em escala e arriscado em produção.
- **Consulta on-demand do SDK diretamente ao Brokkr/Sindri:** aumentaria acoplamento e latência, além de concentrar tráfego em serviços de controle.

## Referências

- Event-Driven Architecture e _outbox pattern_ para publicação de estados derivados.
- Follower Reads em bancos distribuídos (YugabyteDB, Spanner-like).
