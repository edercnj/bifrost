---
id: ADR-SVALINN-09
title: API de Gestão do Svalinn via gRPC/Protobuf (CertificateAuthority Service)
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Security Team", "Platform API Team" ]
---

## Contexto

O Svalinn precisa expor operações de:

- Emissão inicial de certificado (SignIdentity).
- Rotação de certificado (RotateIdentity).
- Revogação de certificado (RevokeCertificate).

Essas operações serão consumidas tanto por SDKs quanto por portais e automações. É desejável um contrato fortemente tipado, versionável e eficiente.

O Svalinn especifica um serviço `CertificateAuthority` em Protobuf, consumido via gRPC. fileciteturn10file0

## Decisão

Definir a API do Svalinn como um serviço gRPC com contratos em Protobuf, por exemplo:

- `service CertificateAuthority` com métodos:
  - `SignIdentity(SignRequest) returns (SignResponse)`
  - `RotateIdentity(RotateRequest) returns (SignResponse)`
  - `RevokeCertificate(RevokeRequest) returns (RevokeResponse)`
- Payloads contendo `csr_pem`, `activation_code`, `device_fingerprint`, `certificate_pem`, `ca_chain_pem`, etc.

Essa API gRPC pode ser exposta diretamente em ambientes internos e, quando necessário, traduzida para HTTP/JSON por BFFs ou gateways.

## Consequências

### Positivas

- Contratos fortemente tipados e versionáveis, com geração automática de clients em várias linguagens.
- gRPC é adequado para comunicação entre serviços de baixa latência no Control Plane.
- Permite evoluir campos e mensagens de forma compatível (backwards-compatible) com ferramentas padrão de Protobuf. 

### Negativas

- Clientes HTTP puros precisam de adaptação (BFF/gateway) se não puderem usar gRPC nativamente.
- Exige que ambientes internos suportem gRPC e o ecossistema de observabilidade associado.

## Alternativas Consideradas

- **API REST pura com JSON**: mais simples de integrar com qualquer cliente, porém menos eficiente e com contratos menos rígidos.
- **Integração somente via CLI/automação interna**: não atenderia bem os casos de uso de SDK/portal.

## Referências

- Documentação oficial do gRPC e Protobuf.
- Padrões de design de APIs internas em plataformas de alta escala.
