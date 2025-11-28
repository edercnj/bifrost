---
id: ADR-MUNINN-04
title: Validação Criptográfica Obrigatória do Mapa de Topologia e Suporte a key_id
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost SDK Team" ]
---

## Contexto

O mapa de topologia do Heimdall é distribuído via CDN/HTTP, canais que podem ser comprometidos ou mal configurados. Se o SDK confiar cegamente no payload, um atacante poderia:

- Redirecionar tráfego para endpoints maliciosos.
- Causar negação de serviço ao apontar para hosts inexistentes.

O Muninn.md especifica que o JSON contém um bloco `integrity` com `alg` e `signature`, e que o SDK deve considerar o cenário de múltiplas chaves regionais via `key_id`.

## Decisão

Definir que o Muninn:

- **DEVE** recalcular o hash do JSON (ignorando `integrity`) e verificar a assinatura com uma chave pública confiável.
- **DEVE** suportar múltiplas chaves públicas, selecionando a correta com base em `key_id` (ou `kid`) definido na assinatura ou metadados.
- **NÃO DEVE** aceitar mapas com assinatura inválida – deve entrar em **Panic Mode** e desencadear fluxo de fallback (seeds, etc.).

## Consequências

### Positivas

- Garante que apenas mapas emitidos pelo Control Plane Bifrost sejam considerados válidos.
- Permite segmentar chaves por região, reduzindo o raio de impacto em caso de vazamento.
- Reforça o modelo de segurança “integrity first”, já adotado pelo Heimdall.

### Negativas

- Aumenta a complexidade do SDK (implementação criptográfica multi-plataforma).
- Qualquer erro de configuração de chaves pode causar falhas globais de discovery se não houver processos de rollout bem definidos.

## Alternativas Consideradas

- **Confiar apenas em HTTPS e na CDN**: protege o canal, mas não previne adulteração na origem/CDN comprometida.
- **Assinatura opcional (logar apenas warning)**: arriscado, pois permitiria uso de mapas potencialmente alterados.

## Referências

- Boas práticas de validação de configuração assinada (TUF, Sigstore-like).
- Estratégias de `kid` e key rotation em JWT/JWS.
