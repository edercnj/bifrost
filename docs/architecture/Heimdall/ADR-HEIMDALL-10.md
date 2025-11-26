---
id: ADR-HEIMDALL-10
title: Rotação de Chaves e Comandos de Emergência sem Atualização de SDK
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

Chaves criptográficas precisam ser rotacionadas periodicamente (políticas de segurança) e, em incidentes, é necessário revogar rapidamente uma chave comprometida.

Atualizar binários de SDK em todos os dispositivos (POS, mobile, backends) é caro e demorado, principalmente em varejo físico. fileciteturn5file0L338-L386

## Decisão

Definir uma estratégia de rotação e resposta a incidentes que **não dependa de atualização de SDK**:

- **Rotação Normal:**
  1. Gerar novo par de chaves no KMS (`v2`).
  2. Publisher passa a assinar novos mapas com `v2` (novo `kid`).
  3. JSON de topologia referencia (ou embute) a nova chave pública, validada a partir da antiga ou via canal seguro.

- **Comandos de Emergência:**
  - Disponibilizar comando de CLI no Control Plane, ex.:  
    `bifrost-cli topology rebuild --merchant={id} --force-purge --rotate-keys`
  - Esse comando força rebuild do mapa, purga da CDN e, opcionalmente, rotação de chave. fileciteturn5file0L338-L386

- **Monitoramento:** métricas de `integrity_error`, `fallback_usage`, etc., ajudam a detectar comportamentos anômalos e disparar investigações. fileciteturn5file0L386-L412

## Consequências

### Positivas

- Permite reagir rapidamente a incidentes de segurança sem distribuir novos SDKs.
- Rotação periódica de chaves torna-se uma operação rotineira de infra, não de desenvolvimento.
- Métricas operacionais auxiliam na detecção precoce de problemas (ataques, falhas de CDN, erros de assinatura).

### Negativas

- Requer coordenação cuidadosa entre SRE/Segurança e o pipeline do Publisher.
- Em ambientes com caches muito longos ou clientes offline por longos períodos, a transição de chaves precisa ser planejada com janelas de compatibilidade.

## Alternativas Consideradas

- **Rotação de chaves apenas via atualização de SDK:** lento e operacionalmente pesado.
- **Nenhuma rotação regular, só ação em incidente:** viola boas práticas de segurança e compliance.

## Referências

- Práticas de rotação de chaves em KMS (AWS KMS, GCP KMS, HashiCorp Vault).
- Padrões de CLI de resposta a incidentes em plataformas distribuídas.
