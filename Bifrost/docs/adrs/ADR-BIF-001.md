# ADR-BIF-001: Arquitetura Celular como modelo de isolamento

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Antigravity (Architect Agent)
**Deciders:** Platform Engineering Team, CTO

## Contexto

O Bifrost precisa escalar globalmente para suportar milhões de transações financeiros com latência baixa e resiliência extrema. Arquiteturas monolíticas ou de microserviços tradicionais sofrem com "blast radius" ilimitado (uma falha em um serviço central pode derrubar toda a plataforma) e dificuldade de conformidade com leis de residência de dados (LGPD, GDPR) em deploy único.

Precisamos de um modelo que garanta:

1.  **Isolamento de Falhas:** Um erro em um tenant ou região não deve afetar outros.
2.  **Residência de Dados:** Dados de clientes brasileiros ficam no Brasil, europeus na Europa.
3.  **Escala Infinita:** A capacidade deve crescer linearmente adicionando unidades, sem gargalos centrais.

## Decisão

Adotamos a **Arquitetura Celular** (Cellular Architecture) como padrão fundamental de deployment e isolamento.

O sistema é dividido hierarquicamente em:

1.  **Cell (Célula):** Unidade atômica lógica. Contém um conjunto completo de serviços (App + Dados) para servir um subconjunto de tenants (Shard). Uma Cell é autocontida e não compartilha banco de dados com outras Cells.
2.  **Stamp (Selo):** Unidade física de infraestrutura (Cluster K8s + Banco de Dados Físico + Rede). Um Stamp hospeda múltiplas Cells. O Stamp provê os recursos computacionais.
3.  **Region (Região):** Fronteira geográfica e de compliance (ex: `sa-east-1` para Brasil). Contém múltiplos Stamps. Dados nunca saem da Região de origem, exceto para agregação anônima.

Critérios:

- Cada Tenant é alocado a uma única Cell.
- O roteamento é feito no Edge (SDK) ou Ingress global baseando-se no ID do Tenant para direcionar à Cell correta.
- O `Sindri` é o orquestrador que cria Stamps.
- O `Brokkr` é o operador que cria Cells dentro dos Stamps.

## Consequências

### Positivas

- **Blast Radius Limitado:** Uma falha de software ou dados corrompidos afeta apenas a Cell (e seus tenants), não a plataforma toda.
- **Compliance Nativo:** Segregação física de dados por região é garantida pela topologia.
- **Escalabilidade Linear:** Para aguentar mais carga, criamos mais Stamps/Cells horizontalmente.
- **Rollout Seguro:** Updates podem ser feitos "Cell por Cell" (Canary por Tenant).

### Negativas

- **Complexidade de Roteamento:** Clientes precisam saber para qual Cell enviar a requisição (resolvido por Heimdall/Muninn).
- **Overhead de Infraestrutura:** Múltiplas instâncias de serviços e bancos podem consumir mais recursos basais do que um cluster gigante compartilhado.
- **Fragmentação de Dados:** Analytics e relatórios globais exigem pipelines de agregação (ETL) complexos.

### Riscos

- **Desbalanceamento:** Cells "baleias" (tenants muito grandes) podem saturar um Stamp se não houver rebalanceamento (mitigado por Cell Migration).
- **Complexidade de Gestão:** Operar milhares de Cells exige automação extrema (daí a necessidade de Operators como Sindri/Brokkr).

## Alternativas Consideradas

### Alternativa 1: Microserviços Tradicionais (Cluster Único Global)

- **Prós:** Simplicidade inicial, menos overhead.
- **Contras:** SPOF gigante, difícil escalar banco de dados, latência alta para usuários distantes, impossível cumprir data residency estrita.

### Alternativa 2: Namespace-per-Tenant (Soft Isolation)

- **Prós:** Menor overhead que Clusters dedicados.
- **Contras:** Não isola falhas de vizinhos barulhentos no nível de Kernel/Banco tão bem quanto Stamps físicos separados para grandes volumes.

## Referências

- Bifrost/docs/ARCHITECTURE-OVERVIEW.md (Seção 3.2)
- AWS Whitepaper: Fault Isolation with Shuffle Sharding
