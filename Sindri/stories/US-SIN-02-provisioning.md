# História de Usuário: Provisionamento de Infraestrutura (Crossplane/CAPI)

**ID:** US-SIN-02
**TYPE:** Feature
**Epic:** Core Orchestration & Provisioning
**Componente:** `sindri-controller`

---

## Descrição

Como **Sindri Controller**,
Eu quero **aplicar manifestos Crossplane e CAPI**,
Para que **a infraestrutura física (VPC, Cluster K8s) seja criada na nuvem de forma declarativa**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Criação de Infraestrutura

**Dado** que o Sindri decidiu criar um novo Stamp
**Quando** ele aplica os CRDs `CompositeResource` (Crossplane) e `Cluster` (CAPI)
**Então** os operadores correspondentes devem provisionar os recursos na AWS/Azure
**E** o Sindri deve aguardar até que o status seja `Ready`

### Cenário 2: Falha de Provisionamento

**Dado** que a API da Cloud retorna erro (ex: Quota Exceeded)
**Quando** o Crossplane falha em reconciliar
**Então** o Sindri deve reportar o erro nas métricas (`sindri_cloud_api_errors_total`)
**E** tentar novamente com backoff exponencial

### Cenário: Observabilidade

**Dado** que o provisionamento inicia
**Então** métricas de duração de cada etapa (VPC, K8s, Nodes) devem ser coletadas
**E** logs de erro da API do Cloud Provider devem ser capturados

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Crossplane:** Usar Compositions (XRDs) para abstrair detalhes de VPC/Subnet.
2.  **CAPI:** Usar `MachineDeployment` para criar Node Pools.
3.  **Timeout:** Definir timeout global para criação (ex: 45 min). Se falhar, destruir e tentar de novo.

---

## Dependências

- Crossplane e CAPI instalados no cluster de gestão.
- Credenciais de Cloud Provider configuradas.
- Dev/CI: LocalStack pode ser usado apenas para lint/plan Terraform (mock AWS) conforme [ADR-BIFROST-23]; provisionamento real continua em cloud.

## Referências

- [ADR-SINDRI-03] Stack Declarativa
- [ADR-SINDRI-05] Provisioning Pipeline
