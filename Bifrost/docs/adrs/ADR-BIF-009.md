# ADR-BIF-009 — MinIO como Object Storage para Topology Maps e CRLs

**Status:** Proposto
**Data:** 2026-02-17
**Autor:** Architecture Team
**Escopo:** Bifrost Platform — Control Plane (Stamp-MGMT)

---

## 1. Contexto

O **Bifrost** necessita de um serviço de armazenamento de objetos para operações críticas:

1. **Topology Maps (Heimdall):** Arquivos JSON estáticos assinados contendo o mapa da topologia de células para que o **Muninn SDK** possa rotear requisições de cliente-side. Estes mapas são gerados pelo `heimdall-publisher` em reação a eventos do **Brokkr** e **Vanir**, e servidos globalmente via MinIO Origin + CDN.

2. **Certificate Revocation Lists (Svalinn):** Listas de revogação de certificados distribuídas pelo `svalinn-crl-distributor` em formato PEM, versionadas por timestamp, servidas via **Heimdall Origin** para consumo por **Yggdrasil Sidecars** e gateways da borda.

3. **Artefatos de Provisioning (Sindri):** Estados de Terraform/Crossplane, planos de execução e logs de provisionamento de infraestrutura.

4. **Potencial: Mandates e Arquivos de Marca (Mimir):** Arquivos de configuração de marca (Brand Mandate Files) e listas de EMV CAPKs usadas no **Mimir** para validação de transações.

### Requisitos Arquiteturais

- **Cloud-Agnostic:** Nenhuma dependência de S3 gerenciado (AWS), GCS (Google Cloud) ou Azure Blob Storage.
- **Kubernetes-Native:** Rodando como **StatefulSet** no Stamp-MGMT Kubernetes.
- **S3-Compatible:** API totalmente compatível com AWS S3 (não apenas em leitura, mas também em escrita, replicação, versionamento).
- **Multi-Tenant & Isolado por Componente:** Buckets separados por componente (`bifrost-heimdall-maps`, `bifrost-svalinn-crls`, etc.) com política de acesso clara.
- **HA & Resiliência:** Estratégias de replicação cross-region e sincronização para mitigação de SPOF.
- **Auditoria e Versionamento:** Histórico imutável de objetos, logs de acesso, rastreabilidade de alterações.

---

## 2. Decisão

**Adotar MinIO como object storage padrão para o Bifrost.**

MinIO será implantado como um **StatefulSet Kubernetes** no **Stamp-MGMT** (Control Plane Global), operando em modo **Gateway S3-compatível** com suporte a:

- Replicação intra-regional (síncrona em PVCs locais de alta performance).
- Replicação cross-region (assíncrona via Helm jobs ou operadores dedicados) para disaster recovery.
- Versionamento de objetos e ciclo de vida (para limpeza de CRLs antigas).
- Integração nativa com Kubernetes (sem dependência de cloud provider).
- HTTPS/TLS via cert-manager para comunicação segura.
- Acesso anônimo (leitura) via Ingress para CDN e Seed Nodes.

### Nomes de Buckets Padrão

| Componente | Bucket | Propósito | Retenção | Access |
|-----------|--------|-----------|----------|--------|
| **Heimdall** | `bifrost-heimdall-maps` | Topology maps JSON (por merchant, por região) | TTL: 7 dias (old versions) | Read-public, Write-restricted |
| **Svalinn** | `bifrost-svalinn-crls` | Certificate Revocation Lists (versionadas) | TTL: 30 dias (old), Permanent (current) | Read-public, Write-restricted |
| **Sindri** | `bifrost-sindri-terraform` | Estado do Terraform / planos de Crossplane | TTL: 90 dias (backups antigos) | Read-restricted, Write-restricted |
| **Mimir** | `bifrost-mimir-mandates` | EMV CAPK, Brand Mandate Files | TTL: 365 dias (histórico) | Read-restricted, Write-restricted |
| **Global Backups** | `bifrost-global-backups` | Snapshots de YugabyteDB, configurações | TTL: 1 ano | Read-restricted, Write-restricted |

---

## 3. Consequências

### 3.1 Positivas

✅ **Cloud-Agnostic:** Sem lock-in em provedores cloud. Mesmo comportamento em on-premise, AWS, GCP, Azure, etc.

✅ **Independência:** MinIO é software open-source auto-hospedado; Bifrost não depende de serviços gerenciados externos.

✅ **API S3 Completa:** Ferramentas e bibliotecas (boto3, AWS SDK Java, Terraform S3 provider) funcionam sem modificação.

✅ **Kubernetes-Native:** Integração limpa com Operators (MinIO Operator), cert-manager, NetworkPolicy, RBAC.

✅ **Performance Previsível:** PVCs em storage local (SSD) oferecem latência determinística, sem variabilidade de rede pública.

