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
