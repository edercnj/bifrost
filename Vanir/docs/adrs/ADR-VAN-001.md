# ADR-VAN-001: Aceitação de SPOF em Escritas — Estratégia de Failover

**Status:** Aceita
**Data:** 2026-02-17
**Autor:** Eder

## Contexto

O Vanir atua como hub centralizado de dados mestres (Master Data Hub) da Bifrost. Todas as operações de **escrita** — criação de Merchants, provisionamento de Devices, atualização de Activation Policies, Re-homing — são executadas **exclusivamente** no Vanir. Os Stamps (regional clusters) são consumidores somente-leitura que replicam dados via eventos.

Esta arquitetura cria um **Single Point of Failure (SPOF) para operações de escrita**:
- **Se o Vanir cai:** Nenhum novo merchant pode ser onboarded
- **Se o Vanir cai:** Nenhum device pode ser provisionado
- **Se o Vanir cai:** Re-homing de clientes não é possível
- **Impacto:** Crescimento e operações de negócio são bloqueadas

**Duração típica de indisponibilidade:** 30-60 minutos (incluindo detecção, failover manual, validação).

**Operações de leitura NÃO são afetadas:** Svalinn, Heimdall e Muninn consomem cache local e podem continuar validando identidades e roteando transações.

## Decisão

**Aceitar o SPOF para escritas na v1 do Vanir**, com mitigações explícitas:

### Mitigações de v1:
1. **Multi-Replica para Leituras:** Banco YugabyteDB global roda com 3+ nós. Svalinn e Heimdall usam réplicas de leitura (zero impacto em disponibilidade de leitura).
2. **Replicação de Dados Críticos:** Via CDC do Yggdrasil, Master Data é replicado continuamente para Stamps. Até 5 segundos de atraso aceitável para replicação.
3. **SLO para Disponibilidade de Escrita:** **99.9%** anual = 8.7 horas de downtime permitido por ano. Isso significa tempo de parada esperado de ~43 minutos/mês.
4. **Procedimento Manual de Failover:** Documentado e testado a cada release. Promove um Sindri standby ou reseta o Vanir em outro Stamp.
5. **Monitoramento Agressivo:** Alertas em tempo real se Vanir fica indisponível por > 5 minutos.

### Roadmap para v2:
- Implementar **Active-Passive Failover** com Leader Election automático
- Múltiplas instâncias do Vanir competindo por lock distribuído (YugabyteDB Raft)
- Failover automático < 30 segundos
- RTO = 30s, RPO = 0

## Alternativas Consideradas

### 1. Arquitetura Active-Active (Escritas Distribuídas)
**Prós:**
- Eliminaria completamente o SPOF
- Alta disponibilidade imediata (v1)

**Contras:**
- Risco crítico de split-brain: dois Vanirs escrevendo simultaneamente podem gerar estados divergentes
- Requer consenso distribuído complexo (Raft/Paxos) — overhead operacional
- Master Data teria múltiplas versões (conflito em cascade)
- Viabilidade: 6-12 meses de desenvolvimento

### 2. Event-Sourced Writes (Escrita Assíncrona)
**Prós:**
- Desacoplaria writes de leitura imediata
- Permitiria múltiplas instâncias

**Contras:**
- Introduziria consistência **eventual** para cadastros críticos (Merchants, Devices)
- Onboarding levaria minutos em vez de segundos
- Complicaria lógica de validação (KYB pendente?)
- User experience degradado (imprevisibilidade)

### 3. Multi-Region Vanir (Georeplicação)
**Prós:**
- Failover geográfico automático

**Contras:**
- Requer infraestrutura em múltiplas regiões simultaneamente
- Custo operacional quadruplicado
- Complexidade de consenso transatlântico (latência)
- Justifica-se apenas se> 99.99% SLO (não planejado para v1)

## Consequências

### Positivas
✅ **Simplicidade Operacional:** Uma única instância = menos configuração, menos bugs.
✅ **Implementação Rápida:** Disponível em v1 (Q1 2026) sem delay.
✅ **Consistência Garantida:** Master Data sempre consistente (CP, não AP).
✅ **Roadmap Claro:** Migração para Active-Passive bem definida para v2.

### Negativas
❌ **Risco de Negócio:** ~40 minutos/mês de impossibilidade de onboarding/provisioning.
❌ **Operações Criticas:** Procedimento de failover manual requer SRE experiente.
❌ **Janela de Recuperação:** Até 1 hora de downtime é aceitável por SLA, mas frustrante para ops.

### Mitigação de Risco
- **Monitoramento:** Alertas de degradação do Vanir gatilham imediatamente.
- **Playbook Documentado:** Procedimento de failover manual testado mensalmente.
- **Backup Strategy:** Snapshots do YugabyteDB cada 6 horas. RTO < 30 min.

## Implementação

### v1 (Atual):
```
[Vanir (Instância Única)]
     ↓
[YugabyteDB Global (3+ nós com Raft)]
     ↓
[CDC Streamer] → [RabbitMQ] → [Stamps + Heimdall + Svalinn]
```

**Failover Manual:**
```bash
# 1. Detectar indisponibilidade
kubectl logs -f deployment/vanir

# 2. Ativar instância standby em Stamp-MGMT-02
kubectl set image deployment/vanir-standby vanir=vanir:latest

# 3. Promover DB readonly → read-write
psql -U vanir_admin -h yugabyte-global \
  "SELECT pg_promote();"

# 4. Validar replicação de dados
curl http://vanir-standby:8080/health/ready

# Tempo Total: 15-20 minutos
```

### v2 (Roadmap 2026-H2):
```
[Vanir-A] ←→ Leader Election ←→ [Vanir-B]
     ↓                              ↓
[YugabyteDB Global Raft Consensus]
     ↓
[Automático Failover < 30s]
```

## Suposições

1. **Disponibilidade Suficiente:** 99.9% SLO (8.7h/ano) é aceitável para negócio.
2. **Operações Preparadas:** SRE team treinado em failover manual.
3. **Monitoramento Confiável:** Detecção de falha do Vanir em < 5 min (probes de health).

## Referências Relacionadas
- ADR-MDM-001: Centralized Master Data Hub
- ADR-MDM-002: Placement Decoupling
- Seção 5.1 de ARCHITECTURE-OVERVIEW.md: Resiliência e Continuidade