✅ **Multi-Região Controlada:** Replicação cross-region sem dependência de configurações proprietárias do cloud.

✅ **Custo:** Redução de custos de egress de dados em comparação com S3 quando tráfego é interno ao Kubernetes.

### 3.2 Negativas

⚠️ **Overhead Operacional:** MinIO requer monitoramento, patches, snapshots de dados, gerenciamento de capacidade, disaster recovery coordenado.

⚠️ **Storage Local:** Dependência de storage rápido (PVCs) e replicação adequada; sem abstrair complexidade de infra de storage do cluster.

⚠️ **Escalabilidade Manual:** Crescimento de storage requer provisionamento de PVCs adicionais e possível rebalanceamento de dados.

⚠️ **Sem Serviço Gerenciado:** Bifrost é responsável por backup, upgrades, patches de segurança e tuning de performance do MinIO.

### 3.3 Riscos

🔴 **Single Point of Failure (SPOF):** Se MinIO fica indisponível no Stamp-MGMT, **publishers** (Heimdall, Svalinn, Sindri) não conseguem escrever novos artefatos. **Clientes** (SDK, Sidecars) continuam operacionais usando cache local, mas atualizações param.

**Mitigação:**
- Múltiplas réplicas de MinIO dentro do Stamp-MGMT com quórum de consenso (requer Operator ou manual setup).
- Cross-region MinIO secondário com replicação assíncrona contínua; failover manual ou automático via script.
- Cache de longa duração no Muninn SDK (24h) e Sidecars (local PVC); CDN cacheando topology maps por 60s.

🔴 **Data Loss sem Backup:** Falha de storage backing (PVCs) resulta em perda permanente de topology maps e CRLs.

**Mitigação:**
- **Snapshots Automáticos:** Helm Job ou CronJob que cria snapshots diários de toda a PVC do MinIO, armazenando-os em storage externo (ex: NAS corporativa, or cross-region S3 gerenciado em staging/prod).
- **Cross-Region Replication:** MinIO replicating para outro Stamp-MGMT standby em zona geográfica diferente.
- **Backup Imutável:** Versioning habilitado com política de que versões antigas nunca são deletadas (apenas expiram conforme TTL).

🔴 **Latência de Publicação:** Publicação de novo mapa pelo `heimdall-publisher` requer escrita em MinIO (network latency) + purge de CDN. Em caso de alta latência, pode atrasar propagação de mudanças de topologia.

**Mitigação:**
- Target SLA: `< 2s` do evento de publicação até objeto estar em MinIO. P95 latência < 500ms.
- Batching de eventos pequenos para reduzir roundtrips ao MinIO.

---

## 4. Mitigação de SPOF — Estratégias

### 4.1 HA Dentro do Stamp-MGMT

Implantar **MinIO em modo distribuído** com múltiplas instâncias (3, 5 ou 7 nós) compartilhando o mesmo storage backend (PVC erasure-coded ou replicated):

```yaml
apiVersion: miniooperator.min.io/v1
kind: Tenant
metadata:
  name: bifrost-minio
spec:
  image: quay.io/minio/minio:latest
  imagePullPolicy: IfNotPresent
  pools:
  - servers: 4                           # 4 servidores por zona
    volumesPerServer: 2                  # 2 volumes (8 discos lógicos total)
    volumeClaimTemplate:
      spec:
        accessModes: [ReadWriteOnce]
        storageClassName: fast-ssd       # Storage local de alta performance
        resources:
          requests:
            storage: 500Gi               # Ajustar conforme necessidade
  pools:
  - servers: 4                           # Zone 2
    volumesPerServer: 2
    affinity:
      podAntiAffinity:
        preferredDuringSchedulingIgnoredDuringExecution:
        - weight: 100
          podAffinityTerm:
            labelSelector:
              matchExpressions:
              - key: app
                operator: In
                values: [minio]
            topologyKey: topology.kubernetes.io/zone
  metrics:
    enabled: true
  console:
    enabled: true
```

**Benefício:** Se 1-2 nós falham, MinIO continua operável com degradação (leitura/escrita via Erasure Code).

### 4.2 Replicação Cross-Region

Configurar **MinIO-to-MinIO Replication** para um segundo MinIO em outro Stamp-MGMT (em outra zona geográfica):

```yaml
# No Stamp-MGMT Primário
mc mirror --watch --remove s3://bifrost-minio/bifrost-heimdall-maps \
          s3://bifrost-minio-dr/bifrost-heimdall-maps
```

**Frequência:** Contínua, com RTO objetivo < 15 minutos para failover manual.

### 4.3 Caching na Borda (Defense in Depth)

1. **Muninn SDK:** TTL de cache local de 24h para topology maps. Mesmo se MinIO e CDN falham, cliente continua transacionando com mapa antigo.

