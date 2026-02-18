> **Rastreabilidade:** Migrado de ADR-HEI-001 (Heimdall → Vanir consolidation)

# ADR-HEI-001: Mapas de Topologia Assinados (Signed Maps)

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Antigravity (Architect Agent)
**Deciders:** Platform Engineering, Security Team

## Contexto

O componente `Muninn` (SDK rodando no Edge/POS) precisa saber para qual Cell enviar a transação de um Tenant específico. Consultar o `Heimdall` (Discovery) a cada transação é inviável devido à latência e volume.

Precisamos de um mecanismo que:

1.  Permita cache local agressivo no Muninn.
2.  Garanta que o mapa não foi adulterado (Segurança).
3.  Permita atualização periódica.

## Decisão

O `Heimdall` gerará **Mapas de Topologia Assinados (JWT/JWS)** contendo o roteamento `TenantRange -> Cell URL`.

- **Formato:** JSON Web Signature (JWS).
- **Payload:** Lista compacta de ranges de BIN/Tenant-ID e seus destinos (Endpoints).
- **Assinatura:** Chave Privada do Heimdall (rotacionada via Svalinn).
- **Distribuição:** CDN (Arquivos estáticos).

O `Muninn` baixa o mapa, verifica a assinatura com a Chave Pública do Heimdall (embutida ou atualizada via mTLS) e faz o roteamento localmente.

## Consequências

- **Latência Zero no Roteamento:** Decisão local, sem network hop extra.
- **Segurança:** Impossível forjar rotas sem a chave privada.
- **Staleness:** Risco de usar mapa desatualizado por alguns minutos (TTL de cache). Aceitável para a maioria dos casos; em caso de erro 404 (Cell não encontrada), o Muninn força refresh.

## Referências

- Bifrost/docs/components/heimdall.md
