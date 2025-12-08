# História de Usuário: Implementação de Smart Routing (Tablet Aware)

**ID:** US-YGG-07
**TYPE:** Feature
**Epic:** Performance & Smart Routing
**Componente:** `yggdrasil-sidecar`

---

## Descrição

Como **Arquiteto de Performance**,
Eu quero **que o Sidecar envie queries diretamente para o nó do YugabyteDB que detém o dado (Tablet Leader)**,
Para que **a latência de rede seja reduzida ao eliminar saltos internos (hops) desnecessários no cluster**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Roteamento Otimizado

**Dado** que o Sidecar possui o mapa de partições (Tablets) do YugabyteDB em cache
**Quando** o Huginn faz uma query para `tenant_id: A`
**Então** o driver do Sidecar deve calcular o hash da chave
**E** abrir conexão direta com o T-Server que é Leader daquele Tablet
**E** a query não deve passar por um nó coordenador intermediário

### Cenário 2: Atualização de Topologia

**Dado** que ocorre um rebalanceamento ou failover no cluster Yugabyte
**Quando** o driver detecta erro de "Not Leader" ou timeout
**Então** ele deve forçar uma atualização do mapa de partições
**E** redirecionar a query para o novo Leader

### Cenário: Observabilidade

**Dado** que o smart routing é usado
**Então** métricas de "topology_updates" devem ser monitoradas
**E** logs devem registrar mudanças de liderança de tablet detectadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Driver:** Utilizar driver Yugabyte Smart Client (fork do pgx ou driver nativo com suporte a topologia).
2.  **Configuração:** Habilitar flag `UsePublicIP` ou `TopologyKeys` conforme configuração de rede do K8s.
3.  **ADR Compliance:** Seguir `ADR-YGGDRASIL-06`.

---

## Dependências

- Cluster YugabyteDB configurado corretamente.
- Acesso de rede direto aos Pods dos T-Servers (Headless Service).

## Referências

- [ADR-YGGDRASIL-06] Smart Routing
