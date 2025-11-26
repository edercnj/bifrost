---
id: ADR-MUNINN-09
title: Tratamento do panToken como Envelope E2EE Opaco e Não Interpretável pelo SDK
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost SDK Team" ]
---

## Contexto

O Muninn atua em ambientes onde dados de cartão (PAN, CVV, EMV tags) são lidos de chip/NFC/tarja. Expor esses dados ao SDK aumentaria:

- Escopo de PCI-DSS do integrador.
- Superfície de ataque (mais código com acesso ao PAN).
- Risco em caso de comprometimento do app/POS.

O Muninn.md define o **panToken** como envelope criptográfico E2EE gerado pelo kernel/terminal, seguindo padrões como TLV/DUKPT, e deixa claro que o SDK **não possui as chaves para abrir esse envelope** – ele apenas transporta o blob.

## Decisão

Definir que o Muninn:

- Trata `panToken` como um **blob opaco** (string/base64) – sem parsing, sem log, sem inspeção interna.
- Nunca expõe internamente:
  - PAN completo.
  - CVV/CVC.
  - Track2/EMV tags de forma decodificada.
- Confia que o terminal/kernel criou o envelope corretamente (KSN, MAC, EMV tags, etc.) e apenas o envia ao backend.

Qualquer lógica de interpretação, validação profunda ou descriptografia ocorre no backend e/ou HSMs da cadeia adquirente.

## Consequências

### Positivas

- Reduz drasticamente o escopo de PCI-DSS do lado do integrador que usa o SDK.
- Limita dano potencial em caso de ataque ao app cliente (não há PAN em texto claro).
- Centraliza criptografia e validação em componentes mais controlados (HSM, backend).

### Negativas

- Dificulta debug avançado no cliente (não é possível ver conteúdo interno do panToken sem ferramentas especiais).
- Exige que kernels/terminais sejam confiáveis e certificados, pois o SDK não corrige payloads malformados.

## Alternativas Consideradas

- **SDK montando panToken a partir de PAN em texto claro**: aumentaria enormemente escopo PCI e risco de vazamento.
- **Expor PAN parcialmente ao SDK**: ainda que mascarado, poderia induzir implementações a tratá-lo de forma insegura.

## Referências

- PCI-DSS – requisitos para proteção de dados sensíveis de cartão.
- Padrões DUKPT, EMV e uso de HSMs em adquirência.
