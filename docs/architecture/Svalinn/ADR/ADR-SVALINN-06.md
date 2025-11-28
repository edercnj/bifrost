---
id: ADR-SVALINN-06
title: Renovação Automática de Certificados Iniciada pelo SDK com Autenticação via mTLS Existente
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Security Team", "Muninn Team" ]
---

## Contexto

Certificados expirados causam falhas imediatas de handshake TLS, derrubando transações. Depender de processos manuais de renovação (abrir chamado, ir em portal) é incompatível com a escala e criticidade da plataforma.

Ao mesmo tempo, o processo de renovação precisa ser autenticado de forma forte para evitar que atores não autorizados consigam obter certificados válidos.

O Svalinn descreve um fluxo de renovação automática iniciado pelo SDK, autenticado com o certificado atual via mTLS. fileciteturn10file0

## Decisão

Definir a renovação de certificados do Muninn como um processo automático, **iniciado pelo próprio SDK**, com as características:

- **Trigger Temporal:**
  - O SDK monitora a validade do certificado atual.
  - Quando o tempo restante cai abaixo de um limiar (ex.: 30 dias), inicia um fluxo de renovação.

- **Novo Par de Chaves:**
  - O SDK gera um **novo par de chaves** no Secure Enclave.
  - Cria um novo CSR com a nova chave pública.

- **Autenticação via mTLS Atual:**
  - O SDK chama a API `RotateIdentity` do Svalinn utilizando **mTLS com o certificado atual**.
  - O Svalinn valida que:
    - A identidade apresentada no mTLS (cert antigo) corresponde ao CSR.
    - O certificado antigo ainda é válido e não revogado.

- **Troca Atômica:**
  - Svalinn emite o novo certificado.
  - O SDK grava o novo certificado e passa a utilizá-lo.
  - Opcionalmente, o certificado antigo é revogado após período de carência.

## Consequências

### Positivas

- Reduz drasticamente a probabilidade de “quebras por expiração” em produção.
- Escala para milhares de dispositivos sem intervenção humana.
- Mantém a propriedade de que a chave privada nunca sai do dispositivo.

### Negativas

- Exige implementação confiável e portável em todas as plataformas-alvo do SDK.
- Se o SDK estiver offline por longos períodos, ainda há risco de expiração antes da renovação.

## Alternativas Consideradas

- **Renovação manual via portal**: não escalável, sujeito a esquecimento.
- **Renovação server-driven, empurrando novos certificados**: entraria em conflito com o modelo de geração de chave privada local.

## Referências

- Padrões de rotação automática de certificados (ACME, SCEP, etc.).
- Boas práticas de _certificate lifecycle management_ em infra modernas.
