---
parent: bifrost-platform
section: dashboards
---

# 13. Dashboards Obrigatórios

| Dashboard             | Conteúdo                                                                                         |
| :-------------------- | :----------------------------------------------------------------------------------------------- |
| **Bifrost Global**    | Mapa de Stamps, status (green/yellow/red), TPS global, SiP active count, Kafka consumer lag, kafka_fallback pending count |
| **Stamp Detail**      | TPS por Cell, latência p50/p95/p99, error rate, Dragonfly hit rate, DB connections, kafka_fallback status |
| **Transaction Flow**  | Trace de uma transação (Muninn → Ingress → Huginn → DB), com breakdown de cada etapa             |
| **SiP Monitor**       | Stamps em SiP, tamanho do buffer, taxa de drenagem, transações pendentes                         |
| **Capacity Planning** | CPU/Memory por Stamp, HPA events, Stamp utilization %, projeção de crescimento                   |
