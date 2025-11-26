---
id: ADR-SVALINN-08
title: Governança, Auditoria Multi-Regional e Revogação via CRL/OCSP Distribuídos
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Security Team" ]
---

## Contexto

Em caso de comprometimento de dispositivo (roubo, perda, fraude), é necessário revogar certificados rapidamente. Além disso, emissões de certificados devem ser auditáveis e resilientes a falhas regionais.

O Svalinn define que logs de emissão são gravados em YugabyteDB Global e que a revogação é feita via CRL/OCSP distribuídos para os Sidecars. fileciteturn10file0

## Decisão

Definir as seguintes políticas de governança e revogação para o Svalinn:

1. **Auditoria Multi-Regional:**
   - Cada emissão de certificado gera um registro de auditoria:
     - DeviceID, MerchantID, timestamp, serial do certificado.
   - Esses registros são gravados em **YugabyteDB Global**, replicados entre regiões.
   - A exclusão ou alteração maliciosa em uma região não apaga evidências já replicadas.

2. **Revogação via CRL/OCSP:**
   - O Svalinn mantém uma **CRL (Certificate Revocation List)** atualizada com seriais revogados.
   - Opcionalmente, expõe OCSP para validação pontual.

3. **Distribuição de Revogação:**
   - CRLs são:
     - Distribuídas via Heimdall/CDN para Sidecars.
     - Ou _pulladas_ periodicamente (ex.: a cada 5 minutos) pelos Sidecars.
   - Durante o handshake, o Sidecar checa a CRL local antes de aceitar o certificado.

4. **Integração com Portal:**
   - Ação “Bloquear Maquininha” no Portal aciona o Svalinn para revogar o certificado correspondente, atualizando CRL/OCSP.

## Consequências

### Positivas

- Forte trilha de auditoria distribuída: difícil para atacantes apagarem rastros.
- Revogação rápida e eficaz, mesmo sem contato direto do dispositivo comprometido.
- Processo claro e acionável pelo time de negócio (Portal → Revogação técnica).

### Negativas

- CRLs grandes podem impactar memória e tempo de validação se não forem bem particionadas e expiradas.
- Requer disciplina operacional na gestão de janelas de cache da CRL para equilibrar segurança e desempenho.

## Alternativas Consideradas

- **Não usar CRL/OCSP, apenas expiração natural**: inaceitável, pois deixaria dispositivos comprometidos ativos até o fim da validade.
- **Consulta online obrigatória ao Svalinn para cada handshake**: segurança alta, porém latência e dependência central excessivas.

## Referências

- RFC 5280 – suporte a CRL e OCSP.
- Práticas de revogação em PKIs corporativas e públicas.
