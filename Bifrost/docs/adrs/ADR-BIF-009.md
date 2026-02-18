# ADR-BIF-009: MinIO como object storage para topology maps e CRLs

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Antigravity (Architect Agent)
**Deciders:** Platform Engineering

## Contexto

Vários componentes do Bifrost precisam armazenar blobs (objetos binários) e servi-los via HTTP/CDN:

1.  **Heimdall:** Mapas de topologia assinados.
2.  **Svalinn:** Listas de Revogação de Certificados (CRLs).
3.  **Sindri:** Estado do Terraform (tfstate).

Requisitos:

- Compatibilidade S3 (padrão de mercado).
- Capacidade de rodar On-Premises (dentro dos Clusters K8s) e na Nuvem.
- Alta disponibilidade e consistência.
- Independência de Cloud Provider (não depender exclusivamente de AWS S3 ou GCS).

## Decisão

Adotamos **MinIO** como solução de Object Storage padrão.

- Em ambiente produtivo na nuvem, podemos usar o serviço gerenciado compatível com S3 se desejado (AWS S3), mas a **interface** é sempre S3 API.
- Para ambientes On-Prem, Híbridos ou Local Development, o MinIO é o componente oficial deployado nos Stamps.
- O `Heimdall` e `Svalinn` publicam artefatos em buckets versionados.

## Consequências

### Positivas

- **S3 Compatible:** Padrão de indústria. Se migrarmos para AWS S3, Azure Blob (via gateway) ou GCS, o código não muda.
- **Self-Hosted:** Permite operação totalmente desconectada (Air-gapped) ou em Data Centers próprios.
- **Performance:** MinIO é otimizado para alta performance.

### Negativas

- **Gestão de Storage:** Operar MinIO em cluster K8s exige gestão de discos (PV/PVCs), capacidade e backup. É mais complexo que usar S3 gerenciado.

### Riscos

- **Perda de Dados:** Se os discos do MinIO falharem sem RAID/Replicação adequada, perdemos o estado. (Mitigação: Deploy em modo Distributed MinIO com Erasure Coding).

## Alternativas Consideradas

### Alternativa 1: Cloud-Specific Storage (AWS S3, Azure Blob) direto

- **Prós:** Zero gestão de infra.
- **Contras:** Vendor lock-in forte. Inviabiliza deploy on-prem ou híbrido transparente.

### Alternativa 2: Ceph

- **Prós:** Solução storage completa (Block + Object).
- **Contras:** Complexidade operacional massiva. MinIO é mais focado e leve para apenas Object Storage.

## Referências

- min.io
- Bifrost/docs/components/heimdall.md
