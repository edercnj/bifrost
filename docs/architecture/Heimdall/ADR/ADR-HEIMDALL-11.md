# ADR-HEIMDALL-11: Estratégia de Roteamento Sticky (Home Cell)

**Status:** Accepted
**Data:** 2025-11-28
**Decisores:** Bifrost Platform Team
**Impacto:** Muninn SDK, Heimdall, Brokkr

## Contexto

Em um ambiente distribuído com múltiplas Células (UBCs), o roteamento de transações pode seguir diversas estratégias (Round-Robin, Random, Least Connections).
No entanto, o Bifrost utiliza caches locais (L1 no Sidecar, L2 no Redis) e bancos de dados distribuídos que se beneficiam de **localidade de dados**.
Enviar o mesmo Merchant para Células diferentes a cada transação ("Ping-Pong") causaria:

- "Cache Thrashing" (caches frios constantemente).
- Aumento de latência em bancos distribuídos (necessidade de buscar dados em shards remotos).

## Decisão

Adotar uma estratégia de **Roteamento Sticky** baseada no conceito de **Home Cell**:

1.  **Home Cell:** Cada Merchant é atribuído a uma Célula preferencial ("Home"). O Heimdall publica essa atribuição no Cell Map.
2.  **Sticky Behavior:** O Muninn SDK **DEVE** sempre priorizar a Home Cell para todas as transações, a menos que ela esteja indisponível.
3.  **Failover Determinístico:** Em caso de falha da Home Cell, o SDK deve tentar as "Spare Cells" listadas no mapa, em ordem.
4.  **Rebalanceamento:** O Vanir pode alterar a Home Cell de um Merchant (ex: para balancear carga). O SDK deve acatar a mudança assim que receber o novo mapa (respeitando TTL).

## Justificativa

1.  **Performance:** Maximiza o "Cache Hit Ratio" e a eficiência do banco de dados (YugabyteDB), garantindo que os dados quentes do merchant estejam na célula onde ele está processando.
2.  **Previsibilidade:** Facilita o debug e rastreamento de problemas, pois sabemos onde o merchant "mora".
3.  **Isolamento:** "Vizinhos barulhentos" afetam apenas sua própria célula, não o cluster todo (como ocorreria em Round-Robin global).

## Consequências

**Positivas:**

- Melhora significativa de latência (p99) e throughput.
- Redução de tráfego cross-zone/cross-region no banco de dados.

**Negativas:**

- Risco de "Hot Spots": Se uma célula tiver muitos merchants grandes ("Whales"), ela pode saturar enquanto outras ficam ociosas. (Mitigado pelo Vanir, que faz o rebalanceamento).
- Failover pode ser mais lento que Round-Robin puro, pois exige detecção de falha da Home Cell antes de tentar a Spare.

## Conformidade

- O JSON de topologia deve conter explicitamente o campo `home_cell`.
- Testes de carga devem verificar se 99% das requisições de um merchant vão para a mesma célula.

## Referências

- [ADR-HEIMDALL-01: Client-Side Load Balancing](./ADR-HEIMDALL-01.md)
- [ADR-HEIMDALL-04: Representar Topologia como JSON](./ADR-HEIMDALL-04.md)
