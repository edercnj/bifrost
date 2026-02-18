> **Rastreabilidade:** Migrado de ADR-HEI-002 (Heimdall → Vanir consolidation)

# ADR-HEI-002: Estratégia de CDN para distribuição de mapas

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Antigravity (Architect Agent)
**Deciders:** Platform Engineering

## Contexto

Milhões de instâncias do `Muninn` (POS, Mobile Apps) precisarão baixar atualizações de topologia. Servir isso diretamente do cluster Kubernetes do Heimdall causaria um ataque DDoS em nós mesmos.

## Decisão

Utilizaremos uma **Content Delivery Network (CDN)** comercial (Cloudflare/AWS CloudFront) para distribuir os arquivos estáticos gerados pelo Heimdall.

- O Heimdall (Writer) gera o mapa assinado e faz upload para um Bucket S3/MinIO (Origin).
- A CDN faz cache desses arquivos nas bordas.
- O Muninn (Reader) consome da URL da CDN.

## Consequências

- **Escalabilidade Infinita:** CDNs aguentam tráfego massivo.
- **Custo:** Mais barato que banda de EC2/ELB.
- **Latência:** Download rápido em qualquer lugar do mundo.

## Referências

- ADR-HEI-001
