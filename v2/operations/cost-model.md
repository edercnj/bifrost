---
parent: bifrost-platform
section: cost-model
---

# 12. Cost Model

## 12.1 Composição de Custo por Stamp Regional

| Componente                   | Recursos Típicos           | Custo Estimado Mensal |
| :--------------------------- | :------------------------- | :-------------------- |
| K8s Cluster (3 nodes mínimo) | 3x 4vCPU, 16GB             | ~$450                 |
| PostgreSQL (por Cell, via CloudNativePG) | Primary + replica por Cell. Sizing na modelagem. | Variável por Cell |
| Dragonfly (1 instância por Stamp) | 2vCPU, 16GB RAM       | ~$120                 |
| Networking                   | ~2TB/mês tráfego           | ~$200                 |
| **Total por Stamp**          |                            | **~$1.420/mês**       |

> Nota: Kafka Global roda no Stamp-MGMT (custo alocado ao Control Plane, não a cada Stamp Regional). Stamps regionais não possuem broker de mensageria local — publicam diretamente no Kafka Global.

### Notas (Cache L2-only)

- **Remoção de Cache L1 por pod**: o custo de cache deixa de escalar linearmente com o número de pods (memória duplicada por pod) e passa a se concentrar no **Dragonfly por Stamp**.
- **Sizing do Dragonfly**: com L2-only no hot path, qualquer aumento de working set (ctx + BINs + rules + idempotency + rate limit) pode exigir ajuste de **RAM/CPU** no Dragonfly.
- **Efeito no PostgreSQL**: evictions/indisponibilidade do Dragonfly deslocam carga para o PG por Cell; capacity planning deve considerar esse cenário (picos e degradação).

## 12.2 Regras de Right-Sizing

| Regra                | Threshold                          | Ação                                       |
| :------------------- | :--------------------------------- | :----------------------------------------- |
| Criar novo Stamp     | Stamp > 80% capacidade por 7 dias  | [Sindri](../services/sindri.md) provisiona novo Stamp               |
| NÃO criar Stamp      | Capacidade resolvida via HPA       | [Brokkr](../services/brokkr.md) escala Cells primeiro (mais barato) |
| Drenar Stamp         | Stamp < 20% utilização por 30 dias | Migrar tenants, drenar, destruir           |

## 12.3 Métrica-Chave

```
custo_por_transacao = custo_total_infra_mensal / total_transacoes_mensais
Target: < R$ 0,003 por transação (em escala de 100M+ TXN/mês)
```