2. **Heimdall Seed Nodes:** Cópia local (read-only) da topologia atualizada via cronjob horário. Se MinIO/CDN falha, Seed Nodes servem versão anterior conhecida (max 1h de atraso).

3. **CDN:** Cache de 60s em POP global (Cloudflare). Permite que 99% das requisições sejam servidas do edge, mesmo com latência variável do MinIO.

4. **Sidecars:** CRL cacheada em PVC local por 24h com revalidação assíncrona. Certificados revogados após 24h podem não ser detectados imediatamente, mas critério aceitável para CRL (padrão PKI).

---

## 5. Alternativas Consideradas

### 5.1 Cloud-Native (S3/GCS/Azure Blob)

**Prós:** Sem overhead operacional, HA automática, escalabilidade ilimitada.

**Contras:** Lock-in a provider específico, custos de egress de dados, dependência de conectividade da internet pública, violação da restrição **cloud-agnostic** do Bifrost.

**Decisão:** Rejeitada.

### 5.2 CephFS (Storage distribuído on-premise)

**Prós:** Distribuído, sem SPOF, open-source, HA nativa.

**Contras:** Overhead operacional ainda maior que MinIO, requer expertise em Ceph, complexidade de setup superior, não oferece API S3 out-of-the-box.

**Decisão:** Rejeitada (MinIO é mais simples).

### 5.3 PersistentVolumeClaim Local

**Prós:** Simples, sem overhead de container adicional.

**Contras:** Sem API S3 compatível, replicação manual, não permite múltiplos acessos concorrentes seguros, sem versionamento nativo.

**Decisão:** Rejeitada (inadequado para requisitos de API).

---

## 6. Referências

| Documento | Relevância |
|-----------|-----------|
| [ARCHITECTURE-OVERVIEW.md](../ARCHITECTURE-OVERVIEW.md) | Stack tecnológico: MinIO mencionado como object storage para Stamp-MGMT |
| [Heimdall.md](../Heimdall.md) | Topology maps publicados em MinIO Global (Stamp-MGMT) |
| [Svalinn.md](../Svalinn.md) | CRLs distribuídas via MinIO + Heimdall Origin |
| [ADR-BIFROST-003](./ADR-BIFROST-003.md) | Everything on Kubernetes — MinIO como StatefulSet |
| [ADR-BIFROST-004](./ADR-BIFROST-004.md) | Topologia Física em Stamps — MinIO no Stamp-MGMT |
| [Rule 07 — Infraestrutura](../../.claude/rules/07-infrastructure.md) | K8S manifests para Bifrost, incluindo storage |

---

## 7. Rastreabilidade

| EPIC | Story | Componente | Status |
|------|-------|-----------|--------|
| EPIC-001 | STORY-010 | Heimdall Publisher | Depends on ADR-BIF-009 |
| EPIC-001 | STORY-011 | Svalinn CRL Distributor | Depends on ADR-BIF-009 |
| EPIC-001 | STORY-015 | Sindri Terraform State Store | Depends on ADR-BIF-009 |

---

## 8. Decisão Final

**MinIO é aprovado como object storage padrão para Bifrost**, desplegado como StatefulSet no Stamp-MGMT com as seguintes garantias:

1. **API S3-compatível:** Nenhuma mudança de código para clientes (boto3, Terraform S3 backend, SDKs Java).
2. **Cloud-Agnostic:** Rodando em Kubernetes puro, sem acoplamento a cloud provider.
3. **HA Dentro de Stamp-MGMT:** Múltiplos nós com replicação de dados (Erasure Coding ou replicação 2x).
4. **Backup Cross-Region:** Replicação assíncrona contínua para Stamp-MGMT DR ou NAS corporativo.
5. **Cache em Camadas:** SDK, Seed Nodes e CDN mitigam impacto de falha do MinIO.
6. **Roadmap de Monitoramento:** Alertas em latência de publicação, capacidade de storage, saúde do cluster MinIO.

---

## 9. Próximos Passos

1. **Helm Chart / Operator:** Definir deployment reproducível de MinIO com Operator MinIO e PVCs configuráveis.
2. **Integração com Bifrost CLI:** Comandos para gerenciar buckets, políticas de retenção, cross-region replication.
3. **Testes de Failover:** Validar RTO/RPO em cenários de perda de nó, perda de PVC, indisponibilidade de Stamp-MGMT.
4. **Documentação Operacional:** Runbooks para unseal, snapshots, replicação, recovery de dados.
5. **Monitoramento:** Prometheus metrics, alertas em SLOs (latência de publicação, disponibilidade).

---

## 10. Histórico de Aprovação

| Data | Revisor | Status | Comentários |
|------|---------|--------|------------|
| 2026-02-17 | Proposed | — | — |
| TBD | Architecture Review Board | Pending | — |

---

**Fim do ADR-BIF-009**
