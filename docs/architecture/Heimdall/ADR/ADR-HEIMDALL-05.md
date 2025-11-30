---
id: ADR-HEIMDALL-05
title: Validação Criptográfica Obrigatória do Cell Map no SDK (Integrity First)
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

O Cell Map é consumido via CDN e potencialmente por canais menos confiáveis. Um atacante que consiga adulterar o JSON poderia redirecionar tráfego para endpoints maliciosos (phishing, man-in-the-middle).

Ao mesmo tempo, o conteúdo do mapa não é sensível do ponto de vista de confidencialidade; o foco é impedir adulteração, não esconder os endpoints. fileciteturn5file0L137-L173

## Decisão

Tornar obrigatória a **validação criptográfica do Cell Map pelo SDK**, definindo que o Muninn deve:

1. Recalcular o hash do JSON, ignorando o campo `integrity`.
2. Verificar a assinatura (`integrity.signature`) utilizando a chave pública embarcada (ou carregada via Keyring regional).
3. Em caso de falha de validação, descartar o mapa e entrar em modo **Panic**, bloqueando o uso dos endpoints daquele arquivo. fileciteturn5file0L137-L173

A segurança do Heimdall, portanto, é **“Integrity First”**.

> Dev/CI: mapas servidos via **LocalStack** (mock S3) devem seguir o mesmo contrato e assinatura, conforme [ADR-BIFROST-23](../../Bifrost/ADR/ADR-BIFROST-23.md).

## Consequências

### Positivas

- Protege contra ataques de adulteração de conteúdo na CDN, storage ou caminho de rede.
- Permite que mapas sejam cacheados amplamente sem perder garantia de autenticidade.
- O SDK torna-se o guardião da integridade, evitando uso de topologia não confiável.

### Negativas

- Aumenta a complexidade do SDK (implementação de verificação de assinatura em múltiplas stacks).
- Em ambientes com problemas de configuração de chaves, pode causar indisponibilidade (falhas falsas de integridade).

## Alternativas Consideradas

- **HTTPS + confiança na CDN/Storage apenas:** não protege contra comprometimento interno ou configurações equivocadas nas bordas.
- **Assinatura opcional (warnings apenas):** arriscado porque permitiria uso de mapas potencialmente adulterados.

## Referências

- Padrões de assinatura de configuração (TUF — The Update Framework, Sigstore-like).
- Criptografia ECDSA-SHA256 e uso de KMS gerenciados em nuvem.
