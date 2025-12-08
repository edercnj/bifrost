---
id: ADR-SVALINN-02
title: Uso de HashiCorp Vault como Motor de PKI com Shamir's Secret Sharing para Proteção de Chave Mestra
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Security Team" ]
---

## Contexto

O Svalinn precisa armazenar e usar chaves privadas sensíveis para:

- Assinar certificados intermediários e de dispositivos.
- Proteger a cadeia de confiança da plataforma.

As opções clássicas são:

- HSMs proprietários (custos altos, vendor lock-in, complexidade de operação).
- Soft HSMs ou soluções caseiras (maior risco de falhas de segurança).

O documento especifica o uso de **HashiCorp Vault (PKI Engine)** como core de PKI e **Shamir's Secret Sharing (SSS)** como mecanismo de proteção da chave mestra (unseal key). fileciteturn10file0

## Decisão

Adotar a seguinte combinação tecnológica para o núcleo criptográfico do Svalinn:

- **HashiCorp Vault** como motor de PKI:
  - Utilizar o engine de PKI do Vault para emissão de certificados de dispositivos e serviços.
  - Armazenar chaves privadas do CA intermediário no Vault, em backend de storage seguro.
- **Shamir's Secret Sharing** para proteção da chave mestra:
  - Dividir a chave de unseal do Vault em múltiplos fragmentos (ex.: 5 shares).
  - Exigir um quórum mínimo (ex.: 3 de 5) para realizar o unseal.
  - Cada fragmento é atribuído a um humano distinto (ou função distinta), removendo dependência de HSM proprietário.

## Consequências

### Positivas

- **Equilíbrio entre segurança e custo**: solução robusta sem necessidade imediata de HSM proprietário.
- **Segurança operacional**: nenhuma pessoa isolada tem a chave completa; é preciso quórum físico para unseal.
- **Integração nativa** com automação (APIs do Vault, PKI engine maduro).

### Negativas

- A configuração incorreta do Vault ou gestão inadequada de shares pode comprometer a disponibilidade (ex.: perda de shares) ou segurança.
- Em ambientes com requisitos regulatórios muito rígidos, pode ser exigida adoção futura de HSMs físicos certificados (FIPS 140-2/3).

## Alternativas Consideradas

- **HSM proprietário com integração customizada**: segurança elevada, porém custo e lock-in significativos, além de maior complexidade.
- **Armazenamento simples de chaves em disco criptografado**: insuficiente para o nível de segurança exigido em pagamentos.

## Referências

- Documentação do HashiCorp Vault – PKI Secrets Engine & Shamir's Secret Sharing.
- Conceitos de Secret Sharing (A. Shamir, “How to Share a Secret”, 1979).
