---
id: ADR-SVALINN-04
title: Validação Descentralizada de Certificados pelos Sidecars sem Dependência Online do Svalinn
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Security Team", "Yggdrasil Team" ]
---

## Contexto

A plataforma Bifrost é distribuída em múltiplos Stamps e Células. Em cenários de falha de rede ou isolamento parcial, não é aceitável depender de uma chamada online ao Svalinn para validar cada certificado.

A validação de certificados precisa funcionar:

- Em qualquer Stamp.
- Mesmo em cenários de desconexão parcial entre regiões.
- Com latência mínima, no próprio caminho de handshake TLS.

O Svalinn descreve que os Sidecars do Huginn possuem a Root CA pública e validam certificados localmente. fileciteturn10file0

## Decisão

Definir que a validação principal dos certificados será feita **localmente pelos Sidecars/Ingress**:

- Todos os Sidecars possuem:
  - **Root CA pública** (e, opcionalmente, certificadas intermediárias) pré-instaladas.
- Durante o handshake TLS, o Sidecar:
  - Verifica se a cadeia apresentada pelo cliente fecha na Root CA confiável.
  - Verifica datas de validade (não expirado, not-before/not-after).
  - Extrai atributos importantes (ex.: MerchantID, DeviceID) do SAN ou de campos específicos.

A pergunta “Este certificado é legítimo?” é respondida matematicamente sem qualquer chamada online ao Svalinn — desde que a CRL/OCSP local não marque este serial como revogado.

## Consequências

### Positivas

- Alta resiliência: validação de identidade continua mesmo com Svalinn offline ou isolado.
- Latência mínima: toda verificação acontece durante o handshake TLS local.
- Modelo coerente com arquitetura distribuída da plataforma.

### Negativas

- Requer processo robusto de distribuição de Root CA e intermediárias para todos os Stamps/Células.
- Mecanismos de revogação (CRL/OCSP) precisam ser bem projetados e distribuídos para que certificados comprometidos sejam de fato bloqueados.

## Alternativas Consideradas

- **Validação online via API Svalinn em tempo real**: simplificaria distribuição de CRLs, porém aumenta latência e cria dependência forte de um serviço central.
- **Delegar validação integral a um API Gateway central**: conflita com a filosofia de Células independentes e aumenta blast radius.

## Referências

- Boas práticas em PKI para ambientes distribuídos (uso de CAs e CRLs locais).
- Materiais de SPIFFE/SPIRE sobre validação de identidade baseada em certificados. 
