# ADR-HUGINN-11: Ingress Gateway Pattern

**Status:** Accepted
**Date:** 2024-03-10
**Tags:** security, networking, ingress

## Contexto

O Huginn Core é uma aplicação crítica que lida com transações financeiras. Expor o Core diretamente à internet pública ou mesmo a redes não confiáveis traz riscos de segurança (DDoS, exploração de vulnerabilidades TLS, ataques de força bruta). Além disso, a gestão de certificados mTLS e a terminação de conexões consomem recursos significativos de CPU que deveriam ser dedicados à lógica de negócio.

Precisamos de uma camada de proteção que isole o Core e padronize a entrada de requisições.

## Decisão

Decidimos utilizar o padrão **Ingress Gateway** dedicado à frente do Huginn Core.

1.  **Componente:** Uso de Nginx (ou controlador Ingress equivalente como Istio Gateway) como ponto único de entrada.
2.  **Responsabilidades:**
    - **Terminação TLS:** O Gateway gerencia os certificados do servidor.
    - **Validação mTLS:** Verifica se o cliente (Muninn/Devices) apresentou um certificado válido emitido pelo Svalinn.
    - **Rate Limiting:** Proteção contra abusos na camada 4/7.
    - **Header Sanitation:** Limpeza de headers inseguros antes de repassar ao Core.
3.  **Topologia:** O Huginn Core roda em rede privada (ClusterIP), acessível apenas pelo Gateway.

## Consequências

### Positivas

- **Segurança em Profundidade:** Isola o Core de ataques diretos de rede.
- **Performance:** Offload de criptografia para componente especializado (Nginx/Envoy).
- **Simplicidade:** O código da aplicação não precisa lidar com complexidades de handshake TLS/mTLS, apenas valida headers de identidade repassados pelo Gateway (ex: `X-Subject-CN`).

### Negativas

- **Complexidade de Infra:** Mais um componente para gerenciar e monitorar.
- **Latência:** Introduz um salto adicional na rede (< 1ms em localhost/pod, desprezível).

## Compliance

Este padrão suporta os requisitos de **Segmentação de Rede** e **Defesa em Profundidade** exigidos pelo PCI-DSS.
